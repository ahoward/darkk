# Darkk Integrity Validator Specification

## Overview

The `Darkk::IntegrityValidator` provides comprehensive content integrity validation using SHA-256 checksums. It detects corruption, tracks corruption events, and provides recovery strategies for the Darkk web scraping system.

## Key Features

### ✓ SHA-256 Checksum Generation
- Generates consistent SHA-256 checksums for string content and files
- Supports both in-memory content and file-based content
- 64-character hexadecimal output format

### ✓ Content Validation During Storage
- Validates content integrity before storage operations
- Compares expected vs actual checksums
- Returns detailed validation results with status and messages

### ✓ Content Validation During Retrieval
- Validates integrity when retrieving stored content
- Supports both database-stored and blob-stored content
- Automatically detects storage strategy based on content type

### ✓ Corruption Detection
- Real-time detection of checksum mismatches
- Identification of missing content files
- Detailed reporting of corruption events

### ✓ Batch Verification Operations
- Efficient validation of multiple content items
- Progress tracking for large batch operations
- Comprehensive reporting with corruption statistics

### ✓ Corruption History Tracking
- Records all corruption events with timestamps
- Tracks corruption types and affected content
- Maintains recovery attempt history

### ✓ Recovery Strategies
- Automatic suggestion of appropriate recovery strategies
- Support for redownload, backup restore, quarantine, and marking as corrupted
- Recovery success rate tracking

## Architecture

### Core Classes

#### `IntegrityValidator`
Main service class providing all validation functionality.

```ruby
validator = Darkk::IntegrityValidator.new(storage: storage_instance)
```

#### `ValidationResult`
Encapsulates validation results with status, checksums, and messages.

```ruby
result = validator.validate_for_storage(content, expected_checksum)
puts result.status    # 'valid', 'corrupted', 'missing', 'checksum_mismatch'
puts result.valid?    # boolean
puts result.message   # descriptive message
```

#### `CorruptionEvent`
Records corruption incidents with metadata for tracking and analysis.

```ruby
event = CorruptionEvent.new(
  content_id: 123,
  content_url: "https://example.com",
  corruption_type: "checksum_mismatch",
  expected_checksum: "abc123...",
  actual_checksum: "def456..."
)
```

#### `BatchValidationReport`
Comprehensive reporting for batch validation operations.

```ruby
report = validator.batch_validate(content_items)
puts report.corruption_rate    # percentage
puts report.valid_count       # number of valid items
puts report.corrupted_count   # number of corrupted items
```

## Integration with Existing Darkk Components

### ScrapedContent Model Integration

The validator leverages existing fields in the `ScrapedContent` model:

- `checksum`: SHA-256 checksum for integrity validation
- `content_data`: Database-stored content for validation
- `content_path`: File path for blob content validation
- `storage_key`: Identifies blob storage location
- `content_type`: Determines storage strategy (database vs blob)

### Storage System Integration

Works with both storage strategies:

1. **Database Storage** (`TEXT_CONTENT_TYPES`):
   - HTML, CSS, JavaScript, JSON, XML, CSV
   - Content stored in `content_data` field
   - Validated directly from database

2. **Blob Storage** (binary and large files):
   - Images, videos, audio, documents
   - Content stored as files referenced by `content_path`
   - Validated by reading file content

## Usage Examples

### Basic Checksum Generation

```ruby
validator = Darkk::IntegrityValidator.new
checksum = validator.generate_checksum("Hello, World!")
# Returns: "dffd6021bb2bd5b0af676290809ec3a53191dd81c7f70a4b28688a362182986f"
```

### Content Validation for Storage

```ruby
content = "Important web content"
expected_checksum = validator.generate_checksum(content)

result = validator.validate_for_storage(content, expected_checksum)
if result.valid?
  # Safe to store content
  scraped_content = ScrapedContent.new(
    content_data: content,
    checksum: result.actual_checksum,
    # ... other attributes
  )
end
```

### Content Validation for Retrieval

```ruby
scraped_content = storage.find_by_url("https://example.com")
result = validator.validate_for_retrieval(scraped_content)

case result.status
when 'valid'
  # Content is safe to use
  process_content(scraped_content.content_data)
when 'checksum_mismatch'
  # Content is corrupted
  strategy = validator.suggest_recovery_strategy(result)
  validator.attempt_recovery(scraped_content, strategy)
when 'missing'
  # Content file is missing
  # Re-download content
end
```

