# Darkk Development Guidelines

Auto-generated from all feature plans. Last updated: 2025-01-24

## Active Technologies
- Ruby 3.2+ (001-base-system)
- SQLite3 with WAL mode (001-base-system)
- Tor SOCKS5 proxy integration (001-base-system)
- Multi-format content storage with blob backends (002-content-types-all)
- AWS S3 integration for binary content (002-content-types-all)
- Onion URL search with provider abstraction (003-add-a-search)
- Encrypted dotenv support with AES-256-CBC (004-support-loading-of)

## Project Structure
```
lib/
 darkk/
    version.rb
    tor_client.rb
    scraper.rb
    parser.rb
    storage.rb
    content_storage.rb
    content_processor.rb
    content_type_detector.rb
    integrity_validator.rb
    migration_runner.rb
    configuration.rb
    env_encryption.rb
    models/
        scraped_content.rb
        content_relationship.rb
        storage_backend.rb
        session.rb
        tor_circuit.rb
        scrape_target.rb
    storage/
        base.rb
        errors.rb
        factory.rb
        s3_backend.rb
        filesystem_backend.rb
 darkk.rb
 darkk/cli.rb

bin/
 darkk

spec/
 contract/
   cli_interface_spec.rb
   content_storage/
     test_cli_store.rb
     test_cli_retrieve.rb
     test_cli_list.rb
     test_cli_verify.rb
   storage/
     test_s3_backend.rb
     test_filesystem_backend.rb
 integration/
   single_url_scraping_spec.rb
   content_storage/
     test_content_detection.rb
     test_binary_storage.rb
     test_storage_backends.rb
     test_html_storage.rb
     test_integrity_verification.rb
   darkk/
     content_processor_integration_spec.rb
 unit/
   darkk/
     content_processor_spec.rb
     storage/
       factory_spec.rb
 spec_helper.rb

config/
 darkk.yml.example

db/
 migrate/
   001_add_content_storage_fields.rb
   002_create_content_relationships.rb
   003_create_storage_backends.rb
```

## Commands
```bash
# Development
bundle install              # Install dependencies
bundle exec rspec          # Run tests
bundle exec darkk          # Run CLI in development

# Scraping (Original)
darkk scrape <url>                    # Scrape single URL
darkk scrape --file urls.txt         # Scrape URLs from file
darkk scrape --file urls.txt --concurrent 5 --verbose

# Content Storage (Full Implementation)
darkk store <url>                     # Store single URL with ContentStorage
darkk store --file urls.txt          # Store URLs from file
darkk store <url> --storage-backend s3       # Use specific backend
darkk store <url> --format json      # JSON output format

# Content Retrieval
darkk retrieve --id 123              # Retrieve by ID
darkk retrieve --url "https://example.com"   # Retrieve by URL
darkk retrieve --id 123 --include-content    # Include content data
darkk retrieve --id 123 --include-relationships  # Include relationships
darkk retrieve --id 123 --format json        # JSON format
darkk retrieve --id 123 --output file.json   # Save to file

# Content Verification
darkk content-storage verify --all           # Verify all content integrity
darkk content-storage verify --id 123        # Verify specific content
darkk content-storage verify --all --format json  # JSON output

# Content Listing (Enhanced)
darkk list                            # Show all content
darkk list --status success           # Filter by status
darkk list --type html                # Filter by content type
darkk list --has-errors               # Show content with errors
darkk list --min-size 1024            # Content larger than 1KB
darkk list --sort size --order desc   # Sort by size, largest first
darkk list --format json --limit 10   # JSON format, 10 results
darkk list --from-date 2024-01-01     # Content since date
darkk list --has-title --no-errors    # With titles, no errors

# Database Management
darkk migrate run                     # Run pending migrations
darkk migrate status                  # Show migration status
darkk migrate rollback                # Rollback last migration
sqlite3 ~/.darkk/darkk.db             # Access database directly

# System Operations
darkk config                          # Show configuration status
darkk demo                            # Interactive demo with safe URLs
darkk demo --all                      # Auto demo all sites

# Testing
rspec spec/contract        # Run contract tests first
rspec spec/integration     # Then integration tests
rspec spec/unit           # Finally unit tests
```

## Code Style
Ruby: Follow standard Ruby conventions
- 2 spaces indentation
- Snake_case for methods and variables
- CamelCase for classes and modules
- Use RuboCop for linting

## Testing Approach
1. RED-GREEN-Refactor strictly enforced
2. Test order: Contract → Integration → Unit
3. Use real Tor connections in integration tests
4. VCR for recording/replaying HTTP interactions

### Test Coverage by Component
- **Contract Tests**: CLI interface validation, storage backend contracts
- **Integration Tests**: End-to-end content storage workflows, backend integration
- **Unit Tests**: Individual component testing (ContentProcessor, Factory, etc.)

### Content Storage Test Suite
- Storage backend functionality (S3, filesystem)
- Content type detection and processing
- Relationship extraction accuracy
- Integrity verification systems
- CLI command interfaces
- Error handling and recovery scenarios

## Key Dependencies
```ruby
# Gemfile
gem 'socksify'        # Tor SOCKS5 proxy support
gem 'nokogiri'        # HTML parsing
gem 'concurrent-ruby' # Thread pool management
gem 'sqlite3'         # Database
gem 'rspec'           # Testing framework
gem 'vcr'            # HTTP recording for tests
gem 'aws-sdk-s3'      # S3 blob storage
gem 'parallel'        # Concurrent processing
gem 'mini_mime'       # Content type detection
```

