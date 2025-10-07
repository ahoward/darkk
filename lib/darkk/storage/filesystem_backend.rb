require 'fileutils'
require 'digest'
require 'securerandom'
require 'time'
require 'json'
require_relative 'errors'

module Darkk
  class Storage
    class FilesystemBackend
      DEFAULT_STORAGE_ROOT = File.expand_path('~/.darkk/content')
      DEFAULT_PERMISSIONS = 0644
      MAX_FILE_SIZE = 10 * 1024 * 1024 * 1024  # 10GB

      attr_reader :storage_root

      def initialize(storage_root: nil)
        @storage_root = File.expand_path(storage_root || DEFAULT_STORAGE_ROOT)
        setup_storage_directory
      end

      # Store content to filesystem and return storage metadata
      def store(content, metadata: {})
        validate_content(content)

        storage_key = generate_storage_key
        file_path = storage_path(storage_key)
        checksum = calculate_checksum(content)

        begin
          write_to_filesystem(file_path, content)
          write_metadata(file_path, metadata.merge(checksum: checksum, size: content.bytesize))

          {
            status: 'success',
            data: {
              storage_key: storage_key,
              checksum: checksum,
              size: content.bytesize
            }
          }
        rescue Errno::ENOSPC
          {
            status: 'error',
            errors: ['Insufficient storage space available']
          }
        rescue => e
          {
            status: 'error',
            errors: ["Storage failed: #{e.message}"]
          }
        end
      end

      # Retrieve content by storage key
      def retrieve(storage_key, verify_checksum: false, include_headers: false)
        file_path = storage_path(storage_key)

        raise ContentNotFoundError.new(storage_key) unless File.exist?(file_path)

        content = read_from_filesystem(file_path)

        if verify_checksum
          metadata = read_metadata(file_path)
          expected_checksum = metadata['checksum']
          actual_checksum = calculate_checksum(content)

          if expected_checksum && expected_checksum != actual_checksum
            raise ChecksumMismatchError.new(expected_checksum, actual_checksum)
          end
        end

        if include_headers
          metadata = read_metadata(file_path)
          headers = {
            'X-Content-Checksum' => metadata['checksum'],
            'X-Content-Size' => metadata['size'].to_s
          }
          [content, headers]
        else
          content
        end
      end

      # Check if content exists, optionally return metadata
      def exists?(storage_key, include_metadata: false)
        file_path = storage_path(storage_key)
        exists = File.exist?(file_path)

        if include_metadata && exists
          metadata = read_metadata(file_path)
          {
            exists: true,
            size: metadata['size'],
            checksum: metadata['checksum']
          }
        else
          exists
        end
      end

      # Delete content from filesystem
      def delete(storage_key, force: false)
        file_path = storage_path(storage_key)

        unless File.exist?(file_path)
          return {
            status: 'error',
            errors: ['Content not found']
          }
        end

        if !force && content_referenced?(storage_key)
          return {
            status: 'error',
            errors: ['Content is still referenced and cannot be deleted without force=true']
          }
        end

        begin
          remove_file(file_path)
          remove_metadata(file_path)

          {
            status: 'success',
            data: {
              storage_key: storage_key,
              deleted_at: Time.now.iso8601
            }
          }
        rescue Errno::EACCES
          {
            status: 'error',
            errors: ['Access denied - insufficient permissions to delete file']
          }
        rescue => e
          {
            status: 'error',
            errors: ["Deletion failed: #{e.message}"]
          }
        end
      end

      # Backend information methods
      def name
        'filesystem'
      end

      def is_active
        Dir.exist?(@storage_root) && File.writable?(@storage_root)
      end

      def capabilities
        {
          max_file_size: MAX_FILE_SIZE,
          supports_streaming: true,
          supports_encryption: false
        }
      end

      def config
        {
          storage_root: mask_sensitive_path(@storage_root)
        }
      end

      private

      def setup_storage_directory
        begin
          FileUtils.mkdir_p(@storage_root, mode: 0755)
        rescue Errno::EACCES
          raise AccessDeniedError.new(@storage_root)
        rescue Errno::ENOSPC
          raise InsufficientSpaceError.new
        end

        unless File.writable?(@storage_root)
          raise AccessDeniedError.new(@storage_root)
        end
      end

      def validate_content(content)
        if content.bytesize > MAX_FILE_SIZE
          raise ArgumentError, "Content size exceeds maximum allowed size of #{MAX_FILE_SIZE} bytes"
        end
      end

      def generate_storage_key
        timestamp = Time.now.strftime('%Y%m%d_%H%M%S')
        random_suffix = SecureRandom.hex(8)
        "#{timestamp}_#{random_suffix}"
      end

      def storage_path(storage_key)
        # Create subdirectories based on first 2 characters for better filesystem performance
        subdir = storage_key[0,2]
        dir_path = File.join(@storage_root, subdir)
        FileUtils.mkdir_p(dir_path, mode: 0755) unless Dir.exist?(dir_path)
        File.join(dir_path, storage_key)
      end

      def calculate_checksum(content)
        Digest::SHA256.hexdigest(content)
      end

      def write_to_filesystem(file_path, content)
        # Store original encoding information in metadata
        original_encoding = content.encoding.name if content.respond_to?(:encoding)

        File.open(file_path, 'wb') do |file|
          if content.respond_to?(:read)
            # Handle streaming for large content
            while chunk = content.read(8192)
              file.write(chunk)
            end
          else
            file.write(content)
          end
        end
        File.chmod(DEFAULT_PERMISSIONS, file_path)

        # Store encoding in a separate file
        if original_encoding
          encoding_path = "#{file_path}.encoding"
          File.write(encoding_path, original_encoding)
          File.chmod(DEFAULT_PERMISSIONS, encoding_path)
        end
      end

      def read_from_filesystem(file_path)
        content = File.binread(file_path)

        # Restore original encoding if available
        encoding_path = "#{file_path}.encoding"
        if File.exist?(encoding_path)
          original_encoding = File.read(encoding_path).strip
          content.force_encoding(original_encoding) if content.respond_to?(:force_encoding)
        end

        content
      end

      def write_metadata(file_path, metadata)
        metadata_path = "#{file_path}.meta"
        File.open(metadata_path, 'w') do |file|
          file.write(metadata.to_json)
        end
        File.chmod(DEFAULT_PERMISSIONS, metadata_path)
      end

      def read_metadata(file_path)
        metadata_path = "#{file_path}.meta"
        return {} unless File.exist?(metadata_path)

        begin
          JSON.parse(File.read(metadata_path))
        rescue JSON::ParserError
          {}
        end
      end

      def remove_file(file_path)
        File.unlink(file_path)
      end

      def remove_metadata(file_path)
        metadata_path = "#{file_path}.meta"
        File.unlink(metadata_path) if File.exist?(metadata_path)

        encoding_path = "#{file_path}.encoding"
        File.unlink(encoding_path) if File.exist?(encoding_path)
      end

      def content_referenced?(storage_key)
        # For now, assume content is not referenced
        # This would typically check the database for references
        false
      end

      def mask_sensitive_path(path)
        if path.include?(ENV['HOME'] || '')
          path.gsub(ENV['HOME'], '***')
        else
          path
        end
      end
    end
  end
end