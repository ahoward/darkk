require 'mini_mime'
require 'uri'
require 'json'

module Darkk
  # Content type detection service for the Darkk scraping system.
  #
  # This service provides comprehensive MIME type detection using multiple methods:
  # 1. HTTP Content-Type headers (highest priority)
  # 2. Magic number detection from content bytes
  # 3. File extension analysis from URLs or filenames
  # 4. Content type override functionality
  # 5. Confidence scoring for detection reliability
  #
  # Features:
  # - Uses mini_mime gem for efficient MIME type detection
  # - Supports magic number detection for binary content
  # - Handles malformed or missing Content-Type headers
  # - Provides confidence scoring and reliability metrics
  # - Follows content type detection research decisions
  #
  # Usage with existing Darkk scraper:
  #
  #   # In scraper.rb, replace direct content_type assignment:
  #   # content.content_type = response[:content_type]
  #   #
  #   # With content type detection:
  #   detector = ContentTypeDetector.new
  #   detected_type = detector.detect(
  #     url: url,
  #     headers: response[:headers],
  #     content: response[:body]
  #   )
  #   content.content_type = detected_type
  #   content.original_headers = response[:headers].to_json
  #
  # Usage with storage strategy:
  #
  #   # The detected content type determines storage strategy
  #   content = ScrapedContent.new(url: url, content_type: detected_type)
  #   if content.store_in_database?
  #     # Store text content in SQLite
  #     content.content_data = response[:body]
  #   else
  #     # Store binary content in blob storage
  #     storage_key = storage_backend.store(response[:body])
  #     content.storage_key = storage_key
  #     content.checksum = content.generate_checksum(response[:body])
  #   end
  #
  class ContentTypeDetector
    # Default MIME type for unknown content
    DEFAULT_MIME_TYPE = 'application/octet-stream'

    # Magic number patterns for common file types
    MAGIC_NUMBERS = {
      # Images
      "\xFF\xD8\xFF".b => 'image/jpeg',
      "\x89PNG\r\n\x1A\n".b => 'image/png',
      "GIF87a".b => 'image/gif',
      "GIF89a".b => 'image/gif',
      "RIFF".b => 'image/webp', # WebP (needs additional validation)
      "\x00\x00\x01\x00".b => 'image/x-icon',

      # Documents
      "%PDF-".b => 'application/pdf',
      "PK\x03\x04".b => 'application/zip', # Also covers DOCX, XLSX, etc.
      "\xD0\xCF\x11\xE0".b => 'application/vnd.ms-office',

      # Media
      "\x00\x00\x00\x20ftypmp4".b => 'video/mp4',
      "\x00\x00\x00\x18ftypmp4".b => 'video/mp4',
      "ID3".b => 'audio/mpeg',
      "\xFF\xFB".b => 'audio/mpeg',
      "\xFF\xF3".b => 'audio/mpeg',
      "\xFF\xF2".b => 'audio/mpeg',
      "OggS".b => 'audio/ogg',
      "RIFF".b => 'audio/wav', # Needs additional validation

      # Archives
      "Rar!\x1A\x07\x00".b => 'application/x-rar-compressed',
      "\x1F\x8B".b => 'application/gzip',
      "7z\xBC\xAF\x27\x1C".b => 'application/x-7z-compressed',

      # Executables
      "MZ".b => 'application/x-msdownload',
      "\x7FELF".b => 'application/x-executable',
      "\xCA\xFE\xBA\xBE".b => 'application/x-mach-binary',

      # Web files
      "<!DOCTYPE html".b => 'text/html',
      "<html".b => 'text/html',
      "<?xml".b => 'text/xml',
      "\xEF\xBB\xBF".b => 'text/plain', # UTF-8 BOM
    }.freeze

    # Confidence levels for detection methods
    CONFIDENCE_LEVELS = {
      override: 100,
      http_header: 90,
      magic_number: 80,
      file_extension: 60,
      fallback: 10
    }.freeze

    attr_reader :confidence, :detection_method, :override_type

    def initialize(override_type: nil)
      @override_type = override_type
      @confidence = 0
      @detection_method = nil
    end

    # Primary detection method
    def detect(url: nil, headers: {}, content: nil, filename: nil)
      reset_state

      # 1. Check for content type override
      if @override_type
        @confidence = CONFIDENCE_LEVELS[:override]
        @detection_method = :override
        return normalize_mime_type(@override_type)
      end

      # 2. Check HTTP headers
      if headers && (header_type = extract_from_headers(headers))
        @confidence = CONFIDENCE_LEVELS[:http_header]
        @detection_method = :http_header
        return normalize_mime_type(header_type)
      end

      # 3. Check magic numbers in content
      if content && (magic_type = detect_by_magic_numbers(content))
        @confidence = CONFIDENCE_LEVELS[:magic_number]
        @detection_method = :magic_number
        return normalize_mime_type(magic_type)
      end

      # 4. Check file extension from URL or filename
      file_path = filename || extract_filename_from_url(url)
      if file_path && (ext_type = detect_by_extension(file_path))
        @confidence = CONFIDENCE_LEVELS[:file_extension]
        @detection_method = :file_extension
        return normalize_mime_type(ext_type)
      end

      # 5. Fallback to default
      @confidence = CONFIDENCE_LEVELS[:fallback]
      @detection_method = :fallback
      return DEFAULT_MIME_TYPE
    end

    # Detect from HTTP headers only
    def detect_from_headers(headers)
      reset_state

      if headers && (header_type = extract_from_headers(headers))
        @confidence = CONFIDENCE_LEVELS[:http_header]
        @detection_method = :http_header
        return normalize_mime_type(header_type)
      end

      nil
    end

    # Detect from file extension only
    def detect_from_extension(filename_or_url)
      reset_state

      if filename_or_url && (ext_type = detect_by_extension(filename_or_url))
        @confidence = CONFIDENCE_LEVELS[:file_extension]
        @detection_method = :file_extension
        return normalize_mime_type(ext_type)
      end

      nil
    end

    # Detect from content magic numbers only
    def detect_from_content(content)
      reset_state

      if content && (magic_type = detect_by_magic_numbers(content))
        @confidence = CONFIDENCE_LEVELS[:magic_number]
        @detection_method = :magic_number
        return normalize_mime_type(magic_type)
      end

      nil
    end

    # Check if detection confidence is above threshold
    def confident?(threshold = 70)
      @confidence >= threshold
    end

    # Check if detection method is reliable
    def reliable?
      [:override, :http_header, :magic_number].include?(@detection_method)
    end

    # Get detection metadata
    def detection_info
      {
        confidence: @confidence,
        method: @detection_method,
        reliable: reliable?,
        confident: confident?
      }
    end

    private

    def reset_state
      @confidence = 0
      @detection_method = nil
    end

    def extract_from_headers(headers)
      # Headers can be a hash or a string (JSON)
      header_hash = case headers
                   when Hash
                     headers
                   when String
                     begin
                       JSON.parse(headers)
                     rescue JSON::ParserError
                       {}
                     end
                   else
                     {}
                   end

      # Look for Content-Type header (case insensitive)
      content_type = header_hash.find { |k, v| k.downcase == 'content-type' }&.last
      return nil unless content_type

      # Extract MIME type from Content-Type header (remove charset, boundary, etc.)
      mime_type = content_type.split(';').first&.strip
      return nil if mime_type.nil? || mime_type.empty?

      mime_type
    end

    def detect_by_magic_numbers(content)
      return nil unless content && content.length > 0

      # Convert to binary string if needed
      binary_content = content.force_encoding('BINARY')

      # Check each magic number pattern
      MAGIC_NUMBERS.each do |pattern, mime_type|
        if binary_content.start_with?(pattern)
          # Special cases that need additional validation
          case pattern
          when "RIFF".b
            return validate_riff_format(binary_content)
          else
            return mime_type
          end
        end
      end

      # Check for text content by looking for printable characters
      detect_text_content(binary_content)
    end

    def validate_riff_format(content)
      return nil if content.length < 12

      # Check if it's WebP
      if content[8..11] == "WEBP"
        return 'image/webp'
      # Check if it's WAV
      elsif content[8..11] == "WAVE"
        return 'audio/wav'
      # Check if it's AVI
      elsif content[8..11] == "AVI "
        return 'video/avi'
      end

      # Default for unrecognized RIFF format
      'application/octet-stream'
    end

    def detect_text_content(content)
      return nil if content.length == 0

      # Sample first 1KB for text detection
      sample = content[0, 1024]

      # Count printable characters
      printable_count = sample.count(" -~")
      total_count = sample.length

      # If more than 90% printable characters, likely text
      if total_count > 0 && (printable_count.to_f / total_count) > 0.9
        # Try to detect specific text formats
        sample_str = sample.force_encoding('UTF-8')

        # Check for HTML
        if sample_str =~ /<\s*html\b/i || sample_str =~ /<!DOCTYPE\s+html/i
          return 'text/html'
        end

        # Check for XML
        if sample_str =~ /<\?xml\b/i || sample_str =~ /<\w+[^>]*>/
          return 'text/xml'
        end

        # Check for CSS
        if sample_str =~ /\{\s*[a-zA-Z-]+\s*:\s*[^}]+\s*\}/
          return 'text/css'
        end

        # Check for JavaScript
        if sample_str =~ /\b(function|var|let|const|if|for|while)\b/ ||
           sample_str =~ /\bwindow\b|\bdocument\b|\bconsole\b/
          return 'application/javascript'
        end

        # Check for JSON
        begin
          JSON.parse(sample_str.strip)
          return 'application/json'
        rescue JSON::ParserError
          # Not JSON, continue
        end

        # Default to plain text
        return 'text/plain'
      end

      nil
    end

    def detect_by_extension(filename_or_url)
      # Extract file extension
      extension = extract_extension(filename_or_url)
      return nil unless extension

      # Use mini_mime for extension-based detection
      mime_info = MiniMime.lookup_by_extension(extension)
      mime_info&.content_type
    end

    def extract_extension(filename_or_url)
      # Handle URL or filename
      path = if filename_or_url =~ /^https?:\/\//
               begin
                 URI.parse(filename_or_url).path
               rescue URI::InvalidURIError
                 filename_or_url
               end
             else
               filename_or_url
             end

      return nil unless path

      # Remove query parameters and fragments
      path = path.split('?').first.split('#').first

      # Extract extension
      extension = File.extname(path).downcase
      extension.empty? ? nil : extension[1..-1] # Remove leading dot
    end

    def extract_filename_from_url(url)
      return nil unless url

      begin
        uri = URI.parse(url)
        File.basename(uri.path)
      rescue URI::InvalidURIError
        nil
      end
    end

    def normalize_mime_type(mime_type)
      return DEFAULT_MIME_TYPE unless mime_type

      # Clean up the MIME type
      normalized = mime_type.strip.downcase

      # Handle common variations and fix common issues
      case normalized
      when 'text/javascript', 'application/x-javascript'
        'application/javascript'
      when 'image/jpg'
        'image/jpeg'
      when 'application/x-gzip'
        'application/gzip'
      when 'text/htm'
        'text/html'
      else
        # Ensure it follows type/subtype pattern
        if normalized =~ /^[a-zA-Z][a-zA-Z0-9][a-zA-Z0-9\-\.\+]*\/[a-zA-Z0-9][a-zA-Z0-9\-\.\+]*$/
          normalized
        else
          DEFAULT_MIME_TYPE
        end
      end
    end
  end
end