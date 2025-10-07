require 'digest'
require 'uri'

module Darkk
  module Models
    class CrawlTarget
      VALID_STATUSES = %w[pending processing completed error skipped].freeze

      attr_reader :id, :crawl_session_id, :url, :url_hash, :parent_url, :depth_level,
                  :discovery_time, :processing_started_at, :processing_completed_at,
                  :status, :error_message, :retry_count, :priority_score,
                  :content_type, :content_size, :scraped_content_id

      def initialize(attributes = {})
        @id = attributes[:id]
        @crawl_session_id = attributes[:crawl_session_id]
        @url = attributes[:url]
        @url_hash = attributes[:url_hash] || generate_url_hash(@url)
        @parent_url = attributes[:parent_url]
        @depth_level = attributes[:depth_level] || 0
        @discovery_time = parse_time(attributes[:discovery_time]) || Time.now
        @processing_started_at = parse_time(attributes[:processing_started_at])
        @processing_completed_at = parse_time(attributes[:processing_completed_at])
        @status = attributes[:status] || 'pending'
        @error_message = attributes[:error_message]
        @retry_count = attributes[:retry_count] || 0
        @priority_score = attributes[:priority_score] || 1.0
        @content_type = attributes[:content_type]
        @content_size = attributes[:content_size]
        @scraped_content_id = attributes[:scraped_content_id]

        validate!
      end

      def self.create(attributes)
        target = new(attributes)
        target.save
        target
      end

      def self.find(id)
        db = get_database
        row = db.get_first_row("SELECT * FROM crawl_targets WHERE id = ?", [id])
        return nil unless row

        new(row_to_attributes(row))
      end

      def self.find_by_session_and_status(session_id, status)
        db = get_database
        rows = db.execute(
          "SELECT * FROM crawl_targets WHERE crawl_session_id = ? AND status = ? ORDER BY priority_score DESC",
          [session_id, status]
        )
        rows.map { |row| new(row_to_attributes(row)) }
      end

      def self.next_pending(session_id, limit = 1)
        db = get_database
        rows = db.execute(
          "SELECT * FROM crawl_targets WHERE crawl_session_id = ? AND status = 'pending' ORDER BY priority_score DESC LIMIT ?",
          [session_id, limit]
        )
        rows.map { |row| new(row_to_attributes(row)) }
      end

      def self.exists_in_session?(session_id, url)
        db = get_database
        url_hash = generate_url_hash(url)
        count = db.get_first_value(
          "SELECT COUNT(*) FROM crawl_targets WHERE crawl_session_id = ? AND url_hash = ?",
          [session_id, url_hash]
        )
        count > 0
      end

      def self.session_progress(session_id)
        db = get_database
        stats = db.get_first_row(<<~SQL, [session_id])
          SELECT
            COUNT(*) as total,
            COUNT(CASE WHEN status = 'completed' THEN 1 END) as completed,
            COUNT(CASE WHEN status = 'error' THEN 1 END) as errors,
            COUNT(CASE WHEN status = 'pending' THEN 1 END) as pending,
            COUNT(CASE WHEN status = 'processing' THEN 1 END) as processing,
            MAX(depth_level) as max_depth
          FROM crawl_targets
          WHERE crawl_session_id = ?
        SQL

        return {} unless stats

        {
          urls_discovered: stats['total'] || 0,
          urls_crawled: stats['completed'] || 0,
          urls_pending: stats['pending'] || 0,
          urls_processing: stats['processing'] || 0,
          errors_count: stats['errors'] || 0,
          current_depth: stats['max_depth'] || 0
        }
      end

      def save
        db = self.class.get_database

        if @id
          update_record(db)
        else
          insert_record(db)
        end
      end

      def start_processing!
        @status = 'processing'
        @processing_started_at = Time.now
        save
      end

      def complete!(content_type: nil, content_size: nil, scraped_content_id: nil)
        @status = 'completed'
        @processing_completed_at = Time.now
        @content_type = content_type if content_type
        @content_size = content_size if content_size
        @scraped_content_id = scraped_content_id if scraped_content_id
        save
      end

      def error!(message)
        @status = 'error'
        @error_message = message
        @processing_completed_at = Time.now
        @retry_count += 1
        save
      end

      def skip!(reason)
        @status = 'skipped'
        @error_message = reason
        @processing_completed_at = Time.now
        save
      end

      def reset_for_retry!
        @status = 'pending'
        @processing_started_at = nil
        @processing_completed_at = nil
        @error_message = nil
        save
      end

      def pending?
        @status == 'pending'
      end

      def processing?
        @status == 'processing'
      end

      def completed?
        @status == 'completed'
      end

      def failed?
        @status == 'error'
      end

      def can_retry?
        failed? && @retry_count < 3
      end

      def processing_duration
        return nil unless @processing_started_at
        end_time = @processing_completed_at || Time.now
        end_time - @processing_started_at
      end

      private

      def validate!
        raise ArgumentError, "crawl_session_id is required" unless @crawl_session_id
        raise ArgumentError, "url is required" unless @url
        raise ArgumentError, "Invalid URL format" unless valid_url?(@url)
        raise ArgumentError, "depth_level must be non-negative" unless @depth_level >= 0
        raise ArgumentError, "Invalid status" unless VALID_STATUSES.include?(@status)
        raise ArgumentError, "retry_count must be non-negative" unless @retry_count >= 0
      end

      def valid_url?(url)
        uri = URI.parse(url)
        uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
      rescue URI::InvalidURIError
        false
      end

      def self.generate_url_hash(url)
        Digest::MD5.hexdigest(url.to_s.strip.downcase)
      end

      def generate_url_hash(url)
        self.class.generate_url_hash(url)
      end

      def parse_time(value)
        return nil if value.nil?
        return value if value.is_a?(Time)
        Time.parse(value.to_s)
      rescue
        nil
      end

      def insert_record(db)
        sql = <<~SQL
          INSERT INTO crawl_targets (
            crawl_session_id, url, url_hash, parent_url, depth_level, discovery_time,
            processing_started_at, processing_completed_at, status, error_message,
            retry_count, priority_score, content_type, content_size, scraped_content_id
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        SQL

        db.execute(sql, [
          @crawl_session_id, @url, @url_hash, @parent_url, @depth_level,
          @discovery_time.iso8601, @processing_started_at&.iso8601,
          @processing_completed_at&.iso8601, @status, @error_message,
          @retry_count, @priority_score, @content_type, @content_size, @scraped_content_id
        ])

        @id = db.last_insert_row_id
      end

      def update_record(db)
        sql = <<~SQL
          UPDATE crawl_targets SET
            processing_started_at = ?, processing_completed_at = ?, status = ?,
            error_message = ?, retry_count = ?, content_type = ?, content_size = ?,
            scraped_content_id = ?
          WHERE id = ?
        SQL

        db.execute(sql, [
          @processing_started_at&.iso8601, @processing_completed_at&.iso8601, @status,
          @error_message, @retry_count, @content_type, @content_size,
          @scraped_content_id, @id
        ])
      end

      def self.get_database
        config = Configuration.load
        db_path = config.dig('storage', 'database_path').gsub('~', ENV['HOME'])
        SQLite3::Database.new(db_path).tap do |db|
          db.results_as_hash = true
        end
      end

      def self.row_to_attributes(row)
        {
          id: row['id'],
          crawl_session_id: row['crawl_session_id'],
          url: row['url'],
          url_hash: row['url_hash'],
          parent_url: row['parent_url'],
          depth_level: row['depth_level'],
          discovery_time: row['discovery_time'],
          processing_started_at: row['processing_started_at'],
          processing_completed_at: row['processing_completed_at'],
          status: row['status'],
          error_message: row['error_message'],
          retry_count: row['retry_count'],
          priority_score: row['priority_score'],
          content_type: row['content_type'],
          content_size: row['content_size'],
          scraped_content_id: row['scraped_content_id']
        }
      end
    end
  end
end