#!/usr/bin/env ruby
# Test script to verify migration system works correctly

require_relative 'lib/darkk'
require 'tempfile'
require 'fileutils'

def test_migrations
  puts "Testing Darkk Migration System"
  puts "=" * 40

  # Create temporary database for testing
  temp_db = Tempfile.new(['darkk_test', '.db'])
  temp_db_path = temp_db.path
  temp_db.close

  begin
    puts "📁 Using temporary database: #{temp_db_path}"

    # Initialize storage (should run migrations automatically)
    puts "\n1. Initializing storage (should run migrations automatically)..."
    storage = Darkk::Storage.new(temp_db_path)

    # Check if tables exist
    puts "\n2. Checking if tables exist after migration..."
    db = SQLite3::Database.new(temp_db_path)

    # Check schema_migrations table
    schema_migrations = db.execute("SELECT name FROM sqlite_master WHERE type='table' AND name='schema_migrations'")
    if schema_migrations.any?
      puts "✅ schema_migrations table exists"
    else
      puts "❌ schema_migrations table missing"
      return false
    end

    # Check migrated tables
    tables_to_check = ['scraped_contents', 'content_relationships', 'storage_backends']
    tables_to_check.each do |table|
      result = db.execute("SELECT name FROM sqlite_master WHERE type='table' AND name='#{table}'")
      if result.any?
        puts "✅ #{table} table exists"
      else
        puts "❌ #{table} table missing"
        return false
      end
    end

    # Check new columns in scraped_contents
    puts "\n3. Checking new columns in scraped_contents..."
    columns = db.execute("PRAGMA table_info(scraped_contents)").map { |row| row[1] }
    new_columns = ['storage_key', 'checksum', 'file_size', 'original_headers', 'content_encoding', 'content_data']

    new_columns.each do |column|
      if columns.include?(column)
        puts "✅ Column '#{column}' exists"
      else
        puts "❌ Column '#{column}' missing"
        return false
      end
    end

    # Check storage_backends default data
    puts "\n4. Checking default storage backends..."
    backends = db.execute("SELECT name FROM storage_backends")
    expected_backends = ['s3', 'filesystem']

    expected_backends.each do |backend_name|
      if backends.flatten.include?(backend_name)
        puts "✅ Backend '#{backend_name}' exists"
      else
        puts "❌ Backend '#{backend_name}' missing"
        return false
      end
    end

    # Check migration status through the CLI
    puts "\n5. Testing migration status command..."
    storage.migration_status

    storage.close
    db.close

    puts "\n✅ All migration tests passed!"
    return true

  rescue => e
    puts "\n❌ Migration test failed: #{e.message}"
    puts e.backtrace.first(5).join("\n")
    return false
  ensure
    # Cleanup
    File.unlink(temp_db_path) if File.exist?(temp_db_path)
  end
end

# Run the test
if __FILE__ == $0
  success = test_migrations
  exit(success ? 0 : 1)
end