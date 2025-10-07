require_relative 'logger'

module Darkk
  # Verbose debugging and diagnostic system for development and troubleshooting
  class DebugMode
    include Darkk::OperationLogging

    class << self
      attr_accessor :enabled, :level, :output_format, :filters

      def configure(enabled: false, level: :debug, output_format: :jsonl, filters: [])
        @enabled = enabled
        @level = level
        @output_format = output_format
        @filters = filters
        @logger = setup_debug_logger
      end

      def enabled?
        @enabled ||= false
      end

      def debug_logger
        @logger ||= setup_debug_logger
      end

      # Enable debug mode with specific configuration
      def enable!(level: :debug, format: :jsonl, filters: [])
        configure(enabled: true, level: level, output_format: format, filters: filters)
        debug_logger.info("Debug mode enabled", data: {
          level: level,
          format: format,
          filters: filters,
          pid: Process.pid
        })
      end

      # Disable debug mode
      def disable!
        debug_logger.info("Debug mode disabled") if enabled?
        configure(enabled: false)
      end

      # Log debug information if debug mode is enabled
      def debug(message, data: {}, component: nil, **kwargs)
        return unless enabled?
        debug_logger.debug(message, data: data, component: component || caller_component, **kwargs)
      end

      # Log verbose operation details
      def verbose(message, data: {}, component: nil, **kwargs)
        return unless enabled?
        debug_logger.info(message, data: data.merge(verbose: true), component: component || caller_component, **kwargs)
      end

      # Log performance metrics
      def perf(operation, duration_ms, data: {}, **kwargs)
        return unless enabled?
        debug_logger.info("Performance: #{operation}", data: data.merge(
          duration_ms: duration_ms,
          performance_metric: true
        ), **kwargs)
      end

      # Log memory usage
      def memory(context, data: {}, **kwargs)
        return unless enabled?

        memory_info = collect_memory_info
        debug_logger.debug("Memory usage: #{context}", data: data.merge(
          memory: memory_info,
          memory_metric: true
        ), **kwargs)
      end

      # Log system state
      def system_state(context, data: {}, **kwargs)
        return unless enabled?

        system_info = collect_system_info
        debug_logger.debug("System state: #{context}", data: data.merge(
          system: system_info,
          system_metric: true
        ), **kwargs)
      end

      # Log error with full context and stack trace
      def error_context(error, operation: nil, data: {}, **kwargs)
        return unless enabled?

        error_data = {
          error_class: error.class.name,
          error_message: error.message,
          operation: operation,
          backtrace_context: extract_backtrace_context(error),
          environment_context: collect_environment_context
        }.merge(data)

        debug_logger.error("Error context: #{operation || 'unknown'}",
          data: error_data,
          exception: error,
          **kwargs
        )
      end

      # Profile a block of code with detailed timing
      def profile(operation_name, data: {}, **kwargs)
        return yield unless enabled?

        start_time = Time.now
        start_memory = get_memory_usage
        operation_id = debug_logger.operation_start(operation_name, data: data.merge(profiling: true), **kwargs)

        begin
          result = yield

          end_time = Time.now
          end_memory = get_memory_usage
          duration_ms = ((end_time - start_time) * 1000).round(3)
          memory_delta = end_memory - start_memory if start_memory && end_memory

          debug_logger.operation_complete(
            operation_name,
            operation_id: operation_id,
            duration: duration_ms,
            data: data.merge(
              profiling: true,
              memory_delta_kb: memory_delta,
              memory_start_kb: start_memory,
              memory_end_kb: end_memory
            ).compact,
            **kwargs
          )

          result
        rescue => e
          end_time = Time.now
          duration_ms = ((end_time - start_time) * 1000).round(3)

          debug_logger.operation_failed(
            operation_name,
            operation_id: operation_id,
            duration: duration_ms,
            exception: e,
            data: data.merge(profiling: true),
            **kwargs
          )

          error_context(e, operation: operation_name, data: data)
          raise
        end
      end

      # Trace method calls for debugging
      def trace_calls(enabled: true)
        return unless self.enabled?

        if enabled
          trace = TracePoint.new(:call, :return) do |tp|
            next unless should_trace_call?(tp)

            case tp.event
            when :call
              debug("Method call", data: {
                class_name: tp.defined_class&.name,
                method_name: tp.method_id,
                file: tp.path,
                line: tp.lineno,
                trace_event: 'call'
              })
            when :return
              debug("Method return", data: {
                class_name: tp.defined_class&.name,
                method_name: tp.method_id,
                file: tp.path,
                line: tp.lineno,
                trace_event: 'return'
              })
            end
          end

          trace.enable

          debug_logger.info("Call tracing enabled", data: {
            filters: @filters,
            trace_id: trace.object_id
          })

          trace
        else
          debug_logger.info("Call tracing disabled")
          nil
        end
      end

      # Dump current state for debugging
      def dump_state(context, include_system: false, include_memory: false)
        return unless enabled?

        state_data = {
          context: context,
          timestamp: Time.now.utc.iso8601,
          process_id: Process.pid,
          thread_id: Thread.current.object_id
        }

        state_data[:system] = collect_system_info if include_system
        state_data[:memory] = collect_memory_info if include_memory

        debug_logger.info("State dump: #{context}", data: state_data)
        state_data
      end

      private

      def setup_debug_logger
        level = @level || :debug
        context = {
          component: 'debug_mode',
          debug_session: true,
          session_id: generate_session_id
        }

        logger = Darkk::Logger.with_context(**context)
        logger.level = level
        logger
      end

      def caller_component
        # Extract component name from caller
        location = caller_locations(3, 1)&.first
        return 'unknown' unless location

        if location.path.include?('/lib/darkk/')
          File.basename(location.path, '.rb')
        else
          'external'
        end
      end

      def collect_memory_info
        if defined?(ObjectSpace)
          {
            object_count: ObjectSpace.count_objects,
            gc_stats: GC.stat
          }
        else
          { available: false }
        end
      rescue
        { error: 'Unable to collect memory info' }
      end

      def collect_system_info
        {
          ruby_version: RUBY_VERSION,
          ruby_platform: RUBY_PLATFORM,
          load_average: (File.read('/proc/loadavg').strip rescue 'unavailable'),
          uptime: (File.read('/proc/uptime').strip rescue 'unavailable')
        }
      rescue
        { error: 'Unable to collect system info' }
      end

      def collect_environment_context
        {
          working_directory: Dir.pwd,
          ruby_version: RUBY_VERSION,
          environment_variables: ENV.select { |k, v| k.start_with?('DARKK_') },
          load_path_size: $LOAD_PATH.size,
          loaded_features_count: $LOADED_FEATURES.size
        }
      end

      def extract_backtrace_context(error, lines: 5)
        return {} unless error.backtrace

        relevant_backtrace = error.backtrace
          .select { |line| line.include?('/lib/darkk/') || line.include?('/bin/darkk') }
          .first(lines)

        {
          relevant_lines: relevant_backtrace,
          full_trace_length: error.backtrace.size,
          darkk_frames: relevant_backtrace.size
        }
      end

      def get_memory_usage
        return nil unless File.readable?('/proc/self/status')

        status_content = File.read('/proc/self/status')
        vmrss_line = status_content.lines.find { |line| line.start_with?('VmRSS:') }
        return nil unless vmrss_line

        # Extract memory in KB
        vmrss_line.scan(/\d+/).first&.to_i
      rescue
        nil
      end

      def should_trace_call?(tp)
        return false unless tp.path.include?('/lib/darkk/')
        return true if @filters.empty?

        @filters.any? do |filter|
          case filter
          when String
            tp.path.include?(filter)
          when Regexp
            tp.path.match?(filter)
          when Hash
            filter.all? do |key, value|
              case key
              when :class
                tp.defined_class&.name == value
              when :method
                tp.method_id == value
              when :file
                tp.path.include?(value)
              else
                false
              end
            end
          else
            false
          end
        end
      end

      def generate_session_id
        "debug-#{Time.now.to_i}-#{rand(10000)}"
      end
    end

    # Instance methods for object-specific debugging
    def initialize(component: nil, context: {})
      @component = component || self.class.name
      @context = context
    end

    attr_reader :component, :context

    # Debug log with instance context
    def debug(message, data: {}, **kwargs)
      self.class.debug(
        message,
        data: data.merge(@context),
        component: @component,
        **kwargs
      )
    end

    # Profile instance method execution
    def profile_method(method_name, *args, **kwargs)
      self.class.profile("#{@component}##{method_name}") do
        send(method_name, *args, **kwargs)
      end
    end

    # Add debug context to instance
    def with_debug_context(**additional_context)
      new_context = @context.merge(additional_context)
      self.class.new(component: @component, context: new_context)
    end
  end
end