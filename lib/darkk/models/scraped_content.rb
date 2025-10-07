module Darkk
  class ScrapedContent
    STATUSES = %w[pending downloading stored failed success partial timeout].freeze
    RELATIONSHIP_TYPES = %w[
      image stylesheet script video audio document font
      iframe embed object link import media
    ].freeze

    # Text content types that should be stored in content_data field
    TEXT_CONTENT_TYPES = %w[
      text/html text/plain text/css text/javascript application/javascript
      text/xml application/xml application/json text/csv
    ].freeze

    attr_accessor :id, :url, :content_hash, :status, :status_code,
                  :content_type, :content_size, :content_path, :title,
                  :meta_description, :language, :error_message, :retry_count,
                  :scraped_at, :created_at, :updated_at,
                  # New fields for extended content storage
                  :storage_key, :checksum, :file_size, :original_headers,
                  :content_encoding, :content_data,
                  # Content detection metadata
                  :detection_method, :detection_confidence
    
    def initialize(attributes = {})
      attributes.each do |key, value|
        send("#{key}=", value) if respond_to?("#{key}=")
      end
      @retry_count ||= 0
      @created_at ||= Time.now
      @updated_at ||= Time.now
      @content_encoding ||= 'identity'
      @status ||= 'pending'
    end
    
    def valid?
      valid_url? &&
      valid_status? &&
      url.present? &&
      valid_content_type? &&
      valid_storage_consistency? &&
      valid_file_size? &&
      valid_checksum_requirement?
    end
    
    def stored?
      %w[stored success].include?(status)
    end

    def failed?
      status == 'failed'
    end

    def pending?
      status == 'pending'
    end

    def downloading?
      status == 'downloading'
    end

    def success?
      status == 'success'
    end

    # Alias for content_data for backward compatibility
    def content
      content_data
    end

    # Determine storage strategy based on content type
    def storage_strategy
      return :blob unless content_type

      if TEXT_CONTENT_TYPES.include?(content_type.downcase)
        :database
      else
        :blob
      end
    end

    # Check if content should be stored in database
    def store_in_database?
      storage_strategy == :database
    end

    # Check if content should be stored in blob storage
    def store_in_blob?
      storage_strategy == :blob
    end

    # Check if content is binary (not text)
    def is_binary
      return false unless content_type
      !TEXT_CONTENT_TYPES.include?(content_type.downcase.split(';').first.strip)
    end

    alias_method :binary?, :is_binary

    # Extract MIME type from content_type (without parameters)
    def mime_type
      return nil unless content_type
      content_type.split(';').first.strip.downcase
    end

    # Extract charset from original headers
    def charset
      return nil unless original_headers

      headers = parsed_headers
      content_type_header = headers.find { |k, v| k.downcase == 'content-type' }&.last
      return nil unless content_type_header

      charset_match = content_type_header.match(/charset\s*=\s*([^;]+)/i)
      charset_match ? charset_match[1].strip : nil
    end

    # Parse original headers from JSON
    def parsed_headers
      return {} unless original_headers
      JSON.parse(original_headers)
    rescue JSON::ParserError
      {}
    end

    # Set original headers from hash
    def original_headers=(headers)
      @original_headers = headers.is_a?(String) ? headers : headers.to_json
    end

    # Generate SHA-256 checksum for content
    def generate_checksum(content)
      require 'digest'
      Digest::SHA256.hexdigest(content)
    end

    # Verify checksum matches content
    def verify_checksum(content)
      return false unless checksum
      generate_checksum(content) == checksum
    end

    # Relationship methods (would typically be implemented by storage layer)
    def content_relationships
      # Return ContentRelationship objects where parent_content_id == self.id
      []
    end

    def child_relationships
      # Return ContentRelationship objects where child_content_id == self.id
      []
    end

    def parent_contents
      # Return ScrapedContent objects that reference this content as a child
      []
    end

    def child_contents
      # Return ScrapedContent objects that this content references as children
      []
    end

    # Get child contents by relationship type
    def images
      child_contents.select { |content| content.content_type&.start_with?('image/') }
    end

    def stylesheets
      child_contents.select { |content| content.content_type == 'text/css' }
    end

    def scripts
      child_contents.select { |content|
        %w[text/javascript application/javascript].include?(content.content_type)
      }
    end

    def media_files
      child_contents.select { |content|
        content.content_type&.match(/^(image|video|audio)\//)
      }
    end

    # Update modification timestamp
    def touch!
      @updated_at = Time.now
    end

    # Convert to hash representation
    def to_h
      {
        id: id,
        url: url,
        content_hash: content_hash,
        status: status,
        status_code: status_code,
        content_type: content_type,
        content_size: content_size,
        content_path: content_path,
        title: title,
        meta_description: meta_description,
        language: language,
        error_message: error_message,
        retry_count: retry_count,
        scraped_at: scraped_at,
        created_at: created_at,
        updated_at: updated_at,
        storage_key: storage_key,
        checksum: checksum,
        file_size: file_size,
        original_headers: original_headers,
        content_encoding: content_encoding,
        content_data: content_data
      }
    end

    private

    def valid_url?
      return false unless url
      # Accept both .onion URLs and regular HTTP/HTTPS URLs
      !!(url =~ /^https?:\/\/.+/i)
    end

    def valid_status?
      STATUSES.include?(status)
    end

    def valid_content_type?
      return true unless content_type
      # Basic MIME type validation (type/subtype)
      content_type =~ /^[a-zA-Z][a-zA-Z0-9][a-zA-Z0-9\-\.\+]*\/[a-zA-Z0-9][a-zA-Z0-9\-\.\+]*$/
    end

    def valid_storage_consistency?
      # For pending/downloading status, content may not be available yet
      return true if %w[pending downloading].include?(status)

      # For stored status, either content_data OR storage_key must be present (not both)
      has_content_data = content_data && !content_data.empty?
      has_storage_key = storage_key && !storage_key.empty?

      # Exactly one should be present for stored content
      if status == 'stored'
        has_content_data ^ has_storage_key
      else
        true # Allow failed status without content
      end
    end

    def valid_file_size?
      return true unless file_size
      file_size.is_a?(Integer) && file_size > 0
    end

    def valid_checksum_requirement?
      # Checksum required when storage_key is present
      if storage_key && !storage_key.empty?
        checksum && !checksum.empty? && checksum.length == 64 # SHA-256 is 64 hex chars
      else
        true # Checksum not required for database-stored content
      end
    end
  end
end

class String
  def present?
    !nil? && !empty?
  end
end