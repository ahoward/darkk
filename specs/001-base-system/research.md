# Research Documentation: Darkk - Darkweb Scraper

## Executive Summary
This document consolidates research findings for implementing a Ruby-based darkweb scraper that operates through Tor. All technical decisions are based on simplicity, efficiency, and respect for the Tor network.

## Research Areas

### 1. Tor SOCKS5 Proxy Integration in Ruby

**Decision**: Use `socksify` gem with native Ruby `Net::HTTP`  
**Rationale**: 
- Minimal dependencies (socksify is lightweight)
- Works with standard library HTTP client
- Battle-tested in production environments
- Simple configuration: just point to Tor's SOCKS5 port (9050/9150)

**Alternatives considered**:
- `tor-ruby`: Abandoned, not maintained since 2014
- `tor.rb`: Complex, tries to implement Tor protocol directly
- Manual SOCKS implementation: Unnecessary complexity

**Implementation approach**:
```ruby
require 'socksify/http'
Net::HTTP.SOCKSProxy('127.0.0.1', 9050)
```

### 2. Concurrent Scraping Through Tor

**Decision**: Use `concurrent-ruby` with thread pool executor  
**Rationale**:
- Tor circuit limitation: ~10 concurrent connections per circuit
- Thread pool prevents overwhelming Tor node
- Built-in circuit rotation every 10 minutes
- Configurable pool size (default: 5 threads)

**Alternatives considered**:
- Native threads: No pool management
- Fibers: Not suitable for I/O blocking operations
- EventMachine: Overkill for this use case

**Best practices**:
- Max 5-10 concurrent connections
- 2-5 second delay between requests to same domain
- Circuit rotation via `NEWNYM` signal when needed
- Exponential backoff for failures

### 3. HTML Parsing for Darkweb Content

**Decision**: Nokogiri with lenient parsing mode  
**Rationale**:
- Handles malformed HTML gracefully
- Built-in encoding detection
- XPath and CSS selector support
- Memory-efficient SAX parser available for large documents

**Alternatives considered**:
- Oga: Less mature, fewer features
- Native REXML: Poor performance, strict parsing
- Regular expressions: Fragile, not recommended for HTML

**Error handling strategy**:
- Use Nokogiri::HTML with RECOVER option
- Fallback to raw text extraction if parsing fails
- Store both raw and parsed content

### 4. SQLite3 Concurrent Access

**Decision**: Single writer with WAL mode + connection pooling  
**Rationale**:
- WAL (Write-Ahead Logging) allows concurrent reads
- Single writer prevents database locks
- Connection pool for read operations
- Simple transaction management

**Alternatives considered**:
- PostgreSQL: Overkill for single-user CLI tool
- Multiple SQLite files: Complex synchronization
- In-memory with periodic flush: Risk of data loss

**Implementation**:
```ruby
db.execute("PRAGMA journal_mode = WAL")
db.execute("PRAGMA synchronous = NORMAL")
```

### 5. Tor Network Etiquette

**Decision**: Implement polite scraping with circuit awareness  
**Rationale**:
- Tor network is volunteer-run with limited resources
- Aggressive scraping can harm network performance
- Respecting limits ensures long-term access

**Guidelines adopted**:
- Max 10 requests per minute per domain
- 2-second minimum delay between requests
- Honor 429 (Too Many Requests) responses
- Rotate user agents from common browser list
- No parallel requests to same domain

**Circuit management**:
- Use existing circuits when possible
- Request new circuit only when blocked
- Max 1 circuit rotation per 10 minutes

### 6. Error Recovery and Resilience

**Decision**: Exponential backoff with jitter + circuit rotation  
**Rationale**:
- Many darkweb sites are unstable
- Tor connections can be unreliable
- Need to distinguish between site issues and Tor issues

**Strategy**:
- 3 retry attempts with exponential backoff (2, 4, 8 seconds)
- Add random jitter (0-1 second) to prevent thundering herd
- Circuit rotation after 2 consecutive failures
- Mark site as "temporarily unavailable" after 3 failures

### 7. Data Storage Format

**Decision**: Hybrid approach - SQLite metadata + filesystem content  
**Rationale**:
- SQLite for searchable metadata (URL, timestamp, status)
- Filesystem for actual content (HTML, images)
- Compression for stored HTML (gzip)
- SHA256 hash for deduplication

**Structure**:
```
data/
 darkk.db (SQLite: metadata, indexes)
 content/
    2025/01/08/ (date-based directories)
       [sha256].html.gz
       [sha256].meta.json
```

### 8. Configuration Management

**Decision**: YAML configuration with sensible defaults  
**Rationale**:
- Human-readable and editable
- Supports comments for documentation
- Hierarchical structure for complex settings
- Standard in Ruby ecosystem

**Key settings**:
```yaml
tor:
  host: 127.0.0.1
  port: 9050
scraping:
  concurrent_connections: 5
  retry_attempts: 3
  timeout: 30
  delay_between_requests: 2
storage:
  database_path: ~/.darkk/darkk.db
  content_path: ~/.darkk/content
```

## Security Considerations

1. **No JavaScript execution**: Prevents malicious code execution
2. **Content sandboxing**: Parse in separate process if possible
3. **URL validation**: Ensure .onion addresses only
4. **No cookie persistence**: Stateless scraping
5. **User agent rotation**: Avoid fingerprinting

## Performance Optimizations

1. **Connection pooling**: Reuse Tor circuits
2. **Lazy parsing**: Parse HTML only when needed
3. **Streaming downloads**: For large files
4. **Database indexing**: On URL and timestamp
5. **Content deduplication**: Via SHA256 hashing

## Conclusion

All research decisions prioritize simplicity and reliability over complex features. The architecture uses well-tested Ruby gems, respects Tor network resources, and provides robust error handling for the unreliable darkweb environment.