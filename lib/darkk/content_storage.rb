require 'digest'
require 'time'
require_relative 'storage'
require_relative 'storage/filesystem_backend'
require_relative 'storage/s3_backend'
require_relative 'storage/errors'
require_relative 'models/scraped_content'
require_relative 'models/content_relationship'
require_relative 'content_processor'
require_relative 'content_type_detector'
require_relative 'integrity_validator'
require_relative 'configuration'
require_relative 'logger'
require_relative 'error_recovery'
require_relative 'health_monitor'
require_relative 'performance_monitor'

module Darkk
  # Main content storage orchestration service that coordinates content detection,
  # processing, storage, and relationship management.
  #
  # This service acts as the central orchestrator for all content storage operations,
  # integrating with storage backends, managing content relationships, and providing
  # a unified API for content storage operations following the library-first principle.
  class ContentStorage
    include Darkk::OperationLogging
    include ErrorRecovery

    # Default configuration values
    DEFAULT_CONFIG = {
      'storage' => {
        'primary_backend' => 'filesystem',
        'validate_content' => true,
        'auto_detect_relationships' => true,
        'checksum_verification' => true,
        'retry_attempts' => 3,
        'concurrent_operations' => 5,
        'operation_timeout' => 300,
        'verbose_logging' => false
      },
      'logging' => {
        'level' => 'info',
        'component' => 'content_storage'
      }
    }.freeze

    attr_reader :database_storage, :blob_backends, :config, :logger

    def initialize(config: nil, database_path: nil, logger: nil)
      @config = merge_config(config)

      # Initialize logger with context
      @logger = logger || Darkk::Logger.with_context(
        component: @config.dig('logging', 'component'),
        storage_backend: @config.dig('storage', 'primary_backend')
      )
      @logger.level = @config.dig('logging', 'level') if @config.dig('logging', 'level')

      @logger.info("Initializing ContentStorage", data: {
        config_keys: @config.keys,
        database_path: database_path,
        primary_backend: @config.dig('storage', 'primary_backend')
      })

      @database_storage = Storage.new(database_path)
      @blob_backends = initialize_backends
      @content_detector = ContentTypeDetector.new
      @content_processor = ContentProcessor.new
      @content_validator = IntegrityValidator.new(storage: @database_storage)

      @logger.info("ContentStorage initialized successfully", data: {
        available_backends: @blob_backends.keys,
        detector_available: !@content_detector.nil?,
        processor_available: !@content_processor.nil?,
        validator_available: !@content_validator.nil?
      })
    end

    # Main API method for storing content with full orchestration
    #
    # @param url [String] The URL of the content being stored
    # @param content [String] The raw content to store
    # @param headers [Hash] HTTP response headers
    # @param metadata [Hash] Additional metadata
    # @param parent_content_id [Integer] ID of parent content for relationship tracking
    # @return [Hash] Result hash with status, scraped_content, and any errors
    def store_content(url:, content:, headers: {}, metadata: {}, parent_content_id: nil)
      log_operation('store_content', data: {
        url: url,
        content_size: content.bytesize,
        content_type: headers['content-type'],
        has_parent: !parent_content_id.nil?
      }) do
        result = {
          status: 'error',
          scraped_content: nil,
          relationships: [],
          errors: []
        }

        begin
          @logger.debug("Starting content storage process", data: {
            url: url,
            content_size: content.bytesize,
            headers_count: headers.size,
            metadata_keys: metadata.keys,
            parent_content_id: parent_content_id
          })

          # Step 1: Create ScrapedContent instance with initial data
          scraped_content = nil
          log_operation('create_scraped_content', data: { url: url }) do
            scraped_content = create_scraped_content(url, headers, metadata)
            @logger.debug("Created ScrapedContent instance", data: {
              content_id: scraped_content.id,
              content_type: scraped_content.content_type,
              initial_status: scraped_content.status
            })
          end

          # Step 2: Detect content characteristics if detector is available
          if @content_detector
            detected_type = log_operation('detect_content_type', data: { url: url, original_type: scraped_content.content_type }) do
              @content_detector.detect(
                url: url,
                headers: headers,
                content: content
              )
            end

            if detected_type && detected_type != scraped_content.content_type
              @logger.info("Content type updated", data: {
                original_type: scraped_content.content_type,
                detected_type: detected_type,
                url: url
              })
              scraped_content.content_type = detected_type
            end
          end

          # Step 3: Validate content if validator is available
          if @content_validator && @config.dig('storage', 'validate_content')
            validation_result = log_operation('validate_content', data: { content_size: content.bytesize }) do
              @content_validator.validate_for_storage(content)
            end

            unless validation_result.valid?
              error = Storage::ValidationError.new(
                'content_validation',
                validation_result.message,
                context: {
                  url: url,
                  content_size: content.bytesize,
                  validation_details: validation_result.to_h
                }
              )

              result[:errors] = [error.to_error_response]
              @logger.error("Content validation failed", data: {
                url: url,
                validation_error: validation_result.message
              }, exception: error)
              return result
            end
          end

          # Step 4: Process content if processor is available
          processed_content = content
          if @content_processor
            streaming_threshold = @config.dig('storage', 'streaming_threshold') || 1024 * 1024
            @logger.debug("Processing content", data: {
              content_size: content.bytesize,
              streaming_threshold: streaming_threshold,
              will_stream: content.bytesize > streaming_threshold
            })

            if content.bytesize > streaming_threshold
              # For large content, we'd use streaming processing, but for now keep it simple
              processed_content = content
            else
              processed_content = content
            end
          end

          # Step 5: Store content using appropriate storage strategy
          storage_result = log_operation('store_content_with_strategy', data: {
            strategy: scraped_content.store_in_database? ? 'database' : 'blob'
          }) do
            store_content_with_strategy(scraped_content, processed_content)
          end

          unless storage_result[:success]
            error_data = storage_result[:errors] || ['Unknown storage error']
            result[:errors] = error_data.map { |err|
              if err.is_a?(String)
                { type: 'StorageError', message: err }
              else
                err
              end
            }

            @logger.error("Content storage failed", data: {
              url: url,
              storage_errors: error_data
            })
            return result
          end

          # Step 6: Update scraped_content with storage results
          scraped_content = apply_storage_result(scraped_content, storage_result)

          # Generate content hash if not already set
          if !scraped_content.content_hash || scraped_content.content_hash.empty?
            scraped_content.content_hash = scraped_content.generate_checksum(processed_content)
            @logger.debug("Generated content checksum", data: {
              checksum: scraped_content.content_hash,
              algorithm: 'sha256'
            })
          end

          scraped_content.status = 'success'
          scraped_content.touch!

          # Step 7: Save to database
          database_save_result = log_operation('save_to_database', data: { content_id: scraped_content.id }) do
            @database_storage.save_content(scraped_content)
          end

          unless database_save_result
            error = Storage::BackendError.new(
              'database',
              nil,
              context: {
                operation: 'save_content',
                content_id: scraped_content.id,
                url: url
              }
            )

            result[:errors] = [error.to_error_response]
            result[:scraped_content] = scraped_content
            @logger.error("Failed to save content to database", data: {
              url: url,
              content_id: scraped_content.id
            }, exception: error)
            return result
          end

          # Step 8: Create content relationships if parent is specified
          relationships = []
          if parent_content_id
            relationship = log_operation('create_content_relationship', data: {
              parent_id: parent_content_id,
              child_id: scraped_content.id
            }) do
              create_content_relationship(parent_content_id, scraped_content.id, metadata)
            end

            if relationship
              relationships << relationship
              @logger.debug("Created content relationship", data: {
                parent_id: parent_content_id,
                child_id: scraped_content.id,
                relationship_type: relationship.relationship_type
              })
            end
          end

          # Step 9: Auto-detect and create embedded resource relationships
          if @config.dig('storage', 'auto_detect_relationships')
            embedded_relationships = log_operation('detect_embedded_relationships', data: {
              content_type: scraped_content.content_type
            }) do
              detect_and_create_relationships(scraped_content, processed_content)
            end

            relationships.concat(embedded_relationships)
            @logger.debug("Detected embedded relationships", data: {
              count: embedded_relationships.size,
              types: embedded_relationships.map(&:relationship_type).uniq
            }) if embedded_relationships.any?
          end

          result[:status] = 'success'
          result[:scraped_content] = scraped_content
          result[:relationships] = relationships

          @logger.info("Content storage completed successfully", data: {
            url: url,
            content_id: scraped_content.id,
            storage_key: scraped_content.storage_key,
            relationships_count: relationships.size,
            final_status: scraped_content.status
          })

        rescue Storage::StorageError => e
          # Handle storage-specific errors with structured response
          e.log_handling(handler: 'ContentStorage#store_content', action: 'storage_operation')
          result[:errors] = [e.to_error_response]
          result[:scraped_content] = scraped_content if defined?(scraped_content)

        rescue => e
          # Handle unexpected errors
          @logger.error("Unexpected error during content storage", data: {
            url: url,
            error_class: e.class.name
          }, exception: e)

          result[:errors] = [{
            type: 'UnexpectedError',
            message: "Content storage failed: #{e.message}",
            recovery_suggestions: [
              'Check system logs for more details',
              'Verify all dependencies are properly configured',
              'Try the operation again',
              'Contact system administrator if problem persists'
            ]
          }]
          result[:scraped_content] = scraped_content if defined?(scraped_content)
        end

        result
      end
    end

    # Retrieve content with optional relationship loading
    #
    # @param content_id [Integer] ID of the content to retrieve
    # @param include_relationships [Boolean] Whether to load relationships
    # @param include_content_data [Boolean] Whether to load actual content data
    # @return [Hash] Result hash with scraped_content and relationships
    def retrieve_content(content_id:, include_relationships: false, include_content_data: false)
      log_operation('retrieve_content', data: {
        content_id: content_id,
        include_relationships: include_relationships,
        include_content_data: include_content_data
      }) do
        result = {
          status: 'error',
          scraped_content: nil,
          relationships: [],
          content_data: nil,
          errors: []
        }

        begin
          # Find content in database
          scraped_content = find_content_by_id(content_id)
          unless scraped_content
            result[:errors] << "Content not found with ID: #{content_id}"
            return result
          end

          result[:scraped_content] = scraped_content

          # Load actual content data if requested
          if include_content_data && scraped_content.stored?
            content_data = load_content_data(scraped_content)
            result[:content_data] = content_data
          end

          # Load relationships if requested
          if include_relationships
            relationships = load_content_relationships(content_id)
            result[:relationships] = relationships
          end

          result[:status] = 'success'

        rescue => e
          result[:errors] << "Content retrieval failed: #{e.message}"
          @logger.error("Content retrieval failed", data: {
            content_id: content_id,
            error_message: e.message
          }, exception: e)
        end

        result
      end
    end

    # Retrieve content by URL with optional relationship loading
    #
    # @param url [String] URL of the content to retrieve
    # @param include_relationships [Boolean] Whether to load relationships
    # @param include_content_data [Boolean] Whether to load actual content data
    # @return [Hash] Result hash with scraped_content and relationships
    def retrieve_content_by_url(url:, include_relationships: false, include_content_data: false)
      result = {
        status: 'error',
        scraped_content: nil,
        relationships: [],
        content_data: nil,
        errors: []
      }

      begin
        # Find content in database by URL
        scraped_content = find_content_by_url(url)
        unless scraped_content
          result[:errors] << "Content not found with URL: #{url}"
          return result
        end

        result[:scraped_content] = scraped_content

        # Load actual content data if requested
        if include_content_data && scraped_content.stored?
          content_data = load_content_data(scraped_content)
          result[:content_data] = content_data
        end

        # Load relationships if requested
        if include_relationships
          relationships = load_content_relationships(scraped_content.id)
          result[:relationships] = relationships
        end

        result[:status] = 'success'

      rescue => e
        result[:errors] << "Content retrieval failed: #{e.message}"
      end

      result
    end

    # Delete content and optionally cascade to relationships
    #
    # @param content_id [Integer] ID of the content to delete
    # @param cascade_relationships [Boolean] Whether to delete related content
    # @param force [Boolean] Force deletion even if referenced
    # @return [Hash] Result hash with deletion status
    def delete_content(content_id:, cascade_relationships: false, force: false)
      result = {
        status: 'error',
        deleted_content_ids: [],
        deleted_relationships: [],
        errors: []
      }

      begin
        scraped_content = find_content_by_id(content_id)
        unless scraped_content
          result[:errors] << "Content not found with ID: #{content_id}"
          return result
        end

        # Check for references unless forced
        if !force && content_has_references?(content_id)
          result[:errors] << "Content is referenced by other content and cannot be deleted without force=true"
          return result
        end

        # Delete related content if cascading
        if cascade_relationships
          relationships = load_content_relationships(content_id)
          relationships.each do |rel|
            if rel.parent_content_id == content_id
              # Delete child content
              child_result = delete_content(
                content_id: rel.child_content_id,
                cascade_relationships: true,
                force: force
              )
              result[:deleted_content_ids].concat(child_result[:deleted_content_ids])
            end
          end
        end

        # Delete blob storage if present
        if scraped_content.storage_key
          backend = get_backend_for_content(scraped_content)
          if backend
            delete_result = backend.delete(scraped_content.storage_key, force: force)
            unless delete_result[:status] == 'success'
              result[:errors].concat(delete_result[:errors])
              return result
            end
          end
        end

        # Delete relationships
        deleted_relationships = delete_content_relationships(content_id)
        result[:deleted_relationships] = deleted_relationships

        # Delete from database
        if delete_content_from_database(content_id)
          result[:deleted_content_ids] << content_id
          result[:status] = 'success'
        else
          result[:errors] << "Failed to delete content from database"
        end

      rescue => e
        result[:errors] << "Content deletion failed: #{e.message}"
      end

      result
    end

    # Get storage statistics and backend status
    #
    # @return [Hash] Storage statistics and backend information
    def storage_info
      {
        database: {
          total_content: @database_storage.total_scraped_count,
          status_counts: @database_storage.count_by_status,
          latest_content: @database_storage.latest_scraped_urls(5).map(&:to_h)
        },
        backends: @blob_backends.map do |name, backend|
          [name, {
            name: backend.name,
            active: backend.is_active,
            capabilities: backend.capabilities,
            config: backend.config
          }]
        end.to_h
      }
    end

    # Validate content integrity across storage systems
    #
    # @param content_id [Integer] ID of content to validate
    # @return [Hash] Validation results
    def validate_content_integrity(content_id)
      result = {
        status: 'error',
        valid: false,
        validation_result: nil,
        errors: []
      }

      begin
        scraped_content = find_content_by_id(content_id)
        unless scraped_content
          result[:errors] << "Content not found with ID: #{content_id}"
          return result
        end

        # Use IntegrityValidator for comprehensive validation
        validation_result = @content_validator.validate_for_retrieval(scraped_content)

        result[:validation_result] = validation_result.to_h
        result[:valid] = validation_result.valid?
        result[:status] = 'success'

        unless validation_result.valid?
          result[:errors] << validation_result.message

          # Suggest recovery strategy if content is corrupted
          if validation_result.corrupted?
            recovery_strategy = @content_validator.suggest_recovery_strategy(validation_result)
            result[:recovery_strategy] = recovery_strategy
          end
        end

      rescue => e
        result[:errors] << "Integrity validation failed: #{e.message}"
      end

      result
    end

    # Verify content integrity by ID or all content
    #
    # @param id [Integer] ID of specific content to verify
    # @param all [Boolean] Whether to verify all content
    # @return [Hash] Verification results with counts and details
    def verify_content(id: nil, all: false)
      result = {
        status: 'error',
        data: {
          total_checked: 0,
          valid_count: 0,
          invalid_count: 0,
          invalid_items: []
        },
        errors: []
      }

      begin
        if all
          # Verify all content items
          verify_all_content(result)
        elsif id
          # Verify specific content item
          verify_single_content(id, result)
        else
          result[:errors] << 'Must specify either id or all parameter'
          return result
        end

        # Set overall status based on results
        if result[:data][:invalid_count] > 0
          result[:status] = 'warning'
        else
          result[:status] = 'success'
        end

      rescue => e
        result[:errors] << "Verification failed: #{e.message}"
      end

      result
    end

    private

    # Merge provided config with defaults
    def merge_config(config)
      return DEFAULT_CONFIG unless config

      merged = DEFAULT_CONFIG.dup
      config.each do |key, value|
        if merged[key].is_a?(Hash) && value.is_a?(Hash)
          merged[key] = merged[key].merge(value)
        else
          merged[key] = value
        end
      end
      merged
    end

    # Initialize storage backends based on configuration
    def initialize_backends
      backends = {}

      # Always initialize filesystem backend as fallback
      backends['filesystem'] = Storage::FilesystemBackend.new

      # Initialize S3 backend if configured
      if @config.dig('storage', 's3')
        begin
          require_relative 'storage/s3_backend'
          backends['s3'] = Storage::S3Backend.new(@config['storage']['s3'])
        rescue => e
          # S3 backend initialization failed, continue without it
        end
      end

      backends
    end

    # Create initial ScrapedContent instance from URL and headers
    def create_scraped_content(url, headers, metadata)
      content_type = headers['content-type'] || headers['Content-Type']
      content_type = content_type.split(';').first.strip if content_type

      ScrapedContent.new(
        url: url,
        content_type: content_type,
        status_code: metadata[:status_code],
        original_headers: headers,
        status: 'partial',
        title: metadata[:title],
        meta_description: metadata[:meta_description],
        language: metadata[:language]
      )
    end


    # Store content using the appropriate storage strategy
    def store_content_with_strategy(scraped_content, content)
      if scraped_content.store_in_database?
        store_in_database(scraped_content, content)
      else
        store_in_blob(scraped_content, content)
      end
    end

    # Store content in database (for text content)
    def store_in_database(scraped_content, content)
      scraped_content.content_data = content
      scraped_content.content_size = content.bytesize
      scraped_content.file_size = content.bytesize

      # Generate checksum for database content too for integrity validation
      checksum = scraped_content.generate_checksum(content)

      {
        success: true,
        storage_key: nil,
        checksum: checksum,
        size: content.bytesize
      }
    end

    # Store content in blob storage (for binary/large content)
    def store_in_blob(scraped_content, content)
      backend_name = @config.dig('storage', 'primary_backend') || 'filesystem'
      backend = @blob_backends[backend_name]

      unless backend
        return {
          success: false,
          errors: ["Backend '#{backend_name}' not available"]
        }
      end

      metadata = {
        content_type: scraped_content.content_type,
        original_filename: extract_filename_from_url(scraped_content.url)
      }

      result = backend.store(content, metadata: metadata)

      if result[:status] == 'success'
        {
          success: true,
          storage_key: result[:data][:storage_key],
          checksum: result[:data][:checksum],
          size: result[:data][:size]
        }
      else
        {
          success: false,
          errors: result[:errors] || ['Unknown storage error']
        }
      end
    end

    # Apply storage results to scraped content
    def apply_storage_result(scraped_content, storage_result)
      if storage_result[:storage_key]
        scraped_content.storage_key = storage_result[:storage_key]
      end

      # Set checksum regardless of storage strategy for integrity validation
      if storage_result[:checksum]
        scraped_content.checksum = storage_result[:checksum]
      end

      scraped_content.file_size = storage_result[:size]
      scraped_content.content_size = storage_result[:size]

      scraped_content
    end

    # Create content relationship between parent and child
    def create_content_relationship(parent_id, child_id, metadata)
      relationship_type = determine_relationship_type(metadata)

      relationship = ContentRelationship.new(
        parent_content_id: parent_id,
        child_content_id: child_id,
        relationship_type: relationship_type,
        reference_context: metadata[:reference_context]
      )

      if relationship.valid? && save_relationship(relationship)
        relationship
      else
        nil
      end
    end

    # Detect and create relationships for embedded resources
    def detect_and_create_relationships(scraped_content, content)
      relationships = []

      # Only process HTML content for embedded resource detection
      return relationships unless scraped_content.content_type == 'text/html'

      # Simple URL extraction for demonstration
      # In practice, this would use proper HTML parsing
      urls = extract_resource_urls(content)

      urls.each do |url_info|
        # Check if we already have this URL stored
        child_content = @database_storage.find_by_url(url_info[:url])
        next unless child_content

        relationship = ContentRelationship.new(
          parent_content_id: scraped_content.id,
          child_content_id: child_content.id,
          relationship_type: url_info[:type],
          reference_context: url_info[:context]
        )

        if relationship.valid? && save_relationship(relationship)
          relationships << relationship
        end
      end

      relationships
    end

    # Determine relationship type based on metadata
    def determine_relationship_type(metadata)
      return metadata[:relationship_type] if metadata[:relationship_type]
      return 'link' # Default relationship type
    end

    # Extract resource URLs from HTML content
    def extract_resource_urls(content)
      urls = []

      # Simple regex-based extraction (in practice, use proper HTML parser)
      content.scan(/<img[^>]+src=["']([^"']+)["']/i) do |match|
        urls << { url: match[0], type: 'image', context: 'img_src' }
      end

      content.scan(/<link[^>]+href=["']([^"']+)["'][^>]*rel=["']stylesheet["']/i) do |match|
        urls << { url: match[0], type: 'stylesheet', context: 'link_stylesheet' }
      end

      content.scan(/<script[^>]+src=["']([^"']+)["']/i) do |match|
        urls << { url: match[0], type: 'script', context: 'script_src' }
      end

      urls
    end

    # Helper methods for database operations
    def find_content_by_id(content_id)
      @database_storage.find_by_id(content_id)
    rescue => e
      nil
    end

    def find_content_by_url(url)
      @database_storage.find_by_url(url)
    rescue => e
      nil
    end

    def load_content_data(scraped_content)
      if scraped_content.content_data && !scraped_content.content_data.empty?
        scraped_content.content_data
      elsif scraped_content.storage_key
        backend = get_backend_for_content(scraped_content)
        return nil unless backend

        begin
          backend.retrieve(scraped_content.storage_key, verify_checksum: @config.dig('storage', 'checksum_verification'))
        rescue => e
          nil
        end
      else
        nil
      end
    end

    def load_content_relationships(content_id)
      # This would query the relationships table
      # For now, return empty array
      []
    end

    def save_relationship(relationship)
      # This would save to relationships table
      # For now, return true
      true
    end

    def delete_content_relationships(content_id)
      # This would delete relationships where parent_id or child_id equals content_id
      # For now, return empty array
      []
    end

    def delete_content_from_database(content_id)
      # This would delete from scraped_contents table
      # For now, return true
      true
    end

    def content_has_references?(content_id)
      # This would check if content is referenced by other content
      # For now, return false
      false
    end

    def get_backend_for_content(scraped_content)
      # Determine which backend was used for this content
      # For now, use primary backend
      backend_name = @config.dig('storage', 'primary_backend') || 'filesystem'
      @blob_backends[backend_name]
    end

    def extract_filename_from_url(url)
      require 'uri'
      begin
        uri = URI.parse(url)
        File.basename(uri.path).empty? ? 'index.html' : File.basename(uri.path)
      rescue
        'unknown_file'
      end
    end

    # Verify all content items using batch validation
    def verify_all_content(result)
      all_content = @database_storage.all_scraped_urls

      if all_content.empty?
        result[:data][:total_checked] = 0
        return
      end

      # Use IntegrityValidator's batch validation for efficiency
      batch_report = @content_validator.batch_validate(all_content, show_progress: false)

      result[:data][:total_checked] = batch_report.total_validated
      result[:data][:valid_count] = batch_report.valid_count
      result[:data][:invalid_count] = batch_report.corrupted_count + batch_report.missing_count

      # Add invalid items with details
      batch_report.corrupted_items.each do |validation_result|
        content = find_content_by_id(validation_result.content_id)
        next unless content

        recovery_strategy = @content_validator.suggest_recovery_strategy(validation_result)
        result[:data][:invalid_items] << {
          id: content.id,
          url: content.url,
          error: validation_result.message,
          status: validation_result.status,
          recovery_strategy: recovery_strategy
        }
      end

      batch_report.missing_items.each do |validation_result|
        content = find_content_by_id(validation_result.content_id)
        next unless content

        recovery_strategy = @content_validator.suggest_recovery_strategy(validation_result)
        result[:data][:invalid_items] << {
          id: content.id,
          url: content.url,
          error: validation_result.message,
          status: validation_result.status,
          recovery_strategy: recovery_strategy
        }
      end
    end

    # Verify a single content item by ID
    def verify_single_content(content_id, result)
      content = find_content_by_id(content_id)
      unless content
        result[:errors] << "Content with ID #{content_id} not found"
        return
      end

      validation_result = @content_validator.validate_for_retrieval(content)

      result[:data][:total_checked] = 1

      if validation_result.valid?
        result[:data][:valid_count] = 1
        result[:data][:invalid_count] = 0
      else
        result[:data][:valid_count] = 0
        result[:data][:invalid_count] = 1

        recovery_strategy = @content_validator.suggest_recovery_strategy(validation_result)
        result[:data][:invalid_items] << {
          id: content.id,
          url: content.url,
          error: validation_result.message,
          status: validation_result.status,
          recovery_strategy: recovery_strategy
        }
      end
    end

  end
end