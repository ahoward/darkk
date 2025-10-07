require_relative '../tor_client'
require_relative 'link_extractor'

module Darkk
  class Crawler
    class Worker
      attr_reader :id

      def initialize(session, queue, options, worker_id)
        @session = session
        @queue = queue
        @options = options
        @id = worker_id
        @running = false
        @idle = true
        @stop_requested = false
        @link_extractor = LinkExtractor.new(options)
        @tor_client = TorClient.new
      end

      def run
        @running = true
        @stop_requested = false

        while @running && !@stop_requested
          begin
            target = @queue.next_url

            if target.nil?
              @idle = true
              sleep(1)
              next
            end

            @idle = false
            process_target(target)

            # Apply delay between requests
            sleep(@options[:delay]) if @options[:delay] > 0

          rescue => e
            # Log error but continue processing
            puts "Worker #{@id} error: #{e.message}"
            sleep(1)
          end
        end

        @running = false
      end

      def stop
        @stop_requested = true
        @running = false
      end

      def idle?
        @idle
      end

      private

      def process_target(target)
        begin
          # Fetch content using existing TorClient
          response = @tor_client.fetch(target.url)

          if response[:body] # TorClient returns body directly on success
            content = response[:body]
            content_type = response[:content_type] || detect_content_type(response[:headers], content)
            content_size = content.length

            # Store content if requested
            scraped_content_id = nil
            if @options[:store_content]
              scraped_content_id = store_content(target.url, content, content_type)
            end

            # Mark as completed
            @queue.mark_completed(target,
              content_type: content_type,
              content_size: content_size,
              scraped_content_id: scraped_content_id
            )

            # Extract links if HTML content and within depth limits
            if should_extract_links?(target, content_type)
              extracted_urls = @link_extractor.extract(content, target.url)

              # Filter URLs based on configuration
              filtered_urls = filter_extracted_urls(extracted_urls, target)

              # Add URLs to queue for next depth level
              @queue.add_urls(filtered_urls, target.url, target.depth_level + 1)
            end

          end

        rescue => e
          # Handle any errors from TorClient (including HTTP errors)
          error_message = "Processing error: #{e.message}"
          @queue.mark_error(target, error_message)

          report_error(target, error_message)
        end
      end

      def detect_content_type(headers, content)
        # Try to get from headers first
        if headers && headers['content-type']
          return headers['content-type'].split(';').first.strip
        end

        # Fall back to content detection
        if content.start_with?('<!DOCTYPE', '<html', '<HTML')
          'text/html'
        elsif content.start_with?('{') || content.start_with?('[')
          'application/json'
        elsif content.start_with?('<?xml')
          'application/xml'
        else
          'text/plain'
        end
      end

      def should_extract_links?(target, content_type)
        return false unless content_type&.include?('html')
        return false if target.depth_level >= @options[:max_depth] - 1
        true
      end

      def filter_extracted_urls(urls, parent_target)
        filtered = []

        urls.each do |url|
          next if filtered.length >= @options[:max_breadth]

          # Skip if URL doesn't match include patterns
          if @options[:include_patterns].any?
            matches_include = @options[:include_patterns].any? { |pattern| url.match?(Regexp.new(pattern)) }
            next unless matches_include
          end

          # Skip if URL matches exclude patterns
          if @options[:exclude_patterns].any?
            matches_exclude = @options[:exclude_patterns].any? { |pattern| url.match?(Regexp.new(pattern)) }
            next if matches_exclude
          end

          # Skip external URLs if not following external links
          unless @options[:follow_external]
            parent_host = URI.parse(parent_target.url).host rescue nil
            url_host = URI.parse(url).host rescue nil
            next if parent_host && url_host && parent_host != url_host
          end

          filtered << url
        end

        filtered
      end

      def store_content(url, content, content_type)
        begin
          content_storage = ContentStorage.new
          headers = { 'content-type' => content_type }

          result = content_storage.store_content(
            url: url,
            content: content,
            headers: headers,
            metadata: { crawl_session_id: @session.id }
          )

          if result[:status] == 'success' && result[:scraped_content]
            result[:scraped_content].id
          else
            nil
          end
        rescue => e
          # Log error but don't fail the crawl
          puts "Content storage error for #{url}: #{e.message}" if @options[:verbose]
          nil
        end
      end

      def report_error(target, error_message)
        return unless @session.instance_variable_get(:@options)[:error_callback]

        error_data = {
          url: target.url,
          error_type: categorize_error(error_message),
          message: error_message,
          retry_count: target.retry_count,
          timestamp: Time.now,
          session_id: target.crawl_session_id,
          depth_level: target.depth_level
        }

        begin
          @session.instance_variable_get(:@options)[:error_callback].call(error_data)
        rescue => e
          # Ignore callback errors
        end
      end

      def categorize_error(error_message)
        case error_message
        when /DNS/, /nonexistent/, /resolve/
          :dns_error
        when /timeout/i
          :timeout_error
        when /HTTP error: 4/
          :client_error
        when /HTTP error: 5/
          :server_error
        when /connection/i
          :connection_error
        else
          :unknown_error
        end
      end
    end
  end
end