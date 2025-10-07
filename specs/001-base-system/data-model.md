# Data Model: Darkk - Darkweb Scraper

## Overview
This document defines the data entities, their relationships, and validation rules for the Darkk darkweb scraper.

## Core Entities

### 1. ScrapedContent
**Purpose**: Represents content extracted from a darkweb site

**Attributes**:
- `id` (Integer): Primary key, auto-increment
- `url` (String): The .onion URL that was scraped
- `content_hash` (String): SHA256 hash of content for deduplication
- `status` (String): Enum - `success`, `failed`, `partial`, `timeout`
- `status_code` (Integer): HTTP status code if available
- `content_type` (String): MIME type of content
- `content_size` (Integer): Size in bytes
- `content_path` (String): Filesystem path to stored content
- `title` (String): Extracted page title, nullable
- `meta_description` (Text): Extracted meta description, nullable
- `language` (String): Detected content language
- `error_message` (Text): Error details if failed, nullable
- `retry_count` (Integer): Number of retry attempts made
- `scraped_at` (DateTime): Timestamp of successful scrape
- `created_at` (DateTime): Record creation timestamp
- `updated_at` (DateTime): Record last update timestamp

**Validations**:
- `url` must be valid .onion address format
- `url` must be present
- `status` must be one of allowed values
- `content_hash` must be 64 characters (SHA256)
- `retry_count` must be >= 0 and <= max_retries (config)
- `content_size` must be >= 0

**Indexes**:
- Unique index on `(url, content_hash)` for deduplication
- Index on `url` for lookups
- Index on `scraped_at` for time-based queries
- Index on `status` for filtering

### 2. Session
**Purpose**: Groups multiple scraping operations with shared configuration

**Attributes**:
- `id` (Integer): Primary key, auto-increment
- `session_id` (String): UUID for external reference
- `description` (String): User-provided session description
- `config` (JSON): Session-specific configuration overrides
- `total_urls` (Integer): Number of URLs to scrape
- `completed_urls` (Integer): Successfully scraped count
- `failed_urls` (Integer): Failed scrape count
- `start_time` (DateTime): Session start timestamp
- `end_time` (DateTime): Session completion timestamp, nullable
- `status` (String): Enum - `running`, `completed`, `aborted`, `paused`
- `created_at` (DateTime): Record creation timestamp
- `updated_at` (DateTime): Record last update timestamp

**Validations**:
- `session_id` must be valid UUID format
- `session_id` must be unique
- `total_urls` must be > 0
- `completed_urls` + `failed_urls` <= `total_urls`
- `end_time` must be > `start_time` when present
- `status` must be one of allowed values

**Indexes**:
- Unique index on `session_id`
- Index on `status` for active session queries
- Index on `created_at` for recent sessions

### 3. ScrapeTarget
**Purpose**: Individual URL target within a session

**Attributes**:
- `id` (Integer): Primary key, auto-increment
- `session_id` (Integer): Foreign key to Session
- `scraped_content_id` (Integer): Foreign key to ScrapedContent, nullable
- `url` (String): Target .onion URL
- `priority` (Integer): Scraping priority (lower = higher priority)
- `status` (String): Enum - `pending`, `in_progress`, `completed`, `failed`, `skipped`
- `scheduled_at` (DateTime): When to attempt scrape, nullable
- `attempted_at` (DateTime): Last scrape attempt timestamp, nullable
- `completed_at` (DateTime): Successful completion timestamp, nullable
- `error_count` (Integer): Number of failed attempts
- `created_at` (DateTime): Record creation timestamp
- `updated_at` (DateTime): Record last update timestamp

**Validations**:
- `url` must be valid .onion address
- `url` must be present
- `session_id` must reference valid Session
- `priority` must be >= 0
- `error_count` must be >= 0
- `status` must be one of allowed values

**Indexes**:
- Index on `(session_id, status)` for queue management
- Index on `(session_id, priority)` for ordered processing
- Index on `url` for duplicate detection
- Foreign key index on `scraped_content_id`

### 4. TorCircuit
**Purpose**: Tracks Tor circuit usage for rate limiting and rotation

**Attributes**:
- `id` (Integer): Primary key, auto-increment
- `circuit_id` (String): Tor circuit identifier
- `created_at` (DateTime): Circuit creation time
- `last_used_at` (DateTime): Last request through circuit
- `request_count` (Integer): Total requests through circuit
- `failure_count` (Integer): Failed requests through circuit
- `is_active` (Boolean): Whether circuit is currently usable
- `rotated_at` (DateTime): When circuit was rotated, nullable

**Validations**:
- `circuit_id` must be present
- `request_count` must be >= 0
- `failure_count` must be >= 0
- `failure_count` <= `request_count`

**Indexes**:
- Index on `is_active` for active circuit lookup
- Index on `last_used_at` for LRU selection

## Relationships

```
Session (1) -----> (*) ScrapeTarget
ScrapeTarget (*) -----> (1) ScrapedContent
TorCircuit (1) -----> (*) ScrapedContent (via circuit_id in logs)
```

