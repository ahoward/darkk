# Library Contract: Darkk::Crawler

## Module Structure

### Main Interface
```ruby
module Darkk
  class Crawler
    # Class-level interface for stateless operation
    def self.crawl(seed_urls, options = {})
    def self.resume_session(session_id)
    def self.stop_session(session_id)
    def self.session_status(session_id)
    def self.list_sessions(filter = :all)
  end
end
```

## Method Contracts

### `Crawler.crawl(seed_urls, options = {})`

**Purpose**: Start new crawl session with specified URLs and configuration

**Parameters**:
- `seed_urls`: String or Array of valid URLs to start crawling
- `options`: Hash of configuration options

**Options Hash**:
```ruby
{
  max_depth: Integer,        # 1-10, default: 3
  max_breadth: Integer,      # 1-1000, default: 100
  max_urls: Integer,         # 1+, default: 1000
  max_duration: Integer,     # seconds, default: 3600
  workers: Integer,          # 1-20, default: 5
  delay: Float,             # seconds between requests, default: 2.0
  respect_robots: Boolean,   # default: false
  follow_external: Boolean,  # follow external domains, default: true
  include_patterns: Array,   # regex patterns to include
  exclude_patterns: Array,   # regex patterns to exclude
  store_content: Boolean,    # auto-store via ContentStorage, default: false
  storage_backend: Symbol,   # :s3 or :filesystem, default from config
  progress_callback: Proc,   # called with progress updates
  error_callback: Proc       # called with error details
}
```

**Returns**:
```ruby
{
  status: :success | :error,
  data: {
    session_id: Integer,
    started_at: Time,
    configuration: Hash,
    initial_queue_size: Integer
  },
  errors: Array
}
```

**Raises**:
- `ArgumentError`: Invalid URLs or option values
- `Darkk::TorConnectionError`: Cannot connect to Tor proxy
- `Darkk::StorageError`: Storage backend unavailable

**Example**:
```ruby
result = Darkk::Crawler.crawl(
  "https://example.onion/start",
  max_depth: 2,
  workers: 3,
  progress_callback: ->(data) { puts "Progress: #{data[:completed]}/#{data[:total]}" }
)

if result[:status] == :success
  session_id = result[:data][:session_id]
  puts "Crawl started with session ID: #{session_id}"
end
```

### `Crawler.resume_session(session_id)`

**Purpose**: Resume previously started crawl session

**Parameters**:
- `session_id`: Integer ID of existing session

**Returns**:
```ruby
{
  status: :success | :error | :not_found,
  data: {
    session_id: Integer,
    resumed_at: Time,
    queue_size: Integer,
    progress: Hash
  },
  errors: Array
}
```

**Raises**:
- `ArgumentError`: Invalid session ID
- `Darkk::SessionNotFoundError`: Session doesn't exist
- `Darkk::SessionStateError`: Session cannot be resumed

### `Crawler.stop_session(session_id)`

**Purpose**: Gracefully stop active crawl session

**Parameters**:
- `session_id`: Integer ID of active session

**Returns**:
```ruby
{
  status: :success | :error | :not_found,
  data: {
    session_id: Integer,
    stopped_at: Time,
    final_stats: Hash
  },
  errors: Array
}
```

### `Crawler.session_status(session_id)`

**Purpose**: Get current status of crawl session

**Parameters**:
- `session_id`: Integer ID of session

**Returns**:
```ruby
{
  status: :success | :not_found,
  data: {
    session_id: Integer,
    status: :active | :completed | :stopped | :error,
    started_at: Time,
    completed_at: Time | nil,
    progress: {
      urls_crawled: Integer,
      urls_discovered: Integer,
      urls_pending: Integer,
      current_depth: Integer,
      errors_count: Integer
    },
    configuration: Hash,
    recent_errors: Array
  }
}
```

### `Crawler.list_sessions(filter = :all)`

**Purpose**: List crawl sessions with optional filtering

