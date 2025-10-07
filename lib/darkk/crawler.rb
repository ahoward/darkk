require_relative 'models/crawl_session'
require_relative 'models/crawl_target'
require_relative 'crawler/session'
require_relative 'crawler/configuration_validator'

module Darkk
  class Crawler
    class << self
      def crawl(seed_urls, options = {})
        begin
          # Normalize seed_urls to array
          urls = Array(seed_urls)

          # Validate parameters
          validator = Crawler::ConfigurationValidator.new
          validator.validate_urls(urls)
          validator.validate_options(options)

          # Create and start session
          session = Crawler::Session.new(urls, options)
          session.start

          {
            status: :success,
            data: {
              session_id: session.id,
              started_at: session.started_at,
              configuration: session.configuration,
              initial_queue_size: urls.length
            },
            errors: []
          }
        rescue => e
          {
            status: :error,
            data: nil,
            errors: [e.message]
          }
        end
      end

      def resume_session(session_id)
        begin
          raise ArgumentError, "session_id must be an integer" unless session_id.is_a?(Integer)
          raise ArgumentError, "session_id cannot be nil" if session_id.nil?

          session_record = Models::CrawlSession.find(session_id)

          if session_record.nil?
            return {
              status: :not_found,
              data: nil,
              errors: ["Session not found: #{session_id}"]
            }
          end

          session = Crawler::Session.from_record(session_record)
          session.resume

          progress = Models::CrawlTarget.session_progress(session_id)

          {
            status: :success,
            data: {
              session_id: session_id,
              resumed_at: Time.now,
              queue_size: progress[:urls_pending] || 0,
              progress: progress
            },
            errors: []
          }
        rescue => e
          {
            status: :error,
            data: nil,
            errors: [e.message]
          }
        end
      end

      def stop_session(session_id)
        begin
          raise ArgumentError, "session_id must be an integer" unless session_id.is_a?(Integer)
          raise ArgumentError, "session_id cannot be nil" if session_id.nil?

          session_record = Models::CrawlSession.find(session_id)

          if session_record.nil?
            return {
              status: :not_found,
              data: nil,
              errors: ["Session not found: #{session_id}"]
            }
          end

          session = Crawler::Session.from_record(session_record)
          session.stop

          progress = Models::CrawlTarget.session_progress(session_id)

          {
            status: :success,
            data: {
              session_id: session_id,
              stopped_at: Time.now,
              final_stats: progress
            },
            errors: []
          }
        rescue => e
          {
            status: :error,
            data: nil,
            errors: [e.message]
          }
        end
      end

      def session_status(session_id)
        begin
          raise ArgumentError, "session_id must be an integer" unless session_id.is_a?(Integer)
          raise ArgumentError, "session_id cannot be nil" if session_id.nil?

          session_record = Models::CrawlSession.find(session_id)

          if session_record.nil?
            return {
              status: :not_found,
              data: nil,
              errors: ["Session not found: #{session_id}"]
            }
          end

          progress = Models::CrawlTarget.session_progress(session_id)

          # Get recent errors
          db = session_record.class.get_database
          recent_errors = db.execute(
            "SELECT url, error_message, retry_count, processing_completed_at FROM crawl_targets WHERE crawl_session_id = ? AND status = 'error' ORDER BY processing_completed_at DESC LIMIT 5",
            [session_id]
          ).map do |row|
            {
              url: row['url'],
              message: row['error_message'],
              retry_count: row['retry_count'],
              timestamp: Time.parse(row['processing_completed_at'])
            }
          end

          {
            status: :success,
            data: {
              session_id: session_id,
              status: session_record.status.to_sym,
              started_at: session_record.started_at,
              completed_at: session_record.completed_at,
              progress: progress,
              configuration: session_record.configuration,
              recent_errors: recent_errors
            }
          }
        rescue => e
          {
            status: :error,
            data: nil,
            errors: [e.message]
          }
        end
      end

      def list_sessions(filter = :all)
        begin
          valid_filters = [:all, :active, :completed, :recent]
          unless valid_filters.include?(filter)
            raise ArgumentError, "Invalid filter: #{filter}. Must be one of #{valid_filters}"
          end

          sessions = Models::CrawlSession.list(filter)

          session_data = sessions.map do |session|
            {
              session_id: session.id,
              status: session.status.to_sym,
              started_at: session.started_at,
              urls_crawled: session.total_urls_crawled,
              seed_urls: session.seed_urls
            }
          end

          {
            status: :success,
            data: session_data
          }
        rescue => e
          {
            status: :error,
            data: [],
            errors: [e.message]
          }
        end
      end
    end
  end
end