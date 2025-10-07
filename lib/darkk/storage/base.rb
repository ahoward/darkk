require 'digest'
require 'time'
require 'securerandom'

module Darkk
  module Storage
    # Base storage interface module that defines the contract for storage backends
    # All storage backends must implement these methods to ensure compatibility
    # with the content storage system.
    #
    # This interface is based on the storage_backend_interface.yaml contract
    # and provides the foundation for pluggable storage backends.
    module Base
      # Store content in the backend storage system
      #
      # @param content [String] Binary content to store
      # @param metadata [Hash] Optional metadata hash with the following keys:
      #   - content_type [String] MIME type of the content
      #   - original_filename [String] Original filename
      #   - checksum [String] Pre-calculated SHA-256 checksum
      #
      # @return [Hash] Result hash with the following structure:
      #   {
      #     status: 'success' | 'error',
      #     data: {
      #       storage_key: String,     # Unique identifier for stored content
      #       checksum: String,        # Verified SHA-256 hash
      #       size: Integer           # Actual bytes stored
      #     },
      #     errors: Array<String>      # Error messages if status is 'error'
      #   }
      #
      # @raise [InsufficientSpaceError] When storage space is insufficient
      # @raise [AccessDeniedError] When access permissions prevent storage
      # @raise [BackendError] For other backend-specific errors
      def store(content, metadata: {})
        raise NotImplementedError, "#{self.class} must implement #store"
      end

      # Retrieve content from the backend storage system
      #
      # @param storage_key [String] The unique storage key returned by store()
      # @param verify_checksum [Boolean] Whether to verify content integrity (default: true)
      # @param include_headers [Boolean] Whether to return headers with content (default: false)
      #
      # @return [String, Array] Content string, or [content, headers] if include_headers is true
      #   Headers hash includes:
      #   - 'X-Content-Checksum' [String] SHA-256 hash of returned content
      #   - 'X-Content-Size' [String] Content size in bytes
      #
      # @raise [ContentNotFoundError] When content doesn't exist
      # @raise [ChecksumMismatchError] When content is corrupted (if verify_checksum is true)
      # @raise [BackendError] For other backend-specific errors
      def retrieve(storage_key, verify_checksum: true, include_headers: false)
        raise NotImplementedError, "#{self.class} must implement #retrieve"
      end

      # Check if content exists in the backend storage system
      #
      # @param storage_key [String] The unique storage key to check
      # @param include_metadata [Boolean] Whether to return metadata (default: false)
      #
      # @return [Boolean, Hash] True/false if include_metadata is false,
      #   or hash with metadata if include_metadata is true:
      #   {
      #     exists: Boolean,
      #     size: Integer,           # Content size in bytes
      #     checksum: String        # SHA-256 hash
      #   }
      def exists?(storage_key, include_metadata: false)
        raise NotImplementedError, "#{self.class} must implement #exists?"
      end

      # Delete content from the backend storage system
      #
      # @param storage_key [String] The unique storage key to delete
      # @param force [Boolean] Force deletion even if content is referenced (default: false)
      #
      # @return [Hash] Result hash with the following structure:
      #   {
      #     status: 'success' | 'error',
      #     data: {
      #       storage_key: String,     # The deleted storage key
      #       deleted_at: String      # ISO 8601 timestamp of deletion
      #     },
      #     errors: Array<String>      # Error messages if status is 'error'
      #   }
      #
      # @raise [ContentNotFoundError] When content doesn't exist
      # @raise [ContentReferencedError] When content is still referenced (unless force is true)
      # @raise [AccessDeniedError] When access permissions prevent deletion
      # @raise [BackendError] For other backend-specific errors
      def delete(storage_key, force: false)
        raise NotImplementedError, "#{self.class} must implement #delete"
      end

      # Get the backend name identifier
      #
      # @return [String] Backend type identifier ('s3', 'filesystem', 'gcs', 'azure')
      def name
        raise NotImplementedError, "#{self.class} must implement #name"
      end

      # Check if the backend is currently active and available
      #
      # @return [Boolean] True if backend is available for operations
      def is_active
        raise NotImplementedError, "#{self.class} must implement #is_active"
      end

      # Get backend capabilities
      #
      # @return [Hash] Capabilities hash with the following structure:
      #   {
      #     max_file_size: Integer,      # Maximum file size in bytes
      #     supports_streaming: Boolean, # Whether backend supports streaming uploads
      #     supports_encryption: Boolean # Whether backend supports server-side encryption
      #   }
      def capabilities
        raise NotImplementedError, "#{self.class} must implement #capabilities"
      end

      # Get backend configuration (with sensitive fields masked)
      #
      # @return [Hash] Configuration hash with sensitive values masked with asterisks
      def config
        raise NotImplementedError, "#{self.class} must implement #config"
      end

      private

      # Generate a unique storage key for content
      # Default implementation uses timestamp and random component
      #
      # @param content [String] The content being stored
      # @return [String] Unique storage key suitable for filesystem use
      def generate_storage_key(content = nil)
        timestamp = Time.now.strftime('%Y%m%d_%H%M%S')
        random_component = SecureRandom.hex(8)
        "#{timestamp}_#{random_component}"
      end

      # Calculate SHA-256 checksum for content
      #
      # @param content [String] Content to checksum
      # @return [String] Hexadecimal SHA-256 hash
      def calculate_checksum(content)
        Digest::SHA256.hexdigest(content)
      end

      # Verify content integrity against expected checksum
      #
      # @param content [String] Content to verify
      # @param expected_checksum [String] Expected SHA-256 hash
      # @raise [ChecksumMismatchError] When checksums don't match
      def verify_checksum(content, expected_checksum)
        actual_checksum = calculate_checksum(content)
        unless actual_checksum == expected_checksum
          raise ChecksumMismatchError, "Content checksum mismatch: expected #{expected_checksum}, got #{actual_checksum}"
        end
      end

      # Check if content is referenced by other records
      # Default implementation returns false, backends can override
      #
      # @param storage_key [String] Storage key to check
      # @return [Boolean] True if content is referenced elsewhere
      def content_referenced?(storage_key)
        false
      end

      # Build success response hash
      #
      # @param data [Hash] Response data
      # @return [Hash] Standardized success response
      def success_response(data)
        {
          status: 'success',
          data: data,
          errors: []
        }
      end

      # Build error response hash
      #
      # @param errors [Array<String>] Error messages
      # @return [Hash] Standardized error response
      def error_response(errors)
        {
          status: 'error',
          data: {},
          errors: Array(errors)
        }
      end

      # Mask sensitive configuration values
      #
      # @param config [Hash] Configuration hash
      # @param sensitive_keys [Array<String, Symbol>] Keys to mask
      # @return [Hash] Configuration with sensitive values masked
      def mask_sensitive_config(config, sensitive_keys = [])
        masked_config = config.dup
        sensitive_keys.each do |key|
          if masked_config.key?(key) && masked_config[key].to_s.length > 0
            masked_config[key] = '*' * [masked_config[key].to_s.length, 8].min
          end
        end
        masked_config
      end
    end

    # Custom storage backend errors
    class StorageError < StandardError; end
    class ContentNotFoundError < StorageError; end
    class ChecksumMismatchError < StorageError; end
    class InsufficientSpaceError < StorageError; end
    class AccessDeniedError < StorageError; end
    class ContentReferencedError < StorageError; end
    class BackendError < StorageError; end
  end
end