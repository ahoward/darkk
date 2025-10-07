# Data Model: Web Crawling System

## Entity Overview
The crawling system extends existing darkk data model with new entities for managing crawl sessions, targets, and configuration.

## Core Entities

### CrawlSession
Represents a single crawling operation with configuration and progress tracking.

**Fields**:
- `id`: Integer (Primary Key)
- `started_at`: Timestamp (session start time)
- `completed_at`: Timestamp (session completion, null if active)
- `status`: String (active, completed, stopped, error)
- `seed_urls`: JSON Array (initial URLs provided by user)
- `max_depth`: Integer (depth limit configuration)
- `max_breadth`: Integer (breadth limit configuration)
- `max_urls`: Integer (URL count limit configuration)
- `max_duration`: Integer (time limit in seconds)
- `concurrent_workers`: Integer (parallelism configuration)
- `respect_robots`: Boolean (robots.txt compliance flag)
- `url_filters`: JSON Object (link extraction rules configuration)
- `total_urls_crawled`: Integer (progress counter)
- `total_urls_discovered`: Integer (progress counter)
- `total_errors`: Integer (error counter)
- `created_at`: Timestamp
- `updated_at`: Timestamp

**Relationships**:
- Has many CrawlTargets
- Has many ScrapedContent (through crawl_session_id)

**Validation Rules**:
- max_depth must be >= 1 and <= 10
- max_breadth must be >= 1 and <= 1000
- max_urls must be >= 1
- max_duration must be >= 60 seconds
- seed_urls must contain at least one valid URL
- status must be one of: active, completed, stopped, error

**State Transitions**:
```
active -> completed (when limits reached or all URLs processed)
active -> stopped (when manually stopped by user)
active -> error (when unrecoverable error occurs)
```

### CrawlTarget
Individual URL discovered during crawl with processing status and metadata.

**Fields**:
- `id`: Integer (Primary Key)
- `crawl_session_id`: Integer (Foreign Key to CrawlSession)
- `url`: String (target URL)
- `url_hash`: String (MD5 hash for deduplication)
- `parent_url`: String (referring URL that discovered this target)
- `depth_level`: Integer (hops from seed URL)
- `discovery_time`: Timestamp (when URL was discovered)
- `processing_started_at`: Timestamp (when processing began)
- `processing_completed_at`: Timestamp (when processing finished)
- `status`: String (pending, processing, completed, error, skipped)
- `error_message`: Text (error details if status = error)
- `retry_count`: Integer (number of retry attempts)
- `priority_score`: Float (calculated priority for processing order)
- `content_type`: String (detected MIME type)
- `content_size`: Integer (content length in bytes)
- `scraped_content_id`: Integer (Foreign Key to ScrapedContent, nullable)

**Relationships**:
- Belongs to CrawlSession
- Belongs to ScrapedContent (optional)
- Has many LinkRelationships (as source)
- Has many LinkRelationships (as target)

**Validation Rules**:
- url must be valid URI format
- depth_level must be >= 0
- status must be one of: pending, processing, completed, error, skipped
- retry_count must be >= 0
- url_hash uniqueness within crawl_session_id (prevents duplicates per session)

**State Transitions**:
```
pending -> processing (when worker picks up URL)
processing -> completed (successful processing)
processing -> error (processing failed, can retry)
processing -> skipped (filtered out during processing)
error -> processing (retry attempt)
```

### LinkRelationship (Extended)
Enhanced existing entity to support crawl-specific relationships.

**Additional Fields**:
- `crawl_session_id`: Integer (Foreign Key to CrawlSession, nullable for non-crawl relationships)
- `discovery_depth`: Integer (depth level when relationship was discovered)
- `link_text`: String (anchor text of the link)
- `link_position`: Integer (position of link on source page)
- `link_context`: Text (surrounding text context)

**Enhanced Relationships**:
- Belongs to CrawlSession (optional)
- Source and target can reference CrawlTargets

### CrawlConfiguration (Value Object)
Configuration settings for crawl behavior, stored as JSON in CrawlSession.

**Structure**:
```json
{
  "url_filters": {
    "include_patterns": [".*\\.onion.*", ".*\\.html.*"],
    "exclude_patterns": [".*\\.(pdf|jpg|png|css|js)$"],
    "max_url_length": 2048,
    "allowed_protocols": ["http", "https"]
  },
  "domain_limits": {
    "max_urls_per_domain": 50,
    "delay_between_requests": 2,
    "request_timeout": 30
  },
  "prioritization": {
    "backlink_weight": 0.4,
    "semantic_weight": 0.3,
    "depth_penalty": 0.1,
    "domain_authority_weight": 0.2
  },
  "error_handling": {
    "max_retries": 3,
    "backoff_multiplier": 2,
    "circuit_breaker_threshold": 10
  }
}
```

