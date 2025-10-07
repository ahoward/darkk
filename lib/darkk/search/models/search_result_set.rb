require 'json'
require 'csv'
require 'uri'
require 'set'

module Darkk
  module Search
    module Models
      class SearchResultSet
        # Onion URL validation patterns
        V2_ONION_REGEX = /^[a-z2-7]{16}\.onion$/i
        V3_ONION_REGEX = /^[a-z2-7]{56}\.onion$/i

        attr_accessor :results, :total_found, :provider_used, :search_time, :errors
        attr_reader :query

        def initialize(query:, results: [], total_found: 0, provider_used: nil, search_time: 0.0, errors: [])
          @query = query
          @original_query = query  # Store original query for proper access
          @results = results || []
          @total_found = total_found || 0
          @provider_used = provider_used
          @search_time = search_time || 0.0
          @errors = errors || []

          validate_results!
        end

        # Check if the result set is empty
        def empty?
          results.empty?
        end

        # Check if there are any errors
        def has_errors?
          !errors.empty?
        end

        # Check if search was successful
        def success?
          !has_errors? && !results.nil?
        end

        # Output as plain text (newline-separated URLs)
        def to_text
          results.map { |result| result.respond_to?(:url) ? result.url : result[:url] || result['url'] }.join("\n")
        end

        # Output as JSON
        def to_json(*args)
          {
            status: success? ? 'success' : 'error',
            data: {
              query: query_to_hash,
              results: results.map { |result| result_to_hash(result) },
              total_found: total_found,
              provider_used: provider_used,
              search_time: search_time,
              errors: errors
            },
            errors: errors
          }.to_json(*args)
        end

        # Output as CSV
        def to_csv
          CSV.generate do |csv|
            csv << ['url', 'title', 'description', 'provider', 'rank']

            results.each do |result|
              csv << [
                extract_field(result, :url, 'url'),
                extract_field(result, :title, 'title'),
                extract_field(result, :description, 'description'),
                extract_field(result, :provider, 'provider'),
                extract_field(result, :rank, 'rank')
              ]
            end
          end
        end

        # Remove duplicate URLs
        def filter_duplicates
          seen_urls = Set.new
          filtered_results = results.select do |result|
            url = extract_field(result, :url, 'url')
            if seen_urls.include?(url)
              false
            else
              seen_urls.add(url)
              true
            end
          end

          SearchResultSet.new(
            query: @original_query,
            results: filtered_results,
            total_found: total_found,
            provider_used: provider_used,
            search_time: search_time,
            errors: errors
          )
        end

        # Sort results by relevance (provider ranking)
        def sort_by_relevance
          sorted_results = results.sort_by do |result|
            extract_field(result, :rank, 'rank') || Float::INFINITY
          end

          SearchResultSet.new(
            query: @original_query,
            results: sorted_results,
            total_found: total_found,
            provider_used: provider_used,
            search_time: search_time,
            errors: errors
          )
        end

        # Calculate success rate (percentage of results without errors)
        def success_rate
          return 0.0 if results.empty?

          successful_results = results.count do |result|
            url = extract_field(result, :url, 'url')
            valid_onion_url?(url)
          end

          (successful_results.to_f / results.length) * 100.0
        end

        # Calculate average rank of results
        def average_rank
          return 0.0 if results.empty?

          ranks = results.map do |result|
            extract_field(result, :rank, 'rank')
          end.compact

          return 0.0 if ranks.empty?

          ranks.sum.to_f / ranks.length
        end

        # Compatibility methods for integration tests

        # Get array of URL strings (for CLI compatibility)
        def to_url_list
          results.map { |result| extract_field(result, :url, 'url') }.compact
        end

        # Convert to hash format (for CLI compatibility)
        def to_hash
          {
            query: query_to_hash[:query],
            total_found: total_found,
            onion_urls: results.map { |result| result_to_hash(result) },
            response_time: search_time,
            provider_used: provider_used,
            errors: errors
          }
        end

        # Format results for different output types (for CLI compatibility)
        def format(format_type)
          case format_type.to_sym
          when :json
            to_json
          when :urls
            to_url_list.join("\n")
          when :human
            format_human_readable
          else
            to_text
          end
        end

        # Test compatibility methods
        def status
          success? ? 'success' : 'error'
        end

        def onion_urls
          # Return array of result objects with URL access
          @onion_url_objects ||= results.map { |result| ResultObject.new(result) }
        end

        # Override query method to return string for integration test compatibility
        def query
          @original_query
        end

        def sanitized_query
          if @original_query.respond_to?(:sanitized_query)
            @original_query.sanitized_query
          elsif @original_query.is_a?(Hash)
            @original_query[:query] || @original_query['query'] || ''
          else
            @original_query.to_s
          end
        end

        def used_tor_proxy
          # This would be set by the search engine if Tor was used
          @used_tor_proxy || false
        end

        def used_tor_proxy=(value)
          @used_tor_proxy = value
        end

        def fallback_used
          @fallback_used || false
        end

        def fallback_used=(value)
          @fallback_used = value
        end

        def response_time
          search_time
        end

        def provider_errors
          errors.select { |error| error.include?('503') || error.include?('HTTP') }
        end

        private

        # Format results in human-readable format
        def format_human_readable
          output = []
          output << "Search Results"
          output << "=" * 50
          output << "Query: #{query_to_hash[:query]}"
          output << "Total found: #{total_found}"
          output << "Provider used: #{provider_used}"
          output << "Response time: #{search_time.round(3)}s"
          output << ""

          if results.empty?
            output << "No results found."
          else
            results.each_with_index do |result, index|
              output << "#{index + 1}. #{extract_field(result, :title, 'title') || 'No title'}"
              output << "   URL: #{extract_field(result, :url, 'url')}"
              description = extract_field(result, :description, 'description')
              output << "   Description: #{description}" if description && !description.empty?
              output << ""
            end
          end

          unless errors.empty?
            output << "Errors:"
            errors.each { |error| output << "  - #{error}" }
          end

          output.join("\n")
        end

        # Validate that all results contain valid onion URLs
        def validate_results!
          results.each do |result|
            url = extract_field(result, :url, 'url')
            unless valid_onion_url?(url)
              @errors << "Invalid onion URL found: #{url}"
            end
          end
        end

        # Check if URL is a valid onion address
        def valid_onion_url?(url)
          return false unless url.is_a?(String) && !url.empty?

          begin
            uri = URI.parse(url)
            domain = uri.host
            return false unless domain

            domain.match?(V2_ONION_REGEX) || domain.match?(V3_ONION_REGEX)
          rescue URI::InvalidURIError
            false
          end
        end

        # Convert query to hash representation
        def query_to_hash
          if @original_query.respond_to?(:to_h)
            @original_query.to_h
          elsif @original_query.is_a?(Hash)
            @original_query
          else
            # Fallback for when query is a simple string
            {
              query: @original_query.to_s,
              limit: 20,
              provider: 'auto',
              format: 'json',
              timeout: 30
            }
          end
        end

        # Convert result to hash representation
        def result_to_hash(result)
          if result.respond_to?(:to_h)
            result.to_h
          elsif result.is_a?(Hash)
            result
          else
            # Fallback for simple objects
            {
              url: extract_field(result, :url, 'url'),
              title: extract_field(result, :title, 'title'),
              description: extract_field(result, :description, 'description'),
              provider: extract_field(result, :provider, 'provider'),
              rank: extract_field(result, :rank, 'rank')
            }
          end
        end

        # Extract field from result object (handles both symbol and string keys, and method calls)
        def extract_field(result, symbol_key, string_key)
          if result.respond_to?(symbol_key)
            result.send(symbol_key)
          elsif result.is_a?(Hash)
            result[symbol_key] || result[string_key]
          else
            nil
          end
        end

        # Wrapper class to provide object-like access to result hashes
        class ResultObject
          def initialize(result_hash)
            @result = result_hash || {}
          end

          def url
            @result[:url] || @result['url']
          end

          def title
            @result[:title] || @result['title']
          end

          def description
            @result[:description] || @result['description']
          end

          def rank
            @result[:rank] || @result['rank']
          end

          def metadata
            @result[:metadata] || @result['metadata'] || {}
          end
        end
      end
    end
  end
end