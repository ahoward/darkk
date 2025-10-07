require_relative '../logger'

module Darkk
  module Search
    # Enhanced error classes with structured logging and contextual information
    # All errors include logging capabilities following constitutional requirements

    # Base error class for all search-related errors
    class SearchError < StandardError
      include Darkk::ErrorLogging

      attr_reader :error_code, :context, :retry_after, :logged_at

      def initialize(message = nil, error_code: nil, context: {}, retry_after: nil)
        super(message)
        @error_code = error_code
        @context = context.dup
        @retry_after = retry_after
        @logged_at = Time.now.utc

        log_error_creation
      end

      # Convert error to structured hash for API responses
      def to_hash
        {
          error: true,
          error_class: self.class.name,
          error_code: @error_code,
          message: message,
          retry_after: @retry_after,
          context: sanitize_context(@context),
          logged_at: @logged_at.iso8601
        }.compact
      end

      private

      def log_error_creation
        Darkk::Logger.error(
          "Search error created",
          data: {
            error_class: self.class.name,
            error_code: @error_code,
            message: message,
            context: sanitize_context(@context),
            retry_after: @retry_after
          },
          component: 'search_error'
        )
      end

      # Sanitize context to remove sensitive information
      def sanitize_context(ctx)
        sanitized = ctx.dup

        # Remove or hash query content to preserve privacy
        if sanitized.key?(:query)
          sanitized[:query_hash] = sanitized[:query].hash.abs.to_s(16)[0..8]
          sanitized.delete(:query)
        end

        # Remove other potentially sensitive fields
        %i[api_key token password].each do |field|
          sanitized.delete(field) if sanitized.key?(field)
        end

        sanitized
      end
    end

    # Provider-specific errors
    class ProviderError < SearchError
      attr_reader :provider_name, :provider_status, :response_time

      def initialize(message, provider_name:, error_code: nil, provider_status: nil,
                     response_time: nil, context: {}, retry_after: nil)
        @provider_name = provider_name
        @provider_status = provider_status
        @response_time = response_time

        enhanced_context = context.merge(
          provider_name: provider_name,
          provider_status: provider_status,
          response_time: response_time
        )

        super(message, error_code: error_code, context: enhanced_context, retry_after: retry_after)
      end
    end

    # Network-related errors with connection context
    class NetworkError < ProviderError
      attr_reader :connection_type, :proxy_used

      def initialize(message, provider_name:, connection_type: :unknown, proxy_used: false,
                     error_code: nil, context: {}, retry_after: nil)
        @connection_type = connection_type
        @proxy_used = proxy_used

        enhanced_context = context.merge(
          connection_type: connection_type,
          proxy_used: proxy_used
        )

        super(message, provider_name: provider_name, error_code: error_code,
              context: enhanced_context, retry_after: retry_after)
      end
    end

    # Timeout-specific errors with detailed timing information
    class TimeoutError < NetworkError
      attr_reader :timeout_duration, :timeout_type

      def initialize(message, provider_name:, timeout_duration: nil, timeout_type: :request,
                     error_code: 'TIMEOUT_ERROR', context: {}, retry_after: 30)
        @timeout_duration = timeout_duration
        @timeout_type = timeout_type

        enhanced_context = context.merge(
          timeout_duration: timeout_duration,
          timeout_type: timeout_type
        )

        super(message, provider_name: provider_name, connection_type: :timeout,
              error_code: error_code, context: enhanced_context, retry_after: retry_after)
      end
    end

    # Rate limiting errors with retry information
    class RateLimitError < ProviderError
      attr_reader :requests_remaining, :window_reset_time, :rate_limit

      def initialize(message, provider_name:, requests_remaining: 0, window_reset_time: nil,
                     rate_limit: nil, error_code: 'RATE_LIMIT_EXCEEDED', retry_after: 60)
        @requests_remaining = requests_remaining
        @window_reset_time = window_reset_time
        @rate_limit = rate_limit

        enhanced_context = {
          requests_remaining: requests_remaining,
          window_reset_time: window_reset_time&.iso8601,
          rate_limit: rate_limit
        }

        super(message, provider_name: provider_name, error_code: error_code,
              context: enhanced_context, retry_after: retry_after)
      end
    end

    # Validation errors for user input
    class ValidationError < SearchError
      attr_reader :validation_field, :validation_rule, :provided_value

      def initialize(message, validation_field: nil, validation_rule: nil, provided_value: nil,
                     error_code: 'VALIDATION_ERROR')
        @validation_field = validation_field
        @validation_rule = validation_rule
        @provided_value = provided_value

        context = {
          validation_field: validation_field,
          validation_rule: validation_rule,
          provided_value_type: provided_value&.class&.name
        }.compact

        super(message, error_code: error_code, context: context)
      end
    end

    # URL validation errors for onion URLs
    class OnionValidationError < ValidationError
      attr_reader :url, :validation_stage

      def initialize(message, url:, validation_stage: :format, error_code: 'INVALID_ONION_URL')
        @url = url
        @validation_stage = validation_stage

        context = {
          url_hash: url&.hash&.abs&.to_s(16)&.[](0..8), # Privacy-safe URL reference
          validation_stage: validation_stage,
          url_length: url&.length
        }

        super(message, validation_field: :url, validation_rule: :onion_format,
              provided_value: url, error_code: error_code)

        @context.merge!(context)
      end
    end

    # Provider unavailable errors with health check information
    class ProviderUnavailableError < ProviderError
      attr_reader :last_health_check, :consecutive_failures, :auto_disabled

      def initialize(message, provider_name:, last_health_check: nil, consecutive_failures: 0,
                     auto_disabled: false, error_code: 'PROVIDER_UNAVAILABLE', retry_after: 300)
        @last_health_check = last_health_check
        @consecutive_failures = consecutive_failures
        @auto_disabled = auto_disabled

        enhanced_context = {
          last_health_check: last_health_check&.iso8601,
          consecutive_failures: consecutive_failures,
          auto_disabled: auto_disabled
        }

        super(message, provider_name: provider_name, error_code: error_code,
              context: enhanced_context, retry_after: retry_after)
      end
    end

    # Search pipeline errors for orchestration failures
    class SearchPipelineError < SearchError
      attr_reader :pipeline_stage, :providers_attempted, :fallback_strategy

      def initialize(message, pipeline_stage:, providers_attempted: [], fallback_strategy: nil,
                     error_code: 'PIPELINE_ERROR')
        @pipeline_stage = pipeline_stage
        @providers_attempted = providers_attempted
        @fallback_strategy = fallback_strategy

        context = {
          pipeline_stage: pipeline_stage,
          providers_attempted: providers_attempted,
          providers_count: providers_attempted.length,
          fallback_strategy: fallback_strategy
        }

        super(message, error_code: error_code, context: context)
      end
    end
  end
end