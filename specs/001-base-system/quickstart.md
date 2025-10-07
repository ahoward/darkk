# Quickstart Guide: Darkk - Darkweb Scraper

## Prerequisites

Before using Darkk, ensure you have:

1. **Ruby 3.2+** installed
2. **Tor service** running on your system
3. **SQLite3** installed
4. **Bundler** for dependency management

### Installing Prerequisites

#### macOS
```bash
# Install Tor
brew install tor
brew services start tor

# Install Ruby (if not already installed)
brew install ruby

# Install SQLite3
brew install sqlite3
```

#### Linux (Ubuntu/Debian)
```bash
# Install Tor
sudo apt-get update
sudo apt-get install tor
sudo systemctl start tor

# Install Ruby
sudo apt-get install ruby-full

# Install SQLite3
sudo apt-get install sqlite3 libsqlite3-dev
```

## Installation

1. **Clone the repository**
```bash
git clone <repository-url>
cd darkk
```

2. **Install dependencies**
```bash
bundle install
```

3. **Set up configuration**
```bash
cp config/darkk.yml.example config/darkk.yml
# Edit config/darkk.yml if needed (default settings work for most cases)
```

4. **Initialize the database**
```bash
darkk init
```

## Basic Usage

### 1. Scraping a Single URL

```bash
darkk scrape "http://example.onion"
```

Expected output:
```
[INFO] Connecting to Tor network...
[INFO] Tor connection established
[INFO] Scraping: http://example.onion
[INFO] Content saved: 2.3KB
[INFO] Scraping completed successfully
```

### 2. Batch Scraping from File

Create a file with URLs (one per line):
```bash
echo "http://site1.onion" > urls.txt
echo "http://site2.onion" >> urls.txt
echo "http://site3.onion" >> urls.txt
```

Run batch scraping:
```bash
darkk scrape --file urls.txt
```

Expected output:
```
[INFO] Starting batch scrape session
[INFO] Loaded 3 URLs from urls.txt
[INFO] Session ID: 550e8400-e29b-41d4-a716-446655440000
[INFO] Progress: [1/3] Scraping http://site1.onion
[INFO] Progress: [2/3] Scraping http://site2.onion
[INFO] Progress: [3/3] Scraping http://site3.onion
[INFO] Session completed: 3 success, 0 failed
```

### 3. Concurrent Scraping

```bash
darkk scrape --file urls.txt --concurrent 5
```

This runs up to 5 simultaneous scraping operations.

### 4. Viewing Scraped Content

List all scraped URLs:
```bash
darkk list
```

Output:
```
URL                          Status    Scraped At           Size
http://example.onion         success   2025-01-08 14:23:01  2.3KB
http://site1.onion          success   2025-01-08 14:25:15  5.1KB
http://site2.onion          failed    2025-01-08 14:25:18  -
http://site3.onion          success   2025-01-08 14:25:45  1.8KB
```

View specific content:
```bash
darkk show "http://example.onion"
```

### 5. Export Data

Export to JSON:
```bash
darkk export --format json --output scraped_data.json
```

Export to CSV:
```bash
darkk export --format csv --output scraped_data.csv
```

## Test Scenarios

### Scenario 1: Basic Functionality Test

```bash
# 1. Initialize fresh database
darkk init --force

# 2. Test single URL scraping
darkk scrape "http://thehiddenwiki.onion" --verbose

# 3. Verify content was saved
darkk list | grep thehiddenwiki

# 4. Show scraped content
darkk show "http://thehiddenwiki.onion"
```

### Scenario 2: Error Handling Test

```bash
# 1. Try scraping invalid URL (should fail gracefully)
darkk scrape "http://invalid-not-onion.com"
# Expected: Error: Invalid .onion address

# 2. Try scraping non-existent onion
darkk scrape "http://doesnotexist123456.onion"
# Expected: Failed: Connection timeout after 3 retries

# 3. Check failure was logged
darkk list --status failed
```

### Scenario 3: Concurrent Performance Test

```bash
# 1. Create test file with 10 URLs
for i in {1..10}; do
  echo "http://test$i.onion" >> test_urls.txt
done

# 2. Run concurrent scraping with timing
time darkk scrape --file test_urls.txt --concurrent 5

# 3. Verify all URLs were attempted
darkk stats --session latest
```

### Scenario 4: Circuit Rotation Test

```bash
# 1. Enable debug logging
export DARKK_LOG_LEVEL=debug

# 2. Scrape with circuit info visible
darkk scrape "http://example.onion" --show-circuit

# 3. Force circuit rotation
darkk circuit --rotate

# 4. Scrape again and verify different circuit
darkk scrape "http://example.onion" --show-circuit
```

## Configuration Options

Key settings in `config/darkk.yml`:

```yaml
tor:
  host: 127.0.0.1        # Tor SOCKS5 proxy host
  port: 9050             # Tor SOCKS5 proxy port
  
scraping:
  concurrent_connections: 5     # Max parallel connections
  timeout: 30                   # Request timeout in seconds
  retry_attempts: 3            # Number of retries on failure
  delay_between_requests: 2    # Seconds between requests
  
storage:
  database_path: ~/.darkk/darkk.db     # SQLite database location
  content_path: ~/.darkk/content       # Scraped content directory
  compress_content: true               # Gzip HTML content
  
logging:
  level: info                  # Log level (debug, info, warn, error)
  file: ~/.darkk/darkk.log    # Log file location
```

## Command Reference

```bash
# Core commands
darkk init                   # Initialize database
darkk scrape URL            # Scrape single URL
darkk scrape --file FILE    # Batch scrape from file

# Data management
darkk list                  # List all scraped content
darkk show URL             # Display specific content
darkk export               # Export data
darkk stats                # Show statistics

# Session management
darkk session list         # List all sessions
darkk session show ID      # Show session details
darkk session resume ID    # Resume paused session

# Tor management
darkk circuit info         # Show current circuit
darkk circuit rotate       # Force new circuit

# Help
darkk --help              # General help
darkk COMMAND --help      # Command-specific help
```

## Troubleshooting

### Tor Connection Issues

If you see "Cannot connect to Tor":
1. Verify Tor is running: `systemctl status tor` or `brew services list`
2. Check Tor port: `netstat -an | grep 9050`
3. Test Tor: `curl --socks5 127.0.0.1:9050 https://check.torproject.org`

### Database Locked Errors

If you see "database is locked":
1. Ensure only one darkk instance is running
2. Run `darkk db --repair` to fix locks
3. Check disk space: `df -h ~/.darkk`

### Slow Performance

For better performance:
1. Increase concurrent connections (max 10)
2. Ensure Tor has sufficient bandwidth
3. Use SSD for content storage
4. Run `darkk db --vacuum` periodically

## Security Notes

1. **Always use Tor**: Darkk enforces .onion URLs only
2. **No JavaScript**: Content is static HTML only
3. **Sandboxed parsing**: HTML parsing in isolated context
4. **No cookies**: Stateless scraping only
5. **User agent rotation**: Automatic randomization

## Support

For issues or questions:
- Check logs: `tail -f ~/.darkk/darkk.log`
- Run diagnostics: `darkk doctor`
- Debug mode: `DARKK_LOG_LEVEL=debug darkk scrape URL`