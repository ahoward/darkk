require 'spec_helper'
require 'tempfile'
require 'digest'
require 'fileutils'

RSpec.describe 'FilesystemStorageBackend Contract' do
  let(:backend) { Darkk::Storage::FilesystemBackend.new(storage_root: temp_dir) }
  let(:temp_dir) { Dir.mktmpdir('darkk_test_storage') }
  let(:test_content) { "This is test content for storage backend validation" }
  let(:test_content_bytes) { test_content.bytes }
  let(:expected_checksum) { Digest::SHA256.hexdigest(test_content) }

  after do
    FileUtils.rm_rf(temp_dir) if Dir.exist?(temp_dir)
  end

  describe 'storage backend interface compliance' do
    context 'when backend is not implemented' do
      it 'fails to instantiate FilesystemBackend' do
        expect { Darkk::Storage::FilesystemBackend }.to raise_error(NameError, /uninitialized constant.*FilesystemBackend/)
      end
    end
  end

  describe '#store' do
    context 'when implementation exists' do
      it 'stores content to filesystem and returns storage_key' do
        result = backend.store(test_content)

        expect(result).to be_a(Hash)
        expect(result[:status]).to eq('success')
        expect(result[:data]).to include(:storage_key, :checksum, :size)
        expect(result[:data][:storage_key]).to be_a(String)
        expect(result[:data][:storage_key]).not_to be_empty
        expect(result[:data][:checksum]).to eq(expected_checksum)
        expect(result[:data][:size]).to eq(test_content.bytesize)
      end

      it 'stores binary content correctly' do
        binary_content = "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
        binary_checksum = Digest::SHA256.hexdigest(binary_content)

        result = backend.store(binary_content)

        expect(result[:status]).to eq('success')
        expect(result[:data][:checksum]).to eq(binary_checksum)
        expect(result[:data][:size]).to eq(binary_content.bytesize)
      end

      it 'stores content with metadata' do
        metadata = {
          content_type: 'text/plain',
          original_filename: 'test.txt',
          checksum: expected_checksum
        }

        result = backend.store(test_content, metadata: metadata)

        expect(result[:status]).to eq('success')
        expect(result[:data][:checksum]).to eq(expected_checksum)
      end

      it 'generates unique storage keys for identical content' do
        result1 = backend.store(test_content)
        result2 = backend.store(test_content)

        expect(result1[:data][:storage_key]).not_to eq(result2[:data][:storage_key])
      end

      it 'handles empty content' do
        result = backend.store('')

        expect(result[:status]).to eq('success')
        expect(result[:data][:size]).to eq(0)
        expect(result[:data][:checksum]).to eq(Digest::SHA256.hexdigest(''))
      end

      it 'returns error when storage fails' do
        allow(backend).to receive(:write_to_filesystem).and_raise(Errno::ENOSPC)

        result = backend.store(test_content)

        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include(/insufficient storage space/i)
      end
    end
  end

  describe '#retrieve' do
    let(:storage_key) { backend.store(test_content)[:data][:storage_key] }

    context 'when implementation exists' do
      it 'retrieves stored content by storage_key' do
        content = backend.retrieve(storage_key)

        expect(content).to eq(test_content)
      end

      it 'retrieves binary content correctly' do
        binary_content = "\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
        binary_key = backend.store(binary_content)[:data][:storage_key]

        retrieved = backend.retrieve(binary_key)

        expect(retrieved).to eq(binary_content)
      end

      it 'verifies checksum when requested' do
        content = backend.retrieve(storage_key, verify_checksum: true)

        expect(content).to eq(test_content)
      end

      it 'returns metadata headers for retrieved content' do
        content, headers = backend.retrieve(storage_key, include_headers: true)

        expect(content).to eq(test_content)
        expect(headers).to include('X-Content-Checksum', 'X-Content-Size')
        expect(headers['X-Content-Checksum']).to eq(expected_checksum)
        expect(headers['X-Content-Size']).to eq(test_content.bytesize.to_s)
      end

      it 'raises error for non-existent storage_key' do
        expect { backend.retrieve('non-existent-key') }.to raise_error(Darkk::Storage::ContentNotFoundError)
      end

      it 'raises error for corrupted content when checksum verification enabled' do
        # Simulate corruption by directly modifying the stored file
        file_path = backend.send(:storage_path, storage_key)
        File.write(file_path, 'corrupted content')

        expect { backend.retrieve(storage_key, verify_checksum: true) }.to raise_error(Darkk::Storage::ChecksumMismatchError)
      end

      it 'handles empty content retrieval' do
        empty_key = backend.store('')[:data][:storage_key]

        content = backend.retrieve(empty_key)

        expect(content).to eq('')
      end
    end
  end

  describe '#exists?' do
    let(:storage_key) { backend.store(test_content)[:data][:storage_key] }

    context 'when implementation exists' do
      it 'returns true for existing content' do
        expect(backend.exists?(storage_key)).to be true
      end

      it 'returns false for non-existent content' do
        expect(backend.exists?('non-existent-key')).to be false
      end

      it 'returns metadata for existing content when requested' do
        result = backend.exists?(storage_key, include_metadata: true)

        expect(result).to be_a(Hash)
        expect(result[:exists]).to be true
        expect(result[:size]).to eq(test_content.bytesize)
        expect(result[:checksum]).to eq(expected_checksum)
      end

      it 'handles deleted content correctly' do
        backend.delete(storage_key)

        expect(backend.exists?(storage_key)).to be false
      end
    end
  end

  describe '#delete' do
    let(:storage_key) { backend.store(test_content)[:data][:storage_key] }

    context 'when implementation exists' do
      it 'deletes existing content and returns success' do
        result = backend.delete(storage_key)

        expect(result[:status]).to eq('success')
        expect(result[:data][:storage_key]).to eq(storage_key)
        expect(result[:data][:deleted_at]).to be_a(String)
        expect(Time.parse(result[:data][:deleted_at])).to be_within(5).of(Time.now)
      end

      it 'removes file from filesystem' do
        file_path = backend.send(:storage_path, storage_key)
        expect(File.exist?(file_path)).to be true

        backend.delete(storage_key)

        expect(File.exist?(file_path)).to be false
      end

      it 'returns error for non-existent content' do
        result = backend.delete('non-existent-key')

        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include(/content not found/i)
      end

      it 'handles force deletion when content is referenced' do
        # Simulate content being referenced
        allow(backend).to receive(:content_referenced?).with(storage_key).and_return(true)

        result = backend.delete(storage_key, force: false)
        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include(/still referenced/i)

        result = backend.delete(storage_key, force: true)
        expect(result[:status]).to eq('success')
      end

      it 'handles deletion errors gracefully' do
        allow(backend).to receive(:remove_file).and_raise(Errno::EACCES)

        result = backend.delete(storage_key)

        expect(result[:status]).to eq('error')
        expect(result[:errors]).to include(/access denied/i)
      end
    end
  end

  describe 'storage backend capabilities' do
    context 'when implementation exists' do
      it 'reports correct backend name' do
        expect(backend.name).to eq('filesystem')
      end

      it 'reports active status' do
        expect(backend.is_active).to be true
      end

      it 'reports capabilities correctly' do
        capabilities = backend.capabilities

        expect(capabilities).to be_a(Hash)
        expect(capabilities[:max_file_size]).to be_a(Integer)
        expect(capabilities[:supports_streaming]).to be_a(Boolean)
        expect(capabilities[:supports_encryption]).to be_a(Boolean)
      end

      it 'provides masked configuration' do
        config = backend.config

        expect(config).to be_a(Hash)
        expect(config).to include(:storage_root)
        # Sensitive paths should be masked
        expect(config[:storage_root]).to match(/\*+/) if config[:storage_root].include?('home')
      end
    end
  end

  describe 'error handling' do
    context 'when implementation exists' do
      it 'raises appropriate storage errors' do
        expect { backend.retrieve('invalid-key') }.to raise_error(Darkk::Storage::ContentNotFoundError)
      end

      it 'handles storage space errors' do
        allow(Dir).to receive(:mktmpdir).and_raise(Errno::ENOSPC)

        expect { Darkk::Storage::FilesystemBackend.new }.to raise_error(Darkk::Storage::InsufficientSpaceError)
      end

      it 'handles access permission errors' do
        allow(FileUtils).to receive(:mkdir_p).and_raise(Errno::EACCES)

        expect { Darkk::Storage::FilesystemBackend.new(storage_root: '/root/forbidden') }.to raise_error(Darkk::Storage::AccessDeniedError)
      end
    end
  end

  describe 'integration with storage interface' do
    context 'when implementation exists' do
      it 'implements required interface methods' do
        expect(backend).to respond_to(:store)
        expect(backend).to respond_to(:retrieve)
        expect(backend).to respond_to(:exists?)
        expect(backend).to respond_to(:delete)
        expect(backend).to respond_to(:name)
        expect(backend).to respond_to(:is_active)
        expect(backend).to respond_to(:capabilities)
        expect(backend).to respond_to(:config)
      end

      it 'follows storage key format conventions' do
        result = backend.store(test_content)
        storage_key = result[:data][:storage_key]

        # Storage key should be suitable for filesystem use
        expect(storage_key).to match(/\A[a-zA-Z0-9_\-\.]+\z/)
        expect(storage_key.length).to be > 8  # Sufficient entropy
      end

      it 'maintains data integrity across store-retrieve cycle' do
        large_content = 'x' * 1024 * 1024  # 1MB of data
        storage_key = backend.store(large_content)[:data][:storage_key]

        retrieved = backend.retrieve(storage_key)

        expect(retrieved).to eq(large_content)
        expect(Digest::SHA256.hexdigest(retrieved)).to eq(Digest::SHA256.hexdigest(large_content))
      end
    end
  end
end