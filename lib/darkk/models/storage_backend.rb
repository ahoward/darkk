require 'json'

module Darkk
  class StorageBackend
    BACKEND_TYPES = %w[s3 filesystem azure gcs].freeze

    attr_accessor :id, :name, :config, :is_default, :is_active,
                  :created_at, :updated_at

    def initialize(attributes = {})
      attributes.each do |key, value|
        send("#{key}=", value) if respond_to?("#{key}=")
      end

      @is_default ||= false
      @is_active ||= true
      @created_at ||= Time.now
      @updated_at ||= Time.now
    end

    def valid?
      name.present? && valid_backend_type? && valid_config?
    end

    def default?
      is_default == true
    end

    def active?
      is_active == true
    end

    def config_hash
      return {} unless config.present?

      if config.is_a?(String)
        JSON.parse(config)
      elsif config.is_a?(Hash)
        config
      else
        {}
      end
    rescue JSON::ParserError
      {}
    end

    def config=(value)
      if value.is_a?(Hash)
        @config = value.to_json
      elsif value.is_a?(String)
        @config = value
      else
        @config = value.to_s
      end
    end

    def update_config(new_config)
      if new_config.is_a?(Hash)
        current_config = config_hash
        merged_config = current_config.merge(new_config)
        self.config = merged_config
      else
        self.config = new_config
      end
      @updated_at = Time.now
    end

    # Scope-like class methods for finding backends
    def self.default
      with_db do |db|
        row = db.get_first_row(
          'SELECT * FROM storage_backends WHERE is_default = 1 AND is_active = 1 ORDER BY created_at DESC LIMIT 1'
        )
        row ? row_to_storage_backend(row) : nil
      end
    rescue => e
      # Return nil if database is not available or table doesn't exist
      nil
    end

    def self.active
      with_db do |db|
        rows = db.execute('SELECT * FROM storage_backends WHERE is_active = 1 ORDER BY created_at ASC')
        rows.map { |row| row_to_storage_backend(row) }
      end
    rescue => e
      # Return empty array if database is not available or table doesn't exist
      []
    end

    def self.by_name(backend_name)
      return nil unless backend_name

      with_db do |db|
        row = db.get_first_row(
          'SELECT * FROM storage_backends WHERE name = ? AND is_active = 1 ORDER BY created_at DESC LIMIT 1',
          [backend_name.to_s]
        )
        row ? row_to_storage_backend(row) : nil
      end
    rescue => e
      # Return nil if database is not available or table doesn't exist
      nil
    end

    def self.all
      with_db do |db|
        rows = db.execute('SELECT * FROM storage_backends ORDER BY created_at ASC')
        rows.map { |row| row_to_storage_backend(row) }
      end
    rescue => e
      # Return empty array if database is not available or table doesn't exist
      []
    end

    def self.create(attributes)
      backend = new(attributes)
      return backend unless backend.valid?

      with_db do |db|
        db.execute(
          'INSERT INTO storage_backends (name, config, is_default, is_active, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?)',
          [
            backend.name,
            backend.config,
            backend.is_default ? 1 : 0,
            backend.is_active ? 1 : 0,
            backend.created_at.strftime('%Y-%m-%d %H:%M:%S'),
            backend.updated_at.strftime('%Y-%m-%d %H:%M:%S')
          ]
        )
        backend.id = db.last_insert_row_id
      end

      backend
    rescue => e
      # Return invalid backend if database operation fails
      backend.instance_variable_set(:@errors, [e.message])
      backend
    end

    private

    def self.with_db
      require_relative '../configuration'

      config = Configuration.load
      db_path = File.expand_path(config.dig('storage', 'database_path') || '~/.darkk/darkk.db')

      return unless File.exist?(db_path)

      require 'sqlite3'
      db = SQLite3::Database.new(db_path)
      result = yield(db)
      db.close
      result
    end

    def self.row_to_storage_backend(row)
      require 'time'
      new(
        id: row[0],
        name: row[1],
        config: row[2],
        is_default: row[3] == 1,
        is_active: row[4] == 1,
        created_at: row[5] ? Time.parse(row[5]) : Time.now,
        updated_at: row[6] ? Time.parse(row[6]) : Time.now
      )
    end

    def valid_backend_type?
      BACKEND_TYPES.include?(name)
    end

    def valid_config?
      return true if config.nil? || config.empty?

      if config.is_a?(String)
        begin
          JSON.parse(config)
          true
        rescue JSON::ParserError
          false
        end
      else
        config.is_a?(Hash)
      end
    end
  end
end