#!/usr/bin/env ruby
# frozen_string_literal: true

# Search Performance Test Runner
# Executes comprehensive performance tests for the search system
# Generates detailed performance reports and validates performance goals

require 'bundler/setup'
require_relative 'test_search_performance'

puts "\n" + "=" * 80
puts "DARKK SEARCH PERFORMANCE TEST RUNNER"
puts "=" * 80
puts "Running comprehensive performance tests for concurrent search operations"
puts "Performance goals: <5s response time, 10-50 concurrent queries"
puts "Test categories: Single query, Concurrent load, Provider timeouts,"
puts "                 Memory usage, Provider fallback, Rate limiting,"
puts "                 Result filtering, CLI integration"
puts "\nStarting test execution..."
puts "=" * 80

# Run the RSpec performance tests
exit_code = RSpec::Core::Runner.run(
  [__dir__ + '/test_search_performance.rb'],
  $stdout,
  $stderr
)

puts "\n" + "=" * 80
puts "PERFORMANCE TEST EXECUTION COMPLETE"
puts "Exit code: #{exit_code}"

if exit_code == 0
  puts "✓ All performance tests passed"
  puts "✓ Search system meets performance requirements"
else
  puts "✗ Some performance tests failed"
  puts "✗ Review test output for performance bottlenecks"
end

puts "=" * 80

exit(exit_code)