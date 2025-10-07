require 'uri'

module Darkk
  module Search
    module Models
      # SearchResult represents an individual onion URL result from search provider
      # Provides validation, normalization, and formatting for search results
      class SearchResult
        # Onion URL validation regex patterns
        V2_ONION_REGEX = /^[a-z2-7]{16}\.onion$/i
        V3_ONION_REGEX = /^[a-z2-7]{56}\.onion$/i

        # Valid provider options
        VALID_PROVIDERS = %w[ahmia duckduckgo].freeze

        attr_reader :url, :title, :description, :provider, :rank

        def initialize(url:, provider:, rank:, title: nil, description: nil)
          @url = url.to_s.strip
          @provider = provider.to_s.downcase
          @rank = rank.to_i
          @title = title
          @description = description

          validate!
        end

        # Boolean check for proper onion URL format
        def valid_onion?
          return false unless @url.is_a?(String) && !@url.empty?

          begin
            uri = URI.parse(@url)
            domain = uri.host
            return false unless domain

            # Check if domain matches either v2 or v3 onion format
            domain.match?(V2_ONION_REGEX) || domain.match?(V3_ONION_REGEX)
          rescue URI::InvalidURIError
            false
          end
        end

        # Boolean check for v2 onion format (16 characters)
        def v2_onion?
          return false unless @url.is_a?(String) && !@url.empty?

          begin
            uri = URI.parse(@url)
            domain = uri.host
            return false unless domain

            domain.match?(V2_ONION_REGEX)
          rescue URI::InvalidURIError
            false
          end
        end

        # Boolean check for v3 onion format (56 characters)
        def v3_onion?
          return false unless @url.is_a?(String) && !@url.empty?

          begin
            uri = URI.parse(@url)
            domain = uri.host
            return false unless domain

            domain.match?(V3_ONION_REGEX)
          rescue URI::InvalidURIError
            false
          end
        end

        # Hash representation
        def to_h
          {
            url: @url,
            title: @title,
            description: @description,
            provider: @provider,
            rank: @rank
          }
        end

        # Array for CSV output
        def to_csv_row
          [@url, @title, @description, @provider, @rank]
        end

        # Clean and normalize URL
        def clean_url
          return nil unless valid_onion?

          begin
            uri = URI.parse(@url)

            # Normalize protocol to lowercase
            uri.scheme = uri.scheme&.downcase

            # Normalize hostname to lowercase
            uri.host = uri.host&.downcase

            # Remove trailing slash from root URLs
            if uri.path == '/'
              uri.path = ''
            end

            uri.to_s
          rescue URI::InvalidURIError
            @url
          end
        end

        # Normalize URL by removing extra whitespace, fixing case, etc.
        def normalize_url
          return nil unless @url.is_a?(String)

          # Strip whitespace
          normalized = @url.strip

          # Convert to lowercase
          normalized = normalized.downcase

          # Ensure protocol is present
          unless normalized.match?(/^https?:\/\//)
            normalized = "http://#{normalized}" if normalized.include?('.onion')
          end

          # Fix double slashes in hostname
          normalized = normalized.gsub(/\/\/+/, '//')
          normalized = normalized.gsub(/^(https?:)\/([^\/])/, '\1//\2')

          begin
            uri = URI.parse(normalized)

            # Remove trailing slash from root path
            if uri.path == '/'
              uri.path = ''
            end

            # Only return if it's a valid onion URL
            domain = uri.host
            return nil unless domain
            return nil unless (domain.match?(V2_ONION_REGEX) || domain.match?(V3_ONION_REGEX))

            uri.to_s
          rescue URI::InvalidURIError
            nil
          end
        end

        private

        def validate!
          validate_url!
          validate_provider!
          validate_rank!
        end

        def validate_url!
          if @url.nil? || @url.empty?
            raise ArgumentError, "URL is required and cannot be empty"
          end

          unless valid_onion?
            raise ArgumentError, "URL must be a valid onion address: #{@url}"
          end
        end

        def validate_provider!
          unless VALID_PROVIDERS.include?(@provider)
            raise ArgumentError, "Provider must be one of: #{VALID_PROVIDERS.join(', ')}, got: #{@provider}"
          end
        end

        def validate_rank!
          unless @rank.is_a?(Integer) && @rank > 0
            raise ArgumentError, "Rank must be a positive integer, got: #{@rank}"
          end
        end
      end
    end
  end
end