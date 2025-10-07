require 'uri'

module Darkk
  module Search
    module Models
      # SearchQuery represents user's search input and parameters
      # Provides validation and sanitization for search requests
      class SearchQuery
        # Valid provider options
        VALID_PROVIDERS = %w[ahmia duckduckgo auto].freeze

        # Valid format options
        VALID_FORMATS = %w[text json csv].freeze

        # Validation ranges
        MIN_LIMIT = 1
        MAX_LIMIT = 100
        MIN_TIMEOUT = 1
        MAX_TIMEOUT = 120
        MIN_QUERY_LENGTH = 1
        MAX_QUERY_LENGTH = 500

        # Default values per specification
        DEFAULT_LIMIT = 20
        DEFAULT_PROVIDER = 'auto'
        DEFAULT_FORMAT = 'text'
        DEFAULT_TIMEOUT = 30

        attr_reader :query, :limit, :provider, :format, :timeout

        def initialize(query:, limit: DEFAULT_LIMIT, provider: DEFAULT_PROVIDER, format: DEFAULT_FORMAT, timeout: DEFAULT_TIMEOUT)
          @query = query
          @limit = limit.to_i
          @provider = provider.to_s.downcase
          @format = format.to_s.downcase
          @timeout = timeout.to_i

          validate!
        end

        # Boolean validation check
        def valid?
          validate!
          true
        rescue ArgumentError
          false
        end

        # Hash representation for logging
        def to_h
          {
            query: @query,
            limit: @limit,
            provider: @provider,
            format: @format,
            timeout: @timeout
          }
        end

        # Query with special characters escaped for URL parameters
        def sanitized_query
          return "" if @query.nil? || @query.empty?

          # Remove potentially dangerous characters and HTML tags
          sanitized = @query.gsub(/<[^>]*>/, '') # Remove HTML tags
          sanitized = sanitized.gsub(/[<>&"']/, '') # Remove dangerous chars
          sanitized = sanitized.strip

          # URL encode for safe parameter passing
          URI.encode_www_form_component(sanitized)
        end

        private

        def validate!
          validate_query!
          validate_limit!
          validate_provider!
          validate_format!
          validate_timeout!
        end

        def validate_query!
          if @query.nil? || @query.to_s.strip.empty?
            raise ArgumentError, "Query parameter is required and cannot be empty"
          end

          if @query.length < MIN_QUERY_LENGTH
            raise ArgumentError, "Query must be at least #{MIN_QUERY_LENGTH} character"
          end

          if @query.length > MAX_QUERY_LENGTH
            raise ArgumentError, "Query must be no more than #{MAX_QUERY_LENGTH} characters"
          end
        end

        def validate_limit!
          unless @limit.between?(MIN_LIMIT, MAX_LIMIT)
            raise ArgumentError, "Limit must be between #{MIN_LIMIT} and #{MAX_LIMIT}"
          end
        end

        def validate_provider!
          unless VALID_PROVIDERS.include?(@provider)
            raise ArgumentError, "Provider must be one of: #{VALID_PROVIDERS.join(', ')}"
          end
        end

        def validate_format!
          unless VALID_FORMATS.include?(@format)
            raise ArgumentError, "Format must be one of: #{VALID_FORMATS.join(', ')}"
          end
        end

        def validate_timeout!
          unless @timeout.between?(MIN_TIMEOUT, MAX_TIMEOUT)
            raise ArgumentError, "Timeout must be between #{MIN_TIMEOUT} and #{MAX_TIMEOUT}"
          end
        end
      end
    end
  end
end