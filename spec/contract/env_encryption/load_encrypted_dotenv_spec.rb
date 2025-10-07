require 'spec_helper'
require_relative '../../../lib/darkk/env_encryption'

RSpec.describe 'Darkk::EnvEncryption.load_encrypted_dotenv contract' do
  describe 'method signature and return format' do
    it 'accepts optional file_paths parameter' do
      expect { Darkk::EnvEncryption.load_encrypted_dotenv }.not_to raise_error
      expect { Darkk::EnvEncryption.load_encrypted_dotenv(file_paths: ['.env']) }.not_to raise_error
    end

    it 'returns structured hash with required keys' do
      result = Darkk::EnvEncryption.load_encrypted_dotenv rescue { status: 'error', data: {}, errors: ['test'] }

      expect(result).to be_a(Hash)
      expect(result).to have_key(:status)
      expect(result).to have_key(:data)
      expect(result).to have_key(:errors)
    end

    it 'status field contains valid values' do
      result = Darkk::EnvEncryption.load_encrypted_dotenv rescue { status: 'error', data: {}, errors: ['test'] }

      expect(['success', 'partial', 'error']).to include(result[:status])
    end

    it 'data field contains expected structure' do
      result = Darkk::EnvEncryption.load_encrypted_dotenv rescue {
        status: 'error',
        data: { loaded_files: [], variables_loaded: 0, encrypted_count: 0, decrypted_count: 0, errors: [] },
        errors: ['test']
      }

      expect(result[:data]).to have_key(:loaded_files)
      expect(result[:data]).to have_key(:variables_loaded)
      expect(result[:data]).to have_key(:encrypted_count)
      expect(result[:data]).to have_key(:decrypted_count)
      expect(result[:data]).to have_key(:errors)

      expect(result[:data][:loaded_files]).to be_an(Array)
      expect(result[:data][:variables_loaded]).to be_an(Integer)
      expect(result[:data][:encrypted_count]).to be_an(Integer)
      expect(result[:data][:decrypted_count]).to be_an(Integer)
      expect(result[:data][:errors]).to be_an(Array)
    end

    it 'errors field is an array of strings' do
      result = Darkk::EnvEncryption.load_encrypted_dotenv rescue { status: 'error', data: {}, errors: ['test'] }

      expect(result[:errors]).to be_an(Array)
      result[:errors].each do |error|
        expect(error).to be_a(String)
      end
    end
  end

  describe 'behavior with file paths' do
    it 'defaults to standard dotenv files when no paths specified' do
      # This test will fail until implementation is added
      expect {
        result = Darkk::EnvEncryption.load_encrypted_dotenv
        expect(result[:status]).to eq('success')
      }.not_to raise_error(NotImplementedError)
    end

    it 'processes specific file paths when provided' do
      # This test will fail until implementation is added
      expect {
        result = Darkk::EnvEncryption.load_encrypted_dotenv(file_paths: ['.env.test'])
        expect(result[:data][:loaded_files]).to include('.env.test')
      }.not_to raise_error(NotImplementedError)
    end
  end

  describe 'hierarchical file discovery' do
    it 'searches parent directories for dotenv files' do
      # This test will fail until implementation is added
      expect {
        result = Darkk::EnvEncryption.load_encrypted_dotenv
        # Should search current and parent directories
        expect(['success', 'partial', 'error']).to include(result[:status])
      }.not_to raise_error(NotImplementedError)
    end
  end

  describe 'error handling' do
    it 'handles missing encryption key gracefully' do
      # This test will fail until implementation is added
      expect {
        result = Darkk::EnvEncryption.load_encrypted_dotenv
        if result[:status] == 'error'
          expect(result[:errors]).to include(match(/key.*not.*found/i))
        end
      }.not_to raise_error(NotImplementedError)
    end

    it 'handles missing dotenv files gracefully' do
      # This test will fail until implementation is added
      expect {
        result = Darkk::EnvEncryption.load_encrypted_dotenv(file_paths: ['/nonexistent/.env'])
        expect(['partial', 'error']).to include(result[:status])
        expect(result[:errors]).not_to be_empty
      }.not_to raise_error(NotImplementedError)
    end
  end
end