require_relative 'logger'

module Darkk
  # Enhanced error recovery system with exponential backoff, circuit breaker,
  # and intelligent retry strategies
  module ErrorRecovery
    include OperationLogging

    # Configuration for retry strategies
    module RetryConfig
      DEFAULT_MAX_RETRIES = 3
      DEFAULT_BASE_DELAY = 1
      DEFAULT_MAX_DELAY = 60
      DEFAULT_MULTIPLIER = 2
      DEFAULT_JITTER_FACTOR = 0.1

      # Circuit breaker configuration
      CIRCUIT_FAILURE_THRESHOLD = 5
      CIRCUIT_TIMEOUT = 60 # seconds
      CIRCUIT_HALF_OPEN_REQUESTS = 2
    end

    # Circuit breaker implementation
    class CircuitBreaker
      attr_reader :name, :state, :failure_count, :last_failure_time

      def initialize(name, failure_threshold: RetryConfig::CIRCUIT_FAILURE_THRESHOLD, timeout: RetryConfig::CIRCUIT_TIMEOUT)
        @name = name
        @state = :closed
        @failure_count = 0
        @failure_threshold = failure_threshold
        @timeout = timeout
        @last_failure_time = nil
        @half_open_attempts = 0
        @mutex = Mutex.new
      end

      def call(&block)
        @mutex.synchronize do
          case @state
          when :open
            if can_attempt_reset?
              @state = :half_open
              @half_open_attempts = 0
              Darkk::Logger.info("Circuit breaker transitioning to half-open", data: { name: @name })
            else
              raise CircuitOpenError, "Circuit breaker #{@name} is open"
            end
          when :half_open
            if @half_open_attempts >= RetryConfig::CIRCUIT_HALF_OPEN_REQUESTS
              # Too many half-open attempts, go back to open
              @state = :open
              raise CircuitOpenError, "Circuit breaker #{@name} is open (half-open limit reached)"
            end
            @half_open_attempts += 1
          end
        end

        begin
          result = yield
          on_success
          result
        rescue => e
          on_failure
          raise e
        end
      end

      def reset
        @mutex.synchronize do
          @state = :closed
          @failure_count = 0
          @last_failure_time = nil
          @half_open_attempts = 0
          Darkk::Logger.info("Circuit breaker reset", data: { name: @name })
        end
      end

      private

      def on_success
        @mutex.synchronize do
          if @state == :half_open
            @state = :closed
            @failure_count = 0
            Darkk::Logger.info("Circuit breaker closed after successful half-open", data: { name: @name })
          elsif @state == :closed && @failure_count > 0
            @failure_count -= 1
          end
        end
      end

      def on_failure
        @mutex.synchronize do
          @failure_count += 1
          @last_failure_time = Time.now

          if @failure_count >= @failure_threshold
            @state = :open
            Darkk::Logger.warn("Circuit breaker opened", data: {
              name: @name,
              failure_count: @failure_count,
              threshold: @failure_threshold
            })
          end
        end
      end

      def can_attempt_reset?
        @last_failure_time && (Time.now - @last_failure_time) > @timeout
      end
    end

    # Circuit breaker error
    class CircuitOpenError < StandardError; end

    # Enhanced retry mechanism with exponential backoff
    class RetryHandler
      include Darkk::OperationLogging

      def initialize(max_retries: RetryConfig::DEFAULT_MAX_RETRIES,
                     base_delay: RetryConfig::DEFAULT_BASE_DELAY,
                     max_delay: RetryConfig::DEFAULT_MAX_DELAY,
                     multiplier: RetryConfig::DEFAULT_MULTIPLIER,
                     jitter: RetryConfig::DEFAULT_JITTER_FACTOR,
                     circuit_breaker: nil)
        @max_retries = max_retries
        @base_delay = base_delay
        @max_delay = max_delay
        @multiplier = multiplier
        @jitter = jitter
        @circuit_breaker = circuit_breaker
      end

      def execute(operation_name = 'operation', &block)
        attempt = 0
        last_error = nil

        log_operation("retry_handler.#{operation_name}", data: { max_retries: @max_retries }) do
          begin
            loop do
              attempt += 1

              begin
                # Use circuit breaker if available
                if @circuit_breaker
                  return @circuit_breaker.call { yield(attempt) }
                else
                  return yield(attempt)
                end
              rescue CircuitOpenError => e
                # Circuit is open, fail immediately
                log_retry_failure(operation_name, attempt, e, circuit_open: true)
                raise e
              rescue => e
                last_error = e

                if should_retry?(e, attempt)
                  delay = calculate_delay(attempt)
                  log_retry_attempt(operation_name, attempt, e, delay)
                  sleep(delay)
                else
                  log_retry_failure(operation_name, attempt, e)
                  raise e
                end
              end
            end
          rescue => e
            {
              status: 'error',
              error: e.class.name,
              message: e.message,
              attempts: attempt,
              last_error: last_error&.message
            }
          end
        end
      end

      private

      def should_retry?(error, attempt)
        return false if attempt >= @max_retries

        # Determine if error is retryable
        case error
        when Errno::ECONNREFUSED, Errno::ETIMEDOUT, Errno::ENETUNREACH
          true
        when Net::ReadTimeout, Net::OpenTimeout
          true
        when OpenSSL::SSL::SSLError
          # Retry SSL errors but not certificate errors
          !error.message.include?('certificate')
        when StandardError
          # Check if error has retry information
          if error.respond_to?(:retryable?)
            error.retryable?
          else
            # Default to not retrying unknown errors
            false
          end
        else
          false
        end
      end

      def calculate_delay(attempt)
        # Exponential backoff with jitter
        delay = [@base_delay * (@multiplier ** (attempt - 1)), @max_delay].min

        # Add jitter to prevent thundering herd
        jitter_amount = delay * @jitter * (rand * 2 - 1) # ±jitter%
        delay + jitter_amount
      end

      def log_retry_attempt(operation, attempt, error, delay)
        Darkk::Logger.warn("Retrying operation", data: {
          operation: operation,
          attempt: attempt,
          max_retries: @max_retries,
          error_class: error.class.name,
          error_message: error.message,
          delay_seconds: delay.round(2)
        })
      end

      def log_retry_failure(operation, attempt, error, circuit_open: false)
        Darkk::Logger.error("Retry exhausted", data: {
          operation: operation,
          attempts: attempt,
          max_retries: @max_retries,
          error_class: error.class.name,
          error_message: error.message,
          circuit_open: circuit_open
        })
      end
    end

    # Fallback handler for graceful degradation
    class FallbackHandler
      def initialize(primary, fallback = nil)
        @primary = primary
        @fallback = fallback
        @fallback_active = false
      end

      def execute(&block)
        begin
          result = @primary.call { yield }
          @fallback_active = false
          result
        rescue => primary_error
          if @fallback
            Darkk::Logger.warn("Primary failed, using fallback", data: {
              primary_error: primary_error.message
            })
            @fallback_active = true

            begin
              @fallback.call { yield }
            rescue => fallback_error
              # Both failed, return structured error
              {
                status: 'error',
                primary_error: primary_error.message,
                fallback_error: fallback_error.message,
                message: 'Both primary and fallback operations failed'
              }
            end
          else
            raise primary_error
          end
        end
      end

      def fallback_active?
        @fallback_active
      end
    end

    # Error recovery strategies
    module RecoveryStrategies
      # Automatic recovery with cleanup
      def self.with_cleanup(cleanup_proc = nil, &block)
        begin
          yield
        rescue => e
          if cleanup_proc
            begin
              cleanup_proc.call(e)
            rescue => cleanup_error
              Darkk::Logger.error("Cleanup failed", data: {
                original_error: e.message,
                cleanup_error: cleanup_error.message
              })
            end
          end
          raise e
        end
      end

      # Bulkhead pattern for resource isolation
      def self.with_bulkhead(resource_name, max_concurrent = 10, &block)
        @bulkheads ||= {}
        @bulkheads[resource_name] ||= Queue.new

        if @bulkheads[resource_name].size >= max_concurrent
          raise StandardError, "Bulkhead limit reached for #{resource_name}"
        end

        @bulkheads[resource_name] << true
        begin
          yield
        ensure
          @bulkheads[resource_name].pop
        end
      end

      # Timeout with automatic retry
      def self.with_timeout(timeout_seconds, retries: 1, &block)
        attempt = 0
        begin
          attempt += 1
          Timeout.timeout(timeout_seconds) { yield }
        rescue Timeout::Error => e
          if attempt < retries
            Darkk::Logger.warn("Operation timed out, retrying", data: {
              attempt: attempt,
              timeout: timeout_seconds
            })
            retry
          else
            raise e
          end
        end
      end

      # Rate limiting with token bucket
      def self.with_rate_limit(bucket_name, tokens_per_second = 10, &block)
        @rate_limiters ||= {}
        @rate_limiters[bucket_name] ||= {
          tokens: tokens_per_second,
          last_refill: Time.now,
          mutex: Mutex.new
        }

        limiter = @rate_limiters[bucket_name]

        limiter[:mutex].synchronize do
          # Refill tokens
          now = Time.now
          elapsed = now - limiter[:last_refill]
          limiter[:tokens] = [limiter[:tokens] + (elapsed * tokens_per_second), tokens_per_second].min
          limiter[:last_refill] = now

          # Check if token available
          if limiter[:tokens] >= 1
            limiter[:tokens] -= 1
            yield
          else
            wait_time = 1.0 / tokens_per_second
            sleep(wait_time)
            limiter[:tokens] = 0
            yield
          end
        end
      end
    end

    # Module methods for direct inclusion
    def with_retry(options = {}, &block)
      handler = RetryHandler.new(**options)
      handler.execute(&block)
    end

    def with_circuit_breaker(name, &block)
      @circuit_breakers ||= {}
      @circuit_breakers[name] ||= CircuitBreaker.new(name)
      @circuit_breakers[name].call(&block)
    end

    def with_fallback(fallback_block = nil, &block)
      handler = FallbackHandler.new(
        ->(&b) { b.call },
        fallback_block ? ->(&b) { fallback_block.call } : nil
      )
      handler.execute(&block)
    end

    def reset_circuit_breaker(name)
      @circuit_breakers ||= {}
      @circuit_breakers[name]&.reset
    end
  end
end