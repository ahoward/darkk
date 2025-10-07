require 'uri'

module Darkk
  class Crawler
    class ConfigurationValidator
      VALID_OPTIONS = {
        max_depth: (1..10),
        max_breadth: (1..1000),
        max_urls: (1..Float::INFINITY),
        max_duration: (60..86400),
        workers: (1..20),
        delay: (0.1..60.0)
      }.freeze

      def validate_urls(urls)
        raise ArgumentError, "URL cannot be nil" if urls.nil?
        raise ArgumentError, "URLs cannot be empty" if urls.empty?

        urls.each do |url|
          validate_single_url(url)
        end
      end

      def validate_options(options)
        options.each do |key, value|
          validate_option(key, value)
        end
      end

      private

      def validate_single_url(url)
        raise ArgumentError, "URL cannot be nil" if url.nil?
        raise ArgumentError, "URL must be a string" unless url.is_a?(String)

        begin
          uri = URI.parse(url)
          unless uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)
            raise ArgumentError, "Unsupported URL scheme: #{uri.scheme}"
          end
        rescue URI::InvalidURIError
          raise ArgumentError, "Invalid URL format: #{url}"
        end
      end

      def validate_option(key, value)
        case key
        when :max_depth
          validate_range(key, value, VALID_OPTIONS[:max_depth])
        when :max_breadth
          validate_range(key, value, VALID_OPTIONS[:max_breadth])
        when :max_urls
          validate_positive(key, value)
        when :max_duration
          validate_range(key, value, VALID_OPTIONS[:max_duration])
        when :workers
          validate_range(key, value, VALID_OPTIONS[:workers])
        when :delay
          validate_positive(key, value, "delay must be positive")
        when :respect_robots, :follow_external, :store_content
          validate_boolean(key, value)
        when :include_patterns, :exclude_patterns
          validate_array(key, value)
        when :storage_backend
          validate_symbol(key, value)
        when :progress_callback, :error_callback
          validate_callable(key, value)
        end
      end

      def validate_range(key, value, range)
        unless value.is_a?(Numeric) && range.include?(value)
          raise ArgumentError, "#{key} must be between #{range.min} and #{range.max}"
        end
      end

      def validate_positive(key, value, message = nil)
        unless value.is_a?(Numeric) && value > 0
          raise ArgumentError, message || "#{key} must be positive"
        end
      end

      def validate_boolean(key, value)
        unless [true, false].include?(value)
          raise ArgumentError, "#{key} must be boolean"
        end
      end

      def validate_array(key, value)
        unless value.is_a?(Array)
          raise ArgumentError, "#{key} must be an array"
        end
      end

      def validate_symbol(key, value)
        unless value.is_a?(Symbol)
          raise ArgumentError, "#{key} must be a symbol"
        end
      end

      def validate_callable(key, value)
        unless value.respond_to?(:call)
          raise ArgumentError, "#{key} must be callable (respond to :call)"
        end
      end
    end
  end
end