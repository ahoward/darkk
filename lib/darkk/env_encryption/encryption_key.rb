module Darkk
  module EnvEncryption
    class EncryptionKey
      attr_reader :value, :file_path, :source

      # Valid key sources
      VALID_SOURCES = [:file, :environment, :generated, :provided].freeze

      def initialize(value, file_path: nil, source: :generated)
        @value = value.to_s
        @file_path = file_path
        @source = source.to_sym

        validate!
      end

      def valid?
        return false unless @value.length == 64
        return false unless @value.match?(/^[a-fA-F0-9]{64}$/)
        return false unless VALID_SOURCES.include?(@source)
        return false if @source == :file && (@file_path.nil? || !File.readable?(@file_path))
        true
      end

      def file_based?
        @source == :file
      end

      def environment_based?
        @source == :environment
      end

      def provided?
        @source == :provided
      end

      def generated?
        @source == :generated
      end

      # Clear sensitive data from memory (best effort)
      def clear!
        @value = '0' * 64 if @value
      end

      # Convert to binary for OpenSSL operations
      def to_binary
        [@value].pack('H*')
      end

      def to_s
        # Don't expose the actual key value in string representation
        "#<EncryptionKey:#{object_id} source=#{@source} file_path=#{@file_path} valid=#{valid?}>"
      end

      def inspect
        to_s
      end

      private

      def validate!
        raise EnvEncryption::Error, "Key value must be exactly 64 hexadecimal characters" unless @value.length == 64
        raise EnvEncryption::Error, "Key value must contain only hexadecimal characters" unless @value.match?(/^[a-fA-F0-9]{64}$/)
        raise EnvEncryption::Error, "Invalid key source: #{@source}" unless VALID_SOURCES.include?(@source)

        if @source == :file
          raise EnvEncryption::Error, "File path required for file-based key" unless @file_path
          raise EnvEncryption::Error, "Key file not readable: #{@file_path}" unless File.readable?(@file_path)
        end
      end
    end
  end
end