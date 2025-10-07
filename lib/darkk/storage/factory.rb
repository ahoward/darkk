require_relative 'filesystem_backend'
require_relative 's3_backend'
require_relative 'errors'
require_relative '../models/storage_backend'
require_relative '../configuration'

module Darkk
  class Storage
    class Factory
      # Backend registry for available storage backends
      BACKEND_REGISTRY = {
        'filesystem' => 'Darkk::Storage::FilesystemBackend',
        's3' => 'Darkk::Storage::S3Backend'
      }.freeze

      # Default backend when no configuration is found
      DEFAULT_BACKEND = 'filesystem'.freeze

      # Configuration validation rules for each backend type
      REQUIRED_CONFIG_KEYS = {
        's3' => %w[bucket region access_key_id secret_access_key],
        'filesystem' => [], # No required config for filesystem
        'azure' => %w[storage_account account_key container],
        'gcs' => %w[project_id bucket credentials_path]
      }.freeze

      class << self
        # Create a storage backend instance based on configuration
        #
        # @param backend_name [String, nil] Specific backend to create (optional)
        # @param config [Hash, nil] Backend configuration (optional)
        # @return [Object] Backend instance implementing Storage::Base interface
        # @raise [ConfigurationError] When backend configuration is invalid
        # @raise [BackendError] When backend cannot be instantiated
        def create_backend(backend_name: nil, config: nil)
          backend_name ||= determine_default_backend
          backend_config = config || load_backend_config(backend_name)

          validate_backend_availability(backend_name)
          validate_backend_config(backend_name, backend_config)

          instantiate_backend(backend_name, backend_config)
        rescue => e
          handle_backend_creation_error(e, backend_name)
        end

        # Get the default backend based on configuration and availability
        #
        # @return [String] Backend name ('filesystem', 's3', etc.)
        def determine_default_backend
          # First, check if there's a configured default in StorageBackend model
          if default_from_model = get_default_from_storage_backends
            return default_from_model
          end

          # Next, check application configuration
          if default_from_config = get_default_from_app_config
            return default_from_config
          end

          # Fall back to built-in default
          DEFAULT_BACKEND
        end

        # List all available backend types
        #
        # @return [Array<String>] Available backend names
        def available_backends
          BACKEND_REGISTRY.keys
        end

        # Check if a backend type is supported
        #
        # @param backend_name [String] Backend name to check
        # @return [Boolean] True if backend is supported
        def backend_supported?(backend_name)
          BACKEND_REGISTRY.key?(backend_name.to_s)
        end

        # Get backend configuration from various sources
        #
        # @param backend_name [String] Backend name
        # @return [Hash] Configuration hash for the backend
        def load_backend_config(backend_name)
          # Try to load from StorageBackend model first
          if model_config = get_config_from_storage_backend(backend_name)
            return model_config
          end

          # Fall back to application configuration
          get_config_from_app_config(backend_name)
        end

        # Validate backend configuration for required keys
        #
        # @param backend_name [String] Backend name
        # @param config [Hash] Configuration to validate
        # @raise [ConfigurationError] When required keys are missing
        def validate_backend_config(backend_name, config)
          required_keys = REQUIRED_CONFIG_KEYS[backend_name] || []
          missing_keys = required_keys - config.keys.map(&:to_s)

          unless missing_keys.empty?
            raise ConfigurationError,
              "Missing required configuration keys for #{backend_name} backend: #{missing_keys.join(', ')}"
          end

          # Backend-specific validation
          case backend_name
          when 's3'
            validate_s3_config(config)
          when 'filesystem'
            validate_filesystem_config(config)
          end
        end

        # Create backend instance for testing with mock configuration
        #
        # @param backend_name [String] Backend name
        # @param test_config [Hash] Test configuration
        # @return [Object] Backend instance for testing
        def create_test_backend(backend_name, test_config = {})
          validate_backend_availability(backend_name)

          default_test_config = get_default_test_config(backend_name)
          merged_config = default_test_config.merge(test_config)

          instantiate_backend(backend_name, merged_config)
        end

        private

        # Get default backend from StorageBackend model
        def get_default_from_storage_backends
          begin
            default_backend = StorageBackend.default
            return default_backend.name if default_backend&.active?
          rescue => e
            # Ignore errors if model/database is not available
            nil
          end
        end

        # Get default backend from application configuration
        def get_default_from_app_config
          begin
            config = Configuration.load
            config.dig('storage', 'default_backend')
          rescue => e
            # Ignore configuration loading errors
            nil
          end
        end

        # Get backend configuration from StorageBackend model
        def get_config_from_storage_backend(backend_name)
          begin
            backend_model = StorageBackend.by_name(backend_name)
            return backend_model.config_hash if backend_model&.active?
          rescue => e
            # Ignore errors if model/database is not available
            nil
          end
        end

        # Get backend configuration from application config file
        def get_config_from_app_config(backend_name)
          begin
            config = Configuration.load
            backend_config = config.dig('storage', 'backends', backend_name) || {}

            # Convert string keys to symbols for consistency
            backend_config.transform_keys(&:to_sym)
          rescue => e
            # Return empty config if configuration loading fails
            {}
          end
        end

        # Check if backend class is available and can be loaded
        def validate_backend_availability(backend_name)
          unless backend_supported?(backend_name)
            raise BackendError, "Unsupported backend: #{backend_name}. Available backends: #{available_backends.join(', ')}"
          end

          begin
            backend_class = get_backend_class(backend_name)
            unless backend_class
              raise BackendError, "Backend class not found for: #{backend_name}"
            end
          rescue NameError => e
            raise BackendError, "Backend class could not be loaded for #{backend_name}: #{e.message}"
          end
        end

        # Get the backend class for instantiation
        def get_backend_class(backend_name)
          class_name = BACKEND_REGISTRY[backend_name]
          return nil unless class_name

          # Convert string class name to actual class
          class_name.split('::').reduce(Object) { |const, name| const.const_get(name) }
        end

        # Instantiate the backend with configuration
        def instantiate_backend(backend_name, config)
          backend_class = get_backend_class(backend_name)

          case backend_name
          when 'filesystem'
            # FilesystemBackend accepts storage_root as keyword argument
            storage_root = config[:storage_root] || config[:path]
            backend_class.new(storage_root: storage_root)
          when 's3'
            # S3Backend accepts config hash
            backend_class.new(config)
          else
            # Generic instantiation - pass config as argument
            backend_class.new(config)
          end
        rescue => e
          raise BackendError, "Failed to instantiate #{backend_name} backend: #{e.message}"
        end

        # Validate S3-specific configuration
        def validate_s3_config(config)
          # Validate bucket name format (simplified)
          bucket = config[:bucket] || config['bucket']
          if bucket && !bucket.match?(/\A[a-z0-9][a-z0-9.-]*[a-z0-9]\z/)
            raise ConfigurationError, "Invalid S3 bucket name format: #{bucket}"
          end

          # Validate region format
          region = config[:region] || config['region']
          if region && !region.match?(/\A[a-z0-9-]+\z/)
            raise ConfigurationError, "Invalid S3 region format: #{region}"
          end
        end

        # Validate filesystem-specific configuration
        def validate_filesystem_config(config)
          storage_root = config[:storage_root] || config[:path]

          if storage_root
            expanded_path = File.expand_path(storage_root)

            # If the directory exists, check if it's writable
            if File.exist?(expanded_path)
              unless File.directory?(expanded_path)
                raise ConfigurationError, "Filesystem storage path is not a directory: #{expanded_path}"
              end

              unless File.writable?(expanded_path)
                raise ConfigurationError, "Filesystem storage directory is not writable: #{expanded_path}"
              end
            else
              # If directory doesn't exist, check if parent directory exists and is writable
              parent_dir = File.dirname(expanded_path)

              unless File.exist?(parent_dir)
                raise ConfigurationError, "Filesystem storage parent directory does not exist: #{parent_dir}"
              end

              unless File.directory?(parent_dir)
                raise ConfigurationError, "Filesystem storage parent path is not a directory: #{parent_dir}"
              end

              unless File.writable?(parent_dir)
                raise ConfigurationError, "Filesystem storage parent directory is not writable: #{parent_dir}"
              end
            end
          end
        end

        # Get default test configuration for each backend type
        def get_default_test_config(backend_name)
          case backend_name
          when 'filesystem'
            {
              storage_root: File.join(Dir.tmpdir, 'darkk_test_storage')
            }
          when 's3'
            {
              bucket: 'test-bucket',
              region: 'us-east-1',
              access_key_id: 'test-access-key',
              secret_access_key: 'test-secret-key',
              endpoint: 'http://localhost:9000' # For testing with minio/localstack
            }
          else
            {}
          end
        end

        # Handle errors during backend creation
        def handle_backend_creation_error(error, backend_name)
          case error
          when ConfigurationError, BackendError
            # Re-raise storage-specific errors as-is
            raise error
          when ArgumentError
            # Convert argument errors to configuration errors
            raise ConfigurationError, "Invalid configuration for #{backend_name} backend: #{error.message}"
          else
            # Wrap unexpected errors
            raise BackendError, "Unexpected error creating #{backend_name} backend: #{error.message}"
          end
        end
      end
    end
  end
end