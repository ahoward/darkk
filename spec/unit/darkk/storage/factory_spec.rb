require 'spec_helper'
require 'tempfile'

RSpec.describe Darkk::Storage::Factory do
  describe '.available_backends' do
    it 'returns a list of supported backend types' do
      backends = described_class.available_backends
      expect(backends).to include('filesystem', 's3')
      expect(backends).to be_an(Array)
    end
  end

  describe '.backend_supported?' do
    it 'returns true for supported backends' do
      expect(described_class.backend_supported?('filesystem')).to be true
      expect(described_class.backend_supported?('s3')).to be true
    end

    it 'returns false for unsupported backends' do
      expect(described_class.backend_supported?('invalid')).to be false
      expect(described_class.backend_supported?('redis')).to be false
    end

    it 'handles string and symbol inputs' do
      expect(described_class.backend_supported?(:filesystem)).to be true
      expect(described_class.backend_supported?(:invalid)).to be false
    end
  end

  describe '.determine_default_backend' do
    it 'returns a valid backend name' do
      default = described_class.determine_default_backend
      expect(default).to be_a(String)
      expect(described_class.backend_supported?(default)).to be true
    end

    it 'falls back to filesystem when no configuration is available' do
      # Mock empty configuration responses
      allow(Darkk::StorageBackend).to receive(:default).and_return(nil)
      allow(Darkk::Configuration).to receive(:load).and_return({})

      default = described_class.determine_default_backend
      expect(default).to eq('filesystem')
    end
  end

  describe '.load_backend_config' do
    context 'when configuration is available' do
      before do
        allow(Darkk::Configuration).to receive(:load).and_return({
          'storage' => {
            'backends' => {
              'filesystem' => {
                'storage_root' => '/custom/path'
              },
              's3' => {
                'bucket' => 'test-bucket',
                'region' => 'us-west-2'
              }
            }
          }
        })
      end

      it 'loads configuration for filesystem backend' do
        config = described_class.load_backend_config('filesystem')
        expect(config).to include(storage_root: '/custom/path')
      end

      it 'loads configuration for s3 backend' do
        config = described_class.load_backend_config('s3')
        expect(config).to include(bucket: 'test-bucket', region: 'us-west-2')
      end
    end

    context 'when configuration is not available' do
      before do
        allow(Darkk::StorageBackend).to receive(:by_name).and_return(nil)
        allow(Darkk::Configuration).to receive(:load).and_return({})
      end

      it 'returns empty hash for missing backend config' do
        config = described_class.load_backend_config('missing_backend')
        expect(config).to eq({})
      end
    end
  end

  describe '.validate_backend_config' do
    context 'filesystem backend' do
      it 'validates empty config successfully' do
        expect {
          described_class.validate_backend_config('filesystem', {})
        }.not_to raise_error
      end

      it 'validates config with storage_root' do
        expect {
          described_class.validate_backend_config('filesystem', {
            storage_root: Dir.tmpdir
          })
        }.not_to raise_error
      end

      it 'raises error for invalid storage_root' do
        expect {
          described_class.validate_backend_config('filesystem', {
            storage_root: '/nonexistent/parent/directory'
          })
        }.to raise_error(Darkk::Storage::ConfigurationError)
      end
    end

    context 's3 backend' do
      let(:valid_s3_config) do
        {
          bucket: 'test-bucket',
          region: 'us-east-1',
          access_key_id: 'test-key',
          secret_access_key: 'test-secret'
        }
      end

      it 'validates complete S3 configuration' do
        expect {
          described_class.validate_backend_config('s3', valid_s3_config)
        }.not_to raise_error
      end

      it 'raises error for missing required keys' do
        incomplete_config = valid_s3_config.dup
        incomplete_config.delete(:bucket)

        expect {
          described_class.validate_backend_config('s3', incomplete_config)
        }.to raise_error(Darkk::Storage::ConfigurationError, /Missing required configuration keys/)
      end

      it 'raises error for invalid bucket name' do
        invalid_config = valid_s3_config.merge(bucket: 'Invalid_Bucket_Name')

        expect {
          described_class.validate_backend_config('s3', invalid_config)
        }.to raise_error(Darkk::Storage::ConfigurationError, /Invalid S3 bucket name format/)
      end

      it 'raises error for invalid region' do
        invalid_config = valid_s3_config.merge(region: 'invalid region')

        expect {
          described_class.validate_backend_config('s3', invalid_config)
        }.to raise_error(Darkk::Storage::ConfigurationError, /Invalid S3 region format/)
      end
    end
  end

  describe '.create_backend' do
    context 'filesystem backend' do
      it 'creates filesystem backend with default config' do
        backend = described_class.create_backend(backend_name: 'filesystem')
        expect(backend).to be_a(Darkk::Storage::FilesystemBackend)
        expect(backend).to respond_to(:store)
        expect(backend).to respond_to(:retrieve)
      end

      it 'creates filesystem backend with custom config' do
        temp_dir = Dir.mktmpdir
        backend = described_class.create_backend(
          backend_name: 'filesystem',
          config: { storage_root: temp_dir }
        )
        expect(backend).to be_a(Darkk::Storage::FilesystemBackend)
        expect(backend.storage_root).to eq(temp_dir)
      ensure
        FileUtils.remove_entry(temp_dir) if temp_dir && Dir.exist?(temp_dir)
      end
    end

    context 's3 backend' do
      let(:s3_config) do
        {
          bucket: 'test-bucket',
          region: 'us-east-1',
          access_key_id: 'test-key',
          secret_access_key: 'test-secret'
        }
      end

      it 'creates S3 backend with valid config' do
        backend = described_class.create_backend(
          backend_name: 's3',
          config: s3_config
        )
        expect(backend).to be_a(Darkk::Storage::S3Backend)
        expect(backend).to respond_to(:store)
        expect(backend).to respond_to(:retrieve)
      end
    end

    context 'error handling' do
      it 'raises error for unsupported backend' do
        expect {
          described_class.create_backend(backend_name: 'unsupported')
        }.to raise_error(Darkk::Storage::BackendError, /Unsupported backend/)
      end

      it 'raises error for invalid S3 configuration' do
        expect {
          described_class.create_backend(
            backend_name: 's3',
            config: { bucket: 'test' }  # Missing required keys
          )
        }.to raise_error(Darkk::Storage::ConfigurationError)
      end
    end
  end

  describe '.create_test_backend' do
    it 'creates filesystem backend with test configuration' do
      backend = described_class.create_test_backend('filesystem')
      expect(backend).to be_a(Darkk::Storage::FilesystemBackend)
      expect(backend.storage_root).to include('darkk_test_storage')
    end

    it 'creates S3 backend with test configuration' do
      backend = described_class.create_test_backend('s3')
      expect(backend).to be_a(Darkk::Storage::S3Backend)
    end

    it 'allows custom test configuration' do
      backend = described_class.create_test_backend('s3', {
        bucket: 'custom-test-bucket',
        endpoint: 'http://localhost:9001'
      })
      expect(backend).to be_a(Darkk::Storage::S3Backend)
    end

    it 'raises error for unsupported backend' do
      expect {
        described_class.create_test_backend('unsupported')
      }.to raise_error(Darkk::Storage::BackendError)
    end
  end

  describe 'error handling and edge cases' do
    context 'when database is not available' do
      before do
        allow(Darkk::StorageBackend).to receive(:default).and_raise(StandardError, 'Database not available')
        allow(Darkk::StorageBackend).to receive(:by_name).and_raise(StandardError, 'Database not available')
      end

      it 'gracefully falls back when StorageBackend model is unavailable' do
        expect {
          described_class.determine_default_backend
        }.not_to raise_error

        expect {
          described_class.load_backend_config('filesystem')
        }.not_to raise_error
      end
    end

    context 'when configuration loading fails' do
      before do
        allow(Darkk::Configuration).to receive(:load).and_raise(StandardError, 'Config error')
      end

      it 'gracefully handles configuration errors' do
        expect {
          described_class.determine_default_backend
        }.not_to raise_error

        config = described_class.load_backend_config('filesystem')
        expect(config).to eq({})
      end
    end
  end

  describe 'integration with backend classes' do
    it 'ensures created backends implement expected interface' do
      backend = described_class.create_backend(backend_name: 'filesystem')

      # Check that backend implements the storage interface
      expect(backend).to respond_to(:store)
      expect(backend).to respond_to(:retrieve)
      expect(backend).to respond_to(:exists?)
      expect(backend).to respond_to(:delete)

      # Check backend metadata methods
      expect(backend).to respond_to(:name) if backend.respond_to?(:name)
      expect(backend).to respond_to(:is_active) if backend.respond_to?(:is_active)
    end
  end
end