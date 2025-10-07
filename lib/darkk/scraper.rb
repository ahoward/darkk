require_relative 'content_type_detector'
require_relative 'error_recovery'
require_relative 'performance_monitor'

module Darkk
  class Scraper
    include ErrorRecovery

    def initialize(config = {})
      tor_config = config[:tor] || {}
      @tor_client = TorClient.new(**tor_config)
      @parser = Parser.new
      @content_detector = ContentTypeDetector.new
      @max_retries = config.dig(:scraping, :retry_attempts) || 3
      @delay = config.dig(:scraping, :delay_between_requests) || 2

      # Initialize retry handler with exponential backoff
      @retry_handler = RetryHandler.new(
        max_retries: @max_retries,
        base_delay: @delay,
        max_delay: 30,
        circuit_breaker: CircuitBreaker.new("scraper_#{object_id}")
      )
    end
    
    def scrape(url, options = {})
      validate_url!(url)

      content = ScrapedContent.new(url: url, status: 'pending')

      # Track the entire scraping operation performance
      Darkk.performance_monitor.track_operation('scraping_operation', { url: url }) do
        # Use the enhanced retry handler
        result = @retry_handler.execute("scrape_#{url.hash}") do |attempt|
        content.retry_count = attempt

        response = @tor_client.fetch(url)

        if response[:error]
          content.error_message = response[:error]
          # Raise to trigger retry logic
          raise StandardError, response[:error]
        end
          
        if response[:body]
          # Use ContentTypeDetector for comprehensive content type detection
          headers_hash = response[:headers] || {}
          if response[:content_type]
            headers_hash['content-type'] = response[:content_type]
          end

          # Create detector with content type override if specified
          detector = if options[:content_type_override]
                       ContentTypeDetector.new(override_type: options[:content_type_override])
                     else
                       @content_detector
                     end

          detected_content_type = detector.detect(
            url: url,
            headers: headers_hash,
            content: response[:body]
          )

          parsed = @parser.parse(response[:body])
          content.status = 'success'
          content.status_code = response[:status_code]
          content.content_type = detected_content_type
          content.detection_method = detector.detection_method.to_s
          content.detection_confidence = detector.confidence
          content.original_headers = headers_hash.to_json
          content.content_hash = parsed[:content_hash]
          content.title = parsed[:title]
          content.meta_description = parsed[:meta_description]
          content.language = parsed[:language]
          content.content_size = parsed[:content_size]
          content.scraped_at = Time.now

          # Store the actual content body for database storage
          content.content_data = response[:body]

          content # Return content to complete the retry handler block
        else
          # No body in response
          raise StandardError, "No content in response"
        end
      end

      # Check if retry handler returned an error hash
      if result.is_a?(Hash) && result[:status] == 'error'
        content.status = 'failed'
        content.error_message = result[:message]
      end

        content
      end
    end
    
    private
    
    def validate_url!(url)
      raise ArgumentError, 'Invalid URL' unless url =~ /^https?:\/\/.+/i
    end
  end
end