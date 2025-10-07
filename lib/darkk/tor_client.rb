require 'net/http'
require 'socksify/http'
require_relative 'error_recovery'
require_relative 'logger'
require_relative 'performance_monitor'

module Darkk
  class TorClient
    include ErrorRecovery
    include OperationLogging

    def initialize(host: '127.0.0.1', port: 9050, timeout: 30, config: {})
      @host = host
      @port = port
      @timeout = timeout
      @max_retries = config.dig(:retry_attempts) || 3
      @base_delay = config.dig(:retry_delay) || 1

      # Initialize retry handler with circuit breaker
      @retry_handler = RetryHandler.new(
        max_retries: @max_retries,
        base_delay: @base_delay,
        max_delay: 30,
        circuit_breaker: CircuitBreaker.new("tor_client_#{object_id}")
      )

      # Register with health monitor
      Darkk.health_monitor.register_component("tor_client", health_check_proc)
    end
    
    def fetch(url)
      uri = URI(url)

      log_operation("tor_client.fetch", data: { url: url, host: @host, port: @port }) do
        Darkk.performance_monitor.track_operation('tor_fetch', { url: url, host: uri.host }) do
          result = @retry_handler.execute("fetch_#{uri.host}") do |attempt|
          Darkk::Logger.debug("Attempting to fetch", data: { url: url, attempt: attempt })

          Net::HTTP.SOCKSProxy(@host, @port).start(uri.host, uri.port,
            use_ssl: uri.scheme == 'https',
            open_timeout: @timeout,
            read_timeout: @timeout) do |http|

            request = Net::HTTP::Get.new(uri.request_uri)
            request['User-Agent'] = random_user_agent

            response = http.request(request)

            # Check for successful response
            if response.code.to_i >= 200 && response.code.to_i < 400
              Darkk.health_monitor.mark_healthy("tor_client", {
                last_fetch_url: url,
                status_code: response.code.to_i
              })

              return {
                body: response.body,
                status_code: response.code.to_i,
                content_type: response['Content-Type'],
                headers: response.to_hash
              }
            else
              # HTTP error - mark as degraded and retry
              error_msg = "HTTP #{response.code}: #{response.message}"
              Darkk.health_monitor.mark_unhealthy("tor_client", error_msg, {
                url: url,
                status_code: response.code.to_i
              })
              raise StandardError, error_msg
            end
          end
        end

        # Check if retry handler returned an error
        if result.is_a?(Hash) && result[:status] == 'error'
          Darkk.health_monitor.mark_unhealthy("tor_client", result[:message], { url: url })
          return {
            body: nil,
            status_code: 0,
            error: result[:message],
            attempts: result[:attempts]
          }
        end

          result
        end
      end
    rescue CircuitOpenError => e
      Darkk.health_monitor.mark_unhealthy("tor_client", e.message, { url: url, circuit_open: true })
      {
        body: nil,
        status_code: 0,
        error: "Circuit breaker open: #{e.message}"
      }
    rescue => e
      Darkk.health_monitor.mark_unhealthy("tor_client", e.message, { url: url, exception: e.class.name })
      Darkk::Logger.error("Tor client fetch failed", data: { url: url, error: e.message })
      {
        body: nil,
        status_code: 0,
        error: e.message
      }
    end
    
    # Check Tor connectivity
    def check_connectivity
      test_url = "http://3g2upl4pq6kufc4m.onion" # DuckDuckGo onion (safe test)

      begin
        result = fetch(test_url)
        { healthy: !result[:error], metadata: { test_url: test_url, status_code: result[:status_code] } }
      rescue => e
        { healthy: false, error: e.message, metadata: { test_url: test_url } }
      end
    end

    # Reset circuit breaker for this client
    def reset_circuit_breaker
      @retry_handler&.instance_variable_get(:@circuit_breaker)&.reset
    end

    # Get client status
    def status
      {
        host: @host,
        port: @port,
        timeout: @timeout,
        max_retries: @max_retries,
        circuit_breaker_state: @retry_handler&.instance_variable_get(:@circuit_breaker)&.state
      }
    end

    private

    def health_check_proc
      proc { check_connectivity }
    end

    def random_user_agent
      agents = [
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36',
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36',
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36'
      ]
      agents.sample
    end
  end
end