## Configuration
Default config location: `~/.darkk/config.yml`

### Full Configuration Example
```yaml
# Network Configuration
tor:
  host: 127.0.0.1
  port: 9050
  timeout: 30

# Scraping Settings
scraping:
  concurrent_connections: 5
  retry_attempts: 3
  delay_between_requests: 2
  timeout: 30

# Database and Legacy Storage
storage:
  database_path: ~/.darkk/darkk.db
  content_path: ~/.darkk/content
  compress_content: true

# Content Storage Backends (New Implementation)
content_storage:
  primary_backend: s3          # or filesystem
  fallback_backend: filesystem # optional fallback

  # S3 Backend Configuration
  s3:
    bucket: darkk-content-bucket
    region: us-east-1
    access_key_id: YOUR_ACCESS_KEY     # or use AWS credentials
    secret_access_key: YOUR_SECRET_KEY # or use AWS credentials
    encryption: AES256                 # optional

  # Filesystem Backend Configuration
  filesystem:
    base_path: ~/.darkk/content
    create_subdirectories: true
    permissions: 0644

# Content Processing
content_processing:
  detect_mime_types: true
  extract_relationships: true
  verify_integrity: true
  parallel_processing: true
  max_content_size: 104857600  # 100MB limit

# Logging
logging:
  level: info
  file: ~/.darkk/darkk.log
```

### Minimal Configuration for Development
```yaml
tor:
  host: 127.0.0.1
  port: 9050

content_storage:
  primary_backend: filesystem
  filesystem:
    base_path: ~/.darkk/content
```

### Production Configuration with S3
```yaml
tor:
  host: 127.0.0.1
  port: 9050

content_storage:
  primary_backend: s3
  fallback_backend: filesystem
  s3:
    bucket: production-darkk-content
    region: us-east-1
    encryption: AES256
  filesystem:
    base_path: /opt/darkk/content
```

## Content Storage Workflow

### Architecture Overview
The content storage system provides a comprehensive solution for storing, retrieving, and managing scraped content:

1. **Content Detection**: Automatic MIME type detection using `mini_mime` gem
2. **Content Processing**: Intelligent processing based on content type (HTML parsing, binary handling)
3. **Backend Abstraction**: Pluggable storage backends (S3, filesystem) with factory pattern
4. **Relationship Extraction**: Automatic detection of content relationships (images, stylesheets, etc.)
5. **Integrity Verification**: Content validation and checksum verification
6. **Database Integration**: Metadata storage in SQLite with blob content in backends

### Storage Flow
```
URL → TorClient.fetch() → ContentTypeDetector → ContentProcessor →
    Storage Backend → Database Metadata → ScrapedContent Record

Parallel: ContentProcessor → RelationshipExtractor → ContentRelationship Records
```

### Key Components

#### ContentStorage Service
- Main orchestration service for all content operations
- Handles store, retrieve, list, and verify operations
- Coordinates between database storage and blob backends

#### Storage Backends
- **S3Backend**: AWS S3 integration with encryption support
- **FilesystemBackend**: Local filesystem storage with directory organization
- **Base**: Abstract base class defining storage interface
- **Factory**: Dynamic backend instantiation based on configuration

#### Content Processing
- **ContentProcessor**: Main processing orchestrator
- **ContentTypeDetector**: MIME type detection and classification
- **IntegrityValidator**: Content validation and checksum verification

#### Database Schema
- **scraped_content**: Core content metadata table (enhanced with storage fields)
- **content_relationships**: Content relationship tracking
- **storage_backends**: Backend configuration and status

### Content Types Supported
- **HTML**: Full parsing with title, meta description, relationships extraction
- **Images**: JPEG, PNG, GIF, WebP with size detection
- **Documents**: PDF with basic metadata extraction
- **JSON/XML**: Structured data with validation
- **Binary**: Generic binary content handling
- **Text**: Plain text with encoding detection

### Backend Features

#### S3 Backend
- Multi-region support
- Server-side encryption (AES256)
- Automatic bucket creation
- Presigned URL generation for large content
- Error handling with retry logic

#### Filesystem Backend
- Hierarchical directory structure
- Configurable permissions
- Atomic write operations
- Content deduplication support
- Space monitoring and cleanup

### Content Verification
- Checksum validation (SHA-256)
- Backend connectivity testing
- Content integrity verification
- Automatic recovery suggestions
- Batch verification support

## Recent Changes
- **003-add-a-search**: 📋 PLANNING - Onion URL search functionality with provider abstraction
- **002-content-types-all**: ✅ COMPLETED - Multi-format content storage with blob backend abstraction
  - Full content storage service implementation
  - S3 and filesystem backend support
  - Content type detection and processing
  - Relationship extraction system
  - Integrity verification system
  - Comprehensive CLI interface
  - Complete test coverage (contract, integration, unit)
  - Database migrations for content storage fields
- **001-base-system**: Initial architecture, data model, and Ruby/Tor integration design

<!-- MANUAL ADDITIONS START -->
<!-- Add any manual notes or overrides here - they will be preserved -->
<!-- MANUAL ADDITIONS END -->