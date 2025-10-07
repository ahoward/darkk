# Quickstart: Web Crawling System

## Overview
This quickstart demonstrates the web crawling functionality in darkk through practical examples and common usage patterns.

## Prerequisites
- Tor proxy running on localhost:9050
- darkk installed and configured
- Valid .onion URLs for testing

## Basic Usage

### 1. Simple Single-URL Crawl
```bash
# Crawl a single onion site with default settings
darkk crawl https://example.onion/

# Expected output:
# Crawl Session: 12345
# Started: 2025-01-24 10:30:00
# Status: completed
# Total URLs Crawled: 23
# Duration: 1m 45s
```

### 2. Multi-URL Crawl with Limits
```bash
# Create seed file
echo "https://site1.onion/" > seeds.txt
echo "https://site2.onion/" >> seeds.txt

# Crawl with custom limits
darkk crawl --file seeds.txt --depth 2 --breadth 50 --max-urls 100
```

### 3. Concurrent Crawling
```bash
# Use more workers for faster crawling
darkk crawl https://example.onion/ --workers 10 --max-urls 500

# Expected output shows parallel processing:
# [10:30:15] Started 10 workers
# [10:30:16] Queue: 0 pending, 8 processing, 15 completed
```

## Advanced Configuration

### 4. Custom Filtering
```bash
# Only crawl HTML pages, exclude media
darkk crawl https://example.onion/ \
  --include-pattern ".*\.(html|php)$" \
  --exclude-pattern ".*\.(jpg|png|pdf|css|js)$"
```

### 5. Time-Limited Crawling
```bash
# Crawl for exactly 30 minutes
darkk crawl https://example.onion/ --max-time 1800 --progress

# Progress output shows time remaining:
# [10:30:15] Crawl started (30m remaining)
# [10:45:15] Queue: 45 pending (15m remaining)
# [11:00:15] Time limit reached - stopping gracefully
```

### 6. Respectful Crawling
```bash
# Respect robots.txt and add delays
darkk crawl https://example.onion/ --respect-robots --delay 5
```

## Output Formats

### 7. JSON Output for Processing
```bash
# Generate JSON for further analysis
darkk crawl https://example.onion/ --format json --output results.json

# Parse with jq
cat results.json | jq '.results.total_urls_crawled'
# Output: 156

# Find URLs with most links
cat results.json | jq -r '.urls[] | select(.links_found > 50) | .url'
```

### 8. CSV Export
```bash
# Export to CSV for spreadsheet analysis
darkk crawl https://example.onion/ --format csv --output crawl-data.csv

# CSV contains: url,depth,status,content_type,content_size,links_found
```

## Session Management

### 9. Long-Running Crawls
```bash
# Start crawl and save session
darkk crawl https://large-site.onion/ --max-urls 10000 --save-session

# If interrupted, resume later
darkk crawl --list-sessions
# Output: Active Sessions: 12345: Started 2025-01-24 10:30:00

darkk crawl --session-id 12345
# Output: Resuming crawl session 12345... Queue: 3,456 pending URLs
```

### 10. Monitor Active Crawls
```bash
# In one terminal - start crawl
darkk crawl https://example.onion/ --max-urls 1000 --save-session

# In another terminal - monitor progress
watch -n 5 'darkk crawl --list-sessions'
```

## Integration Examples

### 11. Store Crawled Content
```bash
# Automatically store all crawled content
darkk crawl https://example.onion/ --store-content

# Use specific storage backend
darkk crawl https://example.onion/ --store-content --storage-backend s3

# Verify stored content
darkk list --crawl-session 12345
```

### 12. Search + Crawl Pipeline
```bash
# Find URLs via search, then crawl them
darkk search "bitcoin marketplace" --format json | \
  jq -r '.results[].url' | \
  head -5 > search-results.txt

darkk crawl --file search-results.txt --depth 1 --store-content
```

## Ruby Library Usage

### 13. Programmatic Access
```ruby
require 'darkk'

# Simple crawl
result = Darkk::Crawler.crawl("https://example.onion/", max_depth: 2)
puts "Crawled #{result[:data][:session_id]} URLs"

# With callbacks
result = Darkk::Crawler.crawl(
  "https://example.onion/",
  max_depth: 3,
  progress_callback: ->(data) {
    puts "Progress: #{data[:completed]}/#{data[:total]}"
  },
  error_callback: ->(error) {
    puts "Error: #{error[:url]} - #{error[:message]}"
  }
)
```

### 14. Session Management in Ruby
```ruby
# Start background crawl
result = Darkk::Crawler.crawl(["https://site1.onion/", "https://site2.onion/"])
session_id = result[:data][:session_id]

# Check status later
status = Darkk::Crawler.session_status(session_id)
puts "Crawled: #{status[:data][:progress][:urls_crawled]}"

# Stop if needed
Darkk::Crawler.stop_session(session_id)
```

## Troubleshooting

### 15. Common Issues

#### Tor Connection Problems
```bash
# Check Tor connectivity
darkk crawl https://httpbin.org/ip

# If fails:
# Error: Failed to connect to Tor proxy at 127.0.0.1:9050
# Solution: Ensure Tor is running: sudo service tor start
```

#### Memory Usage with Large Crawls
```bash
# Monitor memory usage
darkk crawl https://large-site.onion/ --max-urls 50000 --workers 5

# If memory issues, reduce workers and use smaller batches:
darkk crawl https://large-site.onion/ --max-urls 10000 --workers 2
```

#### Too Many Errors
```bash
# Increase delays for unstable sites
darkk crawl https://unstable.onion/ --delay 10 --verbose

# Use smaller breadth to avoid overwhelming sites
darkk crawl https://small-site.onion/ --breadth 20
```

## Performance Tuning

### 16. Optimal Settings by Use Case

#### Fast Discovery (breadth-first)
```bash
darkk crawl https://example.onion/ \
  --depth 2 \
  --breadth 200 \
  --workers 15 \
  --delay 1
```

#### Deep Analysis (depth-first)
```bash
darkk crawl https://example.onion/ \
  --depth 5 \
  --breadth 50 \
  --workers 5 \
  --delay 3 \
  --store-content
```

#### Large Scale Research
```bash
darkk crawl --file large-seed-list.txt \
  --max-urls 100000 \
  --workers 10 \
  --delay 2 \
  --save-session \
  --format json \
  --output massive-crawl-$(date +%Y%m%d).json
```

## Validation Tests

### 17. Verify Installation
```bash
# Test basic functionality
darkk crawl https://httpbin.org/html --max-urls 1 --format json

# Should succeed and show:
# "total_urls_crawled": 1
# "status": "completed"
```

### 18. Test Link Following
```bash
# Create test HTML file
echo '<html><body><a href="/page2">Link</a></body></html>' > test.html

# Serve locally via Tor (requires setup)
# darkk crawl http://local-test.onion/test.html --depth 2

# Should discover and follow the /page2 link
```

This quickstart provides a comprehensive introduction to the crawling functionality, from basic usage to advanced scenarios, troubleshooting, and performance optimization.