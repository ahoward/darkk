# Migration: Add Content Storage Fields
#
# Extends the existing scraped_contents table with new fields for multi-format content storage:
# - storage_key: Reference to blob storage for binary content
# - checksum: SHA-256 hash for integrity verification
# - file_size: Content size in bytes
# - original_headers: HTTP response headers as JSON
# - content_encoding: Content encoding (e.g., 'gzip', 'identity')
# - content_data: Make nullable for binary content stored in blobs
#
# Adds indexes for performance on storage_key, content_type, and checksum

class AddContentStorageFields
  def self.up(db)
    # Add new columns to scraped_contents table
    db.execute("ALTER TABLE scraped_contents ADD COLUMN storage_key VARCHAR(255)")
    db.execute("ALTER TABLE scraped_contents ADD COLUMN checksum VARCHAR(64)")
    db.execute("ALTER TABLE scraped_contents ADD COLUMN file_size INTEGER")
    db.execute("ALTER TABLE scraped_contents ADD COLUMN original_headers TEXT")
    db.execute("ALTER TABLE scraped_contents ADD COLUMN content_encoding VARCHAR(50)")

    # Add content_data column as nullable (for text content)
    # Note: SQLite doesn't support ALTER COLUMN, so we'll handle this differently
    # The existing content_hash will be repurposed as content_data for text content
    db.execute("ALTER TABLE scraped_contents ADD COLUMN content_data TEXT")

    # Add indexes for performance
    db.execute("CREATE INDEX IF NOT EXISTS idx_scraped_contents_storage_key ON scraped_contents(storage_key)")
    db.execute("CREATE INDEX IF NOT EXISTS idx_scraped_contents_content_type ON scraped_contents(content_type)")
    db.execute("CREATE INDEX IF NOT EXISTS idx_scraped_contents_checksum ON scraped_contents(checksum)")

    puts "Added content storage fields to scraped_contents table"
  end

  def self.down(db)
    # Note: SQLite doesn't support DROP COLUMN, so this is for documentation
    # In practice, you would need to recreate the table without these columns
    puts "WARNING: SQLite doesn't support DROP COLUMN. To rollback, recreate table without these columns:"
    puts "- storage_key"
    puts "- checksum"
    puts "- file_size"
    puts "- original_headers"
    puts "- content_encoding"
    puts "- content_data"

    # Drop indexes (this works in SQLite)
    db.execute("DROP INDEX IF EXISTS idx_scraped_contents_storage_key")
    db.execute("DROP INDEX IF EXISTS idx_scraped_contents_content_type")
    db.execute("DROP INDEX IF EXISTS idx_scraped_contents_checksum")
  end
end