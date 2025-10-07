module Darkk
  class TorCircuit
    attr_accessor :id, :circuit_id, :created_at, :last_used_at, :request_count,
                  :failure_count, :is_active, :rotated_at
    
    def initialize(attributes = {})
      attributes.each do |key, value|
        send("#{key}=", value) if respond_to?("#{key}=")
      end
      
      @request_count ||= 0
      @failure_count ||= 0
      @is_active = true if @is_active.nil?
      @created_at ||= Time.now
      @last_used_at ||= Time.now
    end
    
    def active?
      is_active
    end
    
    def should_rotate?
      return true if request_count >= 100
      return true if created_at && Time.now - created_at > 600 # 10 minutes
      return true if failure_count >= 5
      false
    end
    
    def success_rate
      return 1.0 if request_count.zero?
      (request_count - failure_count).to_f / request_count
    end
  end
end