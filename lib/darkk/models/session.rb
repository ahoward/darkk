require 'securerandom'

module Darkk
  class Session
    STATUSES = %w[running completed aborted paused].freeze
    
    attr_accessor :id, :session_id, :description, :config, :total_urls,
                  :completed_urls, :failed_urls, :start_time, :end_time,
                  :status, :created_at, :updated_at
    
    def initialize(attributes = {})
      attributes.each do |key, value|
        send("#{key}=", value) if respond_to?("#{key}=")
      end
      
      @session_id ||= SecureRandom.uuid
      @completed_urls ||= 0
      @failed_urls ||= 0
      @start_time ||= Time.now
      @status ||= 'running'
      @created_at ||= Time.now
      @updated_at ||= Time.now
    end
    
    def valid?
      session_id.present? && total_urls && total_urls > 0
    end
    
    def progress
      return 0 if total_urls.nil? || total_urls.zero?
      ((completed_urls + failed_urls).to_f / total_urls * 100).round(1)
    end
  end
end