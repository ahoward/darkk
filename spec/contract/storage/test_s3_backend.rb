require 'spec_helper'
require 'digest'
require 'securerandom'

RSpec.describe 'S3 Storage Backend Contract', type: :contract do
  subject(:s3_backend) { Darkk::Storage::S3Backend.new(config) }

  let(:config) do
    {
      bucket: 'darkk-test-bucket',
      region: 'us-east-1',
      access_key_id: 'test-access-key',
      secret_access_key: 'test-secret-key',
      endpoint: nil # Use default AWS S3 endpoint
    }
  end

  let(:test_content) { "This is test content for S3 storage backend contract validation" }
  let(:test_content_binary) { test_content.bytes.pack('C*') }
  let(:expected_checksum) { Digest::SHA256.hexdigest(test_content) }

  describe 'storage backend interface compliance' do
    context 'when S3Backend class exists' do
      it 'should be defined' do
        expect(defined?(Darkk::Storage::S3Backend)).to be_truthy
      end

      it 'should be instantiable with configuration' do
        expect { s3_backend }.not_to raise_error
      end
    end

    describe '#store' do
      context 'with valid content' do
        it 'returns storage_key and checksum' do
          result = s3_backend.store(test_content_binary)

          expect(result).to be_a(Hash)
          expect(result).to have_key(:storage_key)
          expect(result).to have_key(:checksum)
          expect(result).to have_key(:size)

          expect(result[:storage_key]).to be_a(String)
          expect(result[:storage_key]).not_to be_empty
          expect(result[:checksum]).to eq(expected_checksum)
          expect(result[:size]).to eq(test_content_binary.bytesize)
        end

        it 'generates unique storage keys for identical content' do
          result1 = s3_backend.store(test_content_binary)
          result2 = s3_backend.store(test_content_binary)

          expect(result1[:storage_key]).not_to eq(result2[:storage_key])
          expect(result1[:checksum]).to eq(result2[:checksum])
        end

        it 'handles metadata correctly' do
          metadata = {
            content_type: 'text/plain',
            original_filename: 'test.txt'
          }

          result = s3_backend.store(test_content_binary, metadata: metadata)

          expect(result).to have_key(:storage_key)
          expect(result[:checksum]).to eq(expected_checksum)
        end
      end

      context 'with invalid content' do
        it 'raises error for nil content' do
          expect { s3_backend.store(nil) }.to raise_error(ArgumentError)
        end

        it 'raises error for empty content' do
          expect { s3_backend.store('') }.to raise_error(ArgumentError)
        end
      end
    end

    describe '#retrieve' do
      let(:storage_key) { s3_backend.store(test_content_binary)[:storage_key] }

      context 'with valid storage key' do
        it 'returns original content' do
          retrieved_content = s3_backend.retrieve(storage_key)

          expect(retrieved_content).to eq(test_content_binary)
        end

        it 'verifies checksum by default' do
          # This should not raise an error if checksum verification passes
          expect { s3_backend.retrieve(storage_key) }.not_to raise_error
        end

        it 'can skip checksum verification' do
          retrieved_content = s3_backend.retrieve(storage_key, verify_checksum: false)

          expect(retrieved_content).to eq(test_content_binary)
        end
      end

      context 'with invalid storage key' do
        it 'raises error for non-existent key' do
          fake_key = "non-existent-#{SecureRandom.uuid}"

          expect { s3_backend.retrieve(fake_key) }.to raise_error(Darkk::Storage::ContentNotFoundError)
        end

        it 'raises error for nil key' do
          expect { s3_backend.retrieve(nil) }.to raise_error(ArgumentError)
        end

        it 'raises error for empty key' do
          expect { s3_backend.retrieve('') }.to raise_error(ArgumentError)
        end
      end
    end

    describe '#exists?' do
      let(:storage_key) { s3_backend.store(test_content_binary)[:storage_key] }

      context 'with valid storage key' do
        it 'returns true for existing content' do
          expect(s3_backend.exists?(storage_key)).to be true
        end

        it 'returns metadata for existing content' do
          metadata = s3_backend.exists?(storage_key, include_metadata: true)

          expect(metadata).to be_a(Hash)
          expect(metadata[:exists]).to be true
          expect(metadata[:size]).to eq(test_content_binary.bytesize)
          expect(metadata[:checksum]).to eq(expected_checksum)
        end
      end

      context 'with invalid storage key' do
        it 'returns false for non-existent content' do
          fake_key = "non-existent-#{SecureRandom.uuid}"

          expect(s3_backend.exists?(fake_key)).to be false
        end

        it 'raises error for nil key' do
          expect { s3_backend.exists?(nil) }.to raise_error(ArgumentError)
        end

        it 'raises error for empty key' do
          expect { s3_backend.exists?('') }.to raise_error(ArgumentError)
        end
      end
    end

    describe '#delete' do
      let(:storage_key) { s3_backend.store(test_content_binary)[:storage_key] }

      context 'with valid storage key' do
        it 'removes content successfully' do
          expect(s3_backend.exists?(storage_key)).to be true

          result = s3_backend.delete(storage_key)

          expect(result).to be_a(Hash)
          expect(result[:status]).to eq('success')
          expect(result[:storage_key]).to eq(storage_key)
          expect(result).to have_key(:deleted_at)

          expect(s3_backend.exists?(storage_key)).to be false
        end

        it 'supports force deletion' do
          result = s3_backend.delete(storage_key, force: true)

          expect(result[:status]).to eq('success')
          expect(s3_backend.exists?(storage_key)).to be false
        end
      end

      context 'with invalid storage key' do
        it 'raises error for non-existent content' do
          fake_key = "non-existent-#{SecureRandom.uuid}"

          expect { s3_backend.delete(fake_key) }.to raise_error(Darkk::Storage::ContentNotFoundError)
        end

        it 'raises error for nil key' do
          expect { s3_backend.delete(nil) }.to raise_error(ArgumentError)
        end

        it 'raises error for empty key' do
          expect { s3_backend.delete('') }.to raise_error(ArgumentError)
        end
      end
    end

    describe 'error handling' do
      context 'when S3 service is unavailable' do
        let(:broken_config) do
          config.merge(
            endpoint: 'https://invalid-s3-endpoint.example.com',
            region: 'invalid-region'
          )
        end

        subject(:broken_backend) { Darkk::Storage::S3Backend.new(broken_config) }

        it 'raises appropriate error for connection failures' do
          expect { broken_backend.store(test_content_binary) }.to raise_error(Darkk::Storage::BackendError)
        end
      end

      context 'when access is denied' do
        let(:unauthorized_config) do
          config.merge(
            access_key_id: 'invalid-key',
            secret_access_key: 'invalid-secret'
          )
        end

        subject(:unauthorized_backend) { Darkk::Storage::S3Backend.new(unauthorized_config) }

        it 'raises appropriate error for authentication failures' do
          expect { unauthorized_backend.store(test_content_binary) }.to raise_error(Darkk::Storage::AccessDeniedError)
        end
      end
    end

    describe 'configuration validation' do
      context 'with missing required configuration' do
        it 'raises error for missing bucket' do
          invalid_config = config.reject { |k, _| k == :bucket }

          expect { Darkk::Storage::S3Backend.new(invalid_config) }.to raise_error(ArgumentError)
        end

        it 'raises error for missing credentials' do
          invalid_config = config.reject { |k, _| k == :access_key_id }

          expect { Darkk::Storage::S3Backend.new(invalid_config) }.to raise_error(ArgumentError)
        end
      end

      context 'with valid configuration' do
        it 'accepts all required parameters' do
          expect { s3_backend }.not_to raise_error
        end

        it 'accepts optional endpoint parameter' do
          config_with_endpoint = config.merge(endpoint: 'https://custom-s3.example.com')

          expect { Darkk::Storage::S3Backend.new(config_with_endpoint) }.not_to raise_error
        end
      end
    end
  end

  describe 'storage backend capabilities' do
    it 'reports correct backend name' do
      expect(s3_backend.name).to eq('s3')
    end

    it 'reports availability status' do
      expect(s3_backend).to respond_to(:available?)
      expect([true, false]).to include(s3_backend.available?)
    end

    it 'reports capabilities' do
      capabilities = s3_backend.capabilities

      expect(capabilities).to be_a(Hash)
      expect(capabilities).to have_key(:max_file_size)
      expect(capabilities).to have_key(:supports_streaming)
      expect(capabilities).to have_key(:supports_encryption)

      expect(capabilities[:max_file_size]).to be > 0
      expect([true, false]).to include(capabilities[:supports_streaming])
      expect([true, false]).to include(capabilities[:supports_encryption])
    end
  end
end