## State Transitions

### ScrapedContent Status
```
nil -> pending -> in_progress -> success
                              \-> failed
                              \-> partial
                              \-> timeout
```

### Session Status
```
nil -> running -> completed
              \-> aborted
              \-> paused -> running
```

### ScrapeTarget Status
```
nil -> pending -> in_progress -> completed
                             \-> failed -> pending (retry)
                             \-> skipped
```

## Database Schema (SQLite)

```sql
CREATE TABLE scraped_contents (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    url TEXT NOT NULL,
    content_hash TEXT NOT NULL,
    status TEXT NOT NULL CHECK(status IN ('success', 'failed', 'partial', 'timeout')),
    status_code INTEGER,
    content_type TEXT,
    content_size INTEGER DEFAULT 0,
    content_path TEXT,
    title TEXT,
    meta_description TEXT,
    language TEXT,
    error_message TEXT,
    retry_count INTEGER DEFAULT 0,
    scraped_at DATETIME,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE sessions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    session_id TEXT NOT NULL UNIQUE,
    description TEXT,
    config TEXT,
    total_urls INTEGER NOT NULL,
    completed_urls INTEGER DEFAULT 0,
    failed_urls INTEGER DEFAULT 0,
    start_time DATETIME NOT NULL,
    end_time DATETIME,
    status TEXT NOT NULL CHECK(status IN ('running', 'completed', 'aborted', 'paused')),
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE scrape_targets (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    session_id INTEGER NOT NULL,
    scraped_content_id INTEGER,
    url TEXT NOT NULL,
    priority INTEGER DEFAULT 0,
    status TEXT NOT NULL CHECK(status IN ('pending', 'in_progress', 'completed', 'failed', 'skipped')),
    scheduled_at DATETIME,
    attempted_at DATETIME,
    completed_at DATETIME,
    error_count INTEGER DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (session_id) REFERENCES sessions(id),
    FOREIGN KEY (scraped_content_id) REFERENCES scraped_contents(id)
);

CREATE TABLE tor_circuits (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    circuit_id TEXT NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    last_used_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    request_count INTEGER DEFAULT 0,
    failure_count INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT 1,
    rotated_at DATETIME
);

-- Indexes
CREATE UNIQUE INDEX idx_scraped_contents_url_hash ON scraped_contents(url, content_hash);
CREATE INDEX idx_scraped_contents_url ON scraped_contents(url);
CREATE INDEX idx_scraped_contents_scraped_at ON scraped_contents(scraped_at);
CREATE INDEX idx_scraped_contents_status ON scraped_contents(status);

CREATE UNIQUE INDEX idx_sessions_session_id ON sessions(session_id);
CREATE INDEX idx_sessions_status ON sessions(status);
CREATE INDEX idx_sessions_created_at ON sessions(created_at);

CREATE INDEX idx_scrape_targets_session_status ON scrape_targets(session_id, status);
CREATE INDEX idx_scrape_targets_session_priority ON scrape_targets(session_id, priority);
CREATE INDEX idx_scrape_targets_url ON scrape_targets(url);

CREATE INDEX idx_tor_circuits_active ON tor_circuits(is_active);
CREATE INDEX idx_tor_circuits_last_used ON tor_circuits(last_used_at);
```

## Ruby Model Definitions

```ruby
# lib/darkk/models/scraped_content.rb
class ScrapedContent
  STATUSES = %w[success failed partial timeout].freeze
  
  attr_accessor :id, :url, :content_hash, :status, :status_code,
                :content_type, :content_size, :content_path, :title,
                :meta_description, :language, :error_message, :retry_count,
                :scraped_at, :created_at, :updated_at
  
  def valid?
    valid_onion_url? && valid_status? && valid_hash?
  end
  
  private
  
  def valid_onion_url?
    url =~ /^https?:\/\/[a-z2-7]{16,56}\.onion/i
  end
  
  def valid_status?
    STATUSES.include?(status)
  end
  
  def valid_hash?
    content_hash =~ /^[a-f0-9]{64}$/i
  end
end

# Similar structure for Session, ScrapeTarget, and TorCircuit models
```

## Data Integrity Rules

1. **Deduplication**: Same URL + content_hash = skip scraping
2. **Cascading Deletes**: Deleting Session removes associated ScrapeTargets
3. **Soft Deletes**: ScrapedContent records are never deleted, only marked
4. **Circuit Rotation**: After 100 requests or 10 minutes, whichever comes first
5. **Retry Limits**: Max 3 retries per URL, then mark as permanently failed

## Performance Considerations

1. **Batch Inserts**: Use transactions for multiple ScrapeTarget insertions
2. **Connection Pooling**: Read pool size = concurrent_connections + 2
3. **WAL Mode**: Enable for concurrent reads during scraping
4. **Vacuum Schedule**: Run VACUUM weekly to reclaim space
5. **Index Statistics**: Run ANALYZE after large batch operations