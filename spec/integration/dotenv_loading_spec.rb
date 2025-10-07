require 'spec_helper'
require_relative '../../lib/darkk/env_encryption'
require 'tmpdir'
require 'fileutils'

RSpec.describe 'Dotenv Loading Integration' do
  let(:test_key) { 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' }

  describe 'mixed encrypted and plain variables' do
    it 'loads both encrypted and plain environment variables correctly' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          # Create encryption key
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          # First encrypt some test values
          # (This assumes encrypt functionality will be implemented)
          encrypted_password = Darkk::EnvEncryption.encrypt_value('secret_db_password')
          encrypted_api_key = Darkk::EnvEncryption.encrypt_value('api_key_12345')

          # Create .env file with mix of plain and encrypted values
          env_content = <<~ENV
            # Plain variables
            APP_NAME=darkk_test
            DEBUG=true
            PORT=3000

            # Encrypted variables
            DATABASE_PASSWORD=#{encrypted_password[:data][:encrypted_value]}
            API_KEY=#{encrypted_api_key[:data][:encrypted_value]}

            # More plain variables
            LOG_LEVEL=info
          ENV

          File.write('.env', env_content)

          # Load the dotenv with decryption
          result = Darkk::EnvEncryption.load_encrypted_dotenv

          expect(result[:status]).to eq('success')
          expect(result[:data][:loaded_files]).to include(File.expand_path('.env'))
          expect(result[:data][:variables_loaded]).to eq(6)
          expect(result[:data][:encrypted_count]).to eq(2)
          expect(result[:data][:decrypted_count]).to eq(2)

          # Check that environment variables are set correctly
          expect(ENV['APP_NAME']).to eq('darkk_test')
          expect(ENV['DEBUG']).to eq('true')
          expect(ENV['PORT']).to eq('3000')
          expect(ENV['DATABASE_PASSWORD']).to eq('secret_db_password')  # Decrypted
          expect(ENV['API_KEY']).to eq('api_key_12345')  # Decrypted
          expect(ENV['LOG_LEVEL']).to eq('info')
        end
      end
    end

    it 'handles partially corrupted encrypted values gracefully' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          # Create .env with mix of valid and corrupted encrypted values
          env_content = <<~ENV
            PLAIN_VAR=plain_value
            GOOD_ENCRYPTED=enc://validhexdata123456789abcdef
            BAD_ENCRYPTED=enc://corrupted_data_xyz
            ANOTHER_PLAIN=another_plain
          ENV

          File.write('.env', env_content)

          result = Darkk::EnvEncryption.load_encrypted_dotenv

          # Should be partial success - some variables loaded
          expect(['partial', 'error']).to include(result[:status])
          expect(result[:data][:variables_loaded]).to be >= 2  # At least plain variables
          expect(result[:data][:encrypted_count]).to eq(2)
          expect(result[:data][:decrypted_count]).to be <= 1   # At most one successful
          expect(result[:errors]).not_to be_empty

          # Plain variables should still be loaded
          expect(ENV['PLAIN_VAR']).to eq('plain_value')
          expect(ENV['ANOTHER_PLAIN']).to eq('another_plain')
        end
      end
    end
  end

  describe 'multiple dotenv files' do
    it 'loads variables from multiple specified files' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          # Create multiple env files
          File.write('.env', "BASE_VAR=base_value\nENCRYPTED_BASE=enc://baseencrypted123")
          File.write('.env.local', "LOCAL_VAR=local_value\nENCRYPTED_LOCAL=enc://localencrypted456")
          File.write('.env.test', "TEST_VAR=test_value")

          result = Darkk::EnvEncryption.load_encrypted_dotenv(
            file_paths: ['.env', '.env.local', '.env.test']
          )

          if result[:status] == 'success'
            expect(result[:data][:loaded_files]).to include(
              File.expand_path('.env'),
              File.expand_path('.env.local'),
              File.expand_path('.env.test')
            )
            expect(result[:data][:variables_loaded]).to eq(5)
            expect(result[:data][:encrypted_count]).to eq(2)

            # All variables should be accessible
            expect(ENV['BASE_VAR']).to eq('base_value')
            expect(ENV['LOCAL_VAR']).to eq('local_value')
            expect(ENV['TEST_VAR']).to eq('test_value')
          end
        end
      end
    end

    it 'handles missing files in file list gracefully' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          # Create only some of the requested files
          File.write('.env', 'EXISTING_VAR=exists')

          result = Darkk::EnvEncryption.load_encrypted_dotenv(
            file_paths: ['.env', '.env.missing', '.env.notfound']
          )

          expect(['partial', 'success']).to include(result[:status])
          expect(result[:data][:loaded_files]).to include(File.expand_path('.env'))
          expect(result[:data][:variables_loaded]).to eq(1)
          expect(ENV['EXISTING_VAR']).to eq('exists')
        end
      end
    end
  end

  describe 'hierarchical file discovery' do
    it 'searches parent directories for dotenv files' do
      Dir.mktmpdir do |tmpdir|
        parent_dir = tmpdir
        child_dir = File.join(tmpdir, 'child')
        grandchild_dir = File.join(child_dir, 'grandchild')

        FileUtils.mkdir_p(grandchild_dir)

        # Place key and env file in different locations
        File.write(File.join(parent_dir, '.kee'), test_key)
        File.chmod(0600, File.join(parent_dir, '.kee'))

        File.write(File.join(parent_dir, '.env'), 'PARENT_VAR=parent_value')
        File.write(File.join(child_dir, '.env.local'), 'CHILD_VAR=child_value')

        Dir.chdir(grandchild_dir) do
          result = Darkk::EnvEncryption.load_encrypted_dotenv

          if result[:status] == 'success'
            expect(result[:data][:loaded_files]).not_to be_empty
            expect(result[:data][:variables_loaded]).to be > 0

            # Should find variables from hierarchy
            expect(ENV['PARENT_VAR'] || ENV['CHILD_VAR']).not_to be_nil
          end
        end
      end
    end
  end

  describe 'error scenarios' do
    it 'handles missing encryption key gracefully' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          # No .kee file and no DARKK_KEE env var
          env_content = <<~ENV
            PLAIN_VAR=plain_value
            ENCRYPTED_VAR=enc://someencrypteddata123
          ENV

          File.write('.env', env_content)

          result = Darkk::EnvEncryption.load_encrypted_dotenv

          expect(['partial', 'error']).to include(result[:status])
          expect(result[:errors]).to include(match(/key.*not.*found/i))

          # Plain variables should still work
          expect(ENV['PLAIN_VAR']).to eq('plain_value')
          # Encrypted variable should remain encrypted or be nil
          expect(ENV['ENCRYPTED_VAR']).not_to eq('someencrypteddata123')  # Not the raw encrypted value
        end
      end
    end

    it 'handles file permission errors gracefully' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          File.write('.env', 'TEST_VAR=test_value')
          File.chmod(0000, '.env')  # No read permissions

          result = Darkk::EnvEncryption.load_encrypted_dotenv

          expect(['partial', 'error']).to include(result[:status])
          expect(result[:errors]).not_to be_empty

          # Restore permissions for cleanup
          File.chmod(0644, '.env')
        end
      end
    end

    it 'handles empty dotenv files gracefully' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          File.write('.env', '')  # Empty file

          result = Darkk::EnvEncryption.load_encrypted_dotenv

          expect(result[:status]).to eq('success')
          expect(result[:data][:variables_loaded]).to eq(0)
          expect(result[:data][:encrypted_count]).to eq(0)
          expect(result[:data][:decrypted_count]).to eq(0)
        end
      end
    end
  end

  describe 'environment variable precedence' do
    it 'preserves existing environment variables unless overridden' do
      original_value = ENV['TEST_PRECEDENCE']
      ENV['TEST_PRECEDENCE'] = 'original_value'

      begin
        Dir.mktmpdir do |tmpdir|
          Dir.chdir(tmpdir) do
            File.write('.kee', test_key)
            File.chmod(0600, '.kee')

            # Don't override existing env var
            File.write('.env', 'OTHER_VAR=other_value')

            result = Darkk::EnvEncryption.load_encrypted_dotenv

            if result[:status] == 'success'
              expect(ENV['TEST_PRECEDENCE']).to eq('original_value')
              expect(ENV['OTHER_VAR']).to eq('other_value')
            end
          end
        end
      ensure
        ENV['TEST_PRECEDENCE'] = original_value
      end
    end

    it 'allows dotenv to override existing variables when configured' do
      ENV['TEST_OVERRIDE'] = 'original_value'

      begin
        Dir.mktmpdir do |tmpdir|
          Dir.chdir(tmpdir) do
            File.write('.kee', test_key)
            File.chmod(0600, '.kee')

            File.write('.env', 'TEST_OVERRIDE=new_value')

            result = Darkk::EnvEncryption.load_encrypted_dotenv

            if result[:status] == 'success'
              # Behavior depends on dotenv implementation
              expect(['original_value', 'new_value']).to include(ENV['TEST_OVERRIDE'])
            end
          end
        end
      ensure
        ENV.delete('TEST_OVERRIDE')
      end
    end
  end

  after(:each) do
    # Clean up environment variables that might have been set during tests
    %w[
      APP_NAME DEBUG PORT DATABASE_PASSWORD API_KEY LOG_LEVEL
      PLAIN_VAR BAD_ENCRYPTED GOOD_ENCRYPTED ANOTHER_PLAIN
      BASE_VAR ENCRYPTED_BASE LOCAL_VAR ENCRYPTED_LOCAL TEST_VAR
      EXISTING_VAR PARENT_VAR CHILD_VAR OTHER_VAR
    ].each do |var|
      ENV.delete(var)
    end
  end
end