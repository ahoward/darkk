# Quickstart: Multi-Format Content Storage

## Prerequisites
- Ruby 3.2+
- SQLite3 with Turso bindings
- AWS credentials or S3-compatible storage
- Tor running on localhost:9050

## Installation
```bash
# From repository root
bundle install
bundle exec rspec  # Verify existing tests pass
```

## Basic Usage

### Store Various Content Types
```bash
# Store an HTML page
./bin/darkk content-storage store --url "https://example.com" --format json

# Store a PDF document
./bin/darkk content-storage store --url "https://example.com/document.pdf" --format json

# Store an image
./bin/darkk content-storage store --url "https://example.com/image.jpg" --format json

# Store a video file
./bin/darkk content-storage store --url "https://example.com/video.mp4" --format json
```

### Retrieve Stored Content
```bash
# List all stored content
./bin/darkk content-storage list --format json

# Get content metadata by ID
./bin/darkk content-storage retrieve --id 123 --format json

# Get content by original URL
./bin/darkk content-storage retrieve --url "https://example.com" --format json

# Retrieve with actual content data
./bin/darkk content-storage retrieve --id 123 --include-content --format json
```

### Filter and Search
```bash
# List only images
./bin/darkk content-storage list --content-type "image/*" --format json

# List only PDFs
./bin/darkk content-storage list --content-type "application/pdf" --format json

# List recent content (last 24 hours)
./bin/darkk content-storage list --since "2025-09-22T00:00:00Z" --format json
```

### Verify Content Integrity
```bash
# Verify specific content
./bin/darkk content-storage verify --id 123 --format json

# Verify all stored content
./bin/darkk content-storage verify --all --format json
```

## Configuration

### Storage Backend Setup
```bash
# Configure S3 backend (default)
export AWS_ACCESS_KEY_ID="your-access-key"
export AWS_SECRET_ACCESS_KEY="your-secret-key"
export AWS_REGION="us-east-1"
export DARKK_S3_BUCKET="your-bucket-name"

# Or use filesystem backend for development
export DARKK_STORAGE_BACKEND="filesystem"
export DARKK_STORAGE_PATH="/tmp/darkk-content"
```

### Database Configuration
```bash
# Default: ~/.darkk/darkk.db
export DARKK_DATABASE_URL="file:///path/to/your/database.db"

# Or Turso for production
export DARKK_DATABASE_URL="libsql://your-database.turso.io"
export DARKK_DATABASE_TOKEN="your-turso-token"
```

## Testing Your Setup

### 1. Store Mixed Content Page
```bash
# This should store HTML + embedded images/CSS/JS
./bin/darkk content-storage store --url "https://httpbin.org/html" --format json
```

Expected output:
```json
{
  "status": "success",
  "data": {
    "id": 1,
    "url": "https://httpbin.org/html",
    "content_type": "text/html",
    "file_size": 3741,
    "checksum": "sha256:abc123...",
    "scraped_at": "2025-09-23T10:30:00Z",
    "relationships": []
  },
  "errors": []
}
```

### 2. Store Binary Content
```bash
# Store a small image
./bin/darkk content-storage store --url "https://httpbin.org/image/png" --format json
```

Expected output:
```json
{
  "status": "success",
  "data": {
    "id": 2,
    "url": "https://httpbin.org/image/png",
    "content_type": "image/png",
    "file_size": 8090,
    "checksum": "sha256:def456...",
    "storage_key": "content/2025/09/23/def456...png",
    "scraped_at": "2025-09-23T10:31:00Z",
    "relationships": []
  },
  "errors": []
}
```

### 3. Verify Content Integrity
```bash
./bin/darkk content-storage verify --id 2 --format json
```

Expected output:
```json
{
  "status": "success",
  "data": {
    "total_checked": 1,
    "valid_count": 1,
    "invalid_count": 0,
    "invalid_items": []
  },
  "errors": []
}
```

### 4. List and Filter Content
```bash
./bin/darkk content-storage list --content-type "image/*" --format json
```

Expected output:
```json
{
  "status": "success",
  "data": [
    {
      "id": 2,
      "url": "https://httpbin.org/image/png",
      "content_type": "image/png",
      "file_size": 8090,
      "scraped_at": "2025-09-23T10:31:00Z"
    }
  ],
  "errors": []
}
```

## Ruby Library Usage

### In Ruby Code
```ruby
require 'darkk/content_storage'

# Store content
result = Darkk::ContentStorage.store(
  url: 'https://example.com/document.pdf',
  storage_backend: 's3'
)

# Retrieve content
content = Darkk::ContentStorage.retrieve(id: result[:data][:id])

# List content
list = Darkk::ContentStorage.list(
  content_type: 'application/pdf',
  limit: 50
)

# Verify integrity
verification = Darkk::ContentStorage.verify(id: content[:data][:id])
```

## Troubleshooting

### Common Issues

**Storage Key Missing**: Content stored in database but not blob storage
```bash
./bin/darkk content-storage verify --all --format json
# Look for invalid_items with storage errors
```

**Checksum Mismatch**: Content corrupted in storage
```bash
# Re-download the content
./bin/darkk content-storage store --url "original-url" --force-refresh
```

**Unknown Content Type**: Content type detection failed
```bash
# Force content type
./bin/darkk content-storage store --url "https://example.com/file" --force-type "application/pdf"
```

**Storage Backend Unavailable**: S3/filesystem not accessible
```bash
# Check configuration
export DARKK_DEBUG=true
./bin/darkk content-storage store --url "test-url"
# Check stderr for detailed error messages
```

### Debug Mode
```bash
export DARKK_DEBUG=true
export DARKK_LOG_LEVEL="debug"
./bin/darkk content-storage store --url "https://example.com" 2>debug.log
```

This will output detailed JSONL logs to stderr showing content detection, storage operations, and any errors.