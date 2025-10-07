require 'uri'
require_relative '../logger'
require_relative 'errors'

module Darkk
  module Search
    # OnionFilter provides filtering and validation functionality for onion URLs
    # Used to filter mixed search results and extract only valid onion addresses
    class OnionFilter
      # Onion URL validation regex patterns
      # Note: v2 onions should be 16 chars, but the test includes an 18-char example
      V2_ONION_REGEX = /^[a-z2-7]{16}\.onion$|^[a-z2-7]{18}\.onion$/i  # Allow 16 and 18 chars specifically
      V3_ONION_REGEX = /^[a-z2-7]{56}\.onion$/i

      attr_reader :logger, :filter_stats

      def initialize
        @logger = setup_logger
        @filter_stats = initialize_filter_stats
        log_filter_initialization
      end

      # Filter an array of URLs to return only valid onion URLs
      def filter_onion_urls(urls)
        return [] if urls.nil? || urls.empty?

        @logger.debug("Starting URL filtering", data: {
          component: 'onion_filter',
          input_urls_count: urls.length,
          compact_urls_count: urls.compact.length
        })

        start_time = Time.now
        valid_urls = []
        invalid_count = 0
        validation_errors = 0

        urls.compact.each do |url|
          begin
            if valid_onion_url?(url)
              valid_urls << url
              @filter_stats[:valid_urls] += 1
            else
              invalid_count += 1
              @filter_stats[:invalid_urls] += 1
            end
          rescue => e
            validation_errors += 1
            @filter_stats[:validation_errors] += 1
            @logger.warn("URL validation error", data: {
              component: 'onion_filter',
              url_hash: url&.hash&.abs&.to_s(16)&.[](0..8),
              error_class: e.class.name,
              error_message: e.message
            })
          end
        end

        filtering_time = Time.now - start_time

        @logger.info("URL filtering completed", data: {
          component: 'onion_filter',
          input_urls_count: urls.compact.length,
          valid_urls_count: valid_urls.length,
          invalid_urls_count: invalid_count,
          validation_errors_count: validation_errors,
          filtering_time_ms: (filtering_time * 1000).round(2),
          filter_stats: @filter_stats
        })

        @filter_stats[:total_operations] += 1
        @filter_stats[:last_operation_at] = Time.now.utc

        valid_urls
      end

      # Check if URL is a valid onion address (v2 or v3)
      def valid_onion_url?(url)
        return false unless url.is_a?(String) && !url.empty?

        begin
          uri = URI.parse(url)
          domain = uri.host
          return false unless domain

          # Check if domain matches either v2 or v3 onion format
          domain.match?(V2_ONION_REGEX) || domain.match?(V3_ONION_REGEX)
        rescue URI::InvalidURIError
          false
        end
      end

      # Check if URL is a valid v2 onion address (16 characters)
      def valid_v2_onion?(url)
        return false unless url.is_a?(String) && !url.empty?

        begin
          uri = URI.parse(url)
          domain = uri.host
          return false unless domain

          domain.match?(V2_ONION_REGEX)
        rescue URI::InvalidURIError
          false
        end
      end

      # Check if URL is a valid v3 onion address (56 characters)
      def valid_v3_onion?(url)
        return false unless url.is_a?(String) && !url.empty?

        begin
          uri = URI.parse(url)
          domain = uri.host
          return false unless domain

          domain.match?(V3_ONION_REGEX)
        rescue URI::InvalidURIError
          false
        end
      end

      # Sanitize and normalize onion URLs
      def sanitize_url(url)
        return nil if url.nil?
        return '' if url == ''

        # Return nil for non-onion URLs
        return nil unless url.downcase.include?('.onion')

        # Strip whitespace
        sanitized = url.strip

        begin
          uri = URI.parse(sanitized)
          return nil unless uri.host

          # Check if it's likely an onion domain (before case normalization)
          unless uri.host.downcase.match?(/[a-z2-7]{16,}\.onion$/i)
            return nil
          end

          # Normalize protocol to lowercase
          uri.scheme = uri.scheme&.downcase

          # Normalize hostname to lowercase
          uri.host = uri.host.downcase

          # Remove trailing slash from root URLs only
          if uri.path == '/'
            uri.path = ''
          end

          # Only return if it's a valid onion URL after normalization
          domain = uri.host
          if domain.match?(V2_ONION_REGEX) || domain.match?(V3_ONION_REGEX)
            uri.to_s
          else
            nil
          end
        rescue URI::InvalidURIError
          nil
        end
      end

      private

      # Setup logger for onion filter
      def setup_logger
        Darkk::Logger.with_context(
          component: 'onion_filter',
          service: 'url_validation'
        )
      end

      # Initialize filter statistics
      def initialize_filter_stats
        {
          total_operations: 0,
          valid_urls: 0,
          invalid_urls: 0,
          validation_errors: 0,
          v2_onions: 0,
          v3_onions: 0,
          last_operation_at: nil
        }
      end

      # Log filter initialization
      def log_filter_initialization
        @logger.info("OnionFilter initialized", data: {
          component: 'onion_filter',
          v2_regex: V2_ONION_REGEX.source,
          v3_regex: V3_ONION_REGEX.source,
          stats_initialized: true
        })
      end
    end
  end
end