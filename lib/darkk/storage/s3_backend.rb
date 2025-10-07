require 'aws-sdk-s3'
require 'digest'
require 'securerandom'
require 'time'
require_relative 'errors'
require_relative '../error_recovery'
require_relative '../logger'

module Darkk
  class Storage
    class S3Backend
      include ErrorRecovery
      include OperationLogging

      MAX_FILE_SIZE = 5 * 1024 * 1024 * 1024 # 5GB S3 single upload limit
      DEFAULT_RETRY_ATTEMPTS = 3
      DEFAULT_RETRY_DELAY = 1.0

      def initialize(config)
        @config = validate_config(config)
        @s3_client = build_s3_client
        @bucket = @config[:bucket]
        @retry_attempts = @config[:retry_attempts] || DEFAULT_RETRY_ATTEMPTS
        @retry_delay = @config[:retry_delay] || DEFAULT_RETRY_DELAY

        # Initialize enhanced retry handler
        @retry_handler = RetryHandler.new(
          max_retries: @retry_attempts,
          base_delay: @retry_delay,
          max_delay: 60,
          circuit_breaker: CircuitBreaker.new("s3_backend_#{@bucket}")
        )

        # Register with health monitor
        Darkk.health_monitor.register_component("s3_backend_#{@bucket}", health_check_proc)
      end

      def store(content, metadata: {})
        log_operation("s3_backend.store", data: { bucket: @bucket, size: content&.bytesize }) do
          begin
            validate_content(content)
            validate_metadata(metadata)
          rescue ArgumentError
            raise # Re-raise ArgumentError as-is
          end

          storage_key = generate_storage_key
          content_binary = content.is_a?(String) ? content : content.to_s
          checksum = Digest::SHA256.hexdigest(content_binary)
          size = content_binary.bytesize

          # Prepare S3 object metadata
          s3_metadata = {
            'content-checksum' => checksum,
            'original-size' => size.to_s
          }

          # Add optional metadata
          s3_metadata['content-type'] = metadata[:content_type] if metadata[:content_type]
          s3_metadata['original-filename'] = metadata[:original_filename] if metadata[:original_filename]

          result = @retry_handler.execute("store_#{storage_key}") do |attempt|
            Darkk::Logger.debug("Storing content to S3", data: {
              bucket: @bucket,
              storage_key: storage_key,
              size: size,
              attempt: attempt
            })

            if size > 100 * 1024 * 1024 # Use multipart upload for files > 100MB
              upload_multipart(storage_key, content_binary, s3_metadata)
            else
              upload_single(storage_key, content_binary, s3_metadata)
            end

            Darkk.health_monitor.mark_healthy("s3_backend_#{@bucket}", {
              last_operation: 'store',
              storage_key: storage_key,
              size: size
            })

            {
              storage_key: storage_key,
              checksum: checksum,
              size: size
            }
          end

          # Handle retry handler error responses
          if result.is_a?(Hash) && result[:status] == 'error'
            Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", result[:message], {
              operation: 'store',
              storage_key: storage_key,
              attempts: result[:attempts]
            })
            raise BackendError, "Failed to store after #{result[:attempts]} attempts: #{result[:message]}"
          end

          result
        end
      rescue CircuitOpenError => e
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", e.message, {
          operation: 'store',
          circuit_open: true
        })
        raise BackendError, "S3 backend circuit breaker open: #{e.message}"
      rescue Aws::S3::Errors::InvalidAccessKeyId, Aws::S3::Errors::SignatureDoesNotMatch
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", "Invalid AWS credentials", {
          operation: 'store'
        })
        raise AccessDeniedError, "Invalid AWS credentials"
      rescue Aws::S3::Errors::NoSuchBucket
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", "Bucket does not exist", {
          operation: 'store'
        })
        raise BackendError, "S3 bucket '#{@bucket}' does not exist"
      rescue Aws::S3::Errors::AccessDenied
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", "Access denied", {
          operation: 'store'
        })
        raise AccessDeniedError, "Access denied to S3 bucket '#{@bucket}'"
      rescue Aws::S3::Errors::ServiceError => e
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", e.message, {
          operation: 'store',
          service_error: true
        })
        raise BackendError, "S3 service error: #{e.message}"
      rescue StandardError => e
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", e.message, {
          operation: 'store',
          exception: e.class.name
        })
        raise BackendError, "Failed to store content: #{e.message}"
      end

      def retrieve(storage_key, verify_checksum: true)
        begin
          validate_storage_key(storage_key)
        rescue ArgumentError
          raise # Re-raise ArgumentError as-is
        end

        response = with_retry do
          @s3_client.get_object(bucket: @bucket, key: storage_key)
        end

        content = response.body.read

        if verify_checksum
          stored_checksum = response.metadata['content-checksum']
          actual_checksum = Digest::SHA256.hexdigest(content)

          if stored_checksum && stored_checksum != actual_checksum
            raise ChecksumMismatchError, "expected: #{stored_checksum}, actual: #{actual_checksum}"
          end
        end

        content
      rescue Aws::S3::Errors::InvalidAccessKeyId, Aws::S3::Errors::SignatureDoesNotMatch
        raise AccessDeniedError, "Invalid AWS credentials"
      rescue Aws::S3::Errors::NoSuchKey
        raise ContentNotFoundError, storage_key
      rescue Aws::S3::Errors::AccessDenied
        raise AccessDeniedError, "Access denied to retrieve '#{storage_key}'"
      rescue Aws::S3::Errors::ServiceError => e
        raise BackendError, "S3 service error: #{e.message}"
      rescue StandardError => e
        raise BackendError, "Failed to retrieve content: #{e.message}"
      end

      def exists?(storage_key, include_metadata: false)
        begin
          validate_storage_key(storage_key)
        rescue ArgumentError
          raise # Re-raise ArgumentError as-is
        end

        response = with_retry do
          @s3_client.head_object(bucket: @bucket, key: storage_key)
        end

        if include_metadata
          {
            exists: true,
            size: response.content_length,
            checksum: response.metadata['content-checksum'],
            last_modified: response.last_modified
          }
        else
          true
        end
      rescue Aws::S3::Errors::InvalidAccessKeyId, Aws::S3::Errors::SignatureDoesNotMatch
        raise AccessDeniedError, "Invalid AWS credentials"
      rescue Aws::S3::Errors::NotFound
        include_metadata ? { exists: false } : false
      rescue Aws::S3::Errors::AccessDenied
        raise AccessDeniedError, "Access denied to check '#{storage_key}'"
      rescue Aws::S3::Errors::ServiceError => e
        raise BackendError, "S3 service error: #{e.message}"
      rescue StandardError => e
        raise BackendError, "Failed to check existence: #{e.message}"
      end

      def delete(storage_key, force: false)
        begin
          validate_storage_key(storage_key)
        rescue ArgumentError
          raise # Re-raise ArgumentError as-is
        end

        # Check if content exists first
        unless exists?(storage_key)
          raise ContentNotFoundError, storage_key
        end

        # If force is false, we could check if content is referenced elsewhere
        # For now, we'll proceed with deletion

        with_retry do
          @s3_client.delete_object(bucket: @bucket, key: storage_key)
        end

        {
          status: 'success',
          storage_key: storage_key,
          deleted_at: Time.now.iso8601
        }
      rescue Aws::S3::Errors::InvalidAccessKeyId, Aws::S3::Errors::SignatureDoesNotMatch
        raise AccessDeniedError, "Invalid AWS credentials"
      rescue Aws::S3::Errors::NoSuchKey
        raise ContentNotFoundError, storage_key
      rescue Aws::S3::Errors::AccessDenied
        raise AccessDeniedError, "Access denied to delete '#{storage_key}'"
      rescue Aws::S3::Errors::ServiceError => e
        raise BackendError, "S3 service error: #{e.message}"
      rescue StandardError => e
        raise BackendError, "Failed to delete content: #{e.message}"
      end

      def name
        's3'
      end

      def available?
        @retry_handler.execute("availability_check") do
          @s3_client.head_bucket(bucket: @bucket)
          Darkk.health_monitor.mark_healthy("s3_backend_#{@bucket}", {
            last_operation: 'availability_check'
          })
          true
        end
      rescue => e
        Darkk.health_monitor.mark_unhealthy("s3_backend_#{@bucket}", e.message, {
          operation: 'availability_check'
        })
        false
      end

      # Health check for monitoring
      def health_check
        begin
          available? ? { healthy: true } : { healthy: false, error: 'Backend not available' }
        rescue => e
          { healthy: false, error: e.message }
        end
      end

      def capabilities
        {
          max_file_size: MAX_FILE_SIZE,
          supports_streaming: true,
          supports_encryption: true
        }
      end

      def config
        # Return configuration with sensitive values masked
        {
          bucket: @config[:bucket],
          region: @config[:region],
          endpoint: @config[:endpoint],
          access_key_id: mask_value(@config[:access_key_id]),
          secret_access_key: mask_value(@config[:secret_access_key])
        }
      end

      private

      def health_check_proc
        proc { health_check }
      end

      def validate_config(config)
        config = config.transform_keys(&:to_sym) if config.respond_to?(:transform_keys)

        required_keys = [:bucket, :region, :access_key_id, :secret_access_key]
        missing_keys = required_keys - config.keys

        unless missing_keys.empty?
          raise ArgumentError, "Missing required configuration keys: #{missing_keys.join(', ')}"
        end

        config
      end

      def build_s3_client
        client_config = {
          region: @config[:region],
          access_key_id: @config[:access_key_id],
          secret_access_key: @config[:secret_access_key]
        }

        client_config[:endpoint] = @config[:endpoint] if @config[:endpoint]

        Aws::S3::Client.new(client_config)
      rescue Aws::Errors::ServiceError => e
        raise BackendError, "Failed to initialize S3 client: #{e.message}"
      end

      def validate_content(content)
        raise ArgumentError, "Content cannot be nil" if content.nil?
        raise ArgumentError, "Content cannot be empty" if content.respond_to?(:empty?) && content.empty?

        size = content.respond_to?(:bytesize) ? content.bytesize : content.to_s.bytesize
        if size > MAX_FILE_SIZE
          raise ArgumentError, "Content size exceeds maximum allowed size of #{MAX_FILE_SIZE} bytes"
        end
      end

      def validate_metadata(metadata)
        return unless metadata

        unless metadata.is_a?(Hash)
          raise ArgumentError, "Metadata must be a hash"
        end
      end

      def validate_storage_key(storage_key)
        raise ArgumentError, "Storage key cannot be nil" if storage_key.nil?
        raise ArgumentError, "Storage key cannot be empty" if storage_key.empty?
      end

      def generate_storage_key
        timestamp = Time.now.strftime('%Y%m%d%H%M%S')
        uuid = SecureRandom.uuid
        "#{timestamp}/#{uuid}"
      end

      def upload_single(storage_key, content, metadata)
        @s3_client.put_object(
          bucket: @bucket,
          key: storage_key,
          body: content,
          metadata: metadata
        )
      end

      def upload_multipart(storage_key, content, metadata)
        # Initialize multipart upload
        response = @s3_client.create_multipart_upload(
          bucket: @bucket,
          key: storage_key,
          metadata: metadata
        )

        upload_id = response.upload_id
        parts = []
        part_size = 100 * 1024 * 1024 # 100MB parts
        part_number = 1

        begin
          content.each_byte.each_slice(part_size) do |chunk|
            chunk_data = chunk.pack('C*')

            part_response = @s3_client.upload_part(
              bucket: @bucket,
              key: storage_key,
              upload_id: upload_id,
              part_number: part_number,
              body: chunk_data
            )

            parts << {
              etag: part_response.etag,
              part_number: part_number
            }

            part_number += 1
          end

          # Complete multipart upload
          @s3_client.complete_multipart_upload(
            bucket: @bucket,
            key: storage_key,
            upload_id: upload_id,
            multipart_upload: { parts: parts }
          )
        rescue StandardError => e
          # Abort multipart upload on error
          @s3_client.abort_multipart_upload(
            bucket: @bucket,
            key: storage_key,
            upload_id: upload_id
          )
          raise e
        end
      end

      def with_retry
        attempts = 0
        begin
          attempts += 1
          yield
        rescue Aws::S3::Errors::ServiceUnavailable,
               Aws::S3::Errors::InternalError,
               Aws::S3::Errors::SlowDown => e
          if attempts < @retry_attempts
            sleep(@retry_delay * attempts)
            retry
          else
            raise BackendError, "S3 operation failed after #{@retry_attempts} attempts: #{e.message}"
          end
        end
      end

      def mask_value(value)
        return nil unless value
        return value if value.length <= 4

        "#{value[0..3]}#{'*' * (value.length - 4)}"
      end
    end
  end
end