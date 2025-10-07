module Darkk
  class ContentRelationship
    RELATIONSHIP_TYPES = %w[
      image stylesheet script video audio document font
      iframe embed object link import media
    ].freeze

    attr_accessor :id, :parent_content_id, :child_content_id, :relationship_type,
                  :reference_context, :created_at

    def initialize(attributes = {})
      attributes.each do |key, value|
        send("#{key}=", value) if respond_to?("#{key}=")
      end
      @created_at ||= Time.now
    end

    def valid?
      valid_parent_content_id? &&
      valid_child_content_id? &&
      valid_relationship_type? &&
      valid_unique_relationship?
    end

    # Association methods
    def parent_content
      # This would typically be implemented by a storage layer
      # Return ScrapedContent with id == parent_content_id
      nil
    end

    def child_content
      # This would typically be implemented by a storage layer
      # Return ScrapedContent with id == child_content_id
      nil
    end

    # Query helper methods
    def image?
      relationship_type == 'image'
    end

    def stylesheet?
      relationship_type == 'stylesheet'
    end

    def script?
      relationship_type == 'script'
    end

    def media?
      %w[image video audio].include?(relationship_type)
    end

    def resource?
      %w[stylesheet script font].include?(relationship_type)
    end

    def embedded?
      %w[iframe embed object].include?(relationship_type)
    end

    # Utility methods
    def to_h
      {
        id: id,
        parent_content_id: parent_content_id,
        child_content_id: child_content_id,
        relationship_type: relationship_type,
        reference_context: reference_context,
        created_at: created_at
      }
    end

    def ==(other)
      return false unless other.is_a?(ContentRelationship)

      parent_content_id == other.parent_content_id &&
      child_content_id == other.child_content_id &&
      relationship_type == other.relationship_type
    end

    private

    def valid_parent_content_id?
      parent_content_id.is_a?(Integer) && parent_content_id > 0
    end

    def valid_child_content_id?
      child_content_id.is_a?(Integer) && child_content_id > 0
    end

    def valid_relationship_type?
      RELATIONSHIP_TYPES.include?(relationship_type)
    end

    def valid_unique_relationship?
      # Prevent circular relationships
      parent_content_id != child_content_id
    end
  end
end