### Batch Validation

```ruby
content_items = storage.all_scraped_urls(limit: 1000)
report = validator.batch_validate(content_items,
                                  show_progress: true,
                                  concurrent_limit: 10)

puts "Validated #{report.total_validated} items"
puts "Corruption rate: #{report.corruption_rate}%"

# Handle corrupted items
report.corrupted_items.each do |result|
  content = storage.find_by_id(result.content_id)
  strategy = validator.suggest_recovery_strategy(result)
  validator.attempt_recovery(content, strategy)
end
```

### Corruption Monitoring

```ruby
# Get recent corruption events
recent_events = validator.corruption_history(limit: 10)

# Get comprehensive corruption report
report = validator.corruption_report
puts "Total corruption events: #{report[:total_events]}"
puts "Recovery success rate: #{report[:recovery_success_rate]}%"
```

## Recovery Strategies

### Available Strategies

1. **`redownload`**: Mark content for re-scraping
   - Used for: Missing content, broken downloads
   - Action: Sets status to 'pending', increments retry_count

2. **`restore_backup`**: Restore from backup storage
   - Used for: Corrupted content with available backups
   - Action: Placeholder for backup system integration

3. **`quarantine`**: Move corrupted files to quarantine
   - Used for: Severely corrupted blob files
   - Action: Moves file to quarantine directory

4. **`mark_corrupted`**: Mark as permanently corrupted
   - Used for: Unrecoverable corruption
   - Action: Sets status to 'failed' with corruption message

## Configuration and Customization

### Constructor Options

```ruby
# With existing storage instance
validator = IntegrityValidator.new(storage: storage_instance)

# With database path (creates storage automatically)
validator = IntegrityValidator.new(db_path: '/path/to/darkk.db')

# Standalone (no storage integration)
validator = IntegrityValidator.new
```

### Batch Validation Options

```ruby
options = {
  concurrent_limit: 5,    # Process 5 items at a time
  show_progress: true     # Display progress updates
}
report = validator.batch_validate(content_items, options)
```

## Error Handling

The validator gracefully handles various error conditions:

- **File access errors**: Returns corruption status for unreadable files
- **Invalid content types**: Raises `ArgumentError` for unsupported content
- **Database errors**: Captures and reports database connectivity issues
- **Memory constraints**: Uses streaming for large file checksum generation

## Performance Considerations

### Checksum Generation
- Uses streaming for large files (8KB chunks)
- Memory-efficient for both string and file content
- Consistent performance regardless of content size

### Batch Operations
- Configurable concurrency limits
- Progress tracking for long-running operations
- Memory management for large content sets

### Storage Integration
- Minimal overhead for database-stored content
- Efficient file access for blob-stored content
- Caching of corruption events in memory

## Testing and Validation

The implementation includes comprehensive test suites:

1. **Unit Tests**: Core functionality validation
2. **Integration Tests**: Storage system integration
3. **Corruption Simulation**: Realistic corruption scenarios
4. **Performance Tests**: Large-scale batch operations

### Test Files

- `test_integrity_validator.rb`: Comprehensive demonstration
- `test_simple_integrity.rb`: Core functionality testing
- `test_integration_example.rb`: Storage integration examples

## Future Enhancements

### Planned Features

1. **Database-backed corruption tracking**: Persistent corruption history
2. **Backup system integration**: Automated backup restoration
3. **Content repair capabilities**: Advanced corruption recovery
4. **Integrity monitoring dashboard**: Real-time corruption monitoring
5. **Configurable validation policies**: Custom validation rules
6. **Multi-algorithm support**: Additional checksum algorithms

### Integration Opportunities

1. **Automated validation workflows**: Integration with scraping pipeline
2. **Alert systems**: Notification of corruption events
3. **Metrics and monitoring**: Prometheus/Grafana integration
4. **Content lifecycle management**: Automated cleanup of corrupted content

## Conclusion

The Darkk Integrity Validator provides a robust foundation for content integrity management in the web scraping system. It offers comprehensive validation capabilities, detailed corruption tracking, and flexible recovery strategies while maintaining excellent performance and integration with existing Darkk components.

The implementation follows the research decisions for SHA-256 usage and provides a clean, extensible API for future enhancements. It successfully addresses all requirements specified in T025 while maintaining backward compatibility with the existing codebase.