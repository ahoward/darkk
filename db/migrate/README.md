# Database Migrations

This directory contains database migrations for the Darkk content storage system.

## Migration Files

### 001_add_content_storage_fields.rb
Extends the existing `scraped_contents` table with new fields for multi-format content storage:
- `storage_key`: Reference to blob storage for binary content
- `checksum`: SHA-256 hash for integrity verification
- `file_size`: Content size in bytes
- `original_headers`: HTTP response headers as JSON
- `content_encoding`: Content encoding (e.g., 'gzip', 'identity')
- `content_data`: Nullable text field for HTML/text content

### 002_create_content_relationships.rb
Creates the `content_relationships` table to track relationships between parent content and embedded resources:
- Links parent content to child resources (images, stylesheets, scripts, etc.)
- Tracks relationship type and reference context
- Includes foreign key constraints and performance indexes

### 003_create_storage_backends.rb
Creates the `storage_backends` table to define available storage backends:
- Supports multiple storage backends (S3, filesystem, Google Cloud Storage, etc.)
- JSON configuration per backend
- Default and active flags for backend management
- Includes default S3 and filesystem backends

## Running Migrations

### Automatic Migration
Migrations run automatically when the Storage class is initialized for the first time.

### Manual Migration Management
Use the CLI commands to manage migrations manually:

```bash
# Run all pending migrations
./bin/darkk migrate run

# Check migration status
./bin/darkk migrate status

# Rollback the last migration (SQLite limitations apply)
./bin/darkk migrate rollback
```

## Migration Status

Check which migrations have been applied:
```bash
./bin/darkk migrate status
```

Output example:
```
Migration Status:
==================
✓ UP    001  add_content_storage_fields
✓ UP    002  create_content_relationships
✓ UP    003  create_storage_backends
```

## SQLite Limitations

**Important**: SQLite has limited ALTER TABLE support:
- Cannot drop columns (rollback operations are limited)
- Cannot modify column types directly
- Rollback operations are primarily for documentation

For production use, always backup your database before running migrations.

## Schema After Migrations

After all migrations are applied, the database will have:

### Extended scraped_contents table:
- All original fields (id, url, content_hash, status, etc.)
- New storage fields (storage_key, checksum, file_size, etc.)
- Proper indexes for performance

### New content_relationships table:
- Tracks embedded resources and their relationships
- Foreign key constraints to scraped_contents
- Composite unique constraints to prevent duplicates

### New storage_backends table:
- Configuration for different storage systems
- Default S3 and filesystem backends pre-configured
- Extensible JSON configuration per backend

## Usage in Code

After migrations, the enhanced storage system supports:

```ruby
# Store content with new fields
content = ScrapedContent.new(
  url: url,
  content_data: html_content,    # For text content
  storage_key: nil,              # For binary content stored in blobs
  checksum: calculated_hash,
  file_size: content.length,
  original_headers: headers.to_json,
  content_encoding: 'gzip'
)

# Create content relationships
relationship = ContentRelationship.new(
  parent_content_id: parent.id,
  child_content_id: image.id,
  relationship_type: 'image',
  reference_context: '<img src="...">'
)
```

## Migration File Format

Each migration file follows this structure:

```ruby
class MigrationName
  def self.up(db)
    # SQL statements to apply the migration
    db.execute("CREATE TABLE ...")
  end

  def self.down(db)
    # SQL statements to rollback the migration (limited in SQLite)
    db.execute("DROP TABLE ...")
  end
end
```

The migration runner automatically tracks applied migrations in the `schema_migrations` table.