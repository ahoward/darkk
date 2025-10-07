# Research: Onion URL Search Implementation

## Search Provider Selection

**Decision**: Use Ahmia.fi API as primary search provider with DuckDuckGo as fallback
**Rationale**:
- Ahmia.fi is specifically designed for onion search and provides cleaner results
- DuckDuckGo includes onion results but requires filtering from mixed results
- Ahmia.fi has a documented API endpoint that's stable and reliable
- Constitutional requirement for privacy preservation is better met with onion-specific search

**Alternatives considered**:
- DuckDuckGo only: Mixed results require heavy filtering, less reliable onion coverage
- Torch Search: Less reliable, no official API
- NotEvil: Unstable service, frequent downtime

## Results Limit Strategy

**Decision**: Default limit of 20 results with configurable --limit flag (max 100)
**Rationale**:
- 20 results provide good coverage without overwhelming users
- Configurable limit allows flexibility for different use cases
- Max 100 prevents abuse and respects search provider limits
- Follows CLI best practices with reasonable defaults

**Alternatives considered**:
- Fixed 10 results: Too limiting for research purposes
- Unlimited results: Risk of abuse, provider rate limits, slow response times
- Fixed 50 results: Too many for typical use, slower responses

## Output Format Options

**Decision**: Support plain text (default), JSON, and CSV formats
**Rationale**:
- Plain text optimal for piping to other commands (constitutional CLI design)
- JSON needed for programmatic consumption and integration
- CSV useful for data analysis and spreadsheet import
- Follows existing darkk CLI format patterns

**Alternatives considered**:
- JSON only: Not optimal for shell piping and human consumption
- Text only: Limited programmatic integration capabilities

## HTTP Client Selection

**Decision**: Use Ruby's built-in Net::HTTP with Socksify for Tor integration
**Rationale**:
- Constitutional requirement for minimal dependencies
- Net::HTTP is stable and well-tested
- Socksify already used in existing Tor integration
- No additional gems required, maintains constitutional simplicity

**Alternatives considered**:
- HTTParty gem: Additional dependency against constitutional principles
- Faraday gem: Over-engineered for simple HTTP requests
- RestClient gem: Additional complexity, not needed

## Onion URL Validation Strategy

**Decision**: Regex-based validation with v2/v3 onion address support
**Rationale**:
- v2 onion addresses: 16 characters + .onion (legacy but still in use)
- v3 onion addresses: 56 characters + .onion (current standard)
- Regex validation is fast and sufficient for format checking
- No DNS resolution needed, purely format validation

**Alternatives considered**:
- DNS resolution validation: Too slow, privacy concerns, not needed for format validation
- Simple string matching: Not robust enough, would accept invalid formats

## Search Provider Integration Architecture

**Decision**: Provider abstraction layer with pluggable search engines
**Rationale**:
- Allows fallback between providers if primary is unavailable
- Future extensibility to add more search providers
- Constitutional library-first design enables testing and reuse
- Provider-specific configuration and rate limiting

**Alternatives considered**:
- Single provider implementation: Less resilient to provider outages
- Hardcoded provider logic: Not extensible, difficult to test

## Error Handling Strategy

**Decision**: Graceful degradation with fallback providers and detailed error reporting
**Rationale**:
- Search providers can be unreliable, fallback improves user experience
- Constitutional structured logging provides debugging information
- CLI should continue working even with provider issues
- Users need clear feedback about search failures

**Alternatives considered**:
- Fail fast on errors: Poor user experience with unreliable services
- Silent failures: No user feedback, difficult debugging

## Rate Limiting Approach

**Decision**: Client-side rate limiting with configurable delays between requests
**Rationale**:
- Respects search provider rate limits to avoid blocking
- Constitutional parallel processing can be limited for search operations
- Configurable delays allow tuning for different providers
- Prevents abuse and maintains good citizenship

**Alternatives considered**:
- No rate limiting: Risk of IP blocking, poor provider relations
- Server-side rate limiting: Not under our control, reactive rather than proactive

## Integration with Existing CLI

**Decision**: Add search command to existing CLI with consistent argument patterns
**Rationale**:
- Follows existing darkk CLI patterns and conventions
- Constitutional CLI interface requirements (--help, --version, --format)
- Seamless integration with existing scraping pipeline
- Users can pipe search results directly to scraping commands

**Alternatives considered**:
- Separate search binary: Inconsistent user experience, duplication
- Library-only implementation: Doesn't meet constitutional CLI requirement

## Technology Stack Decisions

**Ruby HTTP Stack**:
- Net::HTTP (built-in): Primary HTTP client
- Socksify (existing): Tor SOCKS5 proxy integration
- JSON (built-in): Response parsing
- URI (built-in): URL validation and manipulation

**Search Provider APIs**:
- Ahmia.fi API: `https://ahmia.fi/search/?q={query}` (JSON response)
- DuckDuckGo Instant Answer: Fallback option with HTML parsing

**Onion URL Patterns**:
- v2: `/^[a-z2-7]{16}\.onion$/`
- v3: `/^[a-z2-7]{56}\.onion$/`
- Combined validation for both formats

## Performance and Scalability Considerations

**Search Response Time Targets**:
- < 5 seconds for typical queries (including Tor latency)
- < 10 seconds for complex queries with multiple providers
- Timeout handling after 30 seconds with clear error messaging

**Concurrent Search Handling**:
- Rate limiting prevents overwhelming providers
- Parallel gem can be used for processing results
- Provider fallback adds resilience without significant delay

**Memory Usage**:
- Streaming JSON parsing to handle large result sets
- Results limited to prevent memory issues
- No persistent storage, stateless operation