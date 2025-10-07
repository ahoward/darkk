require_relative 'logger'
require 'json'

module Darkk
  # Health monitoring system for tracking component health, failures, and recovery
  class HealthMonitor
    include Singleton
    include OperationLogging

    attr_reader :component_status, :metrics

    def initialize
      @component_status = {}
      @metrics = {}
      @failure_counts = Hash.new(0)
      @success_counts = Hash.new(0)
      @last_check_times = {}
      @mutex = Mutex.new
      @check_interval = 60 # seconds
      @unhealthy_threshold = 3
    end

    # Register a component for health monitoring
    def register_component(name, health_check_proc = nil)
      @mutex.synchronize do
        @component_status[name] = {
          status: :unknown,
          last_check: nil,
          health_check: health_check_proc,
          consecutive_failures: 0,
          last_error: nil,
          metadata: {}
        }
        Darkk::Logger.info("Component registered for health monitoring", data: { component: name })
      end
    end

    # Check health of a specific component
    def check_component_health(name)
      return { status: :unregistered } unless @component_status[name]

      component = @component_status[name]
      return component unless component[:health_check]

      @mutex.synchronize do
        begin
          # Run health check
          result = component[:health_check].call

          if result[:healthy]
            mark_healthy(name, result[:metadata])
          else
            mark_unhealthy(name, result[:error], result[:metadata])
          end

          component
        rescue => e
          mark_unhealthy(name, e.message, { exception: e.class.name })
          component
        end
      end
    end

    # Mark component as healthy
    def mark_healthy(component_name, metadata = {})
      @mutex.synchronize do
        return unless @component_status[component_name]

        component = @component_status[component_name]
        was_unhealthy = component[:status] == :unhealthy

        component[:status] = :healthy
        component[:consecutive_failures] = 0
        component[:last_error] = nil
        component[:last_check] = Time.now
        component[:metadata] = metadata

        @success_counts[component_name] += 1

        if was_unhealthy
          Darkk::Logger.info("Component recovered", data: {
            component: component_name,
            recovery_time: Time.now.iso8601,
            metadata: metadata
          })
        end
      end
    end

    # Mark component as unhealthy
    def mark_unhealthy(component_name, error_message, metadata = {})
      @mutex.synchronize do
        return unless @component_status[component_name]

        component = @component_status[component_name]
        component[:consecutive_failures] += 1
        component[:last_error] = error_message
        component[:last_check] = Time.now
        component[:metadata] = metadata

        @failure_counts[component_name] += 1

        if component[:consecutive_failures] >= @unhealthy_threshold
          was_healthy = component[:status] != :unhealthy
          component[:status] = :unhealthy

          if was_healthy
            Darkk::Logger.error("Component marked unhealthy", data: {
              component: component_name,
              consecutive_failures: component[:consecutive_failures],
              error: error_message,
              metadata: metadata
            })
          end
        else
          component[:status] = :degraded
        end
      end
    end

    # Get overall system health
    def system_health
      @mutex.synchronize do
        components = @component_status.map do |name, status|
          {
            name: name,
            status: status[:status],
            last_check: status[:last_check]&.iso8601,
            consecutive_failures: status[:consecutive_failures],
            last_error: status[:last_error]
          }
        end

        unhealthy_count = components.count { |c| c[:status] == :unhealthy }
        degraded_count = components.count { |c| c[:status] == :degraded }
        healthy_count = components.count { |c| c[:status] == :healthy }

        overall_status = if unhealthy_count > 0
                          :unhealthy
                        elsif degraded_count > 0
                          :degraded
                        elsif healthy_count > 0
                          :healthy
                        else
                          :unknown
                        end

        {
          status: overall_status,
          timestamp: Time.now.iso8601,
          components: components,
          statistics: {
            healthy: healthy_count,
            degraded: degraded_count,
            unhealthy: unhealthy_count,
            total: components.size
          }
        }
      end
    end

    # Record a metric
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

    # Get metrics summary
    def metrics_summary(name = nil, since = nil)
      @mutex.synchronize do
        if name
          return {} unless @metrics[name]

          data = @metrics[name]
          data = data.select { |m| m[:timestamp] > since } if since

          calculate_summary(data)
        else
          summaries = {}
          @metrics.each do |metric_name, data|
            filtered_data = since ? data.select { |m| m[:timestamp] > since } : data
            summaries[metric_name] = calculate_summary(filtered_data)
          end
          summaries
        end
      end
    end

    # Performance tracking
    def track_performance(component, operation, &block)
      start_time = Time.now
      success = false
      result = nil

      begin
        result = yield
        success = true
        result
      rescue => e
        mark_unhealthy(component, e.message, { operation: operation })
        raise e
      ensure
        duration = Time.now - start_time
        record_metric("#{component}.#{operation}.duration", duration * 1000) # ms
        record_metric("#{component}.#{operation}.success", success ? 1 : 0)

        if success
          mark_healthy(component, { operation: operation, duration_ms: (duration * 1000).round(2) })
        end
      end
    end

    # Generate health report
    def generate_report
      health = system_health

      {
        generated_at: Time.now.iso8601,
        overall_health: health[:status],
        components: health[:components],
        statistics: health[:statistics],
        metrics: metrics_summary,
        failure_counts: @failure_counts.dup,
        success_counts: @success_counts.dup,
        recommendations: generate_recommendations(health)
      }
    end

    private

    def calculate_summary(data)
      return {} if data.empty?

      values = data.map { |d| d[:value].to_f }

      {
        count: values.size,
        min: values.min,
        max: values.max,
        mean: values.sum / values.size,
        median: calculate_median(values),
        p95: calculate_percentile(values, 0.95),
        p99: calculate_percentile(values, 0.99),
        latest: values.last
      }
    end

    def calculate_median(values)
      sorted = values.sort
      mid = sorted.size / 2
      sorted.size.odd? ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2.0
    end

    def calculate_percentile(values, percentile)
      sorted = values.sort
      index = (sorted.size * percentile).ceil - 1
      sorted[index]
    end

    def generate_recommendations(health)
      recommendations = []

      # Check for unhealthy components
      unhealthy = health[:components].select { |c| c[:status] == :unhealthy }
      unhealthy.each do |component|
        recommendations << {
          severity: :critical,
          component: component[:name],
          recommendation: "Component #{component[:name]} is unhealthy with #{component[:consecutive_failures]} consecutive failures. Consider restarting or investigating the root cause.",
          error: component[:last_error]
        }
      end

      # Check for degraded components
      degraded = health[:components].select { |c| c[:status] == :degraded }
      degraded.each do |component|
        recommendations << {
          severity: :warning,
          component: component[:name],
          recommendation: "Component #{component[:name]} is experiencing intermittent failures. Monitor closely.",
          failures: component[:consecutive_failures]
        }
      end

      # Check failure rates
      @failure_counts.each do |component, count|
        success_count = @success_counts[component] || 0
        total = count + success_count
        failure_rate = total > 0 ? (count.to_f / total) : 0

        if failure_rate > 0.5
          recommendations << {
            severity: :critical,
            component: component,
            recommendation: "Component #{component} has a high failure rate (#{(failure_rate * 100).round(1)}%). Immediate attention required.",
            failure_rate: failure_rate
          }
        elsif failure_rate > 0.2
          recommendations << {
            severity: :warning,
            component: component,
            recommendation: "Component #{component} has an elevated failure rate (#{(failure_rate * 100).round(1)}%).",
            failure_rate: failure_rate
          }
        end
      end

      recommendations
    end
  end

  # Convenience method for accessing the singleton
  def self.health_monitor
    HealthMonitor.instance
  end
end