# Data Model: Onion URL Search

## Entity Definitions

### SearchQuery
*Represents user's search input and parameters*

**Fields**:
- `query`: String (search terms provided by user)
- `limit`: Integer (maximum number of results to return, default 20)
- `provider`: String (search provider to use: 'ahmia', 'duckduckgo', 'auto')
- `format`: String (output format: 'text', 'json', 'csv')
- `timeout`: Integer (request timeout in seconds, default 30)

**Validation Rules**:
- Query must not be empty or only whitespace
- Limit must be between 1 and 100
- Provider must be from allowed list
- Format must be supported format type
- Timeout must be positive integer

**Methods**:
- `valid?`: Boolean validation check
- `to_h`: Hash representation for logging
- `sanitized_query`: Query with special characters escaped

### SearchResult
*Individual onion URL result from search provider*

**Fields**:
- `url`: String (the .onion URL found)
- `title`: String (page title if available)
- `description`: String (snippet or description if available)
- `provider`: String (which provider returned this result)
- `rank`: Integer (position in search results)

**Validation Rules**:
- URL must be valid onion address (v2 or v3 format)
- Title and description can be nil/empty
- Provider must match SearchQuery provider
- Rank must be positive integer

**Methods**:
- `valid_onion?`: Boolean check for proper onion URL format
- `v2_onion?`: Boolean check for v2 onion format
- `v3_onion?`: Boolean check for v3 onion format
- `to_h`: Hash representation
- `to_csv_row`: Array for CSV output

### SearchResultSet
*Collection of search results with metadata*

**Fields**:
- `query`: SearchQuery (original query parameters)
- `results`: Array[SearchResult] (found onion URLs)
- `total_found`: Integer (total results before limiting)
- `provider_used`: String (which provider actually used)
- `search_time`: Float (time taken for search in seconds)
- `errors`: Array[String] (any errors encountered during search)

**Validation Rules**:
- Results must be array of valid SearchResult objects
- Total found must be non-negative integer
- Search time must be non-negative float
- All results must have valid onion URLs

**Methods**:
- `empty?`: Boolean check for no results
- `has_errors?`: Boolean check for any errors
- `success?`: Boolean check for successful search
- `to_json`: JSON representation
- `to_csv`: CSV formatted string
- `to_text`: Plain text list of URLs
- `filter_duplicates`: Remove duplicate URLs
- `sort_by_relevance`: Sort results by provider ranking

### SearchProvider
*Configuration and interface for search engines*

**Fields**:
- `name`: String (provider identifier: 'ahmia', 'duckduckgo')
- `endpoint`: String (API endpoint URL)
- `rate_limit`: Integer (requests per minute allowed)
- `timeout`: Integer (request timeout in seconds)
- `active`: Boolean (whether provider is currently available)

**Validation Rules**:
- Name must be unique and from supported list
- Endpoint must be valid URL
- Rate limit must be positive integer
- Timeout must be positive integer

**Methods**:
- `available?`: Check if provider is responsive
- `search(query, options)`: Execute search and return results
- `parse_response(response)`: Parse provider-specific response format
- `rate_limited?`: Check if rate limit exceeded
- `base_url`: Extract base URL for configuration

## Data Flow Architecture

### Search Execution Flow
```
SearchQuery → SearchProvider → HTTP Request → Response → SearchResult[] → SearchResultSet
```

### Provider Selection Logic
```
1. If provider specified in query: use that provider
2. If provider='auto': try Ahmia.fi first, fallback to DuckDuckGo
3. If primary provider fails: attempt fallback provider
4. If all providers fail: return SearchResultSet with errors
```

### Result Processing Pipeline
```
Raw Response → Parse Results → Validate Onion URLs → Filter Duplicates →
Sort by Relevance → Limit Results → Create SearchResultSet
```

## Storage Considerations

### Stateless Design
- No persistent storage of search results
- Search queries are not logged or stored
- Results exist only in memory during CLI execution
- Constitutional requirement for privacy preservation

### Caching Strategy (Optional Future Enhancement)
- In-memory cache for repeated queries within session
- Time-based expiration (5-10 minutes)
- Query normalization for cache key generation
- No persistent cache to maintain privacy

## Validation Patterns

### Onion URL Validation
```ruby
V2_ONION_REGEX = /^[a-z2-7]{16}\.onion$/i
V3_ONION_REGEX = /^[a-z2-7]{56}\.onion$/i

def valid_onion_url?(url)
  return false unless url.is_a?(String)
  domain = URI.parse(url).host
  domain.match?(V2_ONION_REGEX) || domain.match?(V3_ONION_REGEX)
rescue URI::InvalidURIError
  false
end
```

### Query Sanitization
```ruby
def sanitize_query(query)
  # Remove potentially dangerous characters
  # Limit length to prevent abuse
  # Encode for URL parameters
end
```

## Error Handling Data Structures

### SearchError
*Represents errors during search operation*

**Fields**:
- `type`: String (error type: 'network', 'provider', 'validation', 'timeout')
- `message`: String (human-readable error message)
- `provider`: String (which provider caused error, if applicable)
- `recoverable`: Boolean (whether error can be retried)

**Methods**:
- `to_h`: Hash for logging
- `to_s`: String representation for display

## Constitutional Compliance

### Library-First Design
- All entities are plain Ruby classes (POD - Plain Old Data)
- No framework dependencies or complex inheritance
- Stateless methods where possible for easy testing
- Clear separation of concerns between entities

### Privacy Preservation
- No logging of user queries or results
- Stateless operation with no persistent storage
- All network requests go through Tor when configured
- No analytics or tracking data collection

### Minimal Dependencies
- Uses only Ruby standard library (URI, JSON, Net::HTTP)
- Leverages existing Socksify integration for Tor
- No additional gems required for data model operations
- Simple data structures over complex ORM patterns