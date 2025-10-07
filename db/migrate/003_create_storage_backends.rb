# Migration: Create Storage Backends Table
#
# Creates the storage_backends table to define available storage backends
# for binary content (S3, filesystem, Google Cloud Storage, etc.)
#
# Fields:
# - name: Backend identifier (e.g., 's3', 'filesystem', 'gcs')
# - config: JSON configuration specific to the backend
# - is_default: Flag indicating the default backend
# - is_active: Flag indicating if backend is available
# - created_at/updated_at: Timestamps for auditing
#
# Includes initial default S3 backend and appropriate constraints

class CreateStorageBackends
  def self.up(db)
    # Create storage_backends table
    db.execute <<~SQL
      CREATE TABLE storage_backends (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name VARCHAR(50) NOT NULL UNIQUE,
        config TEXT NOT NULL,
        is_default BOOLEAN DEFAULT FALSE,
        is_active BOOLEAN DEFAULT TRUE,
        created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
      )
    SQL

    # Add indexes for performance
    db.execute("CREATE INDEX idx_storage_backends_name ON storage_backends(name)")
    db.execute("CREATE INDEX idx_storage_backends_default ON storage_backends(is_default)")
    db.execute("CREATE INDEX idx_storage_backends_active ON storage_backends(is_active)")

    # Insert default S3 backend configuration
    db.execute <<~SQL
      INSERT INTO storage_backends (name, config, is_default, is_active, created_at, updated_at)
      VALUES (
        's3',
        '{"bucket": "darkk-content", "region": "us-east-1", "prefix": "scraped/"}',
        1,
        1,
        datetime('now'),
        datetime('now')
      )
    SQL

    # Insert filesystem backend as secondary option
    db.execute <<~SQL
      INSERT INTO storage_backends (name, config, is_default, is_active, created_at, updated_at)
      VALUES (
        'filesystem',
        '{"base_path": "~/.darkk/content", "create_subdirs": true}',
        0,
        1,
        datetime('now'),
        datetime('now')
      )
    SQL

    puts "Created storage_backends table with default S3 and filesystem backends"
  end

  def self.down(db)
    # Drop indexes first
    db.execute("DROP INDEX IF EXISTS idx_storage_backends_name")
    db.execute("DROP INDEX IF EXISTS idx_storage_backends_default")
    db.execute("DROP INDEX IF EXISTS idx_storage_backends_active")

    # Drop table
    db.execute("DROP TABLE IF EXISTS storage_backends")

    puts "Dropped storage_backends table and indexes"
  end
end