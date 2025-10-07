# Data Model: Multi-Format Content Storage

## Entity Definitions

### ScrapedContent (Extended)
*Extends existing model to support all content types*

**Fields**:
- `id`: Integer (Primary Key)
- `url`: String (Original URL)
- `content_type`: String (MIME type, e.g., 'text/html', 'image/jpeg', 'application/pdf')
- `content_data`: Text (HTML content only, NULL for binary content)
- `storage_key`: String (Blob storage reference for binary content)
- `checksum`: String (SHA-256 hash for integrity verification)
- `file_size`: Integer (Content size in bytes)
- `original_headers`: JSON (HTTP response headers)
- `scraped_at`: DateTime (Extraction timestamp)
- `content_encoding`: String (e.g., 'gzip', 'identity')

**Relationships**:
- `has_many :content_relationships` (for embedded resources)

**Validation Rules**:
- URL must be valid URI format
- Content type must be valid MIME type
- Either content_data OR storage_key must be present (not both)
- Checksum required when storage_key present
- File size must be positive integer

**State Transitions**:
- `pending` → Content detected, not yet downloaded
- `downloading` → Transfer in progress
- `stored` → Successfully saved with verified checksum
- `failed` → Download or storage error

### ContentRelationship
*Tracks relationships between parent content and embedded resources*

**Fields**:
- `id`: Integer (Primary Key)
- `parent_content_id`: Integer (Foreign Key to ScrapedContent)
- `child_content_id`: Integer (Foreign Key to ScrapedContent)
- `relationship_type`: String (e.g., 'image', 'stylesheet', 'script', 'video')
- `reference_context`: String (HTML tag or CSS context where referenced)
- `created_at`: DateTime

**Relationships**:
- `belongs_to :parent_content, class_name: 'ScrapedContent'`
- `belongs_to :child_content, class_name: 'ScrapedContent'`

**Validation Rules**:
- Parent and child must be different content items
- Relationship type must be from predefined list
- No circular relationships allowed

### StorageBackend (Configuration)
*Defines available storage backends*

**Fields**:
- `id`: Integer (Primary Key)
- `name`: String (e.g., 's3', 'filesystem', 'gcs')
- `config`: JSON (Backend-specific configuration)
- `is_default`: Boolean (Default backend flag)
- `is_active`: Boolean (Availability status)

**Validation Rules**:
- Only one default backend allowed
- Name must be unique
- Config must be valid JSON

## Schema Extensions

### Migration: Add Content Storage Fields
```sql
ALTER TABLE scraped_contents ADD COLUMN storage_key VARCHAR(255);
ALTER TABLE scraped_contents ADD COLUMN checksum VARCHAR(64);
ALTER TABLE scraped_contents ADD COLUMN file_size INTEGER;
ALTER TABLE scraped_contents ADD COLUMN original_headers TEXT;
ALTER TABLE scraped_contents ADD COLUMN content_encoding VARCHAR(50);

-- Make content_data nullable for binary content
ALTER TABLE scraped_contents ALTER COLUMN content_data DROP NOT NULL;

-- Add indexes for performance
CREATE INDEX idx_scraped_contents_storage_key ON scraped_contents(storage_key);
CREATE INDEX idx_scraped_contents_content_type ON scraped_contents(content_type);
CREATE INDEX idx_scraped_contents_checksum ON scraped_contents(checksum);
```

### Migration: Create Content Relationships
```sql
CREATE TABLE content_relationships (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  parent_content_id INTEGER NOT NULL,
  child_content_id INTEGER NOT NULL,
  relationship_type VARCHAR(50) NOT NULL,
  reference_context TEXT,
  created_at DATETIME NOT NULL,
  FOREIGN KEY (parent_content_id) REFERENCES scraped_contents(id),
  FOREIGN KEY (child_content_id) REFERENCES scraped_contents(id),
  UNIQUE(parent_content_id, child_content_id, relationship_type)
);

CREATE INDEX idx_content_relationships_parent ON content_relationships(parent_content_id);
CREATE INDEX idx_content_relationships_child ON content_relationships(child_content_id);
```

### Migration: Create Storage Backends
```sql
CREATE TABLE storage_backends (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name VARCHAR(50) NOT NULL UNIQUE,
  config TEXT NOT NULL,
  is_default BOOLEAN DEFAULT FALSE,
  is_active BOOLEAN DEFAULT TRUE,
  created_at DATETIME NOT NULL,
  updated_at DATETIME NOT NULL
);

-- Default S3 backend
INSERT INTO storage_backends (name, config, is_default, is_active, created_at, updated_at)
VALUES ('s3', '{}', TRUE, TRUE, datetime('now'), datetime('now'));
```

## Content Type Mapping

### Primary Content Categories
- **Text**: text/html, text/plain, text/css, text/javascript
- **Images**: image/jpeg, image/png, image/gif, image/webp, image/svg+xml
- **Documents**: application/pdf, application/msword, application/vnd.openxmlformats-officedocument
- **Media**: video/mp4, video/webm, audio/mpeg, audio/wav
- **Archives**: application/zip, application/gzip, application/x-tar
- **Data**: application/json, application/xml, text/csv

### Storage Decision Logic
```ruby
def storage_strategy(content_type)
  case content_type
  when /^text\/(html|plain|css|javascript)$/
    :database  # Store in content_data field
  when /^(image|video|audio|application)\//
    :blob      # Store in blob storage with storage_key
  else
    :blob      # Default to blob storage for unknown types
  end
end
```

## Integrity Constraints

### Business Rules
1. **Content Consistency**: If storage_key exists, content_data must be NULL
2. **Integrity Verification**: Checksum must match stored content
3. **Relationship Validity**: Child content must exist before creating relationship
4. **Storage Backend**: At least one active storage backend required
5. **Size Limits**: Content size must not exceed configured limits

### Referential Integrity
- Content relationships cascade delete when parent content removed
- Storage backend changes require content migration plan
- Orphaned storage keys trigger cleanup jobs

## Performance Considerations

### Indexing Strategy
- Primary lookups: URL, content_type, storage_key
- Relationship queries: parent_content_id, child_content_id
- Integrity checks: checksum for duplicate detection

### Partitioning (Future)
- Consider partitioning by content_type for large datasets
- Time-based partitioning by scraped_at for archival

### Caching Strategy
- Content metadata cached in memory for active scraping sessions
- Storage backend configuration cached to avoid repeated DB queries