# Research: Web Crawling System

## Overview
Research findings for implementing link-following web crawler with configurable limits in Ruby/darkk ecosystem.

## Link Extraction Rules

**Decision**: Selective href extraction with configurable filtering based on URL patterns and file extensions
**Rationale**: Extract all href attributes initially, then apply intelligent filtering to balance comprehensiveness with resource efficiency. For onion crawling, include .onion domains while filtering out binary content (images, PDFs, stylesheets).
**Alternatives considered**: Extract all links indiscriminately (resource-intensive), pre-filter during extraction (may miss valuable content, harder to debug)

**Implementation**: Use Nokogiri with CSS selectors `doc.css('a[href]')` then apply regex patterns for filtering

## Breadth Limiting Strategy

**Decision**: Hybrid per-domain + per-crawl-session limits with priority queuing
**Rationale**: Per-domain limits prevent overwhelming single servers (essential for Tor network politeness). Per-crawl-session limits provide overall resource control. Priority queuing ensures important pages get crawled even when limits reached.
**Alternatives considered**: Simple per-page limits (doesn't account for domain distribution), pure per-domain limits (may miss important cross-domain content)

**Implementation**: Track domain_counts hash with configurable limits per domain and total crawl

## robots.txt Compliance

**Decision**: Ignore robots.txt by default with optional `--respect-robots` flag for compliance
**Rationale**: Dark web research and onion crawling often requires bypassing robots.txt restrictions. Many onion sites use robots.txt to block legitimate research. Default to unrestricted crawling with opt-in compliance for conventional web crawling.
**Alternatives considered**: Always respect (limits research capabilities), mandatory ignore (removes compliance option for surface web)

**Implementation**: Skip robots.txt checks by default, add optional robots gem integration behind `--respect-robots` flag

## Link Prioritization

**Decision**: Multi-factor scoring with PageRank-style algorithm and semantic quality assessment
**Rationale**: Research shows breadth-first with partial PageRank captures high-value pages early. Combines backlink count, semantic quality, referring page importance, and domain authority for robust prioritization.
**Alternatives considered**: Simple FIFO (misses important content), random selection (unpredictable results), domain-only prioritization (ignores page-level importance)

**Implementation**: Calculate priority score using weighted factors, sort queue by priority before processing

## Ruby Crawler Architecture

**Decision**: concurrent-ruby with Nokogiri foundation, avoiding deprecated libraries
**Rationale**: Nokogiri is stable, fast foundation used by all major Ruby crawlers. concurrent-ruby is actively maintained (unlike Anemone). Modern architecture with thread pools and async processing.
**Alternatives considered**: Mechanize (slower for pure crawling), Anemone (deprecated), Kimura Framework (newer, less battle-tested)

**Implementation**: Use FixedThreadPool with Queue-based work distribution, avoid process-based parallelism for I/O-bound crawling

## Concurrency Patterns

**Decision**: FixedThreadPool with Queue-based work distribution
**Rationale**: Prevents resource exhaustion (critical for Tor network). Thread-safe Queue for URL distribution. Thread pools more appropriate than processes for I/O-bound web crawling.
**Alternatives considered**: Parallel gem processes (better for CPU-bound), raw threads (harder to manage), async/Fiber approach (complex error handling)

**Implementation**:
```ruby
pool = Concurrent::FixedThreadPool.new(configurable_size)
url_queue = Queue.new
seen_urls = Set.new # Thread-safe in Ruby 3+
```

## Additional Decisions

### URL Deduplication
**Decision**: In-memory Set for session-based deduplication with optional Redis persistence
**Rationale**: O(1) lookup time, handles large crawls, survives process restarts if Redis enabled
**Implementation**: Thread-safe Set with Mutex for write operations

### Error Handling
**Decision**: Exponential backoff with circuit breaker pattern
**Rationale**: Essential for Tor network's variable reliability and connection issues
**Implementation**: Retry failed requests with increasing delays, skip problematic domains after threshold

### Content Storage Integration
**Decision**: Extend existing darkk ContentStorage with crawl metadata
**Rationale**: Leverage existing S3/filesystem backends, maintain separation of metadata (SQLite) and content blobs
**Implementation**: Add crawl_session_id, depth_level, parent_url fields to existing schema

## Resolved Clarifications

1. **Link Definition**: All href attributes filtered by URL patterns (exclude binary content, include .onion domains)
2. **Breadth Limiting**: Hybrid per-domain (default: 50) + per-crawl-session (configurable) with priority queue
3. **robots.txt**: Ignore by default with `--respect-robots` override flag for compliance
4. **Priority Rules**: Multi-factor scoring based on backlink count, semantic quality, referring page importance

## Technology Stack

**Core Dependencies**:
- nokogiri: HTML/XML parsing
- concurrent-ruby: Modern concurrency primitives
- addressable: Robust URL handling
- robots (optional): robots.txt parsing when `--respect-robots` enabled

**Integration with Existing darkk**:
- Extend existing TorClient for network access
- Use existing ContentStorage for blob management
- Leverage existing database migrations for schema changes