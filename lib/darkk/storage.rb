require 'sqlite3'
require 'fileutils'
require_relative 'migration_runner'

module Darkk
  class Storage
    def initialize(db_path = nil)
      config = Configuration.load if db_path.nil?
      @db_path = File.expand_path(db_path || config.dig('storage', 'database_path') || '~/.darkk/darkk.db')
      ensure_directory_exists
      initialize_database
    end
    
    def save_content(scraped_content)
      return false unless scraped_content.valid?
      
      @db.execute(
        'INSERT INTO scraped_contents (url, content_hash, status, status_code, content_type, content_size, content_path, title, meta_description, language, error_message, retry_count, scraped_at, created_at, updated_at, storage_key, checksum, file_size, original_headers, content_encoding, content_data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          scraped_content.url,
          scraped_content.content_hash,
          scraped_content.status,
          scraped_content.status_code,
          scraped_content.content_type,
          scraped_content.content_size,
          scraped_content.content_path,
          scraped_content.title,
          scraped_content.meta_description,
          scraped_content.language,
          scraped_content.error_message,
          scraped_content.retry_count,
          scraped_content.scraped_at&.strftime('%Y-%m-%d %H:%M:%S'),
          scraped_content.created_at.strftime('%Y-%m-%d %H:%M:%S'),
          scraped_content.updated_at.strftime('%Y-%m-%d %H:%M:%S'),
          scraped_content.storage_key,
          scraped_content.checksum,
          scraped_content.file_size,
          scraped_content.original_headers,
          scraped_content.content_encoding,
          scraped_content.content_data
        ]
      )
      
      scraped_content.id = @db.last_insert_row_id
      true
    rescue => e
      puts "Error saving content: #{e.message}"
      false
    end
    
    def find_by_url(url)
      row = @db.get_first_row(
        'SELECT * FROM scraped_contents WHERE url = ? ORDER BY created_at DESC LIMIT 1',
        [url]
      )

      return nil unless row

      row_to_scraped_content(row)
    end

    def find_by_id(id)
      row = @db.get_first_row(
        'SELECT * FROM scraped_contents WHERE id = ?',
        [id]
      )

      return nil unless row

      row_to_scraped_content(row)
    end
    
    def all_scraped_urls(limit: nil, status: nil, order: 'created_at DESC',
                         content_type: nil, from_date: nil, to_date: nil,
                         min_size: nil, max_size: nil, has_errors: nil,
                         has_title: nil, sort: nil)
      query = 'SELECT * FROM scraped_contents'
      params = []
      conditions = []

      # Status filter
      if status
        conditions << 'status = ?'
        params << status
      end

      # Content type filter
      if content_type
        conditions << 'content_type LIKE ?'
        params << "%#{content_type}%"
      end

      # Date range filters
      if from_date
        conditions << 'scraped_at >= ?'
        params << from_date
      end

      if to_date
        conditions << 'scraped_at <= ?'
        params << to_date
      end

      # Size filters
      if min_size
        conditions << 'content_size >= ?'
        params << min_size
      end

      if max_size
        conditions << 'content_size <= ?'
        params << max_size
      end

      # Error filter
      if has_errors == true
        conditions << 'error_message IS NOT NULL AND error_message != ""'
      elsif has_errors == false
        conditions << '(error_message IS NULL OR error_message = "")'
      end

      # Title filter
      if has_title == true
        conditions << 'title IS NOT NULL AND title != ""'
      elsif has_title == false
        conditions << '(title IS NULL OR title = "")'
      end

      # Add conditions to query
      if conditions.any?
        query += ' WHERE ' + conditions.join(' AND ')
      end

      # Determine sorting
      order_clause = determine_order_clause(sort, order)
      query += " ORDER BY #{order_clause}"

      # Add limit
      if limit
        query += ' LIMIT ?'
        params << limit
      end

      @db.execute(query, params).map do |row|
        row_to_scraped_content(row)
      end
    end
    
    def count_by_status
      @db.execute('SELECT status, COUNT(*) FROM scraped_contents GROUP BY status').to_h
    end
    
    def total_scraped_count
      @db.get_first_value('SELECT COUNT(*) FROM scraped_contents') || 0
    end
    
    def latest_scraped_urls(limit = 10)
      all_scraped_urls(limit: limit, order: 'scraped_at DESC')
    end
    
    def close
      @db.close if @db
    end

    def run_migrations
      migration_runner = MigrationRunner.new(@db_path)
      migration_runner.run_migrations
      migration_runner.close
    end

    def migration_status
      migration_runner = MigrationRunner.new(@db_path)
      migration_runner.migration_status
      migration_runner.close
    end
    
    private

    def determine_order_clause(sort, order)
      # Map sort options to actual column names
      sort_mapping = {
        'date' => 'scraped_at',
        'created' => 'created_at',
        'updated' => 'updated_at',
        'size' => 'content_size',
        'status' => 'status',
        'title' => 'title',
        'url' => 'url',
        'type' => 'content_type',
        'code' => 'status_code'
      }

      # Use sort option if provided, otherwise use order
      if sort && sort_mapping[sort]
        column = sort_mapping[sort]
        direction = order&.upcase&.include?('DESC') ? 'DESC' : 'ASC'
        "#{column} #{direction}"
      elsif order
        # Validate the order string for security
        sanitized_order = order.gsub(/[^a-zA-Z0-9_\s]/, '').strip
        sanitized_order.empty? ? 'created_at DESC' : sanitized_order
      else
        'created_at DESC'
      end
    end

    def ensure_directory_exists
      dir = File.dirname(@db_path)
      FileUtils.mkdir_p(dir) unless Dir.exist?(dir)
    end
    
    def initialize_database
      @db = SQLite3::Database.new(@db_path)
      @db.execute('PRAGMA journal_mode = WAL')
      @db.execute('PRAGMA synchronous = NORMAL')

      create_tables
      run_pending_migrations
    end
    
    def create_tables
      @db.execute <<~SQL
        CREATE TABLE IF NOT EXISTS scraped_contents (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          url TEXT NOT NULL,
          content_hash TEXT NOT NULL,
          status TEXT NOT NULL CHECK(status IN ('success', 'failed', 'partial', 'timeout')),
          status_code INTEGER,
          content_type TEXT,
          content_size INTEGER DEFAULT 0,
          content_path TEXT,
          title TEXT,
          meta_description TEXT,
          language TEXT,
          error_message TEXT,
          retry_count INTEGER DEFAULT 0,
          scraped_at DATETIME,
          created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
          updated_at DATETIME DEFAULT CURRENT_TIMESTAMP
        )
      SQL
      
      @db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_scraped_contents_url_hash ON scraped_contents(url, content_hash)')
      @db.execute('CREATE INDEX IF NOT EXISTS idx_scraped_contents_url ON scraped_contents(url)')
      @db.execute('CREATE INDEX IF NOT EXISTS idx_scraped_contents_status ON scraped_contents(status)')
    end

    def run_pending_migrations
      # Only run migrations if this is a new database or if there are pending migrations
      migration_runner = MigrationRunner.new(@db_path)
      migration_runner.run_migrations
      migration_runner.close
    rescue => e
      puts "Warning: Migration error during initialization: #{e.message}"
      # Continue with normal operation - migrations can be run manually later
    end
    
    def row_to_scraped_content(row)
      require 'time'
      ScrapedContent.new(
        id: row[0],
        url: row[1],
        content_hash: row[2],
        status: row[3],
        status_code: row[4],
        content_type: row[5],
        content_size: row[6],
        content_path: row[7],
        title: row[8],
        meta_description: row[9],
        language: row[10],
        error_message: row[11],
        retry_count: row[12],
        scraped_at: row[13] ? Time.parse(row[13]) : nil,
        created_at: Time.parse(row[14]),
        updated_at: Time.parse(row[15]),
        storage_key: row[16],
        checksum: row[17],
        file_size: row[18],
        original_headers: row[19],
        content_encoding: row[20],
        content_data: row[21]
      )
    end
  end
end