require 'dotenv'
require 'openssl'
require 'securerandom'
require 'fileutils'
require 'time'
require_relative 'env_encryption/encryption_key'
require_relative 'env_encryption/encrypted_value'
require_relative 'env_encryption/dotenv_file'

module Darkk
  module EnvEncryption
    class Error < StandardError; end

    # Public API methods

    def self.load_encrypted_dotenv(file_paths: [])
      begin
        start_time = Time.now

        # Find dotenv files if none specified
        if file_paths.empty?
          file_paths = DotenvFile.find_dotenv_files
          if file_paths.empty?
            return {
              status: 'error',
              data: {
                files_processed: 0,
                variables_loaded: 0,
                encrypted_variables_decrypted: 0,
                loaded_files: [],
                encrypted_count: 0,
                decrypted_count: 0,
                files: [],
                errors: [],
                loaded_at: start_time.iso8601
              },
              errors: ['No .env files found in directory hierarchy']
            }
          end
        end

        # Find encryption key
        key_result = find_encryption_key
        encryption_key = nil
        key_errors = []

        if key_result[:status] == 'success'
          # Create encryption key object
          encryption_key = if key_result[:data][:key_source] == 'environment'
                            EncryptionKey.new(ENV['DARKK_KEE'], source: :environment)
                          else
                            EncryptionKey.new(File.read(key_result[:data][:file_path]).strip,
                                            file_path: key_result[:data][:file_path],
                                            source: :file)
                          end
        else
          # Key not found - we'll still process plain variables but track the error
          key_errors = key_result[:errors]
        end

        # Process each file
        files_processed = 0
        total_variables_loaded = 0
        total_encrypted_decrypted = 0
        file_results = []
        errors = []

        file_paths.each do |file_path|
          begin
            expanded_path = File.expand_path(file_path)
            dotenv_file = DotenvFile.new(file_path)

            if File.exist?(file_path)
              if dotenv_file.load!
                files_processed += 1

                # Decrypt encrypted variables if key is available
                decrypt_result = if encryption_key && dotenv_file.has_encrypted_variables?
                                  dotenv_file.decrypt_encrypted_variables!(encryption_key)
                                else
                                  { success: 0, failed: 0, errors: [] }
                                end

                # Set environment variables (plain ones will work regardless of key)
                vars_set = dotenv_file.set_environment_variables!(override: false)

                total_variables_loaded += vars_set
                total_encrypted_decrypted += decrypt_result[:success]

                # Track errors for missing key when encrypted variables are present
                if !encryption_key && dotenv_file.has_encrypted_variables?
                  decrypt_result[:errors] << {
                    error: 'MissingEncryptionKey',
                    message: 'Cannot decrypt encrypted variables without encryption key',
                    file: expanded_path
                  }
                end

                file_results << {
                  file_path: expanded_path,
                  loaded: true,
                  variables_found: dotenv_file.variable_count,
                  encrypted_variables: dotenv_file.encrypted_variable_count,
                  variables_set: vars_set,
                  encrypted_decrypted: decrypt_result[:success],
                  errors: decrypt_result[:errors]
                }

                # Collect decryption errors
                errors.concat(decrypt_result[:errors].map { |err| "#{file_path}: #{err[:error]}" })

                # Add key errors if any
                if !key_errors.empty?
                  errors.concat(key_errors)
                end
              else
                file_results << {
                  file_path: expanded_path,
                  loaded: false,
                  variables_found: 0,
                  encrypted_variables: 0,
                  variables_set: 0,
                  encrypted_decrypted: 0,
                  errors: dotenv_file.load_errors
                }

                errors << "Failed to load #{file_path}: #{dotenv_file.load_errors.map { |e| e[:message] }.join(', ')}"
              end
            else
              # File doesn't exist - this is not necessarily an error for partial loading
              file_results << {
                file_path: expanded_path,
                loaded: false,
                variables_found: 0,
                encrypted_variables: 0,
                variables_set: 0,
                encrypted_decrypted: 0,
                errors: [{ error: 'FileNotFound', message: 'File does not exist' }]
              }
              # Don't add to errors array for missing files - allow partial success
            end
          rescue => e
            file_results << {
              file_path: expanded_path,
              loaded: false,
              variables_found: 0,
              encrypted_variables: 0,
              variables_set: 0,
              encrypted_decrypted: 0,
              errors: [{ error: e.class.name, message: e.message }]
            }

            errors << "Error processing #{file_path}: #{e.message}"
          end
        end

        # Determine status based on results
        status = if errors.empty?
                  'success'
                elsif files_processed > 0
                  'partial'  # Some files loaded successfully despite errors
                else
                  'error'    # No files loaded successfully
                end

        {
          status: status,
          data: {
            files_processed: files_processed,
            variables_loaded: total_variables_loaded,
            encrypted_variables_decrypted: total_encrypted_decrypted,
            loaded_files: file_results.select { |f| f[:loaded] }.map { |f| f[:file_path] },
            encrypted_count: file_results.sum { |f| f[:encrypted_variables] },
            decrypted_count: total_encrypted_decrypted,
            files: file_results,
            key_source: encryption_key&.source&.to_s,
            errors: file_results.flat_map { |f| f[:errors] },
            loaded_at: start_time.iso8601
          },
          errors: errors
        }
      rescue => e
        {
          status: 'error',
          data: {
            files_processed: 0,
            variables_loaded: 0,
            encrypted_variables_decrypted: 0,
            loaded_files: [],
            encrypted_count: 0,
            decrypted_count: 0,
            files: [],
            errors: [],
            loaded_at: Time.now.iso8601
          },
          errors: ["Dotenv loading failed: #{e.message}"]
        }
      end
    end

    def self.find_encryption_key
      start_time = Time.now

      begin
        # Check DARKK_KEE environment variable first
        if ENV['DARKK_KEE']
          env_key = ENV['DARKK_KEE'].to_s.strip
          if env_key.length == 64 && env_key.match?(/^[a-fA-F0-9]{64}$/)
            key = EncryptionKey.new(env_key, source: :environment)
            return {
              status: 'success',
              data: {
                key_present: true,
                key_source: 'environment',
                file_path: nil,
                discovered_at: start_time.iso8601
              },
              errors: []
            }
          else
            return {
              status: 'error',
              data: {
                key_present: false,
                key_source: nil,
                file_path: nil,
                discovered_at: start_time.iso8601
              },
              errors: ['Invalid key format in DARKK_KEE environment variable']
            }
          end
        end

        # Search directory hierarchy for .kee files
        current_dir = Dir.pwd
        max_depth = 10
        depth = 0

        while current_dir != '/' && depth < max_depth
          key_file = File.join(current_dir, '.kee')

          if File.exist?(key_file)
            if File.readable?(key_file)
              begin
                file_key = File.read(key_file).strip
                if file_key.length == 64 && file_key.match?(/^[a-fA-F0-9]{64}$/)
                  key = EncryptionKey.new(file_key, file_path: key_file, source: :file)
                  return {
                    status: 'success',
                    data: {
                      key_present: true,
                      key_source: 'file',
                      file_path: key_file,
                      discovered_at: start_time.iso8601
                    },
                    errors: []
                  }
                else
                  return {
                    status: 'error',
                    data: {
                      key_present: false,
                      key_source: nil,
                      file_path: key_file,
                      discovered_at: start_time.iso8601
                    },
                    errors: ["Invalid key format in file: #{key_file}"]
                  }
                end
              rescue => e
                return {
                  status: 'error',
                  data: {
                    key_present: false,
                    key_source: nil,
                    file_path: key_file,
                    discovered_at: start_time.iso8601
                  },
                  errors: ["Error reading key file #{key_file}: #{e.message}"]
                }
              end
            else
              return {
                status: 'error',
                data: {
                  key_present: false,
                  key_source: nil,
                  file_path: key_file,
                  discovered_at: start_time.iso8601
                },
                errors: ["Key file not readable: #{key_file}"]
              }
            end
          end

          parent_dir = File.dirname(current_dir)
          break if parent_dir == current_dir

          current_dir = parent_dir
          depth += 1
        end

        # No key found anywhere
        {
          status: 'error',
          data: {
            key_present: false,
            key_source: nil,
            file_path: nil,
            discovered_at: start_time.iso8601
          },
          errors: ['Key not found in environment or filesystem hierarchy']
        }

      rescue => e
        {
          status: 'error',
          data: {
            key_present: false,
            key_source: nil,
            file_path: nil,
            discovered_at: start_time.iso8601
          },
          errors: ["Key discovery failed: #{e.message}"]
        }
      end
    end

    def self.encrypt_value(plain_text, key: nil)
      begin
        # Get the encryption key
        encryption_key = if key
                          case key
                          when EncryptionKey
                            key
                          when String
                            EncryptionKey.new(key, source: :provided)
                          else
                            return {
                              status: 'error',
                              data: {
                                encrypted_value: nil,
                                key_source: nil,
                                encrypted_at: Time.now.iso8601
                              },
                              errors: ['Key must be an EncryptionKey object or valid key string']
                            }
                          end
                        else
                          # Find key using standard discovery
                          key_result = find_encryption_key
                          if key_result[:status] == 'error'
                            return {
                              status: 'error',
                              data: {
                                encrypted_value: nil,
                                key_source: nil,
                                encrypted_at: Time.now.iso8601
                              },
                              errors: key_result[:errors]
                            }
                          end

                          # Create EncryptionKey from discovered key
                          if key_result[:data][:key_source] == 'environment'
                            EncryptionKey.new(ENV['DARKK_KEE'], source: :environment)
                          else
                            EncryptionKey.new(File.read(key_result[:data][:file_path]).strip,
                                            file_path: key_result[:data][:file_path],
                                            source: :file)
                          end
                        end

        # Convert plain text to string if needed
        text_to_encrypt = plain_text.to_s

        # Set up AES-256-CBC cipher for encryption
        cipher = OpenSSL::Cipher.new('aes-256-cbc')
        cipher.encrypt
        cipher.key = encryption_key.to_binary

        # Generate random IV
        iv = cipher.random_iv

        # Encrypt the text
        encrypted_data = cipher.update(text_to_encrypt) + cipher.final

        # Combine IV + encrypted data and convert to hex
        combined_data = iv + encrypted_data
        hex_data = combined_data.unpack1('H*')

        # Format as enc:// prefixed value
        encrypted_value = "enc://#{hex_data}"

        {
          status: 'success',
          data: {
            encrypted_value: encrypted_value,
            encrypted_data: hex_data,
            algorithm: 'aes-256-cbc',
            key_source: encryption_key.source.to_s,
            encrypted_at: Time.now.iso8601
          },
          errors: []
        }
      rescue => e
        {
          status: 'error',
          data: {
            encrypted_value: nil,
            key_source: nil,
            encrypted_at: Time.now.iso8601
          },
          errors: ["Encryption failed: #{e.message}"]
        }
      end
    end

    def self.decrypt_value(encrypted_value, key: nil)
      begin
        # Validate encrypted value format
        unless encrypted_value.is_a?(String) && encrypted_value.start_with?('enc://')
          return {
            status: 'error',
            data: {
              decrypted_value: nil,
              key_source: nil,
              decrypted_at: Time.now.iso8601
            },
            errors: ['Invalid format: encrypted value must start with enc://']
          }
        end

        # Create EncryptedValue object to handle validation
        begin
          encrypted_obj = EncryptedValue.new(encrypted_value)
        rescue EnvEncryption::Error => e
          return {
            status: 'error',
            data: {
              decrypted_value: nil,
              key_source: nil,
              decrypted_at: Time.now.iso8601
            },
            errors: ["Invalid format: #{e.message}"]
          }
        end

        # Get the encryption key
        encryption_key = if key
                          case key
                          when EncryptionKey
                            key
                          when String
                            EncryptionKey.new(key, source: :provided)
                          else
                            return {
                              status: 'error',
                              data: {
                                decrypted_value: nil,
                                key_source: nil,
                                decrypted_at: Time.now.iso8601
                              },
                              errors: ['Key must be an EncryptionKey object or valid key string']
                            }
                          end
                        else
                          # Find key using standard discovery
                          key_result = find_encryption_key
                          if key_result[:status] == 'error'
                            return {
                              status: 'error',
                              data: {
                                decrypted_value: nil,
                                key_source: nil,
                                decrypted_at: Time.now.iso8601
                              },
                              errors: key_result[:errors]
                            }
                          end

                          # Create EncryptionKey from discovered key
                          if key_result[:data][:key_source] == 'environment'
                            EncryptionKey.new(ENV['DARKK_KEE'], source: :environment)
                          else
                            EncryptionKey.new(File.read(key_result[:data][:file_path]).strip,
                                            file_path: key_result[:data][:file_path],
                                            source: :file)
                          end
                        end

        # Extract hex data (remove enc:// prefix)
        hex_data = encrypted_value[6..-1]

        # Convert hex to binary
        combined_data = [hex_data].pack('H*')

        # Split IV and encrypted data
        # AES-256-CBC uses 16 byte (128-bit) IV
        iv_size = 16
        if combined_data.length < iv_size
          return {
            status: 'error',
            data: {
              decrypted_value: nil,
              key_source: encryption_key.source.to_s,
              decrypted_at: Time.now.iso8601
            },
            errors: ['Invalid encrypted data: too short to contain IV']
          }
        end

        iv = combined_data[0...iv_size]
        encrypted_data = combined_data[iv_size..-1]

        # Set up AES-256-CBC cipher for decryption
        cipher = OpenSSL::Cipher.new('aes-256-cbc')
        cipher.decrypt
        cipher.key = encryption_key.to_binary
        cipher.iv = iv

        # Decrypt the data
        decrypted_text = cipher.update(encrypted_data) + cipher.final
        decrypted_text.force_encoding('UTF-8')

        {
          status: 'success',
          data: {
            decrypted_value: decrypted_text,
            algorithm: 'aes-256-cbc',
            key_source: encryption_key.source.to_s,
            decrypted_at: Time.now.iso8601
          },
          errors: []
        }
      rescue EnvEncryption::Error => e
        {
          status: 'error',
          data: {
            decrypted_value: nil,
            key_source: nil,
            decrypted_at: Time.now.iso8601
          },
          errors: ["Decryption failed: #{e.message}"]
        }
      rescue => e
        {
          status: 'error',
          data: {
            decrypted_value: nil,
            key_source: nil,
            decrypted_at: Time.now.iso8601
          },
          errors: ["Decryption failed: #{e.message}"]
        }
      end
    end

    def self.generate_key
      begin
        # Generate a cryptographically secure 256-bit (32 byte) key
        key_bytes = SecureRandom.hex(32)

        key = EncryptionKey.new(key_bytes, source: :generated)

        {
          status: 'success',
          data: {
            key: key,
            key_value: key_bytes,
            source: 'generated',
            generated_at: Time.now.iso8601
          },
          errors: []
        }
      rescue => e
        {
          status: 'error',
          data: {
            key: nil,
            key_value: nil,
            source: nil,
            generated_at: Time.now.iso8601
          },
          errors: ["Key generation failed: #{e.message}"]
        }
      end
    end

    def self.save_key_to_file(key, file_path: '.kee')
      begin
        # Accept either an EncryptionKey object or a raw key string
        key_value = case key
                   when EncryptionKey
                     key.value
                   when String
                     # Validate the raw key format
                     unless key.length == 64 && key.match?(/^[a-fA-F0-9]{64}$/)
                       return {
                         status: 'error',
                         data: {
                           file_path: nil,
                           key_saved: false,
                           saved_at: Time.now.iso8601
                         },
                         errors: ['Invalid key format: must be 64 hexadecimal characters']
                       }
                     end
                     key
                   else
                     return {
                       status: 'error',
                       data: {
                         file_path: nil,
                         key_saved: false,
                         saved_at: Time.now.iso8601
                       },
                       errors: ['Key must be an EncryptionKey object or valid key string']
                     }
                   end

        file_path = File.expand_path(file_path)

        # Ensure the directory exists
        dir_path = File.dirname(file_path)
        FileUtils.mkdir_p(dir_path) unless Dir.exist?(dir_path)

        # Write the key to file
        File.write(file_path, key_value)

        # Set secure file permissions (read/write for owner only)
        File.chmod(0600, file_path)

        {
          status: 'success',
          data: {
            file_path: file_path,
            key_saved: true,
            saved_at: Time.now.iso8601
          },
          errors: []
        }
      rescue => e
        {
          status: 'error',
          data: {
            file_path: file_path,
            key_saved: false,
            saved_at: Time.now.iso8601
          },
          errors: ["Failed to save key to file: #{e.message}"]
        }
      end
    end
  end
end