module Darkk
  class ScrapeTarget
    STATUSES = %w[pending in_progress completed failed skipped].freeze
    
    attr_accessor :id, :session_id, :scraped_content_id, :url, :priority,
                  :status, :scheduled_at, :attempted_at, :completed_at,
                  :error_count, :created_at, :updated_at
    
    def initialize(attributes = {})
      attributes.each do |key, value|
        send("#{key}=", value) if respond_to?("#{key}=")
      end
      
      @priority ||= 0
      @status ||= 'pending'
      @error_count ||= 0
      @created_at ||= Time.now
      @updated_at ||= Time.now
    end
    
    def valid?
      url.present? && valid_onion_url? && session_id
    end
    
    def pending?
      status == 'pending'
    end
    
    def completed?
      status == 'completed'
    end
    
    def failed?
      status == 'failed'
    end
    
    private
    
    def valid_onion_url?
      url =~ /^https?:\/\/[a-z2-7]+\.onion/i
    end
  end
end