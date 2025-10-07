#!/usr/bin/env ruby
# frozen_string_literal: true

require 'spec_helper'
require 'benchmark'
require 'concurrent'
require 'objspace'

# Load memory_profiler if available, skip memory tests if not
begin
  require 'memory_profiler'
  MEMORY_PROFILER_AVAILABLE = true
rescue LoadError
  MEMORY_PROFILER_AVAILABLE = false
  puts "Warning: memory_profiler gem not available, skipping detailed memory analysis"
end

# Performance Tests: Concurrent Search Operations (T022)
#
# This test suite validates search system performance under concurrent load,
# measuring response times, throughput, memory usage, and provider fallback
# behavior to ensure sub-5 second response time goals and 10-50 concurrent
# query handling capabilities are met.
#
# Performance Requirements Validated:
# - Sub-5 second response time for search queries
# - Handle 10-50 concurrent search operations simultaneously
# - Provider timeout handling under load
# - Memory usage optimization during concurrent operations
# - Provider fallback performance impact
# - Rate limiting behavior under concurrent load
# - Search result filtering performance with large result sets
# - CLI integration performance end-to-end
#
# Test Categories:
# 1. Single Query Benchmarks - baseline performance metrics
# 2. Concurrent Load Tests - multi-threaded search operations
# 3. Provider Timeout Tests - behavior under network delays
# 4. Memory Usage Tests - allocation patterns and cleanup
# 5. Provider Fallback Tests - failover performance impact
# 6. Rate Limiting Tests - concurrent rate limit handling
# 7. Result Filtering Tests - onion URL filtering performance
# 8. CLI Integration Tests - end-to-end performance
#
# Implementation uses Ruby's Benchmark library, Concurrent-Ruby for
# thread management, and MemoryProfiler for allocation analysis.
#
# BENCHMARKING METHODOLOGY:
#
# Single Query Tests:
# - Measure baseline performance for different query types
# - Average multiple runs to account for variance
# - Test different result limits to understand scaling
#
# Concurrent Load Tests:
# - Use thread pools to simulate realistic concurrent usage
# - Test 10, 25, and 50 concurrent threads (matching requirements)
# - Measure both individual response times and overall throughput
# - Validate success rates under load
#
# Provider Timeout Tests:
# - Configure very short timeouts to force timeout scenarios
# - Measure graceful degradation performance
# - Validate fallback behavior doesn't significantly impact performance
#
# Memory Usage Tests:
# - Use MemoryProfiler to track allocations and retentions
# - Monitor memory growth during concurrent operations
# - Ensure memory is properly cleaned up after operations
#
# Provider Fallback Tests:
# - Mock primary provider failures to test fallback performance
# - Measure overhead of fallback logic
# - Ensure fallback doesn't exceed 2x normal response time
#
# Rate Limiting Tests:
# - Configure aggressive rate limits to trigger rate limiting
# - Test concurrent requests against rate limits
# - Measure graceful handling of rate limit errors
#
# Result Filtering Tests:
# - Test onion URL filtering performance with large datasets
# - Measure items processed per second
# - Validate filtering doesn't become a bottleneck
#
# CLI Integration Tests:
# - Simulate complete CLI workflow from query to formatted output
# - Measure end-to-end user experience timing
# - Include result processing and formatting overhead

