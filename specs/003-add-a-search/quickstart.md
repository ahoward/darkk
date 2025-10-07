# Quickstart: Onion URL Search

## Prerequisites
- Ruby 3.2+
- Existing Darkk installation with Tor client
- Tor running on localhost:9050
- Internet connection

## Installation
```bash
# From repository root
bundle install
bundle exec rspec  # Verify existing tests pass
```

## Basic Usage

### Simple Search
```bash
# Search for onion URLs
darkk search "bitcoin wallet"

# Search with JSON output
darkk search "marketplace" --format json

# Search with specific limit
darkk search "forum" --limit 10
```

### Search with Provider Selection
```bash
# Use specific provider
darkk search "news" --provider ahmia

# Use DuckDuckGo as provider
darkk search "books" --provider duckduckgo

# Auto-select provider (default)
darkk search "services" --provider auto
```

### Output Formats
```bash
# Plain text output (default) - good for piping
darkk search "crypto" --format text

# JSON output - good for programmatic use
darkk search "crypto" --format json

# CSV output - good for data analysis
darkk search "crypto" --format csv
```

### Advanced Options
```bash
# Increase timeout for slow searches
darkk search "complex query" --timeout 60

# Limit results and use JSON format
darkk search "popular topic" --limit 5 --format json

# Combine with existing scraping
darkk search "target topic" | head -3 | xargs -I {} darkk scrape {}
```

## Configuration

### Provider Configuration
No additional configuration required - uses existing Tor settings from darkk configuration.

### Environment Variables
```bash
# Optional: Override default timeout
export DARKK_SEARCH_TIMEOUT=45

# Optional: Set default result limit
export DARKK_SEARCH_LIMIT=25

# Optional: Set default provider
export DARKK_SEARCH_PROVIDER=ahmia
```

## Testing Your Setup

### 1. Basic Search Test
```bash
darkk search "test" --limit 5 --format json
```

Expected output structure:
```json
{
  "status": "success",
  "data": {
    "query": {
      "query": "test",
      "limit": 5,
      "provider": "auto",
      "format": "json",
      "timeout": 30
    },
    "results": [
      {
        "url": "http://example1234567890.onion",
        "title": "Test Site",
        "description": "A test site description",
        "provider": "ahmia",
        "rank": 1
      }
    ],
    "total_found": 15,
    "provider_used": "ahmia",
    "search_time": 2.3,
    "errors": []
  },
  "errors": []
}
```

### 2. Provider Fallback Test
```bash
# This tests fallback when primary provider fails
darkk search "test query" --provider auto --format json
```

### 3. Output Format Test
```bash
# Test all output formats
darkk search "bitcoin" --format text
darkk search "bitcoin" --format json
darkk search "bitcoin" --format csv
```

Expected text format:
```
http://example1234567890.onion
http://another1234567890.onion
http://third12345678901234.onion
```

Expected CSV format:
```
url,title,description,provider,rank
http://example1234567890.onion,Bitcoin Wallet,Secure wallet service,ahmia,1
http://another1234567890.onion,Crypto Exchange,Anonymous trading,ahmia,2
```

### 4. Integration with Scraping
```bash
# Search and scrape pipeline
darkk search "forum" --limit 3 --format text | head -2 | while read url; do
  echo "Scraping: $url"
  darkk scrape "$url"
done
```

### 5. Error Handling Test
```bash
# Test with empty query (should fail gracefully)
darkk search "" --format json

# Test with invalid limit (should show error)
darkk search "test" --limit 999 --format json

# Test timeout behavior
darkk search "slow query" --timeout 1 --format json
```

## Common Use Cases

### Research Workflow
```bash
# 1. Search for topic
darkk search "target research topic" --limit 20 --format json > search_results.json

# 2. Extract URLs for scraping
cat search_results.json | jq -r '.data.results[].url' > urls_to_scrape.txt

# 3. Scrape discovered URLs
cat urls_to_scrape.txt | xargs -I {} darkk scrape "{}"
```

### Monitoring and Analysis
```bash
# Daily search for monitoring topics
darkk search "surveillance keywords" --format csv >> daily_monitoring.csv

# Compare provider results
darkk search "comparison topic" --provider ahmia --format json > ahmia_results.json
darkk search "comparison topic" --provider duckduckgo --format json > ddg_results.json
```

### Automated Discovery
```bash
#!/bin/bash
# Automated discovery script
TOPICS=("cybersecurity" "privacy" "cryptocurrency")

for topic in "${TOPICS[@]}"; do
  echo "Searching for: $topic"
  darkk search "$topic" --limit 10 --format text >> discovered_urls.txt
done

# Remove duplicates
sort discovered_urls.txt | uniq > unique_urls.txt
```

## Troubleshooting

### Common Issues

**No Results Found**
```bash
# Try different providers
darkk search "your query" --provider ahmia
darkk search "your query" --provider duckduckgo

# Check if Tor is running
curl --socks5 localhost:9050 https://check.torproject.org/
```

**Search Timeout**
```bash
# Increase timeout
darkk search "complex query" --timeout 60

# Try simpler query
darkk search "single word" --format json
```

**Provider Unavailable**
```bash
# Check provider status
darkk search "test" --provider ahmia --format json
# Look for provider errors in response

# Use alternative provider
darkk search "test" --provider duckduckgo --format json
```

**Invalid Onion URLs in Results**
This indicates a filtering issue - search results should only contain valid .onion URLs. Check logs for validation errors.

### Debug Mode
```bash
# Enable verbose logging
export DARKK_DEBUG=true
darkk search "debug test" --format json 2>debug.log

# Check logs for detailed error information
cat debug.log
```

### Verification Commands
```bash
# Verify onion URLs are valid format
darkk search "test" --format text | while read url; do
  if [[ $url =~ \.onion$ ]]; then
    echo "Valid: $url"
  else
    echo "Invalid: $url"
  fi
done

# Check search response structure
darkk search "test" --format json | jq '.data | keys'
# Should show: ["query", "results", "total_found", "provider_used", "search_time", "errors"]
```

## Performance Expectations

### Response Times
- **Ahmia searches**: 2-5 seconds typical
- **DuckDuckGo searches**: 1-3 seconds typical
- **With Tor latency**: Add 1-2 seconds additional
- **Timeout default**: 30 seconds maximum

### Result Limits
- **Default**: 20 results
- **Maximum**: 100 results per query
- **Recommended**: 10-20 for performance, 50+ for comprehensive research

### Provider Reliability
- **Ahmia**: Specialized for onion content, may have occasional downtime
- **DuckDuckGo**: More reliable but requires filtering from mixed results
- **Auto mode**: Provides best balance with fallback capability

## Integration Examples

### With Existing Darkk Commands
```bash
# Search → Store → Verify workflow
darkk search "research topic" --format text | head -5 | \
  xargs -I {} darkk store "{}" && \
  darkk content-storage verify --all
```

### With External Tools
```bash
# Export to spreadsheet format
darkk search "analysis topic" --format csv > results.csv

# Filter and process with jq
darkk search "json topic" --format json | \
  jq -r '.data.results[] | select(.title | contains("keyword")) | .url'

# Combine with curl for quick checks
darkk search "check topic" --format text | head -3 | \
  xargs -I {} curl -s --socks5 localhost:9050 "{}" | head -c 100
```

The search functionality integrates seamlessly with the existing Darkk scraping pipeline, providing an efficient way to discover onion URLs for research and monitoring purposes.