# Search Provider Integration Tests

This directory contains integration tests for the search provider fallback mechanism.

## Test Files

### test_provider_fallback.rb

Integration test that validates the provider fallback mechanism for darkweb search functionality.

**Key Features Tested:**
- Automatic fallback from Ahmia to DuckDuckGo when primary provider fails
- Provider availability checking and health monitoring
- Error handling and retry logic with exponential backoff
- Fallback configuration and behavior controls
- Search quality maintenance across different providers
- Search result normalization and consistency

**TDD Status:** ✅ FAILING (as required)
All tests properly fail with `NameError: uninitialized constant Darkk::SearchClient` because the implementation doesn't exist yet.

**VCR Cassettes:**
- `search_provider_fallback_ahmia_to_duckduckgo.yml` - Records fallback scenario
- `search_quality_comparison.yml` - Records provider comparison data

## Expected Implementation Components

When implementing the search provider fallback system, these components will be needed:

1. **Darkk::SearchClient** - Main orchestration class
2. **Darkk::Search::ProviderTimeoutError** - Timeout error handling
3. **Darkk::Search::ProviderNetworkError** - Network error handling
4. **Darkk::Search::SearchResult** - Normalized result structure
5. **Provider availability checking** - Health monitoring logic
6. **Exponential backoff retry** - Resilient retry mechanism
7. **Configuration-driven behavior** - Configurable fallback settings

## Test Execution

```bash
# Run all search integration tests
bundle exec rspec spec/integration/search/

# Run specific provider fallback test
bundle exec rspec spec/integration/search/test_provider_fallback.rb

# Run with verbose output
bundle exec rspec spec/integration/search/test_provider_fallback.rb --format documentation
```

## Test Coverage

The integration test covers:
- ✅ Automatic provider fallback
- ✅ Provider availability detection
- ✅ Error handling and retry logic
- ✅ Configuration behavior validation
- ✅ Search result consistency
- ✅ Quality maintenance across providers

All tests are currently failing (TDD requirement) and will pass once the search provider system is implemented.