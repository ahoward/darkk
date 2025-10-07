# CLI Contract: darkk crawl

## Command Interface

### Basic Usage
```bash
darkk crawl <seed_url> [options]
darkk crawl --file <urls_file> [options]
```

### Arguments
- `seed_url`: Single URL to start crawling (required if no --file)
- `--file PATH`: File containing seed URLs, one per line (required if no seed_url)

### Options

#### Crawl Limits
- `--depth N`: Maximum depth to crawl (default: 3, max: 10)
- `--breadth N`: Maximum links per page to follow (default: 100, max: 1000)
- `--max-urls N`: Maximum total URLs to crawl (default: 1000)
- `--max-time SECONDS`: Maximum crawl duration (default: 3600)

#### Concurrency
- `--workers N`: Number of concurrent workers (default: 5, max: 20)
- `--delay SECONDS`: Delay between requests to same domain (default: 2)

#### Behavior
- `--respect-robots`: Respect robots.txt files (default: false)
- `--follow-external`: Follow links to external domains (default: true)
- `--include-pattern REGEX`: Include URLs matching pattern
- `--exclude-pattern REGEX`: Exclude URLs matching pattern

#### Output
- `--format FORMAT`: Output format (text|json|csv) (default: text)
- `--output FILE`: Save results to file instead of stdout
- `--progress`: Show progress updates during crawl (default: false)
- `--verbose`: Show detailed crawling information (default: false)

#### Session Management
- `--session-id ID`: Resume existing crawl session
- `--save-session`: Save session for later resumption
- `--list-sessions`: List active/recent crawl sessions

### Exit Codes
- `0`: Crawl completed successfully
- `1`: Invalid arguments or configuration
- `2`: Network or connection errors
- `3`: Interrupted by user (SIGINT)
- `4`: Resource limits exceeded
- `5`: Unrecoverable crawl errors

## Input Format

### Seed URLs File
```
# Comments start with #
https://example.onion/start
https://another.onion/page
# URLs can have fragments
https://site.onion/page#section
```

### Configuration File (Optional)
```yaml
# ~/.darkk/crawl-config.yml
limits:
  max_depth: 5
  max_breadth: 200
  max_urls: 5000
  max_time: 7200

behavior:
  respect_robots: false
  follow_external: true
  delay_between_requests: 3

filters:
  include_patterns:
    - ".*\\.onion.*"
    - ".*\\.(html|php)$"
  exclude_patterns:
    - ".*\\.(pdf|jpg|png|css|js)$"
    - ".*/admin/.*"
```

## Output Format

### Text Format (Default)
```
Crawl Session: 12345
Started: 2025-01-24 10:30:00
Status: completed
Seed URLs: 2
Total URLs Crawled: 847
Total URLs Discovered: 1,234
Errors: 12
Duration: 25m 34s

Top URLs by Links:
  https://example.onion/index [156 links]
  https://example.onion/about [89 links]
  https://another.onion/main [67 links]

Errors:
  Connection timeout: https://slow.onion/page (3 retries)
  404 Not Found: https://example.onion/missing
```

### JSON Format
```json
{
  "session": {
    "id": 12345,
    "started_at": "2025-01-24T10:30:00Z",
    "completed_at": "2025-01-24T10:55:34Z",
    "status": "completed",
    "configuration": {
      "max_depth": 3,
      "max_breadth": 100,
      "max_urls": 1000,
      "max_time": 3600,
      "workers": 5
    }
  },
  "results": {
    "total_urls_crawled": 847,
    "total_urls_discovered": 1234,
    "total_errors": 12,
    "duration_seconds": 1534
  },
  "urls": [
    {
      "url": "https://example.onion/index",
      "depth": 0,
      "status": "completed",
      "content_type": "text/html",
      "content_size": 15420,
      "links_found": 156,
      "processing_time": 2.34
    }
  ],
  "errors": [
    {
      "url": "https://slow.onion/page",
      "error": "Connection timeout",
      "retry_count": 3,
      "timestamp": "2025-01-24T10:45:12Z"
    }
  ]
}
```

### CSV Format
```csv
url,depth,status,content_type,content_size,links_found,processing_time,error
"https://example.onion/index",0,"completed","text/html",15420,156,2.34,""
"https://slow.onion/page",1,"error","","",0,0.0,"Connection timeout"
```

## Progress Output (--progress flag)

### Real-time Updates (stderr)
```
[10:30:15] Crawl started with 2 seed URLs
[10:30:16] Discovered 23 URLs from https://example.onion/
[10:30:18] Queue: 31 pending, 5 processing, 12 completed
[10:30:22] Depth 1 complete: 45 URLs processed
[10:30:25] Queue: 67 pending, 5 processing, 45 completed
^C[10:30:28] Crawl interrupted by user - graceful shutdown...
[10:30:30] Final results: 52 URLs crawled, 15 errors
```

## Error Handling

### Validation Errors
```bash
# Invalid depth
$ darkk crawl https://example.onion --depth 15
Error: --depth must be between 1 and 10

# Missing seed URL
$ darkk crawl
Error: Must provide either seed_url or --file option

# Invalid URL
$ darkk crawl not-a-url
Error: Invalid seed URL format: not-a-url
```

### Runtime Errors
```bash
# Network connectivity
$ darkk crawl https://unreachable.onion
Error: Failed to connect to Tor proxy at 127.0.0.1:9050

# Permission errors
$ darkk crawl https://example.onion --output /root/results.json
Error: Permission denied writing to /root/results.json
```

## Session Management

### List Sessions
```bash
$ darkk crawl --list-sessions
Active Sessions:
  12345: Started 2025-01-24 10:30:00 (25 URLs crawled)
  12346: Started 2025-01-24 11:00:00 (156 URLs crawled)

Recent Completed:
  12344: Completed 2025-01-24 09:45:30 (1,234 URLs)
  12343: Stopped 2025-01-24 08:30:15 (567 URLs)
```

### Resume Session
```bash
$ darkk crawl --session-id 12345
Resuming crawl session 12345...
Configuration: depth=3, breadth=100, workers=5
Queue: 234 pending URLs remaining
[Progress continues...]
```

## Integration with Existing Commands

### Store Crawled Content
```bash
# Crawl and automatically store content
$ darkk crawl https://example.onion --store-content

# Use specific storage backend
$ darkk crawl https://example.onion --store-content --storage-backend s3
```

### Search Integration
```bash
# Crawl URLs from search results
$ darkk search "bitcoin" --format json | jq -r '.results[].url' | darkk crawl --file -
```

## Configuration Precedence
1. Command line options (highest priority)
2. Configuration file `~/.darkk/crawl-config.yml`
3. Environment variables (DARKK_CRAWL_*)
4. Built-in defaults (lowest priority)

## Logging
- Progress and errors go to stderr
- Results go to stdout (or --output file)
- Detailed logs go to `~/.darkk/logs/crawl-YYYYMMDD.log`
- JSON Lines format for structured logging