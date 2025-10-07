require 'spec_helper'
require_relative '../../lib/darkk/env_encryption'
require 'tmpdir'
require 'fileutils'

RSpec.describe 'Encrypt/Decrypt Round-trip Integration' do
  let(:test_key) { 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' }

  describe 'basic round-trip functionality' do
    it 'successfully encrypts and decrypts simple text' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          original_text = 'simple_test_password'

          # Encrypt the value
          encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
          expect(encrypt_result[:status]).to eq('success')
          expect(encrypt_result[:data][:encrypted_value]).to start_with('enc://')

          # Decrypt the value
          decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
          expect(decrypt_result[:status]).to eq('success')
          expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
        end
      end
    end

    it 'produces different encrypted values for same plaintext' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          text = 'consistent_test_value'

          # Encrypt the same value multiple times
          result1 = Darkk::EnvEncryption.encrypt_value(text)
          result2 = Darkk::EnvEncryption.encrypt_value(text)
          result3 = Darkk::EnvEncryption.encrypt_value(text)

          expect(result1[:status]).to eq('success')
          expect(result2[:status]).to eq('success')
          expect(result3[:status]).to eq('success')

          # Encrypted values should be different (due to random IV)
          expect(result1[:data][:encrypted_value]).not_to eq(result2[:data][:encrypted_value])
          expect(result2[:data][:encrypted_value]).not_to eq(result3[:data][:encrypted_value])

          # But all should decrypt to the same original value
          decrypt1 = Darkk::EnvEncryption.decrypt_value(result1[:data][:encrypted_value])
          decrypt2 = Darkk::EnvEncryption.decrypt_value(result2[:data][:encrypted_value])
          decrypt3 = Darkk::EnvEncryption.decrypt_value(result3[:data][:encrypted_value])

          expect(decrypt1[:data][:decrypted_value]).to eq(text)
          expect(decrypt2[:data][:decrypted_value]).to eq(text)
          expect(decrypt3[:data][:decrypted_value]).to eq(text)
        end
      end
    end
  end

  describe 'various data types and formats' do
    before do
      @tmpdir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@tmpdir)
      File.write('.kee', test_key)
      File.chmod(0600, '.kee')
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@tmpdir)
    end

    it 'handles empty strings' do
      original_text = ''

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      if encrypt_result[:status] == 'success'
        decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
        expect(decrypt_result[:status]).to eq('success')
        expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
      else
        # Empty strings might be rejected - that's acceptable behavior
        expect(encrypt_result[:errors]).to include(match(/empty|required/i))
      end
    end

    it 'handles whitespace-only strings' do
      original_text = '   \t\n  '

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end

    it 'handles special characters and symbols' do
      original_text = 'password!@#$%^&*()_+-={}[]|\\:";\'<>?,./'

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end

    it 'handles Unicode and international characters' do
      original_text = 'café_münchen_тест_测试_🔐🌍'

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end

    it 'handles multiline strings' do
      original_text = <<~MULTILINE
        This is a multiline
        database connection string:

        postgresql://user:pass@host:5432/db?sslmode=require

        With empty lines and trailing spaces.
      MULTILINE

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end

    it 'handles large text values' do
      original_text = 'A' * 10000  # 10KB of text

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end

    it 'handles JSON-like strings' do
      original_text = '{"database":{"host":"localhost","password":"secret123!"},"api_key":"key_12345"}'

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end

    it 'handles URL-like strings with special encoding' do
      original_text = 'postgresql://user%40domain:p%40ssw%3rd@host.com:5432/database_name?sslmode=require&param=value%20with%20spaces'

      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end
  end

  describe 'key source consistency' do
    it 'works with file-based keys' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          original_text = 'file_key_test'

          encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
          expect(encrypt_result[:status]).to eq('success')
          expect(encrypt_result[:data][:key_source]).to eq('file')

          decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
          expect(decrypt_result[:status]).to eq('success')
          expect(decrypt_result[:data][:key_source]).to eq('file')
          expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
        end
      end
    end

    it 'works with environment variable keys' do
      original_env = ENV['DARKK_KEE']
      ENV['DARKK_KEE'] = test_key

      begin
        Dir.mktmpdir do |tmpdir|
          Dir.chdir(tmpdir) do
            original_text = 'env_key_test'

            encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
            expect(encrypt_result[:status]).to eq('success')
            expect(encrypt_result[:data][:key_source]).to eq('environment')

            decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
            expect(decrypt_result[:status]).to eq('success')
            expect(decrypt_result[:data][:key_source]).to eq('environment')
            expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
          end
        end
      ensure
        ENV['DARKK_KEE'] = original_env
      end
    end

    it 'works with explicitly provided keys' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          original_text = 'provided_key_test'
          provided_key = 'b' * 64  # Different key

          encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text, key: provided_key)
          expect(encrypt_result[:status]).to eq('success')
          expect(encrypt_result[:data][:key_source]).to eq('provided')

          decrypt_result = Darkk::EnvEncryption.decrypt_value(
            encrypt_result[:data][:encrypted_value],
            key: provided_key
          )
          expect(decrypt_result[:status]).to eq('success')
          expect(decrypt_result[:data][:key_source]).to eq('provided')
          expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
        end
      end
    end
  end

  describe 'cross-key compatibility' do
    it 'fails gracefully when using wrong key for decryption' do
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          original_text = 'cross_key_test'
          wrong_key = 'c' * 64

          # Encrypt with file key
          encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
          expect(encrypt_result[:status]).to eq('success')

          # Try to decrypt with wrong key
          decrypt_result = Darkk::EnvEncryption.decrypt_value(
            encrypt_result[:data][:encrypted_value],
            key: wrong_key
          )

          expect(decrypt_result[:status]).to eq('error')
          expect(decrypt_result[:errors]).to include(match(/decrypt.*failed|wrong.*key/i))
        end
      end
    end

    it 'maintains consistency across different key sources for same key value' do
      # Test that the same key value works regardless of source
      Dir.mktmpdir do |tmpdir|
        Dir.chdir(tmpdir) do
          original_text = 'consistency_test'

          # Test with file-based key
          File.write('.kee', test_key)
          File.chmod(0600, '.kee')

          encrypt_with_file = Darkk::EnvEncryption.encrypt_value(original_text)
          expect(encrypt_with_file[:status]).to eq('success')

          # Test decryption with explicitly provided same key
          decrypt_with_provided = Darkk::EnvEncryption.decrypt_value(
            encrypt_with_file[:data][:encrypted_value],
            key: test_key
          )
          expect(decrypt_with_provided[:status]).to eq('success')
          expect(decrypt_with_provided[:data][:decrypted_value]).to eq(original_text)
        end
      end
    end
  end

  describe 'format validation and corruption handling' do
    before do
      @tmpdir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@tmpdir)
      File.write('.kee', test_key)
      File.chmod(0600, '.kee')
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@tmpdir)
    end

    it 'rejects corrupted encrypted values gracefully' do
      original_text = 'corruption_test'

      # Get a valid encrypted value
      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      expect(encrypt_result[:status]).to eq('success')

      encrypted_value = encrypt_result[:data][:encrypted_value]

      # Corrupt the encrypted data
      corrupted_value = encrypted_value[0..-10] + 'corrupted'

      decrypt_result = Darkk::EnvEncryption.decrypt_value(corrupted_value)
      expect(decrypt_result[:status]).to eq('error')
      expect(decrypt_result[:errors]).to include(match(/decrypt.*failed|corrupt/i))
    end

    it 'validates encrypted value format strictly' do
      invalid_formats = [
        'invalid_no_prefix',
        'enc://',  # Empty after prefix
        'enc://xyz',  # Invalid hex
        'enc://1234',  # Too short
        'ENC://abcdef123456',  # Wrong case prefix
        'enc:abcdef123456'  # Missing //
      ]

      invalid_formats.each do |invalid_format|
        decrypt_result = Darkk::EnvEncryption.decrypt_value(invalid_format)
        expect(decrypt_result[:status]).to eq('error')
        expect(decrypt_result[:errors]).to include(match(/invalid.*format/i))
      end
    end
  end

  describe 'performance characteristics' do
    before do
      @tmpdir = Dir.mktmpdir
      @original_dir = Dir.pwd
      Dir.chdir(@tmpdir)
      File.write('.kee', test_key)
      File.chmod(0600, '.kee')
    end

    after do
      Dir.chdir(@original_dir)
      FileUtils.rm_rf(@tmpdir)
    end

    it 'completes encryption/decryption within reasonable time limits' do
      original_text = 'performance_test_value'

      # Measure encryption time
      encrypt_start = Time.now
      encrypt_result = Darkk::EnvEncryption.encrypt_value(original_text)
      encrypt_time = Time.now - encrypt_start

      expect(encrypt_result[:status]).to eq('success')
      expect(encrypt_time).to be < 0.1  # Should complete within 100ms

      # Measure decryption time
      decrypt_start = Time.now
      decrypt_result = Darkk::EnvEncryption.decrypt_value(encrypt_result[:data][:encrypted_value])
      decrypt_time = Time.now - decrypt_start

      expect(decrypt_result[:status]).to eq('success')
      expect(decrypt_time).to be < 0.1  # Should complete within 100ms
      expect(decrypt_result[:data][:decrypted_value]).to eq(original_text)
    end
  end
end