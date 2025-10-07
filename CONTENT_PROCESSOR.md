# Darkk Content Processor

A streaming content processor that handles binary content efficiently with chunked reads, checksum calculation, and progress monitoring.

## Features

- **Memory Efficient Streaming**: Processes large files without loading them entirely into memory
- **Chunked Processing**: Configurable chunk sizes for optimal performance
- **Real-time Checksums**: Calculates MD5, SHA1, SHA256, or SHA512 checksums during streaming
- **Progress Monitoring**: Optional callbacks for tracking processing progress
- **Parallel Processing**: Uses `parallel` gem for concurrent stream processing
- **Multiple Encodings**: Supports identity, gzip, and deflate encoding types
- **Error Handling**: Graceful error recovery with detailed error reporting

## Constitutional Compliance

- ✅ **Library-first**: Self-contained, independently testable module
- ✅ **CLI Interface**: Full command-line interface with JSON/human-readable output
- ✅ **Test-driven**: Comprehensive unit and integration tests
- ✅ **Memory Efficient**: Streaming design prevents memory overflow
- ✅ **Parallel Processing**: Auto-tuned worker count for maximum performance

## Usage

### Library Usage

```ruby
require 'darkk/content_processor'

# Process a single stream
result = Darkk::ContentProcessor.process_stream(
  input: 'large_file.dat',
  output: 'processed.dat',
  encoding: 'identity',
  checksum_algorithm: :sha256,
  progress_callback: ->(progress) { puts "#{progress[:bytes_processed]} bytes" }
)

# Process multiple streams in parallel
configs = [
  { input: 'file1.txt', output: 'out1.txt' },
  { input: 'file2.txt', output: 'out2.txt' }
]

result = Darkk::ContentProcessor.process_parallel(configs)

# Calculate/verify checksums
checksum = Darkk::ContentProcessor.calculate_checksum('file.txt', algorithm: :sha256)
is_valid = Darkk::ContentProcessor.verify_checksum('file.txt', expected_checksum, algorithm: :sha256)
```

### CLI Usage

```bash
# Process a single file with progress
./bin/darkk-content-processor process -i input.dat -o output.dat --progress

# Calculate checksum
./bin/darkk-content-processor checksum -i file.txt -a sha256

# Verify file integrity
./bin/darkk-content-processor verify -i file.txt --expected-checksum abc123...

# Parallel processing from config
./bin/darkk-content-processor parallel --config streams.json --progress

# Parallel processing from stdin (JSONL)
echo '[{"input":"file1.txt","output":"out1.txt"}]' | ./bin/darkk-content-processor parallel
```

## Configuration

### Chunk Sizes
- Default: 64KB chunks for optimal memory/performance balance
- Configurable via `chunk_size` parameter

### Parallel Workers
- Auto-detects CPU core count by default
- Configurable via `parallel_workers` parameter

### Supported Encodings
- `identity`: Pass-through (no encoding)
- `gzip`: Gzip compression
- `deflate`: Deflate compression

### Checksum Algorithms
- `md5`: MD5 hash
- `sha1`: SHA-1 hash
- `sha256`: SHA-256 hash (default)
- `sha512`: SHA-512 hash

## Testing

```bash
# Run unit tests
bundle exec rspec spec/unit/darkk/content_processor_spec.rb

# Run integration tests
bundle exec rspec spec/integration/darkk/content_processor_integration_spec.rb

# Run demo
ruby demo_content_processor.rb
```

## File Locations

- **Library**: `/home/drawohara/gh/ahoward/darkk/lib/darkk/content_processor.rb`
- **CLI**: `/home/drawohara/gh/ahoward/darkk/bin/darkk-content-processor`
- **Unit Tests**: `/home/drawohara/gh/ahoward/darkk/spec/unit/darkk/content_processor_spec.rb`
- **Integration Tests**: `/home/drawohara/gh/ahoward/darkk/spec/integration/darkk/content_processor_integration_spec.rb`
- **Demo Script**: `/home/drawohara/gh/ahoward/darkk/demo_content_processor.rb`