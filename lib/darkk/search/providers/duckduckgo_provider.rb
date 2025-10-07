require_relative 'base'
require 'nokogiri'

module Darkk
  module Search
    module Providers
      class DuckduckgoProvider < Base
        def initialize(config = {})
          default_provider_config = {
            name: 'duckduckgo',
            endpoint: 'https://duckduckgo.com/',
            rate_limit: 100, # DuckDuckGo is more permissive
            timeout: 30,
            supports_onion_filtering: false,
            supports_metadata: true,
            requires_tor: false,
            active: true
          }

          super(default_provider_config.merge(config))
        end

        def search(query, options = {})
          start_time = Time.now

          begin
            # Validate parameters
            validate_search_params(query, options)

            # Check rate limiting
            rate_limit_response = handle_rate_limit
            return rate_limit_response if rate_limit_response

            # Build search URL
            search_url = build_search_url(query, options)

            # Make HTTP request
            http_response = make_http_request(search_url, options)

            # Check if request failed
            if http_response[:status_code] != 200
              return build_provider_unavailable_response(
                "HTTP #{http_response[:status_code]} error",
                'HTTP_ERROR'
              )
            end

            # Parse results
            results = parse_search_results(http_response[:body])

            # Apply limit
            limited_results = results.take(options[:limit])

            # Build successful response
            build_success_response(
              limited_results,
              results.length,
              Time.now - start_time,
              {
                instant_answer: false,
                search_url: search_url
              }
            )

          rescue ValidationError => e
            # Convert validation errors to ArgumentError for tests
            raise ArgumentError, e.message
          rescue => e
            handle_generic_error(e, Time.now - start_time)
          end
        end

        def health_check
          start_time = Time.now

          begin
            test_url = "#{@config[:endpoint]}?q=test"
            response = make_http_request(test_url, timeout: 10)

            if response[:status_code] == 200
              {
                status: 'healthy',
                data: {
                  provider_name: @config[:name],
                  endpoint: @config[:endpoint],
                  rate_limit: @config[:rate_limit],
                  response_time: Time.now - start_time,
                  last_checked: Time.now.iso8601
                }
              }
            else
              {
                status: 'unavailable',
                data: {
                  provider_name: @config[:name],
                  error_code: "HTTP_#{response[:status_code]}",
                  retry_recommended: true
                },
                errors: ["Health check failed with HTTP #{response[:status_code]}"]
              }
            end
          rescue => e
            {
              status: 'unavailable',
              data: {
                provider_name: @config[:name],
                error_code: 'HEALTH_CHECK_FAILED',
                retry_recommended: true
              },
              errors: ["Health check failed: #{e.message}"]
            }
          end
        end

        def configuration
          {
            status: 'success',
            data: {
              name: @config[:name],
              endpoint: @config[:endpoint],
              rate_limit: @config[:rate_limit],
              timeout: @config[:timeout],
              supports_onion_filtering: @config[:supports_onion_filtering],
              supports_metadata: @config[:supports_metadata],
              requires_tor: @config[:requires_tor],
              active: @config[:active]
            }
          }
        end

        private

        def build_search_url(query, options)
          # DuckDuckGo search URL format
          encoded_query = URI.encode_www_form_component(query)
          "#{@config[:endpoint]}?q=#{encoded_query}&format=html&no_redirect=1"
        end

        def parse_search_results(html_body)
          return [] unless html_body

          begin
            doc = Nokogiri::HTML(html_body)
            results = []
            rank = 1

            # DuckDuckGo uses different CSS selectors for results
            # This is a simplified parser - in reality, DuckDuckGo's HTML structure is complex
            doc.css('div.results_links, div.result, .web-result').each do |result_elem|
              url = extract_url(result_elem)
              next unless url

              title = extract_title(result_elem)
              description = extract_description(result_elem)

              results << {
                url: url,
                title: title,
                description: description,
                rank: rank,
                metadata: {
                  provider_specific_id: "duckduckgo_#{rank}"
                }
              }

              rank += 1
            end

            results
          rescue => e
            @logger&.error("Failed to parse DuckDuckGo results: #{e.message}")
            []
          end
        end

        def extract_url(element)
          # Try different possible URL selectors
          link = element.at_css('a') || element.at_css('.result__url') || element.at_css('[href]')
          return nil unless link

          href = link['href']
          return nil unless href

          # Clean up DuckDuckGo redirect URLs
          if href.start_with?('/l/?uddg=')
            # DuckDuckGo redirect format
            decoded = URI.decode_www_form_component(href.split('uddg=').last)
            decoded.split('&').first
          elsif href.start_with?('http')
            href
          else
            nil
          end
        end

        def extract_title(element)
          title_elem = element.at_css('a.result__a, .result__title a, h2 a, h3 a')
          title_elem&.text&.strip
        end

        def extract_description(element)
          desc_elem = element.at_css('.result__snippet, .snippet, .description')
          desc_elem&.text&.strip
        end
      end
    end
  end
end