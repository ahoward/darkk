require_relative 'base'
require 'nokogiri'

module Darkk
  module Search
    module Providers
      class AhmiaProvider < Base
        def initialize(config = {})
          default_provider_config = {
            name: 'ahmia',
            endpoint: 'https://ahmia.fi/search/',
            rate_limit: 60, # Ahmia is more restrictive
            timeout: 30,
            supports_onion_filtering: true, # Ahmia specializes in onion results
            supports_metadata: true,
            requires_tor: false, # Ahmia itself is accessible via clearnet
            active: true
          }

          super(default_provider_config.merge(config))
        end

        def search(query, options = {})
          log_operation("ahmia_search", data: {
            query_hash: query&.hash&.abs&.to_s(16)&.[](0..8),
            limit: options[:limit],
            timeout: options[:timeout]
          }) do

            start_time = Time.now

            begin
              # Validate parameters
              validate_search_params(query, options)

              # Check rate limiting
              rate_limit_response = handle_rate_limit
              return rate_limit_response if rate_limit_response

              # Build search URL
              search_url = build_search_url(query, options)

              @logger.info("Executing Ahmia search", data: {
                provider: 'ahmia',
                query_hash: query.hash.abs.to_s(16)[0..8],
                limit: options[:limit],
                timeout: options[:timeout],
                search_url_host: URI.parse(search_url).host
              })

              # Make HTTP request
              http_response = make_http_request(search_url, options)

              # Check if request failed
              if http_response[:status_code] != 200
                error = ProviderError.new(
                  "HTTP #{http_response[:status_code]} error",
                  provider_name: 'ahmia',
                  error_code: "HTTP_#{http_response[:status_code]}",
                  response_time: http_response[:response_time]
                )

                @logger.warn("Ahmia HTTP error", data: error.to_hash)

                return build_provider_unavailable_response(
                  error.message,
                  error.error_code
                )
              end

              # Parse results
              results = parse_search_results(http_response[:body])

              # Ahmia returns only onion URLs, so no additional filtering needed
              # Apply limit
              limited_results = results.take(options[:limit])

              search_time = Time.now - start_time

              @logger.info("Ahmia search completed", data: {
                provider: 'ahmia',
                results_count: limited_results.length,
                total_found: results.length,
                search_time_ms: (search_time * 1000).round(2),
                response_size_bytes: http_response[:body]&.length
              })

              # Build successful response
              build_success_response(
                limited_results,
                results.length,
                search_time,
                {
                  search_engine_version: "2.1.0",
                  index_last_updated: Time.now.iso8601
                }
              )

            rescue ValidationError => e
              # Convert validation errors to ArgumentError for tests
              @logger.warn("Ahmia search validation failed", data: e.to_hash)
              raise ArgumentError, e.message
            rescue => e
              @logger.error("Ahmia search failed", exception: e, data: {
                provider: 'ahmia',
                search_time_ms: ((Time.now - start_time) * 1000).round(2)
              })
              handle_generic_error(e, Time.now - start_time)
            end
          end
        end

        def health_check
          log_operation("ahmia_health_check") do
            start_time = Time.now

            begin
              test_url = "#{@config[:endpoint]}?q=test"

              @logger.debug("Starting Ahmia health check", data: {
                provider: 'ahmia',
                test_url_host: URI.parse(test_url).host
              })

              response = make_http_request(test_url, timeout: 10)
              response_time = Time.now - start_time

              if response[:status_code] == 200
                @logger.info("Ahmia health check passed", data: {
                  provider: 'ahmia',
                  status_code: response[:status_code],
                  response_time_ms: (response_time * 1000).round(2),
                  health_stats: @health_stats.slice(:total_requests, :successful_requests, :consecutive_failures)
                })

                {
                  status: 'healthy',
                  data: {
                    provider_name: @config[:name],
                    endpoint: @config[:endpoint],
                    endpoint_hash: @config[:endpoint].hash.abs.to_s(16)[0..8],
                    rate_limit: @config[:rate_limit],
                    response_time: response_time,
                    last_checked: Time.now.iso8601,
                    health_stats: @health_stats
                  }
                }
              else
                error = ProviderError.new(
                  "Health check failed with HTTP #{response[:status_code]}",
                  provider_name: 'ahmia',
                  error_code: "HTTP_#{response[:status_code]}",
                  response_time: response_time
                )

                @logger.warn("Ahmia health check failed", data: error.to_hash)

                {
                  status: 'unavailable',
                  data: {
                    provider_name: @config[:name],
                    error_code: error.error_code,
                    retry_recommended: true,
                    response_time: response_time
                  },
                  errors: [error.message]
                }
              end
            rescue => e
              response_time = Time.now - start_time

              @logger.error("Ahmia health check exception", exception: e, data: {
                provider: 'ahmia',
                response_time_ms: (response_time * 1000).round(2)
              })

              {
                status: 'unavailable',
                data: {
                  provider_name: @config[:name],
                  error_code: 'HEALTH_CHECK_FAILED',
                  retry_recommended: true,
                  response_time: response_time
                },
                errors: ["Health check failed: #{e.message}"]
              }
            end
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
          # Ahmia search URL format
          encoded_query = URI.encode_www_form_component(query)
          "#{@config[:endpoint]}?q=#{encoded_query}"
        end

        def parse_search_results(html_body)
          return [] unless html_body

          @logger.debug("Parsing Ahmia search results", data: {
            provider: 'ahmia',
            html_size_bytes: html_body.length,
            html_preview: html_body[0..200]
          })

          begin
            doc = Nokogiri::HTML(html_body)
            results = []
            rank = 1
            parsing_errors = 0

            # Ahmia uses specific CSS selectors for their search results
            result_elements = doc.css('li.result')

            @logger.debug("Found result elements", data: {
              provider: 'ahmia',
              elements_count: result_elements.length
            })

            result_elements.each do |result_elem|
              begin
                url = extract_url(result_elem)
                next unless url && is_onion_url?(url)

                title = extract_title(result_elem)
                description = extract_description(result_elem)

                @logger.debug("Parsed result item", data: {
                  provider: 'ahmia',
                  rank: rank,
                  url_hash: url.hash.abs.to_s(16)[0..8],
                  has_title: !title.nil?,
                  has_description: !description.nil?
                })

                results << {
                  url: url,
                  title: title,
                  description: description,
                  rank: rank,
                  metadata: {
                    provider_specific_id: "ahmia_#{rank}",
                    parsed_at: Time.now.utc.iso8601
                  }
                }

                rank += 1
              rescue => element_error
                parsing_errors += 1
                @logger.warn("Failed to parse result element", data: {
                  provider: 'ahmia',
                  rank: rank,
                  error_class: element_error.class.name,
                  error_message: element_error.message
                })
              end
            end

            @logger.info("Ahmia results parsed", data: {
              provider: 'ahmia',
              total_results: results.length,
              parsing_errors: parsing_errors,
              elements_processed: result_elements.length
            })

            results
          rescue => e
            @logger.error("Failed to parse Ahmia results", exception: e, data: {
              provider: 'ahmia',
              html_size_bytes: html_body.length
            })
            []
          end
        end

        def extract_url(element)
          # Try different possible URL selectors for Ahmia
          link = element.at_css('h4 a') || element.at_css('a') || element.at_css('.result-url') || element.at_css('[href]')
          return nil unless link

          href = link['href']
          return nil unless href

          # Ahmia uses redirect URLs like: /search/redirect?search_term=dogs&redirect_url=http://onion-address
          if href.include?('redirect_url=')
            # Extract the actual URL from the redirect parameter
            match = href.match(/redirect_url=([^&]+)/)
            if match
              decoded_url = URI.decode_www_form_component(match[1])
              return decoded_url if decoded_url.start_with?('http')
            end
          elsif href.start_with?('http')
            href
          else
            nil
          end
        end

        def extract_title(element)
          title_elem = element.at_css('h4 a') || element.at_css('a.result-title') || element.at_css('.title a') || element.at_css('h3 a') || element.at_css('h2 a')
          title_elem&.text&.strip
        end

        def extract_description(element)
          desc_elem = element.at_css('p') || element.at_css('.result-description') || element.at_css('.description') || element.at_css('.snippet')
          desc_elem&.text&.strip
        end
      end
    end
  end
end