RSpec.describe 'Search Performance Tests', :performance do
  let(:search_service) { Darkk::Search::SearchService.new }
  let(:search_engine) { Darkk::SearchEngine.new }

  # Performance test configuration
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

  # Test queries for different scenarios
  let(:test_queries) do
    {
      simple: 'test',
      complex: 'darknet marketplace security privacy',
      long: 'lorem ipsum dolor sit amet consectetur adipiscing elit sed do eiusmod tempor',
      special_chars: 'test & query "with" special-characters',
      short: 'a',
      empty: ''
    }
  end

  before(:all) do
    # Setup performance test environment
    @performance_results = {}
    @memory_snapshots = []

    # Create test data for large result set tests
    @large_result_set = generate_large_result_set(performance_config[:large_result_count])

    puts "\n=== Starting Search Performance Tests ==="
    puts "Testing concurrent search operations for load handling"
    puts "Performance goals: <5s response time, 10-50 concurrent queries"
    puts "=" * 60
  end

  after(:all) do
    # Generate performance report
    generate_performance_report

    puts "\n=== Search Performance Tests Complete ==="
    puts "Check performance report for detailed metrics"
    puts "=" * 60
  end

  describe 'Single Search Query Performance Benchmarks' do
    it 'measures baseline search performance for different query types' do
      results = {}

      test_queries.each do |query_type, query_string|
        next if query_type == :empty # Skip empty query for performance tests

        times = []

        performance_config[:test_iterations].times do
          time = Benchmark.realtime do
            begin
              result = search_service.search(query_string, limit: 10)
              expect(result).to be_a(Darkk::Search::Models::SearchResultSet)
            rescue Darkk::SearchError => e
              # Expected for some test queries
              expect(e.message).to be_a(String)
            end
          end
          times << time
        end

        avg_time = times.sum / times.length
        max_time = times.max
        min_time = times.min

        results[query_type] = {
          average: avg_time,
          maximum: max_time,
          minimum: min_time,
          times: times
        }

        # Validate performance requirement: <5 seconds
        expect(avg_time).to be < performance_config[:single_query_timeout],
          "#{query_type} query averaged #{avg_time.round(2)}s, exceeds #{performance_config[:single_query_timeout]}s limit"

        puts "#{query_type.to_s.capitalize} query: avg=#{avg_time.round(3)}s max=#{max_time.round(3)}s min=#{min_time.round(3)}s"
      end

      @performance_results[:single_query] = results
    end

    it 'measures search performance with different result limits' do
      limits = [5, 10, 20, 50, 100]
      results = {}

      limits.each do |limit|
        time = Benchmark.realtime do
          result = search_service.search('test query', limit: limit)
          expect(result.results.length).to be <= limit
        end

        results[limit] = time

        # Performance should scale reasonably with result count
        expect(time).to be < performance_config[:single_query_timeout]

        puts "Limit #{limit}: #{time.round(3)}s"
      end

      @performance_results[:limit_scaling] = results
    end
  end

  describe 'Concurrent Search Operations Performance' do
    performance_config[:concurrent_threads].each do |thread_count|
      it "handles #{thread_count} concurrent search queries within performance limits" do
        thread_pool = Concurrent::FixedThreadPool.new(thread_count)
        futures = []
        start_time = Time.now

        # Submit concurrent search tasks
        thread_count.times do |i|
          query = test_queries.values.sample # Random query for each thread

          future = Concurrent::Future.execute(executor: thread_pool) do
            search_start = Time.now
            begin
              result = search_service.search(query, limit: 10)
              {
                thread_id: i,
                success: true,
                response_time: Time.now - search_start,
                result_count: result.results.length,
                provider_used: result.provider_used
              }
            rescue => e
              {
                thread_id: i,
                success: false,
                response_time: Time.now - search_start,
                error: e.message,
                result_count: 0,
                provider_used: 'none'
              }
            end
          end

          futures << future
        end

        # Wait for all searches to complete
        results = futures.map(&:value!)
        total_time = Time.now - start_time

        # Analyze results
        successful_searches = results.select { |r| r[:success] }
        failed_searches = results.reject { |r| r[:success] }

        avg_response_time = successful_searches.map { |r| r[:response_time] }.sum / successful_searches.length
        max_response_time = successful_searches.map { |r| r[:response_time] }.max
        throughput = thread_count.to_f / total_time

        # Performance validations
        expect(avg_response_time).to be < performance_config[:single_query_timeout],
          "Average response time #{avg_response_time.round(2)}s exceeds limit"

        expect(successful_searches.length).to be > (thread_count * 0.8),
          "Success rate too low: #{successful_searches.length}/#{thread_count}"

        puts "#{thread_count} concurrent queries:"
        puts "  Total time: #{total_time.round(2)}s"
        puts "  Avg response: #{avg_response_time.round(3)}s"
        puts "  Max response: #{max_response_time.round(3)}s"
        puts "  Throughput: #{throughput.round(2)} queries/sec"
        puts "  Success rate: #{successful_searches.length}/#{thread_count}"
        puts "  Failed queries: #{failed_searches.length}"

        @performance_results["concurrent_#{thread_count}".to_sym] = {
          total_time: total_time,
          avg_response_time: avg_response_time,
          max_response_time: max_response_time,
          throughput: throughput,
          success_rate: successful_searches.length.to_f / thread_count,
          results: results
        }

        thread_pool.shutdown
        thread_pool.wait_for_termination(5)
      end
    end
  end

  describe 'Provider Timeout Handling Under Load' do
    it 'maintains performance when providers timeout under concurrent load' do
      # Configure short timeouts to trigger timeout scenarios
      service_with_timeouts = Darkk::Search::SearchService.new(
        config: {
          providers: {
            ahmia: { timeout: 0.1 },      # Very short timeout
            duckduckgo: { timeout: 0.1 }  # Very short timeout
          }
        }
      )

      thread_count = 20
      thread_pool = Concurrent::FixedThreadPool.new(thread_count)
      futures = []

      start_time = Time.now

      thread_count.times do |i|
        future = Concurrent::Future.execute(executor: thread_pool) do
          search_start = Time.now
          begin
            result = service_with_timeouts.search('test query', limit: 5)
            {
              thread_id: i,
              response_time: Time.now - search_start,
              timeout_occurred: false,
              provider_used: result.provider_used,
              fallback_used: result.respond_to?(:fallback_used) ? result.fallback_used : false
            }
          rescue => e
            {
              thread_id: i,
              response_time: Time.now - search_start,
              timeout_occurred: e.message.include?('timeout') || e.message.include?('Timeout'),
              error: e.message,
              provider_used: 'none',
              fallback_used: true
            }
          end
        end

        futures << future
      end

      results = futures.map(&:value!)
      total_time = Time.now - start_time

      # Analyze timeout handling performance
      timeout_count = results.count { |r| r[:timeout_occurred] }
      fallback_count = results.count { |r| r[:fallback_used] }
      avg_response_time = results.map { |r| r[:response_time] }.sum / results.length

      # Performance should still be reasonable even with timeouts
      expect(avg_response_time).to be < (performance_config[:single_query_timeout] * 1.5)
      expect(total_time).to be < 10.0 # Total should complete within 10 seconds

      puts "Timeout handling performance:"
      puts "  Total time: #{total_time.round(2)}s"
      puts "  Avg response: #{avg_response_time.round(3)}s"
      puts "  Timeouts: #{timeout_count}/#{thread_count}"
      puts "  Fallbacks: #{fallback_count}/#{thread_count}"

      @performance_results[:timeout_handling] = {
        total_time: total_time,
        avg_response_time: avg_response_time,
        timeout_rate: timeout_count.to_f / thread_count,
        fallback_rate: fallback_count.to_f / thread_count
      }

      thread_pool.shutdown
      thread_pool.wait_for_termination(5)
    end
  end

  describe 'Memory Usage During Concurrent Operations' do
    it 'maintains reasonable memory usage under concurrent load' do
      skip "memory_profiler gem not available" unless MEMORY_PROFILER_AVAILABLE

      # Take baseline memory snapshot
      GC.start
      GC.compact if GC.respond_to?(:compact)
      baseline_memory = get_memory_usage

      # Run concurrent operations with memory monitoring
      memory_samples = []

      report = MemoryProfiler.report do
        thread_count = 25
        thread_pool = Concurrent::FixedThreadPool.new(thread_count)
        futures = []

        thread_count.times do |i|
          future = Concurrent::Future.execute(executor: thread_pool) do
            # Sample memory usage during execution
            memory_samples << get_memory_usage if i % 5 == 0

            result = search_service.search('memory test query', limit: 10)
            result.results.length
          end

          futures << future
        end

        futures.map(&:value!)

        thread_pool.shutdown
        thread_pool.wait_for_termination(5)
      end

      # Analyze memory usage
      peak_memory = memory_samples.max || baseline_memory
      memory_increase = peak_memory - baseline_memory
      memory_increase_mb = memory_increase / (1024 * 1024)

      allocated_memory_mb = report.total_allocated_memsize / (1024 * 1024)
      retained_memory_mb = report.total_retained_memsize / (1024 * 1024)

      # Memory usage should stay within reasonable bounds
      expect(memory_increase_mb).to be < performance_config[:memory_threshold_mb],
        "Memory increase #{memory_increase_mb.round(2)}MB exceeds #{performance_config[:memory_threshold_mb]}MB threshold"

      puts "Memory usage analysis:"
      puts "  Baseline: #{(baseline_memory / 1024 / 1024).round(2)}MB"
      puts "  Peak: #{(peak_memory / 1024 / 1024).round(2)}MB"
      puts "  Increase: #{memory_increase_mb.round(2)}MB"
      puts "  Allocated: #{allocated_memory_mb.round(2)}MB"
      puts "  Retained: #{retained_memory_mb.round(2)}MB"
      puts "  Objects created: #{report.total_allocated}"
      puts "  Objects retained: #{report.total_retained}"

      @performance_results[:memory_usage] = {
        baseline_mb: baseline_memory / 1024 / 1024,
        peak_mb: peak_memory / 1024 / 1024,
        increase_mb: memory_increase_mb,
        allocated_mb: allocated_memory_mb,
        retained_mb: retained_memory_mb,
        objects_created: report.total_allocated,
        objects_retained: report.total_retained
      }
    end
  end

  describe 'Provider Fallback Performance Impact' do
    it 'measures fallback performance when primary provider fails' do
      # Create service with mocked failing primary provider
      service_with_fallback = Darkk::Search::SearchService.new

      # Mock the first provider to fail, forcing fallback
      begin
        allow_any_instance_of(Darkk::Search::Providers::AhmiaProvider).to receive(:search)
          .and_raise(Darkk::Search::ProviderError.new("Primary provider failed", provider_name: 'ahmia'))
      rescue NameError
        # If the provider classes don't exist, skip this test
        skip "Provider classes not available for mocking"
      end

      fallback_times = []
      normal_times = []

      # Measure normal search performance (without fallback)
      service_normal = Darkk::Search::SearchService.new(
        config: { providers: { order: ['duckduckgo'], ahmia: { active: false } } }
      )

      5.times do
        time = Benchmark.realtime do
          service_normal.search('fallback test', limit: 10)
        end
        normal_times << time
      end

      # Measure fallback performance
      5.times do
        time = Benchmark.realtime do
          result = service_with_fallback.search('fallback test', limit: 10)
          expect(result.provider_used).to eq('duckduckgo') # Should fallback to second provider
        end
        fallback_times << time
      end

      avg_normal_time = normal_times.sum / normal_times.length
      avg_fallback_time = fallback_times.sum / fallback_times.length
      fallback_overhead = avg_fallback_time - avg_normal_time

      # Fallback should still meet performance requirements
      expect(avg_fallback_time).to be < performance_config[:single_query_timeout]

      # Overhead should be reasonable (less than 2x normal time)
      expect(avg_fallback_time).to be < (avg_normal_time * 2)

      puts "Provider fallback performance:"
      puts "  Normal search: #{avg_normal_time.round(3)}s"
      puts "  Fallback search: #{avg_fallback_time.round(3)}s"
      puts "  Overhead: #{fallback_overhead.round(3)}s"
      puts "  Overhead %: #{((fallback_overhead / avg_normal_time) * 100).round(1)}%"

      @performance_results[:fallback_performance] = {
        normal_time: avg_normal_time,
        fallback_time: avg_fallback_time,
        overhead: fallback_overhead,
        overhead_percentage: (fallback_overhead / avg_normal_time) * 100
      }
    end
  end

  describe 'Rate Limiting Behavior Under Concurrent Load' do
    it 'handles rate limiting efficiently during concurrent operations' do
      # Configure aggressive rate limits to trigger rate limiting
      service_with_limits = Darkk::Search::SearchService.new(
        config: {
          providers: {
            order: ['ahmia', 'duckduckgo'],
            ahmia: {
              active: true,
              rate_limit: 5,      # Very low rate limit
              timeout: 10
            },
            duckduckgo: {
              active: true,
              rate_limit: 5,      # Very low rate limit
              timeout: 10
            }
          }
        }
      )

      thread_count = 15 # Exceed rate limit
      rate_limited_count = 0
      successful_count = 0

      start_time = Time.now

      threads = thread_count.times.map do |i|
        Thread.new do
          begin
            result = service_with_limits.search("rate limit test #{i}", limit: 5)
            successful_count += 1
          rescue Darkk::Search::RateLimitError => e
            rate_limited_count += 1
          rescue Darkk::Search::ProviderError, Darkk::Search::SearchError => e
            if e.message.include?('rate') || e.message.include?('limit')
              rate_limited_count += 1
            else
              # Other errors - still count as unsuccessful
            end
          rescue => e
            # Any other unexpected errors
            puts "Unexpected error in rate limiting test: #{e.class} - #{e.message}"
          end
        end
      end

      threads.each(&:join)
      total_time = Time.now - start_time

      # Rate limiting should prevent system overload
      expect(total_time).to be < 30.0 # Should complete within reasonable time

      puts "Rate limiting performance:"
      puts "  Total time: #{total_time.round(2)}s"
      puts "  Successful: #{successful_count}/#{thread_count}"
      puts "  Rate limited: #{rate_limited_count}/#{thread_count}"
      puts "  Throughput: #{(successful_count / total_time).round(2)} successful/sec"

      @performance_results[:rate_limiting] = {
        total_time: total_time,
        successful_count: successful_count,
        rate_limited_count: rate_limited_count,
        success_rate: successful_count.to_f / thread_count,
        throughput: successful_count / total_time
      }
    end
  end

  describe 'Search Result Filtering Performance' do
    it 'filters large result sets efficiently' do
      # Test onion URL filtering performance with large datasets
      large_results = @large_result_set

      filtering_time = Benchmark.realtime do
        # Use the onion filter directly for performance testing
        onion_filter = Darkk::Search::OnionFilter.new

        filtered_results = large_results.select do |result|
          url = result[:url] || result['url']
          onion_filter.valid_onion_url?(url)
        end

        expect(filtered_results.length).to be > 0
      end

      items_per_second = performance_config[:large_result_count] / filtering_time

      # Filtering should be fast even for large datasets
      expect(filtering_time).to be < 2.0 # Should filter 1000 items in <2 seconds
      expect(items_per_second).to be > 500 # Should process >500 items/second

      puts "Result filtering performance:"
      puts "  Dataset size: #{performance_config[:large_result_count]} items"
      puts "  Filtering time: #{filtering_time.round(3)}s"
      puts "  Items/second: #{items_per_second.round(0)}"

      @performance_results[:filtering_performance] = {
        dataset_size: performance_config[:large_result_count],
        filtering_time: filtering_time,
        items_per_second: items_per_second
      }
    end
  end

  describe 'CLI Integration Performance End-to-End' do
    it 'measures complete CLI search command performance' do
      # Test the complete CLI integration performance
      # This simulates the actual user experience

      cli_times = []

      5.times do
        time = Benchmark.realtime do
          # Simulate CLI search command
          search_engine = Darkk::SearchEngine.new
          result = search_engine.search('cli performance test', limit: 10)

          # Simulate result processing (what CLI would do)
          result.results.each do |r|
            # Basic result processing
            url = r[:url] || r['url']
            title = r[:title] || r['title']
            # Simulate output formatting
            formatted = "#{title} - #{url}"
            expect(formatted).to be_a(String)
          end
        end

        cli_times << time
      end

      avg_cli_time = cli_times.sum / cli_times.length
      max_cli_time = cli_times.max

      # CLI should meet user experience requirements
      expect(avg_cli_time).to be < performance_config[:single_query_timeout]

      puts "CLI integration performance:"
      puts "  Average: #{avg_cli_time.round(3)}s"
      puts "  Maximum: #{max_cli_time.round(3)}s"
      puts "  All times: #{cli_times.map { |t| t.round(3) }.join(', ')}s"

      @performance_results[:cli_integration] = {
        average_time: avg_cli_time,
        maximum_time: max_cli_time,
        all_times: cli_times
      }
    end
  end

  private

  def get_memory_usage
    # Get current memory usage in bytes
    ObjectSpace.count_objects_size[:TOTAL] rescue (GC.stat[:heap_allocated_pages] * 16384)
  end

  def generate_large_result_set(count)
    results = []
    onion_domains = %w[
      3g2upl4pq6kufc4m.onion
      facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion
      7rmath4ro2of2a42.onion
      duckduckgogg42ts72.onion
      expyuzz4wqqyqhjn.onion
    ]

    count.times do |i|
      is_onion = i % 5 == 0 # 20% onion URLs for realistic filtering

      if is_onion
        domain = onion_domains.sample
        url = "http://#{domain}/page#{i}"
      else
        url = "https://example#{i % 50}.com/page#{i}"
      end

      results << {
        url: url,
        title: "Test Result #{i}",
        description: "This is test result number #{i} for performance testing",
        rank: i + 1,
        metadata: { source: 'performance_test' }
      }
    end

    results
  end

  def generate_performance_report
    return if @performance_results.empty?

    puts "\n" + "=" * 60
    puts "SEARCH PERFORMANCE REPORT"
    puts "=" * 60

    # Summary of key metrics
    puts "\nKEY PERFORMANCE METRICS:"

    if @performance_results[:single_query]
      avg_times = @performance_results[:single_query].map { |k, v| v[:average] }
      overall_avg = avg_times.sum / avg_times.length
      puts "  Single Query Average: #{overall_avg.round(3)}s"
      puts "  Performance Goal (<5s): #{overall_avg < 5.0 ? 'PASS' : 'FAIL'}"
    end

    performance_config[:concurrent_threads].each do |thread_count|
      key = "concurrent_#{thread_count}".to_sym
      if @performance_results[key]
        result = @performance_results[key]
        puts "  #{thread_count} Concurrent Queries:"
        puts "    Average Response: #{result[:avg_response_time].round(3)}s"
        puts "    Success Rate: #{(result[:success_rate] * 100).round(1)}%"
        puts "    Throughput: #{result[:throughput].round(2)} queries/sec"
      end
    end

    if @performance_results[:memory_usage]
      mem = @performance_results[:memory_usage]
      puts "  Memory Usage:"
      puts "    Peak Memory: #{mem[:peak_mb].round(2)}MB"
      puts "    Memory Increase: #{mem[:increase_mb].round(2)}MB"
      puts "    Threshold (<#{performance_config[:memory_threshold_mb]}MB): #{mem[:increase_mb] < performance_config[:memory_threshold_mb] ? 'PASS' : 'FAIL'}"
    end

    if @performance_results[:filtering_performance]
      filter = @performance_results[:filtering_performance]
      puts "  Result Filtering:"
      puts "    Items/Second: #{filter[:items_per_second].round(0)}"
      puts "    Large Dataset (#{filter[:dataset_size]} items): #{filter[:filtering_time].round(3)}s"
    end

    puts "\nDETAILED RESULTS:"
    @performance_results.each do |test_name, data|
      puts "\n#{test_name.to_s.upcase.gsub('_', ' ')}:"
      if data.is_a?(Hash)
        data.each do |key, value|
          next if [:results, :all_times, :times].include?(key) # Skip large arrays

          if value.is_a?(Numeric)
            if key.to_s.include?('time') || key.to_s.include?('response')
              puts "  #{key}: #{value.round(3)}s"
            elsif key.to_s.include?('rate') || key.to_s.include?('percentage')
              puts "  #{key}: #{(value * 100).round(1)}%" if value <= 1.0
              puts "  #{key}: #{value.round(1)}%" if value > 1.0
            else
              puts "  #{key}: #{value}"
            end
          else
            puts "  #{key}: #{value}"
          end
        end
      end
    end

    puts "\n" + "=" * 60
    puts "Performance test report generated at #{Time.now}"
    puts "All tests target: <5s response time, 10-50 concurrent queries"
    puts "=" * 60
  end
end