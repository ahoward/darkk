# Search Performance Tests

This directory contains comprehensive performance tests for the Darkk search system, specifically testing concurrent search operations and validating performance requirements.

## Performance Requirements

The search system must meet these performance goals:
- **Response Time**: Sub-5 second response time for search queries
- **Concurrency**: Handle 10-50 concurrent search operations simultaneously
- **Memory Usage**: Maintain reasonable memory allocation patterns
- **Provider Fallback**: Graceful degradation when providers fail
- **Rate Limiting**: Proper handling of rate limits under load

## Test Categories

### 1. Single Query Benchmarks
- Baseline performance metrics for different query types
- Result limit scaling performance
- Query complexity impact analysis

### 2. Concurrent Load Tests
- 10, 25, and 50 concurrent thread tests
- Throughput and response time measurements
- Success rate validation under load

### 3. Provider Timeout Tests
- Behavior under network delays and timeouts
- Graceful degradation performance
- Fallback mechanism efficiency

### 4. Memory Usage Tests
- Memory allocation patterns during concurrent operations
- Memory cleanup validation
- Memory growth monitoring

### 5. Provider Fallback Tests
- Primary provider failure scenarios
- Fallback overhead measurement
- Performance impact analysis

### 6. Rate Limiting Tests
- Concurrent request handling with rate limits
- Rate limit error handling performance
- System stability under rate limiting

### 7. Result Filtering Tests
- Onion URL filtering performance with large datasets
- Processing speed benchmarks (items/second)
- Filtering bottleneck identification

### 8. CLI Integration Tests
- End-to-end CLI workflow performance
- Complete user experience timing
- Output formatting overhead

## Running the Tests

### Prerequisites

```bash
# Install required gems
bundle install

# Ensure memory_profiler is available for detailed memory analysis
gem install memory_profiler
```

### Execution Options

#### Run All Performance Tests
```bash
# Using the test runner script
./spec/performance/run_search_performance.rb

# Using RSpec directly
bundle exec rspec spec/performance/test_search_performance.rb
```

#### Run Specific Test Categories
```bash
# Single query benchmarks only
bundle exec rspec spec/performance/test_search_performance.rb -e "Single Search Query"

# Concurrent load tests only
bundle exec rspec spec/performance/test_search_performance.rb -e "Concurrent Search Operations"

# Memory usage tests only
bundle exec rspec spec/performance/test_search_performance.rb -e "Memory Usage"
```

#### Performance Test Configuration

Test parameters can be adjusted by modifying the `performance_config` in the test file:

```ruby
let(:performance_config) do
  {
    single_query_timeout: 5.0,      # Max 5 seconds per query
    concurrent_threads: [10, 25, 50], # Test different concurrency levels
    test_iterations: 10,             # Number of test runs for averaging
    memory_threshold_mb: 100,        # Max memory usage in MB
    provider_timeout: 2.0,           # Provider timeout in seconds
    large_result_count: 1000         # Large result set size for filtering tests
  }
end
```

## Test Output

The performance tests generate detailed reports including:

### Key Metrics
- Average, minimum, and maximum response times
- Concurrent query success rates
- Memory usage patterns
- Provider fallback overhead
- Rate limiting behavior
- Filtering performance (items/second)

### Performance Report
A comprehensive performance report is generated at the end of test execution showing:
- Summary of all test results
- Performance goal validation (PASS/FAIL)
- Detailed metrics for each test category
- System resource utilization

### Example Output
```
=== SEARCH PERFORMANCE REPORT ===

KEY PERFORMANCE METRICS:
  Single Query Average: 0.245s
  Performance Goal (<5s): PASS

  10 Concurrent Queries:
    Average Response: 0.312s
    Success Rate: 100.0%
    Throughput: 32.05 queries/sec

  Memory Usage:
    Peak Memory: 45.23MB
    Memory Increase: 12.45MB
    Threshold (<100MB): PASS
```

## Troubleshooting

### Common Issues

#### Memory Profiler Not Available
If you see "memory_profiler gem not available", install it:
```bash
gem install memory_profiler
```
The tests will skip detailed memory analysis but run other performance tests.

#### Provider Classes Not Found
If provider mocking fails, ensure all search components are properly loaded:
```bash
# Verify search system is properly initialized
bundle exec ruby -r ./lib/darkk -e "puts Darkk::Search::SearchService.new.inspect"
```

#### Timeout Issues
If tests timeout frequently:
1. Check network connectivity for provider tests
2. Adjust timeout values in `performance_config`
3. Consider mocking external services for pure performance testing

### Performance Debugging

For detailed performance debugging:
1. Enable debug logging in the search system
2. Use Ruby's built-in profiler: `ruby-prof`
3. Monitor system resources during test execution
4. Use `benchmark-ips` for more detailed micro-benchmarks

## Integration with CI/CD

To integrate performance tests into continuous integration:

```bash
# Set performance test thresholds as environment variables
export DARKK_PERF_MAX_RESPONSE_TIME=3.0
export DARKK_PERF_MIN_THROUGHPUT=20.0
export DARKK_PERF_MAX_MEMORY_MB=80

# Run with JUnit output for CI systems
bundle exec rspec spec/performance/test_search_performance.rb --format junit --out performance_results.xml
```

## Contributing

When modifying performance tests:

1. Maintain backward compatibility with existing metrics
2. Document any new performance requirements
3. Ensure tests are deterministic and repeatable
4. Add appropriate error handling for flaky network conditions
5. Update this README when adding new test categories

## Technical Notes

- Tests use Ruby's `Benchmark` library for accurate timing
- Concurrent tests use `Concurrent::FixedThreadPool` for controlled threading
- Memory analysis uses `MemoryProfiler` for detailed allocation tracking
- Thread safety is validated through concurrent execution patterns
- Provider mocking uses RSpec's mocking framework for controlled failure scenarios