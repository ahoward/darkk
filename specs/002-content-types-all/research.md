# Research: Multi-Format Content Storage

## Content Type Detection

**Decision**: Use Ruby's MIMETypes gem + HTTP Content-Type headers + file extension fallback
**Rationale**:
- Ruby MIMETypes provides comprehensive MIME type database
- HTTP headers are primary source but can be missing/incorrect
- File extension provides backup detection method
- Built-in Ruby support reduces dependencies

**Alternatives considered**:
- Unix `file` command: External dependency, slower
- Manual MIME detection: Incomplete coverage, maintenance burden

## Binary Content Handling

**Decision**: Stream processing with chunked reads to avoid memory overflow
**Rationale**:
- Large files (videos, PDFs) can exceed available memory
- Streaming allows processing files larger than RAM
- Parallel gem supports concurrent streaming operations
- Maintains data integrity through checksums

**Alternatives considered**:
- Load entire file to memory: Memory limitations for large files
- Temporary files: Disk I/O overhead, cleanup complexity

## Storage Interface Design

**Decision**: Pluggable storage abstraction with S3-compatible API as primary
**Rationale**:
- Constitution requires S3 support via aws-sdk-s3
- Interface abstraction allows filesystem fallback for development
- S3-compatible pattern supports multiple cloud providers
- Enables testing with local storage backends

**Alternatives considered**:
- Direct S3 coupling: Less flexible, harder testing
- Filesystem only: Doesn't meet scaling requirements

## Content Integrity Validation

**Decision**: SHA-256 checksums stored with metadata, verified on retrieval
**Rationale**:
- SHA-256 provides strong collision resistance
- Checksums detect corruption during storage/retrieval
- Standard Ruby Digest library support
- Reasonable performance for integrity checking

**Alternatives considered**:
- MD5: Cryptographically weak, collision vulnerabilities
- No validation: Risk of silent data corruption

## Database Schema Extensions

**Decision**: Extend existing ScrapedContent model with binary content support
**Rationale**:
- Leverages existing SQLite/Turso infrastructure
- Constitutional requirement for minimal dependencies
- Single table approach reduces complexity
- Supports existing scraping workflow

**Alternatives considered**:
- Separate content types table: Additional complexity, joins required
- NoSQL metadata: Against constitutional SQL requirement

## Parallel Processing Strategy

**Decision**: Content type detection and storage operations parallelized per URL
**Rationale**:
- Constitution mandates parallel gem usage for performance
- Independent content items can be processed concurrently
- Tor latency benefits from parallel connections
- Auto-tuning handles optimal thread count

**Alternatives considered**:
- Sequential processing: Poor performance with Tor latency
- File-level parallelization: Complex coordination, limited benefit

## Error Handling Approach

**Decision**: Retry with exponential backoff, graceful degradation for content type detection
**Rationale**:
- Tor connections can be unstable, retries improve reliability
- Unknown content types should not block scraping entirely
- JSONL error reporting maintains observability requirements
- Preserves partial results when possible

**Alternatives considered**:
- Fail fast: Poor user experience with Tor instability
- Infinite retries: Resource exhaustion risk

## Technology Integration Points

**Ruby Gems Required**:
- `aws-sdk-s3`: S3-compatible blob storage (constitutional requirement)
- `mimemagic` or `mini_mime`: Content type detection
- `parallel`: Concurrent processing (constitutional requirement)
- `digest`: Checksum generation (built-in)

**Storage Backend Interface**:
```ruby
module Darkk::Storage
  def store(content, metadata)
  def retrieve(storage_key)
  def exists?(storage_key)
  def delete(storage_key)
end
```

**Content Processing Pipeline**:
1. Download content via existing Tor client
2. Detect content type (MIME headers → extension → magic bytes)
3. Generate storage key and checksum
4. Stream content to blob storage
5. Store metadata in SQLite with storage reference
6. Verify integrity on completion