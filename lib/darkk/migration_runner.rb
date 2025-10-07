require 'sqlite3'

module Darkk
  class MigrationRunner
    def initialize(db_path)
      @db_path = db_path
      @db = SQLite3::Database.new(@db_path)
      @db.execute('PRAGMA journal_mode = WAL')
      @db.execute('PRAGMA synchronous = NORMAL')
      create_migrations_table
    end

    def run_migrations
      pending_migrations = find_pending_migrations

      if pending_migrations.empty?
        puts "No pending migrations found."
        return
      end

      puts "Running #{pending_migrations.length} pending migration(s):"

      pending_migrations.each do |migration_file|
        run_migration(migration_file)
      end

      puts "All migrations completed successfully."
    end

    def rollback_last_migration
      last_migration = get_last_migration

      if last_migration.nil?
        puts "No migrations to rollback."
        return
      end

      migration_file = "#{last_migration['version']}_#{last_migration['name']}.rb"
      migration_path = File.join(migrations_directory, migration_file)

      if File.exist?(migration_path)
        puts "Rolling back migration: #{migration_file}"
        load_and_run_migration(migration_path, :down)
        @db.execute("DELETE FROM schema_migrations WHERE version = ?", [last_migration['version']])
        puts "Rollback completed for: #{migration_file}"
      else
        puts "Migration file not found: #{migration_path}"
      end
    end

    def migration_status
      all_migrations = Dir.glob(File.join(migrations_directory, "*.rb")).sort
      executed_migrations = get_executed_migrations

      puts "Migration Status:"
      puts "=================="

      all_migrations.each do |migration_path|
        filename = File.basename(migration_path, '.rb')
        version = filename.split('_').first
        name = filename.split('_')[1..-1].join('_')

        status = executed_migrations.include?(version) ? "✓ UP" : "  DOWN"
        puts "#{status}  #{version}  #{name}"
      end
    end

    def close
      @db.close if @db
    end

    private

    def create_migrations_table
      @db.execute <<~SQL
        CREATE TABLE IF NOT EXISTS schema_migrations (
          version VARCHAR(255) PRIMARY KEY,
          name VARCHAR(255) NOT NULL,
          executed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
        )
      SQL
    end

    def find_pending_migrations
      all_migrations = Dir.glob(File.join(migrations_directory, "*.rb")).sort
      executed_migrations = get_executed_migrations

      all_migrations.select do |migration_path|
        filename = File.basename(migration_path, '.rb')
        version = filename.split('_').first
        !executed_migrations.include?(version)
      end
    end

    def get_executed_migrations
      @db.execute("SELECT version FROM schema_migrations ORDER BY version").flatten
    end

    def get_last_migration
      @db.get_first_row("SELECT version, name FROM schema_migrations ORDER BY version DESC LIMIT 1", &:to_h)
    end

    def run_migration(migration_path)
      filename = File.basename(migration_path, '.rb')
      version = filename.split('_').first
      name = filename.split('_')[1..-1].join('_')

      puts "Running migration: #{filename}"

      begin
        @db.transaction do
          load_and_run_migration(migration_path, :up)
          @db.execute(
            "INSERT INTO schema_migrations (version, name) VALUES (?, ?)",
            [version, name]
          )
        end
        puts "Completed migration: #{filename}"
      rescue => e
        puts "Error running migration #{filename}: #{e.message}"
        raise e
      end
    end

    def load_and_run_migration(migration_path, direction)
      # Load the migration file
      migration_code = File.read(migration_path)

      # Create a temporary namespace to avoid conflicts
      migration_module = Module.new
      migration_module.module_eval(migration_code)

      # Find the migration class (should be the first constant defined)
      migration_class = migration_module.constants.first
      migration_class = migration_module.const_get(migration_class)

      # Run the migration
      case direction
      when :up
        migration_class.up(@db)
      when :down
        migration_class.down(@db)
      else
        raise "Unknown migration direction: #{direction}"
      end
    end

    def migrations_directory
      File.join(File.dirname(File.dirname(File.dirname(__FILE__))), 'db', 'migrate')
    end
  end
end