## Database Schema Changes

### New Tables

#### crawl_sessions
```sql
CREATE TABLE crawl_sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  started_at TIMESTAMP NOT NULL,
  completed_at TIMESTAMP,
  status VARCHAR(20) NOT NULL DEFAULT 'active',
  seed_urls JSON NOT NULL,
  max_depth INTEGER NOT NULL DEFAULT 3,
  max_breadth INTEGER NOT NULL DEFAULT 100,
  max_urls INTEGER NOT NULL DEFAULT 1000,
  max_duration INTEGER NOT NULL DEFAULT 3600,
  concurrent_workers INTEGER NOT NULL DEFAULT 5,
  respect_robots BOOLEAN NOT NULL DEFAULT false,
  url_filters JSON,
  total_urls_crawled INTEGER NOT NULL DEFAULT 0,
  total_urls_discovered INTEGER NOT NULL DEFAULT 0,
  total_errors INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_crawl_sessions_status ON crawl_sessions(status);
CREATE INDEX idx_crawl_sessions_started_at ON crawl_sessions(started_at);
```

#### crawl_targets
```sql
CREATE TABLE crawl_targets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  crawl_session_id INTEGER NOT NULL,
  url TEXT NOT NULL,
  url_hash VARCHAR(32) NOT NULL,
  parent_url TEXT,
  depth_level INTEGER NOT NULL DEFAULT 0,
  discovery_time TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  processing_started_at TIMESTAMP,
  processing_completed_at TIMESTAMP,
  status VARCHAR(20) NOT NULL DEFAULT 'pending',
  error_message TEXT,
  retry_count INTEGER NOT NULL DEFAULT 0,
  priority_score REAL DEFAULT 1.0,
  content_type VARCHAR(100),
  content_size INTEGER,
  scraped_content_id INTEGER,
  FOREIGN KEY (crawl_session_id) REFERENCES crawl_sessions(id),
  FOREIGN KEY (scraped_content_id) REFERENCES scraped_content(id),
  UNIQUE(crawl_session_id, url_hash)
);

CREATE INDEX idx_crawl_targets_session_status ON crawl_targets(crawl_session_id, status);
CREATE INDEX idx_crawl_targets_priority ON crawl_targets(priority_score DESC);
CREATE INDEX idx_crawl_targets_depth ON crawl_targets(depth_level);
CREATE INDEX idx_crawl_targets_hash ON crawl_targets(url_hash);
```

### Modified Tables

#### content_relationships (add crawl support)
```sql
ALTER TABLE content_relationships ADD COLUMN crawl_session_id INTEGER;
ALTER TABLE content_relationships ADD COLUMN discovery_depth INTEGER;
ALTER TABLE content_relationships ADD COLUMN link_text TEXT;
ALTER TABLE content_relationships ADD COLUMN link_position INTEGER;
ALTER TABLE content_relationships ADD COLUMN link_context TEXT;

CREATE INDEX idx_content_relationships_crawl ON content_relationships(crawl_session_id);
```

#### scraped_content (add crawl reference)
```sql
ALTER TABLE scraped_content ADD COLUMN crawl_session_id INTEGER;
ALTER TABLE scraped_content ADD COLUMN crawl_target_id INTEGER;

CREATE INDEX idx_scraped_content_crawl ON scraped_content(crawl_session_id);
```

## Data Flow

1. **Crawl Initialization**: Create CrawlSession with seed URLs and configuration
2. **Target Discovery**: Create CrawlTargets for seed URLs at depth 0
3. **URL Processing**: Worker threads claim pending CrawlTargets, update status to processing
4. **Content Storage**: Successful crawls create ScrapedContent records, link back to CrawlTarget
5. **Link Extraction**: Discovered links create new CrawlTargets and LinkRelationships
6. **Progress Tracking**: Update CrawlSession counters and status as processing continues
7. **Session Completion**: Mark CrawlSession as completed when limits reached or queue empty

## Indexing Strategy

- **Performance**: Priority queues use priority_score DESC index
- **Deduplication**: url_hash provides fast duplicate detection within sessions
- **Progress Queries**: Combined indexes on session_id + status for dashboard queries
- **Relationship Queries**: Crawl session indexes support link analysis
- **Cleanup**: Time-based indexes support session archival and cleanup