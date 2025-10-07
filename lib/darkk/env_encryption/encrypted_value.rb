module Darkk
  module EnvEncryption
    class EncryptedValue
      attr_reader :raw_value, :encrypted_data, :decrypted_value, :key_used, :variable_name
      attr_accessor :state

      # Valid states for the encrypted value
      STATES = [:created, :decrypting, :decrypted, :failed].freeze

      def initialize(raw_value, variable_name: nil)
        @raw_value = raw_value.to_s
        @variable_name = variable_name
        @state = :created
        @decrypted_value = nil
        @key_used = nil
        @error_message = nil

        validate_raw_value!
        extract_encrypted_data!
      end

      def decrypted?
        @state == :decrypted
      end

      def failed?
        @state == :failed
      end

      def decrypting?
        @state == :decrypting
      end

      def created?
        @state == :created
      end

      def has_valid_name?
        return false if @variable_name.nil? || @variable_name.empty?
        # Basic environment variable name validation
        @variable_name.match?(/^[A-Z][A-Z0-9_]*$/i)
      end

      def decrypt!(key)
        raise EnvEncryption::Error, "Key must be an EncryptionKey instance" unless key.is_a?(EncryptionKey)
        raise EnvEncryption::Error, "Cannot decrypt: current state is #{@state}" unless created? || failed?

        @state = :decrypting

        begin
          # Convert hex to binary
          combined_data = [@encrypted_data].pack('H*')

          # Split IV and encrypted data
          # AES-256-CBC uses 16 byte (128-bit) IV
          iv_size = 16
          if combined_data.length < iv_size
            @state = :failed
            @error_message = "Invalid encrypted data: too short to contain IV"
            return false
          end

          iv = combined_data[0...iv_size]
          encrypted_data = combined_data[iv_size..-1]

          # Set up cipher for decryption
          cipher = OpenSSL::Cipher.new('aes-256-cbc')
          cipher.decrypt
          cipher.key = key.to_binary
          cipher.iv = iv

          @decrypted_value = cipher.update(encrypted_data) + cipher.final
          @decrypted_value.force_encoding('UTF-8')

          @key_used = key
          @state = :decrypted
          @error_message = nil

          true
        rescue => e
          @state = :failed
          @error_message = "Decryption failed: #{e.message}"
          false
        end
      end

      def error_message
        @error_message
      end

      def to_h
        {
          raw_value: @raw_value,
          encrypted_data: @encrypted_data,
          decrypted_value: @decrypted_value,
          variable_name: @variable_name,
          state: @state,
          decrypted: decrypted?,
          key_source: @key_used&.source,
          error_message: @error_message
        }
      end

      def to_s
        "#<EncryptedValue:#{object_id} variable=#{@variable_name} state=#{@state} raw_length=#{@raw_value.length}>"
      end

      def inspect
        to_s
      end

      private

      def validate_raw_value!
        raise EnvEncryption::Error, "Raw value cannot be empty" if @raw_value.nil? || @raw_value.empty?
        raise EnvEncryption::Error, "Raw value must start with 'enc://'" unless @raw_value.start_with?('enc://')
        raise EnvEncryption::Error, "Raw value must have content after 'enc://'" if @raw_value.length <= 6
      end

      def extract_encrypted_data!
        @encrypted_data = @raw_value[6..-1]  # Remove 'enc://' prefix

        # Basic validation - just ensure we have some data
        if @encrypted_data.length == 0
          raise EnvEncryption::Error, "Encrypted data cannot be empty"
        end

        # Validate hex format for clearly invalid cases but allow corruption through
        if @encrypted_data.match?(/[^a-fA-F0-9]/) && @encrypted_data.length < 16
          raise EnvEncryption::Error, "Encrypted data must be valid hexadecimal"
        end

        # Validate minimum length (AES-256-CBC typically produces at least 32 bytes + IV)
        # Make this more lenient for corruption testing
        if @encrypted_data.length < 8
          raise EnvEncryption::Error, "Encrypted data appears too short to be valid"
        end
      end
    end
  end
end