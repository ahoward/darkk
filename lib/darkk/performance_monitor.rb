require_relative 'logger'
require 'concurrent'
require 'benchmark'
require 'singleton'

module Darkk
  # Performance monitoring and optimization system for tracking operation performance,
  # resource usage, and providing performance insights and recommendations
  class PerformanceMonitor
    include Singleton
    include OperationLogging

    # Performance thresholds (in seconds)
    PERFORMANCE_THRESHOLDS = {
      tor_fetch: 30.0,           # Tor network requests
      content_store: 10.0,       # Content storage operations
      content_retrieve: 5.0,     # Content retrieval operations
      database_query: 1.0,       # Database operations
      content_processing: 15.0,  # Content processing (parsing, relationships)
      scraping_operation: 45.0   # Full scraping operation
    }.freeze

    # Memory usage thresholds (in MB)
    MEMORY_THRESHOLDS = {
      warning: 500,   # 500MB
      critical: 1000  # 1GB
    }.freeze

    attr_reader :metrics, :operation_stats, :resource_usage

    def initialize
      @metrics = Concurrent::Hash.new
      @operation_stats = Concurrent::Hash.new { |h, k| h[k] = [] }
      @resource_usage = Concurrent::Hash.new
      @mutex = Mutex.new
      @start_time = Time.now

      # Initialize performance tracking
      reset_counters
      start_resource_monitoring
    end

    # Track operation performance with automatic timing
    def track_operation(operation_name, metadata = {}, &block)
      start_time = Time.now
      memory_before = current_memory_usage
      success = false
      result = nil

      begin
        result = yield
        success = true
        result
      rescue => e
        record_error(operation_name, e, metadata)
        raise e
      ensure
        duration = Time.now - start_time
        memory_after = current_memory_usage
        memory_delta = memory_after - memory_before

        record_operation_metrics(operation_name, {
          duration: duration,
          success: success,
          memory_before: memory_before,
          memory_after: memory_after,
          memory_delta: memory_delta,
          metadata: metadata
        })

        # Check for performance issues
        check_performance_threshold(operation_name, duration)
        check_memory_usage(memory_after)
      end
    end

    # Record custom metric
    def record_metric(name, value, tags = {})
      @mutex.synchronize do
        @metrics[name] ||= []
        @metrics[name] << {
          value: value,
          timestamp: Time.now,
          tags: tags
        }

        # Keep only last 1000 entries per metric
        @metrics[name] = @metrics[name].last(1000)
      end
    end

    # Record concurrent operation count
    def record_concurrent_operations(count)
      @mutex.synchronize do
        @resource_usage[:concurrent_operations] = count
        @resource_usage[:peak_concurrent_operations] = [
          @resource_usage[:peak_concurrent_operations] || 0,
          count
        ].max
      end
    end

    # Get performance summary for specific operation
    def operation_summary(operation_name, since: nil)
      # Use a copy of stats to avoid nested synchronization
      stats = nil
      @mutex.synchronize do
        stats = (@operation_stats[operation_name] || []).dup
      end

      stats = stats.select { |s| s[:timestamp] > since } if since
      return {} if stats.empty?

      durations = stats.map { |s| s[:duration] }
      successes = stats.count { |s| s[:success] }
      failures = stats.count { |s| !s[:success] }

      {
        operation: operation_name,
        total_operations: stats.size,
        success_count: successes,
        failure_count: failures,
        success_rate: (successes.to_f / stats.size * 100).round(2),
        duration_stats: calculate_duration_stats(durations),
        memory_usage: calculate_memory_stats(stats),
        performance_grade: calculate_performance_grade(operation_name, durations)
      }
    end

    # Get overall performance report
    def performance_report
      # Collect data without nested synchronization
      operation_keys = nil
      resource_usage_copy = nil

      @mutex.synchronize do
        operation_keys = @operation_stats.keys.dup
        resource_usage_copy = @resource_usage.dup
      end

      {
        generated_at: Time.now.iso8601,
        uptime: Time.now - @start_time,
        operations: operation_keys.map { |op| operation_summary(op) },
        resource_usage: resource_usage_copy,
        performance_alerts: generate_performance_alerts,
        recommendations: generate_performance_recommendations,
        system_health: assess_system_health
      }
    end

    # Get top performing operations
    def top_performers(limit = 5)
      operation_stats_copy = nil
      @mutex.synchronize do
        operation_stats_copy = @operation_stats.dup
      end

      operation_stats_copy.map do |operation, stats|
        next if stats.empty?

        durations = stats.map { |s| s[:duration] }
        avg_duration = durations.sum / durations.size

        {
          operation: operation,
          avg_duration: avg_duration,
          total_operations: stats.size,
          success_rate: (stats.count { |s| s[:success] }.to_f / stats.size * 100).round(2)
        }
      end.compact.sort_by { |op| op[:avg_duration] }.first(limit)
    end

    # Get bottleneck operations
    def bottlenecks(limit = 5)
      operation_stats_copy = nil
      @mutex.synchronize do
        operation_stats_copy = @operation_stats.dup
      end

      operation_stats_copy.map do |operation, stats|
        next if stats.empty?

        durations = stats.map { |s| s[:duration] }
        avg_duration = durations.sum / durations.size
        threshold = PERFORMANCE_THRESHOLDS[operation.to_sym] || 10.0

        next if avg_duration < threshold * 0.5 # Only show significant bottlenecks

        {
          operation: operation,
          avg_duration: avg_duration,
          threshold: threshold,
          slowdown_factor: (avg_duration / threshold).round(2),
          total_operations: stats.size
        }
      end.compact.sort_by { |op| op[:slowdown_factor] }.reverse.first(limit)
    end

    # Reset all performance counters
    def reset_counters
      @mutex.synchronize do
        @metrics.clear
        @operation_stats.clear
        @resource_usage.clear
        @resource_usage[:start_time] = Time.now
        @resource_usage[:peak_memory_usage] = 0
        @resource_usage[:peak_concurrent_operations] = 0
      end
    end

    # Start resource monitoring thread
    def start_resource_monitoring
      @monitoring_thread = Thread.new do
        loop do
          begin
            update_resource_usage
            sleep(30) # Update every 30 seconds
          rescue => e
            Darkk::Logger.warn("Resource monitoring error", data: { error: e.message })
            sleep(60) # Back off on error
          end
        end
      end
      @monitoring_thread.name = "darkk-resource-monitor"
    end

    # Stop resource monitoring
    def stop_monitoring
      @monitoring_thread&.kill
      @monitoring_thread&.join(1) # Wait up to 1 second
    end

    private

    def record_operation_metrics(operation_name, metrics)
      @mutex.synchronize do
        @operation_stats[operation_name] << {
          timestamp: Time.now,
          duration: metrics[:duration],
          success: metrics[:success],
          memory_before: metrics[:memory_before],
          memory_after: metrics[:memory_after],
          memory_delta: metrics[:memory_delta],
          metadata: metrics[:metadata]
        }

        # Keep only last 1000 operations per type
        @operation_stats[operation_name] = @operation_stats[operation_name].last(1000)
      end
    end

    def record_error(operation_name, error, metadata)
      Darkk::Logger.error("Operation failed", data: {
        operation: operation_name,
        error_class: error.class.name,
        error_message: error.message,
        metadata: metadata
      })
    end

    def check_performance_threshold(operation_name, duration)
      threshold = PERFORMANCE_THRESHOLDS[operation_name.to_sym]
      return unless threshold

      if duration > threshold
        Darkk::Logger.warn("Performance threshold exceeded", data: {
          operation: operation_name,
          duration: duration,
          threshold: threshold,
          slowdown_factor: (duration / threshold).round(2)
        })
      end
    end

    def check_memory_usage(current_memory)
      @resource_usage[:peak_memory_usage] = [
        @resource_usage[:peak_memory_usage] || 0,
        current_memory
      ].max

      if current_memory > MEMORY_THRESHOLDS[:critical]
        Darkk::Logger.error("Critical memory usage", data: {
          current_memory_mb: current_memory,
          threshold_mb: MEMORY_THRESHOLDS[:critical]
        })
      elsif current_memory > MEMORY_THRESHOLDS[:warning]
        Darkk::Logger.warn("High memory usage", data: {
          current_memory_mb: current_memory,
          threshold_mb: MEMORY_THRESHOLDS[:warning]
        })
      end
    end

    def current_memory_usage
      # Get current process memory usage in MB
      if File.exist?('/proc/self/status')
        status = File.read('/proc/self/status')
        vmrss_line = status.lines.find { |line| line.start_with?('VmRSS:') }
        return 0 unless vmrss_line

        vmrss_kb = vmrss_line.split[1].to_i
        vmrss_kb / 1024.0 # Convert to MB
      else
        # Fallback for non-Linux systems
        `ps -o rss= -p #{Process.pid}`.to_i / 1024.0 rescue 0
      end
    end

    def update_resource_usage
      @mutex.synchronize do
        @resource_usage[:current_memory] = current_memory_usage
        @resource_usage[:thread_count] = Thread.list.size
        @resource_usage[:last_updated] = Time.now
      end
    end

    def calculate_duration_stats(durations)
      return {} if durations.empty?

      sorted = durations.sort
      {
        min: sorted.first,
        max: sorted.last,
        mean: durations.sum / durations.size,
        median: calculate_median(sorted),
        p95: calculate_percentile(sorted, 0.95),
        p99: calculate_percentile(sorted, 0.99)
      }
    end

    def calculate_memory_stats(stats)
      memory_deltas = stats.map { |s| s[:memory_delta] }
      memory_after = stats.map { |s| s[:memory_after] }

      {
        avg_memory_delta: memory_deltas.sum / memory_deltas.size,
        max_memory_delta: memory_deltas.max,
        peak_memory: memory_after.max,
        memory_efficiency: calculate_memory_efficiency(memory_deltas)
      }
    end

    def calculate_median(sorted_values)
      mid = sorted_values.size / 2
      sorted_values.size.odd? ? sorted_values[mid] : (sorted_values[mid - 1] + sorted_values[mid]) / 2.0
    end

    def calculate_percentile(sorted_values, percentile)
      index = (sorted_values.size * percentile).ceil - 1
      sorted_values[index]
    end

    def calculate_performance_grade(operation_name, durations)
      return 'N/A' if durations.empty?

      avg_duration = durations.sum / durations.size
      threshold = PERFORMANCE_THRESHOLDS[operation_name.to_sym] || 10.0

      ratio = avg_duration / threshold

      case ratio
      when 0..0.25 then 'A+'
      when 0.25..0.5 then 'A'
      when 0.5..0.75 then 'B'
      when 0.75..1.0 then 'C'
      when 1.0..1.5 then 'D'
      else 'F'
      end
    end

    def calculate_memory_efficiency(memory_deltas)
      return 'N/A' if memory_deltas.empty?

      avg_delta = memory_deltas.sum / memory_deltas.size
      max_delta = memory_deltas.max

      if max_delta <= 10 # Under 10MB
        'Excellent'
      elsif avg_delta <= 25 # Under 25MB average
        'Good'
      elsif avg_delta <= 50 # Under 50MB average
        'Fair'
      else
        'Poor'
      end
    end

    def generate_performance_alerts
      alerts = []

      # Check for slow operations
      bottlenecks.each do |bottleneck|
        if bottleneck[:slowdown_factor] > 2.0
          alerts << {
            severity: :critical,
            type: :performance,
            message: "Operation '#{bottleneck[:operation]}' is #{bottleneck[:slowdown_factor]}x slower than threshold",
            recommendation: "Consider optimizing #{bottleneck[:operation]} or increasing resources"
          }
        end
      end

      # Check memory usage
      current_memory = @resource_usage[:current_memory] || 0
      if current_memory > MEMORY_THRESHOLDS[:critical]
        alerts << {
          severity: :critical,
          type: :memory,
          message: "Memory usage at #{current_memory.round(2)}MB exceeds critical threshold",
          recommendation: "Consider reducing concurrent operations or optimizing memory usage"
        }
      end

      alerts
    end

    def generate_performance_recommendations
      recommendations = []

      # Analyze operation patterns
      @operation_stats.each do |operation, stats|
        next if stats.size < 10 # Need sufficient data

        failure_rate = stats.count { |s| !s[:success] }.to_f / stats.size
        if failure_rate > 0.1 # More than 10% failure rate
          recommendations << {
            operation: operation,
            type: :reliability,
            message: "High failure rate (#{(failure_rate * 100).round(1)}%) detected",
            suggestion: "Review error handling and add circuit breaker protection"
          }
        end

        # Memory usage analysis
        memory_deltas = stats.map { |s| s[:memory_delta] }
        avg_memory_growth = memory_deltas.sum / memory_deltas.size
        if avg_memory_growth > 50 # More than 50MB average growth
          recommendations << {
            operation: operation,
            type: :memory,
            message: "High memory usage growth (#{avg_memory_growth.round(2)}MB average)",
            suggestion: "Review for memory leaks and implement garbage collection optimizations"
          }
        end
      end

      recommendations
    end

    def assess_system_health
      current_memory = @resource_usage[:current_memory] || 0
      thread_count = @resource_usage[:thread_count] || 0

      health_score = 100

      # Deduct for high memory usage
      if current_memory > MEMORY_THRESHOLDS[:critical]
        health_score -= 30
      elsif current_memory > MEMORY_THRESHOLDS[:warning]
        health_score -= 15
      end

      # Deduct for too many threads
      if thread_count > 50
        health_score -= 20
      elsif thread_count > 25
        health_score -= 10
      end

      # Deduct for performance issues
      bottlenecks.each do |bottleneck|
        if bottleneck[:slowdown_factor] > 2.0
          health_score -= 15
        elsif bottleneck[:slowdown_factor] > 1.5
          health_score -= 5
        end
      end

      {
        score: [health_score, 0].max,
        status: case health_score
                when 80..100 then 'excellent'
                when 60..79 then 'good'
                when 40..59 then 'fair'
                when 20..39 then 'poor'
                else 'critical'
                end,
        current_memory: current_memory,
        thread_count: thread_count
      }
    end
  end

  # Convenience method for accessing the singleton
  def self.performance_monitor
    PerformanceMonitor.instance
  end
end