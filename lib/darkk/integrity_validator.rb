require 'digest'
require 'fileutils'
require 'json'
require 'time'

module Darkk
  class IntegrityValidator
    # Validation result constants
    VALIDATION_RESULTS = %w[valid corrupted missing checksum_mismatch].freeze

    # Recovery strategies
    RECOVERY_STRATEGIES = %w[redownload restore_backup mark_corrupted quarantine].freeze

    class ValidationResult
      attr_reader :status, :expected_checksum, :actual_checksum, :message, :timestamp, :content_id

      def initialize(status:, expected_checksum: nil, actual_checksum: nil, message: nil, content_id: nil)
        @status = status
        @expected_checksum = expected_checksum
        @actual_checksum = actual_checksum
        @message = message
        @content_id = content_id
        @timestamp = Time.now
      end

      def valid?
        @status == 'valid'
      end

      def corrupted?
        %w[corrupted checksum_mismatch].include?(@status)
      end

      def missing?
        @status == 'missing'
      end

      def to_h
        {
          status: @status,
          expected_checksum: @expected_checksum,
          actual_checksum: @actual_checksum,
          message: @message,
          content_id: @content_id,
          timestamp: @timestamp.iso8601
        }
      end
    end

    class CorruptionEvent
      attr_accessor :content_id, :content_url, :detected_at, :corruption_type,
                    :expected_checksum, :actual_checksum, :recovery_strategy,
                    :recovery_attempted_at, :recovery_successful

      def initialize(attributes = {})
        @content_id = attributes[:content_id]
        @content_url = attributes[:content_url]
        @detected_at = attributes[:detected_at] || Time.now
        @corruption_type = attributes[:corruption_type]
        @expected_checksum = attributes[:expected_checksum]
        @actual_checksum = attributes[:actual_checksum]
        @recovery_strategy = attributes[:recovery_strategy]
        @recovery_attempted_at = attributes[:recovery_attempted_at]
        @recovery_successful = attributes[:recovery_successful]
      end

      def to_h
        {
          content_id: @content_id,
          content_url: @content_url,
          detected_at: @detected_at&.iso8601,
          corruption_type: @corruption_type,
          expected_checksum: @expected_checksum,
          actual_checksum: @actual_checksum,
          recovery_strategy: @recovery_strategy,
          recovery_attempted_at: @recovery_attempted_at&.iso8601,
          recovery_successful: @recovery_successful
        }
      end
    end

    def initialize(storage: nil, db_path: nil)
      @storage = storage
      if @storage.nil? && db_path
        # Only try to create Storage if the class is available
        if defined?(Darkk::Storage)
          @storage = Storage.new(db_path)
        end
      end
      @corruption_events = []
      initialize_corruption_tracking
    end

    # Generate SHA-256 checksum for content
    def generate_checksum(content)
      case content
      when String
        Digest::SHA256.hexdigest(content)
      when File, IO
        digest = Digest::SHA256.new
        while chunk = content.read(8192)
          digest.update(chunk)
        end
        digest.hexdigest
      else
        raise ArgumentError, "Unsupported content type: #{content.class}"
      end
    end

    # Generate checksum for file at given path
    def generate_file_checksum(file_path)
      return nil unless File.exist?(file_path)

      digest = Digest::SHA256.new
      File.open(file_path, 'rb') do |file|
        while chunk = file.read(8192)
          digest.update(chunk)
        end
      end
      digest.hexdigest
    rescue => e
      nil
    end

    # Validate content integrity during storage
    def validate_for_storage(content, expected_checksum = nil)
      actual_checksum = generate_checksum(content)

      if expected_checksum
        if actual_checksum == expected_checksum
          ValidationResult.new(
            status: 'valid',
            expected_checksum: expected_checksum,
            actual_checksum: actual_checksum,
            message: 'Content checksum matches expected value'
          )
        else
          ValidationResult.new(
            status: 'checksum_mismatch',
            expected_checksum: expected_checksum,
            actual_checksum: actual_checksum,
            message: 'Content checksum does not match expected value'
          )
        end
      else
        ValidationResult.new(
          status: 'valid',
          actual_checksum: actual_checksum,
          message: 'Content checksum generated successfully'
        )
      end
    rescue => e
      ValidationResult.new(
        status: 'corrupted',
        message: "Error generating checksum: #{e.message}"
      )
    end

    # Validate content integrity during retrieval
    def validate_for_retrieval(scraped_content)
      return ValidationResult.new(
        status: 'missing',
        content_id: scraped_content.id,
        message: 'No checksum available for validation'
      ) unless scraped_content.checksum

      # Validate based on storage strategy
      if scraped_content.store_in_database?
        validate_database_content(scraped_content)
      else
        validate_blob_content(scraped_content)
      end
    end

    # Validate content stored in database
    def validate_database_content(scraped_content)
      return ValidationResult.new(
        status: 'missing',
        content_id: scraped_content.id,
        message: 'Content data not found in database'
      ) unless scraped_content.content_data

      actual_checksum = generate_checksum(scraped_content.content_data)

      if actual_checksum == scraped_content.checksum
        ValidationResult.new(
          status: 'valid',
          expected_checksum: scraped_content.checksum,
          actual_checksum: actual_checksum,
          content_id: scraped_content.id,
          message: 'Database content integrity verified'
        )
      else
        record_corruption_event(
          content_id: scraped_content.id,
          content_url: scraped_content.url,
          corruption_type: 'checksum_mismatch',
          expected_checksum: scraped_content.checksum,
          actual_checksum: actual_checksum
        )

        ValidationResult.new(
          status: 'checksum_mismatch',
          expected_checksum: scraped_content.checksum,
          actual_checksum: actual_checksum,
          content_id: scraped_content.id,
          message: 'Database content checksum mismatch detected'
        )
      end
    rescue => e
      ValidationResult.new(
        status: 'corrupted',
        content_id: scraped_content.id,
        message: "Error validating database content: #{e.message}"
      )
    end

    # Validate content stored in blob storage
    def validate_blob_content(scraped_content)
      return ValidationResult.new(
        status: 'missing',
        content_id: scraped_content.id,
        message: 'Storage key not found'
      ) unless scraped_content.storage_key

      # For filesystem storage, validate file directly
      if scraped_content.content_path && File.exist?(scraped_content.content_path)
        actual_checksum = generate_file_checksum(scraped_content.content_path)

        if actual_checksum.nil?
          ValidationResult.new(
            status: 'corrupted',
            content_id: scraped_content.id,
            message: 'Unable to read blob content for checksum validation'
          )
        elsif actual_checksum == scraped_content.checksum
          ValidationResult.new(
            status: 'valid',
            expected_checksum: scraped_content.checksum,
            actual_checksum: actual_checksum,
            content_id: scraped_content.id,
            message: 'Blob content integrity verified'
          )
        else
          record_corruption_event(
            content_id: scraped_content.id,
            content_url: scraped_content.url,
            corruption_type: 'checksum_mismatch',
            expected_checksum: scraped_content.checksum,
            actual_checksum: actual_checksum
          )

          ValidationResult.new(
            status: 'checksum_mismatch',
            expected_checksum: scraped_content.checksum,
            actual_checksum: actual_checksum,
            content_id: scraped_content.id,
            message: 'Blob content checksum mismatch detected'
          )
        end
      else
        ValidationResult.new(
          status: 'missing',
          content_id: scraped_content.id,
          message: 'Blob content file not found'
        )
      end
    rescue => e
      ValidationResult.new(
        status: 'corrupted',
        content_id: scraped_content.id,
        message: "Error validating blob content: #{e.message}"
      )
    end

    # Batch validation of multiple content items
    def batch_validate(content_items, options = {})
      results = []
      concurrent_limit = options[:concurrent_limit] || 5
      show_progress = options[:show_progress] || false

      total_items = content_items.length
      completed = 0

      content_items.each_slice(concurrent_limit) do |batch|
        batch_results = batch.map do |content|
          result = validate_for_retrieval(content)
          completed += 1

          if show_progress
            progress = (completed.to_f / total_items * 100).round(1)
            puts "Validation progress: #{completed}/#{total_items} (#{progress}%)"
          end

          result
        end

        results.concat(batch_results)
      end

      BatchValidationReport.new(results)
    end

    # Get corruption history and events
    def corruption_history(limit: 100, status: nil)
      events = @corruption_events.dup

      if status
        events = events.select { |event| event.corruption_type == status }
      end

      events.sort_by(&:detected_at).reverse.take(limit)
    end

    # Get detailed corruption report
    def corruption_report
      {
        total_events: @corruption_events.length,
        by_type: @corruption_events.group_by(&:corruption_type).transform_values(&:length),
        recent_events: corruption_history(limit: 10),
        recovery_success_rate: calculate_recovery_success_rate
      }
    end

    # Suggest recovery strategy for corrupted content
    def suggest_recovery_strategy(validation_result)
      return nil unless validation_result.corrupted? || validation_result.missing?

      case validation_result.status
      when 'missing'
        'redownload'
      when 'checksum_mismatch'
        'restore_backup'
      when 'corrupted'
        'quarantine'
      else
        'mark_corrupted'
      end
    end

    # Attempt to recover corrupted content
    def attempt_recovery(scraped_content, strategy = nil)
      strategy ||= suggest_recovery_strategy(validate_for_retrieval(scraped_content))
      return false unless strategy

      recovery_event = record_corruption_event(
        content_id: scraped_content.id,
        content_url: scraped_content.url,
        corruption_type: 'recovery_attempt',
        recovery_strategy: strategy
      )

      success = case strategy
                when 'redownload'
                  attempt_redownload(scraped_content)
                when 'restore_backup'
                  attempt_backup_restore(scraped_content)
                when 'quarantine'
                  quarantine_content(scraped_content)
                when 'mark_corrupted'
                  mark_as_corrupted(scraped_content)
                else
                  false
                end

      # Update recovery event with results
      recovery_event.recovery_attempted_at = Time.now
      recovery_event.recovery_successful = success

      success
    end

    private

    def initialize_corruption_tracking
      # Initialize in-memory corruption tracking
      # In a production system, this would be backed by database storage
      @corruption_events = []
    end

    def record_corruption_event(attributes)
      event = CorruptionEvent.new(attributes)
      @corruption_events << event

      # Log corruption event
      puts "Corruption detected: #{event.corruption_type} for content #{event.content_id} (#{event.content_url})"

      event
    end

    def calculate_recovery_success_rate
      recovery_events = @corruption_events.select { |e| e.recovery_strategy }
      return 0.0 if recovery_events.empty?

      successful_recoveries = recovery_events.count(&:recovery_successful)
      (successful_recoveries.to_f / recovery_events.length * 100).round(2)
    end

    def attempt_redownload(scraped_content)
      # Mark content for redownloading by changing status to pending
      # This would typically integrate with the scraper to re-fetch content
      scraped_content.status = 'pending'
      scraped_content.error_message = 'Marked for redownload due to corruption'
      scraped_content.retry_count += 1
      scraped_content.touch!

      # In a real implementation, this would trigger the scraper
      puts "Content #{scraped_content.id} marked for redownload"
      true
    rescue => e
      puts "Failed to initiate redownload for content #{scraped_content.id}: #{e.message}"
      false
    end

    def attempt_backup_restore(scraped_content)
      # Attempt to restore from backup storage
      # This is a placeholder - would integrate with backup systems
      puts "Backup restore not yet implemented for content #{scraped_content.id}"
      false
    end

    def quarantine_content(scraped_content)
      # Move corrupted content to quarantine location
      return false unless scraped_content.content_path && File.exist?(scraped_content.content_path)

      quarantine_dir = File.join(File.dirname(scraped_content.content_path), 'quarantine')
      FileUtils.mkdir_p(quarantine_dir)

      quarantine_path = File.join(quarantine_dir, "#{scraped_content.id}_#{File.basename(scraped_content.content_path)}")
      FileUtils.mv(scraped_content.content_path, quarantine_path)

      scraped_content.status = 'failed'
      scraped_content.error_message = 'Content quarantined due to corruption'
      scraped_content.content_path = quarantine_path
      scraped_content.touch!

      puts "Content #{scraped_content.id} quarantined to #{quarantine_path}"
      true
    rescue => e
      puts "Failed to quarantine content #{scraped_content.id}: #{e.message}"
      false
    end

    def mark_as_corrupted(scraped_content)
      # Mark content as corrupted in the database
      scraped_content.status = 'failed'
      scraped_content.error_message = 'Content marked as corrupted by integrity validator'
      scraped_content.touch!

      puts "Content #{scraped_content.id} marked as corrupted"
      true
    rescue => e
      puts "Failed to mark content #{scraped_content.id} as corrupted: #{e.message}"
      false
    end
  end

  class BatchValidationReport
    attr_reader :results, :generated_at

    def initialize(results)
      @results = results
      @generated_at = Time.now
    end

    def total_validated
      @results.length
    end

    def valid_count
      @results.count(&:valid?)
    end

    def corrupted_count
      @results.count(&:corrupted?)
    end

    def missing_count
      @results.count(&:missing?)
    end

    def corruption_rate
      return 0.0 if total_validated == 0
      (corrupted_count.to_f / total_validated * 100).round(2)
    end

    def summary
      {
        total_validated: total_validated,
        valid: valid_count,
        corrupted: corrupted_count,
        missing: missing_count,
        corruption_rate: "#{corruption_rate}%",
        generated_at: @generated_at.iso8601
      }
    end

    def corrupted_items
      @results.select(&:corrupted?)
    end

    def missing_items
      @results.select(&:missing?)
    end

    def detailed_report
      {
        summary: summary,
        corrupted_details: corrupted_items.map(&:to_h),
        missing_details: missing_items.map(&:to_h)
      }
    end
  end
end