**Parameters**:
- `filter`: Symbol (:all, :active, :completed, :recent)

**Returns**:
```ruby
{
  status: :success,
  data: [
    {
      session_id: Integer,
      status: Symbol,
      started_at: Time,
      urls_crawled: Integer,
      seed_urls: Array
    }
  ]
}
```

## Internal Library Structure

### Core Classes

#### `Darkk::Crawler::Session`
```ruby
class Session
  attr_reader :id, :configuration, :status, :progress

  def initialize(seed_urls, options = {})
  def start
  def stop
  def resume
  def update_progress(stats)
  def add_error(error)
end
```

#### `Darkk::Crawler::Worker`
```ruby
class Worker
  def initialize(session, worker_id)
  def process_url(crawl_target)
  def extract_links(content, source_url)
  def calculate_priority(url, context)
end
```

#### `Darkk::Crawler::Queue`
```ruby
class Queue
  def initialize(session)
  def add_urls(urls, parent_url, depth)
  def next_url
  def mark_completed(url, result)
  def mark_error(url, error)
  def empty?
  def size
end
```

#### `Darkk::Crawler::LinkExtractor`
```ruby
class LinkExtractor
  def initialize(configuration)
  def extract(html_content, base_url)
  def filter_links(urls)
  def calculate_priority(url, context)
end
```

## Error Handling

### Exception Hierarchy
```ruby
module Darkk
  class CrawlerError < StandardError; end
  class SessionNotFoundError < CrawlerError; end
  class SessionStateError < CrawlerError; end
  class InvalidConfigurationError < CrawlerError; end
  class WorkerError < CrawlerError; end
  class LinkExtractionError < CrawlerError; end
end
```

### Error Response Format
```ruby
{
  status: :error,
  data: nil,
  errors: [
    {
      type: :validation_error,
      message: "max_depth must be between 1 and 10",
      field: :max_depth,
      value: 15
    }
  ]
}
```

## Callback Interfaces

### Progress Callback
```ruby
progress_callback = lambda do |data|
  # Called every 10 seconds during active crawl
  puts "Session #{data[:session_id]}: #{data[:urls_completed]}/#{data[:urls_total]} complete"
  puts "Current depth: #{data[:current_depth]}, Errors: #{data[:errors_count]}"
end
```

### Error Callback
```ruby
error_callback = lambda do |error_data|
  # Called for each crawl error
  logger.warn "Crawl error: #{error_data[:url]} - #{error_data[:message]}"
  # error_data contains: url, error_type, message, retry_count, timestamp
end
```

## Thread Safety

- All public methods are thread-safe
- Internal state uses concurrent-ruby primitives
- Session data protected by mutexes
- Queue operations use thread-safe data structures

## Performance Characteristics

- **Initialization**: O(1) for session setup
- **URL Processing**: O(n) where n = number of URLs
- **Link Extraction**: O(m) where m = links per page
- **Priority Calculation**: O(1) per URL
- **Memory Usage**: ~100MB baseline + ~1KB per queued URL
- **Concurrent Workers**: Scales linearly up to I/O limits

## Configuration Validation

```ruby
# Built-in validation rules
VALID_OPTIONS = {
  max_depth: (1..10),
  max_breadth: (1..1000),
  max_urls: (1..Float::INFINITY),
  max_duration: (60..86400),
  workers: (1..20),
  delay: (0.1..60.0)
}.freeze

def validate_options(options)
  # Validates all options against rules
  # Returns array of validation errors
end
```

## Integration Points

### With Existing Darkk Components
- Uses `Darkk::TorClient` for HTTP requests
- Integrates with `Darkk::ContentStorage` for content persistence
- Extends `Darkk::Models::ScrapedContent` with crawl metadata
- Uses existing database connection and migration system

### With CLI Interface
- CLI calls `Crawler.crawl()` with parsed options
- Progress updates written to stderr in CLI
- Results formatted according to CLI --format option
- Session management exposed through CLI subcommands