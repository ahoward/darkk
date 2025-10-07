require 'json'
require 'time'

module Darkk
  # Structured JSONL logger that outputs to stderr following constitutional requirements
  # All log messages are written as JSON lines to stderr for observability
  class Logger
    LOG_LEVELS = {
      debug: 0,
      info: 1,
      warn: 2,
      error: 3,
      fatal: 4
    }.freeze

    attr_reader :level, :context

    def initialize(level: :info, context: {})
      @level = normalize_level(level)
      @context = context.dup
      @mutex = Mutex.new
    end

    # Log debug message with optional data
    def debug(message, data: {}, **kwargs)
      log(:debug, message, data: data, **kwargs)
    end

    # Log info message with optional data
    def info(message, data: {}, **kwargs)
      log(:info, message, data: data, **kwargs)
    end

    # Log warning message with optional data
    def warn(message, data: {}, **kwargs)
      log(:warn, message, data: data, **kwargs)
    end

    # Log error message with optional data and exception
    def error(message, data: {}, exception: nil, **kwargs)
      log_data = data.dup

      if exception
        log_data[:exception] = {
          class: exception.class.name,
          message: exception.message,
          backtrace: exception.backtrace
        }
      end

      log(:error, message, data: log_data, **kwargs)
    end

    # Log fatal error message - system cannot continue
    def fatal(message, data: {}, exception: nil, **kwargs)
      log_data = data.dup

      if exception
        log_data[:exception] = {
          class: exception.class.name,
          message: exception.message,
          backtrace: exception.backtrace
        }
      end

      log(:fatal, message, data: log_data, **kwargs)
    end

    # Log operation start with timing context
    def operation_start(operation, data: {}, **kwargs)
      log_data = data.merge(
        operation: operation,
        operation_status: 'started',
        operation_id: generate_operation_id
      )

      info("Operation started: #{operation}", data: log_data, **kwargs)
      log_data[:operation_id]
    end

    # Log operation completion with timing
    def operation_complete(operation, operation_id: nil, duration: nil, data: {}, **kwargs)
      log_data = data.merge(
        operation: operation,
        operation_status: 'completed',
        operation_id: operation_id,
        duration_ms: duration
      )

      info("Operation completed: #{operation}", data: log_data, **kwargs)
    end

    # Log operation failure with error context
    def operation_failed(operation, operation_id: nil, duration: nil, exception: nil, data: {}, **kwargs)
      log_data = data.merge(
        operation: operation,
        operation_status: 'failed',
        operation_id: operation_id,
        duration_ms: duration
      )

      error("Operation failed: #{operation}", data: log_data, exception: exception, **kwargs)
    end

    # Create child logger with additional context
    def with_context(**additional_context)
      new_context = @context.merge(additional_context)
      self.class.new(level: @level, context: new_context)
    end

    # Set log level
    def level=(new_level)
      @level = normalize_level(new_level)
    end

    # Check if level would be logged
    def will_log?(check_level)
      LOG_LEVELS[normalize_level(check_level)] >= LOG_LEVELS[@level]
    end

    private

    # Core logging method that formats and outputs JSONL to stderr
    def log(level, message, data: {}, component: nil, **kwargs)
      return unless will_log?(level)

      @mutex.synchronize do
        log_entry = build_log_entry(level, message, data, component, **kwargs)
        $stderr.puts JSON.generate(log_entry)
        $stderr.flush
      end
    rescue => e
      # Fallback logging if JSON generation fails
      $stderr.puts "LOGGER_ERROR: Failed to generate log entry: #{e.message}"
      $stderr.puts "ORIGINAL_MESSAGE: #{message}"
      $stderr.flush
    end

    # Build structured log entry following JSONL format
    def build_log_entry(level, message, data, component, **kwargs)
      {
        timestamp: Time.now.utc.iso8601,
        level: level.to_s.upcase,
        message: message,
        component: component || infer_component,
        pid: Process.pid,
        thread_id: Thread.current.object_id,
        data: data.empty? ? nil : data,
        context: @context.empty? ? nil : @context
      }.merge(kwargs).compact
    end

    # Infer component name from caller
    def infer_component
      caller_locations(4, 1)&.first&.label || 'unknown'
    end

    # Normalize log level input
    def normalize_level(level)
      case level
      when Symbol
        level
      when String
        level.downcase.to_sym
      when Integer
        LOG_LEVELS.key(level) || :info
      else
        :info
      end
    end

    # Generate unique operation ID for tracking
    def generate_operation_id
      "#{Time.now.to_f}-#{rand(10000)}"
    end

    class << self
      # Global logger instance
      def instance
        @instance ||= new
      end

      # Configure global logger
      def configure(level: :info, context: {})
        @instance = new(level: level, context: context)
      end

      # Delegate logging methods to global instance
      [:debug, :info, :warn, :error, :fatal].each do |method|
        define_method(method) do |*args, **kwargs|
          instance.send(method, *args, **kwargs)
        end
      end

      # Delegate operation tracking methods to global instance
      [:operation_start, :operation_complete, :operation_failed].each do |method|
        define_method(method) do |*args, **kwargs|
          instance.send(method, *args, **kwargs)
        end
      end

      # Create logger with context
      def with_context(**context)
        instance.with_context(**context)
      end
    end
  end

  # Error classes with structured logging support
  module ErrorLogging
    def self.included(base)
      base.extend(ClassMethods)
    end

    module ClassMethods
      # Log error creation with context
      def log_error_creation(message, context: {}, exception: nil)
        Darkk::Logger.error(
          "Error created: #{self.name}",
          data: {
            error_class: self.name,
            error_message: message,
            context: context
          },
          exception: exception,
          component: 'error_creation'
        )
      end
    end

    # Initialize error with logging
    def initialize(message = nil, context: {}, cause: nil)
      self.class.log_error_creation(message, context: context, exception: cause)
      super(message)
      @context = context
      @logged_at = Time.now.utc
    end

    attr_reader :context, :logged_at

    # Get structured error information
    def to_structured_hash
      {
        error_class: self.class.name,
        message: message,
        context: @context,
        logged_at: @logged_at&.iso8601,
        backtrace: backtrace
      }
    end

    # Log error when it's handled
    def log_handling(handler: nil, action: nil, data: {})
      Darkk::Logger.warn(
        "Error handled: #{self.class.name}",
        data: {
          error_class: self.class.name,
          error_message: message,
          handler: handler,
          action: action,
          original_context: @context
        }.merge(data),
        component: 'error_handling'
      )
    end

    # Log error when it's being recovered from
    def log_recovery(strategy: nil, data: {})
      Darkk::Logger.info(
        "Error recovery attempted: #{self.class.name}",
        data: {
          error_class: self.class.name,
          error_message: message,
          recovery_strategy: strategy,
          original_context: @context
        }.merge(data),
        component: 'error_recovery'
      )
    end
  end

  # Helper module for consistent operation timing and logging
  module OperationLogging
    # Execute block with automatic operation logging and timing
    def self.log_operation(operation_name, logger: Darkk::Logger, data: {}, component: nil)
      operation_id = logger.operation_start(operation_name, data: data, component: component)
      start_time = Time.now

      begin
        result = yield
        duration = ((Time.now - start_time) * 1000).round(2)
        logger.operation_complete(operation_name, operation_id: operation_id, duration: duration, data: data, component: component)
        result
      rescue => e
        duration = ((Time.now - start_time) * 1000).round(2)
        logger.operation_failed(operation_name, operation_id: operation_id, duration: duration, exception: e, data: data, component: component)
        raise
      end
    end

    # Execute block with operation logging using instance logger
    def log_operation(operation_name, logger: nil, data: {}, component: nil)
      actual_logger = logger || (respond_to?(:logger) ? self.logger : Darkk::Logger)
      OperationLogging.log_operation(operation_name, logger: actual_logger, data: data, component: component) do
        yield
      end
    end
  end
end
