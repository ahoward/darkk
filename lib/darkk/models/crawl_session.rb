require 'json'
require 'time'

module Darkk
  module Models
    class CrawlSession
      VALID_STATUSES = %w[active completed stopped error].freeze

      attr_reader :id, :started_at, :completed_at, :status, :seed_urls, :max_depth,
                  :max_breadth, :max_urls, :max_duration, :concurrent_workers,
                  :respect_robots, :url_filters, :total_urls_crawled,
                  :total_urls_discovered, :total_errors, :created_at, :updated_at

      def initialize(attributes = {})
        @id = attributes[:id]
        @started_at = parse_time(attributes[:started_at])
        @completed_at = parse_time(attributes[:completed_at])
        @status = attributes[:status] || 'active'
        @seed_urls = parse_json_array(attributes[:seed_urls])
        @max_depth = attributes[:max_depth] || 3
        @max_breadth = attributes[:max_breadth] || 100
        @max_urls = attributes[:max_urls] || 1000
        @max_duration = attributes[:max_duration] || 3600
        @concurrent_workers = attributes[:concurrent_workers] || 5
        @respect_robots = attributes[:respect_robots] || false
        @url_filters = parse_json(attributes[:url_filters]) || {}
        @total_urls_crawled = attributes[:total_urls_crawled] || 0
        @total_urls_discovered = attributes[:total_urls_discovered] || 0
        @total_errors = attributes[:total_errors] || 0
        @created_at = parse_time(attributes[:created_at]) || Time.now
        @updated_at = parse_time(attributes[:updated_at]) || Time.now

        validate!
      end

      def self.create(attributes)
        attributes[:started_at] ||= Time.now
        session = new(attributes)
        session.save
        session
      end

      def self.find(id)
        db = get_database
        row = db.get_first_row("SELECT * FROM crawl_sessions WHERE id = ?", [id])
        return nil unless row

        new(row_to_attributes(row))
      end

      def self.find_by_status(status)
        db = get_database
        rows = db.execute("SELECT * FROM crawl_sessions WHERE status = ? ORDER BY started_at DESC", [status])
        rows.map { |row| new(row_to_attributes(row)) }
      end

      def self.list(filter = :all)
        db = get_database
        sql = case filter
              when :active
                "SELECT * FROM crawl_sessions WHERE status = 'active' ORDER BY started_at DESC"
              when :completed
                "SELECT * FROM crawl_sessions WHERE status IN ('completed', 'stopped') ORDER BY completed_at DESC"
              when :recent
                "SELECT * FROM crawl_sessions ORDER BY started_at DESC LIMIT 10"
              else
                "SELECT * FROM crawl_sessions ORDER BY started_at DESC"
              end

        rows = db.execute(sql)
        rows.map { |row| new(row_to_attributes(row)) }
      end

      def save
        db = self.class.get_database
        @updated_at = Time.now

        if @id
          update_record(db)
        else
          insert_record(db)
        end
      end

      def update_progress(crawled: nil, discovered: nil, errors: nil)
        @total_urls_crawled = crawled if crawled
        @total_urls_discovered = discovered if discovered
        @total_errors = errors if errors
        @updated_at = Time.now
        save
      end

      def complete!
        @status = 'completed'
        @completed_at = Time.now
        save
      end

      def stop!
        @status = 'stopped'
        @completed_at = Time.now
        save
      end

      def error!(message = nil)
        @status = 'error'
        @completed_at = Time.now
        save
      end

      def active?
        @status == 'active'
      end

      def completed?
        %w[completed stopped error].include?(@status)
      end

      def configuration
        {
          max_depth: @max_depth,
          max_breadth: @max_breadth,
          max_urls: @max_urls,
          max_duration: @max_duration,
          workers: @concurrent_workers,
          respect_robots: @respect_robots,
          url_filters: @url_filters
        }
      end

      def elapsed_time
        end_time = @completed_at || Time.now
        end_time - @started_at
      end

      def within_limits?
        return false if @total_urls_crawled >= @max_urls
        return false if elapsed_time >= @max_duration
        true
      end

      private

      def validate!
        raise ArgumentError, "max_depth must be between 1 and 10" unless @max_depth.between?(1, 10)
        raise ArgumentError, "max_breadth must be between 1 and 1000" unless @max_breadth.between?(1, 1000)
        raise ArgumentError, "max_urls must be positive" unless @max_urls > 0
        raise ArgumentError, "max_duration must be at least 60 seconds" unless @max_duration >= 60
        raise ArgumentError, "seed_urls must contain at least one URL" if @seed_urls.empty?
        raise ArgumentError, "Invalid status" unless VALID_STATUSES.include?(@status)

        # Validate URLs
        @seed_urls.each do |url|
          uri = URI.parse(url)
          raise ArgumentError, "Invalid URL format: #{url}" unless uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
        end
      end

      def parse_time(value)
        return nil if value.nil?
        return value if value.is_a?(Time)
        Time.parse(value.to_s)
      rescue
        nil
      end

      def parse_json_array(value)
        return [] if value.nil?
        return value if value.is_a?(Array)
        JSON.parse(value.to_s)
      rescue
        []
      end

      def parse_json(value)
        return nil if value.nil?
        return value if value.is_a?(Hash)
        JSON.parse(value.to_s)
      rescue
        nil
      end

      def insert_record(db)
        sql = <<~SQL
          INSERT INTO crawl_sessions (
            started_at, completed_at, status, seed_urls, max_depth, max_breadth,
            max_urls, max_duration, concurrent_workers, respect_robots, url_filters,
            total_urls_crawled, total_urls_discovered, total_errors, created_at, updated_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        SQL

        db.execute(sql, [
          @started_at.iso8601, @completed_at&.iso8601, @status, JSON.generate(@seed_urls),
          @max_depth, @max_breadth, @max_urls, @max_duration, @concurrent_workers,
          @respect_robots ? 1 : 0, JSON.generate(@url_filters),
          @total_urls_crawled, @total_urls_discovered, @total_errors,
          @created_at.iso8601, @updated_at.iso8601
        ])

        @id = db.last_insert_row_id
      end

      def update_record(db)
        sql = <<~SQL
          UPDATE crawl_sessions SET
            completed_at = ?, status = ?, total_urls_crawled = ?,
            total_urls_discovered = ?, total_errors = ?, updated_at = ?
          WHERE id = ?
        SQL

        db.execute(sql, [
          @completed_at&.iso8601, @status, @total_urls_crawled,
          @total_urls_discovered, @total_errors, @updated_at.iso8601, @id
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
          started_at: row['started_at'],
          completed_at: row['completed_at'],
          status: row['status'],
          seed_urls: row['seed_urls'],
          max_depth: row['max_depth'],
          max_breadth: row['max_breadth'],
          max_urls: row['max_urls'],
          max_duration: row['max_duration'],
          concurrent_workers: row['concurrent_workers'],
          respect_robots: row['respect_robots'],
          url_filters: row['url_filters'],
          total_urls_crawled: row['total_urls_crawled'],
          total_urls_discovered: row['total_urls_discovered'],
          total_errors: row['total_errors'],
          created_at: row['created_at'],
          updated_at: row['updated_at']
        }
      end
    end
  end
end