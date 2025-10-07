require 'dotenv'

module Darkk
  module EnvEncryption
    class DotenvFile
      attr_reader :file_path, :variables, :encrypted_variables, :load_errors, :loaded_at

      def initialize(file_path)
        @file_path = File.expand_path(file_path)
        @variables = {}
        @encrypted_variables = {}
        @load_errors = []
        @loaded_at = nil
      end

      def load!
        return false unless File.exist?(@file_path)
        return false unless File.readable?(@file_path)

        begin
          # Use dotenv to parse the file
          parsed_vars = Dotenv::Parser.call(File.read(@file_path))

          @variables = parsed_vars
          @loaded_at = Time.now

          # Identify encrypted variables
          identify_encrypted_variables!

          true
        rescue => e
          @load_errors << {
            error: e.class.name,
            message: e.message,
            file: @file_path,
            timestamp: Time.now
          }
          false
        end
      end

      def loaded?
        !@loaded_at.nil?
      end

      def has_encrypted_variables?
        !@encrypted_variables.empty?
      end

      def variable_count
        @variables.size
      end

      def encrypted_variable_count
        @encrypted_variables.size
      end

      def plain_variable_count
        variable_count - encrypted_variable_count
      end

      def decrypt_encrypted_variables!(key)
        return { success: 0, failed: 0, errors: [] } if @encrypted_variables.empty?

        success_count = 0
        failed_count = 0
        errors = []

        @encrypted_variables.each do |var_name, encrypted_value|
          begin
            if encrypted_value.decrypt!(key)
              success_count += 1
              # Update the main variables hash with decrypted value
              @variables[var_name] = encrypted_value.decrypted_value
            else
              failed_count += 1
              errors << {
                variable: var_name,
                error: encrypted_value.error_message,
                file: @file_path
              }
            end
          rescue => e
            failed_count += 1
            errors << {
              variable: var_name,
              error: "Decryption exception: #{e.message}",
              file: @file_path
            }
          end
        end

        {
          success: success_count,
          failed: failed_count,
          errors: errors
        }
      end

      def set_environment_variables!(override: false)
        return 0 unless loaded?

        set_count = 0

        @variables.each do |key, value|
          if override || !ENV.key?(key)
            ENV[key] = value
            set_count += 1
          end
        end

        set_count
      end

      def to_h
        {
          file_path: @file_path,
          loaded: loaded?,
          loaded_at: @loaded_at&.iso8601,
          variable_count: variable_count,
          encrypted_variable_count: encrypted_variable_count,
          plain_variable_count: plain_variable_count,
          load_errors: @load_errors,
          variables: @variables.keys,  # Don't expose values
          encrypted_variables: @encrypted_variables.keys
        }
      end

      def self.find_dotenv_files(search_paths: ['.env', '.env.local'], max_depth: 10)
        found_files = []
        current_dir = Dir.pwd
        depth = 0

        while current_dir != '/' && depth < max_depth
          search_paths.each do |filename|
            file_path = File.join(current_dir, filename)
            if File.exist?(file_path) && File.readable?(file_path)
              found_files << file_path
            end
          end

          parent_dir = File.dirname(current_dir)
          break if parent_dir == current_dir  # Reached filesystem root

          current_dir = parent_dir
          depth += 1
        end

        found_files.uniq
      end

      def to_s
        "#<DotenvFile:#{object_id} path=#{@file_path} loaded=#{loaded?} vars=#{variable_count} encrypted=#{encrypted_variable_count}>"
      end

      def inspect
        to_s
      end

      private

      def identify_encrypted_variables!
        @encrypted_variables = {}

        @variables.each do |var_name, var_value|
          if var_value.to_s.start_with?('enc://')
            begin
              encrypted_value = EncryptedValue.new(var_value, variable_name: var_name)
              @encrypted_variables[var_name] = encrypted_value
            rescue EnvEncryption::Error => e
              @load_errors << {
                error: 'InvalidEncryptedValue',
                message: e.message,
                variable: var_name,
                value_preview: var_value.to_s[0..20] + '...',
                file: @file_path,
                timestamp: Time.now
              }
            end
          end
        end
      end
    end
  end
end