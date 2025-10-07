require 'net/http'
require 'uri'
require 'json'
require 'concurrent'
require 'socksify/http'
require_relative '../errors'
require_relative '../../logger'

module Darkk
  module Search
    module Providers
      class Base
        # Abstract base class for search providers
        # Provides common functionality and enforces interface contract
        include Darkk::OperationLogging

        attr_reader :config, :rate_limiter, :logger, :health_stats

        def initialize(config = {})
          @config = default_config.merge(config)
          @rate_limiter = setup_rate_limiter
          @logger = setup_logger
          @last_request_time = Time.now
          @health_stats = initialize_health_stats

          validate_config!
          log_provider_initialization
        end

        # Abstract interface methods - must be implemented by subclasses
        def search(query, options = {})
          raise NotImplementedError, "Subclasses must implement search method"
        end

        def health_check
          raise NotImplementedError, "Subclasses must implement health_check method"
        end

        def configuration
          raise NotImplementedError, "Subclasses must implement configuration method"
        end

        protected

        # Common functionality for all providers with comprehensive logging

        def validate_search_params(query, options)
          @logger.debug("Validating search parameters", data: {
            query_length: query&.length,
            options_keys: options.keys,
            provider: provider_name
          })

          # Query validation
          if query.nil?
            error = ValidationError.new("query is required",
              validation_field: :query,
              validation_rule: :presence,
              provided_value: query
            )
            @logger.warn("Query validation failed", data: error.to_hash)
            raise error
          end

          if query.empty?
            error = ValidationError.new("query cannot be empty",
              validation_field: :query,
              validation_rule: :not_empty,
              provided_value: query
            )
            @logger.warn("Query validation failed", data: error.to_hash)
            raise error
          end

          if query.length > 500
            error = ValidationError.new("query is too long (maximum 500 characters)",
              validation_field: :query,
              validation_rule: :max_length,
              provided_value: query
            )
            @logger.warn("Query validation failed", data: error.to_hash)
            raise error
          end

          # Options validation
          unless options.key?(:limit)
            error = ValidationError.new("limit is required",
              validation_field: :limit,
              validation_rule: :presence,
              provided_value: nil
            )
            @logger.warn("Options validation failed", data: error.to_hash)
            raise error
          end

          limit = options[:limit]
          if !limit.is_a?(Integer) || limit < 1
            error = ValidationError.new("limit must be minimum 1",
              validation_field: :limit,
              validation_rule: :minimum,
              provided_value: limit
            )
            @logger.warn("Options validation failed", data: error.to_hash)
            raise error
          end

          if limit > 100
            error = ValidationError.new("limit must be maximum 100",
              validation_field: :limit,
              validation_rule: :maximum,
              provided_value: limit
            )
            @logger.warn("Options validation failed", data: error.to_hash)
            raise error
          end

          # Timeout validation (optional)
          if options.key?(:timeout)
            timeout = options[:timeout]
            if !timeout.is_a?(Integer) || timeout < 1
              error = ValidationError.new("timeout must be minimum 1 second",
                validation_field: :timeout,
                validation_rule: :minimum,
                provided_value: timeout
              )
              @logger.warn("Options validation failed", data: error.to_hash)
              raise error
            end

            if timeout > 120
              error = ValidationError.new("timeout must be maximum 120 seconds",
                validation_field: :timeout,
                validation_rule: :maximum,
                provided_value: timeout
              )
              @logger.warn("Options validation failed", data: error.to_hash)
              raise error
            end
          end

          @logger.debug("Search parameters validated successfully", data: {
            query_hash: query.hash.abs.to_s(16)[0..8],
            limit: limit,
            timeout: options[:timeout],
            provider: provider_name
          })

          true
        end

        def handle_rate_limit
          if rate_limited?
            wait_time = calculate_retry_after

            error = RateLimitError.new(
              "Rate limit of #{@config[:rate_limit]} requests per minute exceeded",
              provider_name: provider_name,
              requests_remaining: 0,
              rate_limit: @config[:rate_limit],
              retry_after: wait_time
            )

            @logger.warn("Rate limit exceeded", data: error.to_hash)
            update_health_stats(:rate_limit_hit)

            return build_rate_limit_response(wait_time)
          end

          update_rate_limit_state
          @logger.debug("Rate limit check passed", data: {
            provider: provider_name,
            requests_in_window: @rate_limiter[:requests].length,
            rate_limit: @config[:rate_limit]
          })
          nil
        end

        def make_http_request(url, options = {})
          log_operation("http_request", data: {
            provider: provider_name,
            url_hash: url.hash.abs.to_s(16)[0..8],
            timeout: options[:timeout] || @config[:timeout] || 30,
            proxy_enabled: @config.dig(:tor_proxy, :host) ? true : false
          }) do

            start_time = Time.now
            timeout = options[:timeout] || @config[:timeout] || 30

            @logger.debug("Making HTTP request", data: {
              provider: provider_name,
              url_host: URI.parse(url).host,
              timeout: timeout,
              proxy_enabled: @config.dig(:tor_proxy, :host) ? true : false
            })

            begin
              response = http_client.get_response(url, timeout)
              response_time = Time.now - start_time

              @logger.info("HTTP request completed", data: {
                provider: provider_name,
                status_code: response.status_code,
                response_time_ms: (response_time * 1000).round(2),
                response_size_bytes: response.body&.length,
                headers_count: response.headers&.keys&.length
              })

              update_health_stats(:request_success, response_time)

              {
                body: response.body,
                status_code: response.status_code,
                response_time: response_time,
                headers: response.headers || {}
              }

            rescue Net::TimeoutError, Timeout::Error => e
              response_time = Time.now - start_time
              update_health_stats(:request_timeout, response_time)
              handle_timeout_error(e, response_time)
            rescue SocketError, Errno::ECONNREFUSED, Errno::EHOSTUNREACH => e
              response_time = Time.now - start_time
              update_health_stats(:connection_error, response_time)
              handle_connection_error(e, response_time)
            rescue => e
              response_time = Time.now - start_time
              update_health_stats(:request_error, response_time)
              handle_generic_error(e, response_time)
            end
          end
        end

        def filter_onion_urls(results)
          results.select { |result| is_onion_url?(result[:url]) }
        end

        def is_onion_url?(url)
          return false unless url.is_a?(String)

          begin
            uri = URI.parse(url)
            uri.host&.end_with?('.onion')
          rescue URI::InvalidURIError
            false
          end
        end

        def build_success_response(results, total_found, response_time, provider_metadata = {})
          {
            status: 'success',
            data: {
              results: results,
              total_found: total_found,
              response_time: response_time,
              provider_metadata: provider_metadata
            },
            errors: []
          }
        end

        def build_error_response(status, errors, data = nil)
          response = {
            status: status,
            errors: Array(errors)
          }

          response[:data] = data if data
          response
        end

        def build_rate_limit_response(retry_after)
          build_error_response(
            'rate_limited',
            [
              "Rate limit of #{@config[:rate_limit]} requests per minute exceeded",
              "Please wait #{retry_after} seconds before making another request"
            ],
            {
              retry_after: retry_after,
              requests_remaining: 0
            }
          )
        end

        def build_provider_unavailable_response(error_message, error_code = nil)
          build_error_response(
            'unavailable',
            [
              "Provider #{provider_name} is currently unavailable",
              error_message
            ],
            {
              provider_name: provider_name,
              error_code: error_code || 'UNKNOWN_ERROR',
              retry_recommended: true
            }
          )
        end

        private

        def default_config
          {
            rate_limit: 60, # requests per minute
            timeout: 30,    # seconds
            tor_proxy: {
              host: '127.0.0.1',
              port: 9050
            },
            user_agents: [
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
              'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36'
            ]
          }
        end

        def validate_config!
          required_fields = [:rate_limit, :timeout]

          required_fields.each do |field|
            unless @config.key?(field) && @config[field].is_a?(Integer) && @config[field] > 0
              raise ValidationError, "Invalid config: #{field} must be a positive integer"
            end
          end
        end

        def setup_rate_limiter
          # Simple in-memory rate limiter
          # In production, this might use Redis or similar
          {
            requests: [],
            window_start: Time.now
          }
        end

        def setup_logger
          # Create a provider-specific logger with context
          Darkk::Logger.with_context(
            component: 'search_provider',
            provider: provider_name
          )
        end

        def rate_limited?
          current_time = Time.now
          window_start = current_time - 60 # 1 minute window

          # Clean old requests
          @rate_limiter[:requests].reject! { |time| time < window_start }

          @rate_limiter[:requests].length >= @config[:rate_limit]
        end

        def calculate_retry_after
          return 60 if @rate_limiter[:requests].empty?

          oldest_request = @rate_limiter[:requests].min
          (60 - (Time.now - oldest_request)).ceil.clamp(1, 60)
        end

        def update_rate_limit_state
          @rate_limiter[:requests] << Time.now
          @last_request_time = Time.now
        end

        def http_client
          @http_client ||= create_http_client
        end

        def create_http_client
          # Create HTTP client with Tor proxy support
          HttpClient.new(
            proxy_host: @config.dig(:tor_proxy, :host),
            proxy_port: @config.dig(:tor_proxy, :port),
            user_agents: @config[:user_agents]
          )
        end

        def handle_timeout_error(error, response_time)
          timeout_error = TimeoutError.new(
            "Connection timeout after #{@config[:timeout]} seconds",
            provider_name: provider_name,
            timeout_duration: @config[:timeout],
            timeout_type: :request,
            retry_after: 30
          )

          @logger.error("Request timeout",
            data: timeout_error.to_hash.merge(response_time_ms: (response_time * 1000).round(2)),
            exception: error
          )

          build_provider_unavailable_response(
            timeout_error.message,
            timeout_error.error_code
          )
        end

        def handle_connection_error(error, response_time)
          network_error = NetworkError.new(
            "Connection failed: #{error.message}",
            provider_name: provider_name,
            connection_type: classify_connection_error(error),
            proxy_used: @config.dig(:tor_proxy, :host) ? true : false,
            error_code: 'CONNECTION_FAILED',
            retry_after: 60
          )

          @logger.error("Connection error",
            data: network_error.to_hash.merge(response_time_ms: (response_time * 1000).round(2)),
            exception: error
          )

          build_provider_unavailable_response(
            network_error.message,
            network_error.error_code
          )
        end

        def handle_generic_error(error, response_time)
          provider_error = ProviderError.new(
            "Internal provider error: #{error.message}",
            provider_name: provider_name,
            error_code: classify_generic_error(error),
            response_time: response_time,
            retry_after: 120
          )

          @logger.error("Provider error",
            data: provider_error.to_hash.merge(
              response_time_ms: (response_time * 1000).round(2),
              error_class: error.class.name
            ),
            exception: error
          )

          build_provider_unavailable_response(
            provider_error.message,
            provider_error.error_code
          )
        end

        def provider_name
          # Extract provider name from class name
          # e.g., Darkk::Search::Providers::AhmiaProvider -> 'ahmia'
          self.class.name.split('::').last.gsub(/Provider$/, '').downcase
        end

        # Initialize health statistics tracking
        def initialize_health_stats
          {
            total_requests: 0,
            successful_requests: 0,
            failed_requests: 0,
            timeout_requests: 0,
            rate_limit_hits: 0,
            connection_errors: 0,
            average_response_time: 0.0,
            last_request_at: nil,
            last_success_at: nil,
            last_error_at: nil,
            consecutive_failures: 0
          }
        end

        # Update health statistics
        def update_health_stats(event_type, response_time = nil)
          @health_stats[:total_requests] += 1
          @health_stats[:last_request_at] = Time.now.utc

          case event_type
          when :request_success
            @health_stats[:successful_requests] += 1
            @health_stats[:last_success_at] = Time.now.utc
            @health_stats[:consecutive_failures] = 0
            update_average_response_time(response_time) if response_time
          when :request_timeout
            @health_stats[:timeout_requests] += 1
            @health_stats[:failed_requests] += 1
            @health_stats[:last_error_at] = Time.now.utc
            @health_stats[:consecutive_failures] += 1
          when :connection_error
            @health_stats[:connection_errors] += 1
            @health_stats[:failed_requests] += 1
            @health_stats[:last_error_at] = Time.now.utc
            @health_stats[:consecutive_failures] += 1
          when :request_error
            @health_stats[:failed_requests] += 1
            @health_stats[:last_error_at] = Time.now.utc
            @health_stats[:consecutive_failures] += 1
          when :rate_limit_hit
            @health_stats[:rate_limit_hits] += 1
          end

          @logger.debug("Health stats updated", data: {
            provider: provider_name,
            event_type: event_type,
            stats_snapshot: @health_stats.slice(:total_requests, :successful_requests, :failed_requests, :consecutive_failures)
          })
        end

        # Update running average response time
        def update_average_response_time(response_time)
          current_avg = @health_stats[:average_response_time]
          success_count = @health_stats[:successful_requests]

          # Calculate new running average
          @health_stats[:average_response_time] =
            ((current_avg * (success_count - 1)) + response_time) / success_count
        end

        # Log provider initialization
        def log_provider_initialization
          @logger.info("Provider initialized", data: {
            provider: provider_name,
            config: sanitize_config_for_logging(@config),
            health_stats_initialized: true
          })
        end

        # Classify connection errors for better error categorization
        def classify_connection_error(error)
          case error
          when SocketError
            :dns_resolution_failed
          when Errno::ECONNREFUSED
            :connection_refused
          when Errno::EHOSTUNREACH
            :host_unreachable
          when Errno::ENETUNREACH
            :network_unreachable
          else
            :unknown_connection_error
          end
        end

        # Classify generic errors for structured error codes
        def classify_generic_error(error)
          case error
          when JSON::ParserError
            'INVALID_JSON_RESPONSE'
          when Nokogiri::XML::SyntaxError
            'INVALID_HTML_RESPONSE'
          when URI::InvalidURIError
            'INVALID_URI_ERROR'
          when Encoding::UndefinedConversionError
            'ENCODING_ERROR'
          else
            'INTERNAL_ERROR'
          end
        end

        # Sanitize configuration for safe logging (remove sensitive data)
        def sanitize_config_for_logging(config)
          safe_config = config.dup

          # Remove sensitive fields
          %i[api_key token password auth_token secret].each do |field|
            safe_config.delete(field) if safe_config.key?(field)
          end

          # Hash endpoint URLs for privacy
          if safe_config[:endpoint]
            safe_config[:endpoint_hash] = safe_config[:endpoint].hash.abs.to_s(16)[0..8]
            safe_config.delete(:endpoint)
          end

          safe_config
        end

        # Simple HTTP client wrapper with Tor proxy support
        class HttpClient
          def initialize(proxy_host: nil, proxy_port: nil, user_agents: [])
            @proxy_host = proxy_host
            @proxy_port = proxy_port
            @user_agents = user_agents || ['Mozilla/5.0 (compatible; DarkkBot/1.0)']
          end

          def get_response(url, timeout = 30)
            uri = URI.parse(url)

            http = if @proxy_host && @proxy_port
              Net::HTTP.SOCKSProxy(@proxy_host, @proxy_port)
            else
              Net::HTTP
            end

            response = http.start(
              uri.host,
              uri.port,
              use_ssl: uri.scheme == 'https',
              open_timeout: timeout,
              read_timeout: timeout
            ) do |client|
              request = Net::HTTP::Get.new(uri.request_uri)
              request['User-Agent'] = @user_agents.sample
              client.request(request)
            end

            HttpResponse.new(
              body: response.body,
              status_code: response.code.to_i,
              headers: response.to_hash
            )
          end
        end

        # Simple response wrapper
        class HttpResponse
          attr_reader :body, :status_code, :headers

          def initialize(body:, status_code:, headers: {})
            @body = body
            @status_code = status_code
            @headers = headers
          end
        end
      end
    end
  end
end