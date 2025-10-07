require 'spec_helper'
require 'tmpdir'
require 'fileutils'
require 'aws-sdk-s3'

RSpec.describe 'Storage Backend Switching Integration', type: :integration do
  let(:temp_dir) { Dir.mktmpdir('darkk_storage_test') }
  let(:filesystem_config) do
    {
      'storage' => {
        'backend' => 'filesystem',
        'database_path' => File.join(temp_dir, 'filesystem.db'),
        'content_path' => File.join(temp_dir, 'filesystem_content')
      }
    }
  end

  let(:s3_config) do
    {
      'storage' => {
        'backend' => 's3',
        'database_path' => File.join(temp_dir, 's3.db'),
        'content_path' => File.join(temp_dir, 's3_content'),
        's3' => {
          'bucket' => 'test-darkk-bucket',
          'region' => 'us-east-1',
          'access_key_id' => 'test_key',
          'secret_access_key' => 'test_secret',
          'endpoint' => 'http://localhost:9000' # MinIO for testing
        }
      }
    }
  end

  let(:sample_content) do
    Darkk::ScrapedContent.new(
      url: 'https://example.com/test',
      content_hash: 'abc123',
      status: 'success',
      status_code: 200,
      content_type: 'text/html',
      content_size: 1024,
      content_path: '/test/content.html',
      title: 'Test Page',
      meta_description: 'A test page',
      language: 'en',
      scraped_at: Time.now,
      created_at: Time.now,
      updated_at: Time.now
    )
  end

  after do
    FileUtils.rm_rf(temp_dir) if Dir.exist?(temp_dir)
  end

  describe 'Backend Configuration Management' do
    it 'should detect and load filesystem backend configuration' do
      # This test will fail since backend switching doesn't exist yet
      expect {
        storage = Darkk::Storage.new(backend: 'filesystem', config: filesystem_config)
        expect(storage.backend_type).to eq('filesystem')
      }.not_to raise_error
    end

    it 'should detect and load S3 backend configuration' do
      # This test will fail since S3 backend doesn't exist yet
      expect {
        storage = Darkk::Storage.new(backend: 's3', config: s3_config)
        expect(storage.backend_type).to eq('s3')
      }.not_to raise_error
    end

    it 'should validate required S3 configuration parameters' do
      # This test will fail since S3 backend validation doesn't exist yet
      invalid_s3_config = s3_config.dup
      invalid_s3_config['storage']['s3'].delete('bucket')

      expect {
        Darkk::Storage.new(backend: 's3', config: invalid_s3_config)
      }.to raise_error(Darkk::Storage::ConfigurationError, /bucket.*required/)
    end

    it 'should fall back to default backend when invalid backend specified' do
      # This test will fail since fallback handling doesn't exist yet
      storage = Darkk::Storage.new(backend: 'invalid_backend', config: filesystem_config)
      expect(storage.backend_type).to eq('filesystem') # Default fallback
    end
  end

  describe 'Backend Switching' do
    let(:filesystem_storage) { Darkk::Storage.new(backend: 'filesystem', config: filesystem_config) }
    let(:s3_storage) { Darkk::Storage.new(backend: 's3', config: s3_config) }

    it 'should store content using filesystem backend' do
      # This test will fail since backend-specific storage doesn't exist yet
      expect(filesystem_storage.save_content(sample_content)).to be true

      # Verify content is stored in filesystem
      expect(File.exist?(File.join(filesystem_config['storage']['content_path'], 'test', 'content.html'))).to be true

      # Verify metadata is in SQLite
      retrieved = filesystem_storage.find_by_url('https://example.com/test')
      expect(retrieved).not_to be_nil
      expect(retrieved.url).to eq(sample_content.url)
    end

    it 'should store content using S3 backend' do
      # This test will fail since S3 backend doesn't exist yet
      # Mock S3 client for testing
      allow_any_instance_of(Aws::S3::Client).to receive(:put_object).and_return(true)
      allow_any_instance_of(Aws::S3::Client).to receive(:head_object).and_return(
        OpenStruct.new(content_length: 1024, last_modified: Time.now)
      )

      expect(s3_storage.save_content(sample_content)).to be true

      # Verify metadata is in SQLite but content path points to S3
      retrieved = s3_storage.find_by_url('https://example.com/test')
      expect(retrieved).not_to be_nil
      expect(retrieved.content_path).to start_with('s3://')
    end

    it 'should switch between backends without data loss' do
      # This test will fail since backend switching doesn't exist yet
      # Store in filesystem first
      filesystem_storage.save_content(sample_content)

      # Switch to S3 backend
      s3_storage_instance = Darkk::Storage.new(backend: 's3', config: s3_config)

      # Data should still be accessible
      retrieved = s3_storage_instance.find_by_url('https://example.com/test')
      expect(retrieved).not_to be_nil
      expect(retrieved.url).to eq(sample_content.url)
    end
  end

  describe 'Data Migration Between Backends' do
    let(:source_storage) { Darkk::Storage.new(backend: 'filesystem', config: filesystem_config) }
    let(:target_storage) { Darkk::Storage.new(backend: 's3', config: s3_config) }

    before do
      # Set up test data in source backend
      source_storage.save_content(sample_content)

      additional_content = sample_content.dup
      additional_content.url = 'https://example.com/test2'
      additional_content.content_hash = 'def456'
      source_storage.save_content(additional_content)
    end

    it 'should migrate all content from filesystem to S3' do
      # This test will fail since migration functionality doesn't exist yet
      migration_result = Darkk::Storage::BackendMigrator.new(
        source: source_storage,
        target: target_storage
      ).migrate_all

      expect(migration_result[:success]).to be true
      expect(migration_result[:migrated_count]).to eq(2)
      expect(migration_result[:failed_count]).to eq(0)

      # Verify content is accessible in target backend
      migrated_content1 = target_storage.find_by_url('https://example.com/test')
      migrated_content2 = target_storage.find_by_url('https://example.com/test2')

      expect(migrated_content1).not_to be_nil
      expect(migrated_content2).not_to be_nil
      expect(migrated_content1.content_path).to start_with('s3://')
    end

    it 'should handle migration failures gracefully' do
      # This test will fail since migration error handling doesn't exist yet
      # Mock S3 failure for one item
      allow_any_instance_of(Aws::S3::Client).to receive(:put_object)
        .and_raise(Aws::S3::Errors::ServiceError.new(nil, 'Upload failed'))
        .once
        .then.and_return(true)

      migration_result = Darkk::Storage::BackendMigrator.new(
        source: source_storage,
        target: target_storage
      ).migrate_all

      expect(migration_result[:success]).to be false
      expect(migration_result[:failed_count]).to be > 0
      expect(migration_result[:errors]).to be_an(Array)
      expect(migration_result[:errors].first).to include('Upload failed')
    end

    it 'should provide migration progress reporting' do
      # This test will fail since progress reporting doesn't exist yet
      progress_updates = []

      Darkk::Storage::BackendMigrator.new(
        source: source_storage,
        target: target_storage
      ).migrate_all do |progress|
        progress_updates << progress
      end

      expect(progress_updates).not_to be_empty
      expect(progress_updates.last[:completed]).to eq(2)
      expect(progress_updates.last[:total]).to eq(2)
      expect(progress_updates.last[:percentage]).to eq(100)
    end
  end

  describe 'Backend Availability and Fallback' do
    it 'should detect when S3 backend is unavailable' do
      # This test will fail since availability checking doesn't exist yet
      unavailable_s3_config = s3_config.dup
      unavailable_s3_config['storage']['s3']['endpoint'] = 'http://invalid-endpoint:9999'

      storage = Darkk::Storage.new(backend: 's3', config: unavailable_s3_config)
      expect(storage.backend_available?).to be false
    end

    it 'should automatically fallback to filesystem when S3 is unavailable' do
      # This test will fail since automatic fallback doesn't exist yet
      unavailable_s3_config = s3_config.dup
      unavailable_s3_config['storage']['s3']['endpoint'] = 'http://invalid-endpoint:9999'
      unavailable_s3_config['storage']['fallback_backend'] = 'filesystem'

      storage = Darkk::Storage.new(backend: 's3', config: unavailable_s3_config)

      # Should fallback to filesystem and still work
      expect(storage.save_content(sample_content)).to be true
      expect(storage.current_backend).to eq('filesystem')
    end

    it 'should retry S3 operations with exponential backoff' do
      # This test will fail since retry logic doesn't exist yet
      call_count = 0
      allow_any_instance_of(Aws::S3::Client).to receive(:put_object) do
        call_count += 1
        if call_count < 3
          raise Aws::S3::Errors::ServiceError.new(nil, 'Temporary failure')
        else
          true
        end
      end

      start_time = Time.now
      storage = Darkk::Storage.new(backend: 's3', config: s3_config)
      result = storage.save_content(sample_content)
      end_time = Time.now

      expect(result).to be true
      expect(call_count).to eq(3)
      # Should have exponential backoff delays
      expect(end_time - start_time).to be > 2 # At least some delay occurred
    end
  end

  describe 'Performance Characteristics' do
    let(:large_content) do
      content = sample_content.dup
      content.content_size = 10_000_000 # 10MB
      content
    end

    it 'should measure filesystem backend performance' do
      # This test will fail since performance monitoring doesn't exist yet
      storage = Darkk::Storage.new(backend: 'filesystem', config: filesystem_config)

      start_time = Time.now
      result = storage.save_content(large_content)
      end_time = Time.now

      expect(result).to be true

      performance_stats = storage.last_operation_stats
      expect(performance_stats[:backend]).to eq('filesystem')
      expect(performance_stats[:operation]).to eq('save_content')
      expect(performance_stats[:duration]).to be > 0
      expect(performance_stats[:content_size]).to eq(10_000_000)
    end

    it 'should measure S3 backend performance' do
      # This test will fail since S3 performance monitoring doesn't exist yet
      allow_any_instance_of(Aws::S3::Client).to receive(:put_object).and_return(true)

      storage = Darkk::Storage.new(backend: 's3', config: s3_config)

      result = storage.save_content(large_content)
      expect(result).to be true

      performance_stats = storage.last_operation_stats
      expect(performance_stats[:backend]).to eq('s3')
      expect(performance_stats[:operation]).to eq('save_content')
      expect(performance_stats[:duration]).to be > 0
      expect(performance_stats[:upload_speed_mbps]).to be > 0
    end

    it 'should compare performance between backends' do
      # This test will fail since performance comparison doesn't exist yet
      filesystem_storage = Darkk::Storage.new(backend: 'filesystem', config: filesystem_config)
      s3_storage = Darkk::Storage.new(backend: 's3', config: s3_config)

      allow_any_instance_of(Aws::S3::Client).to receive(:put_object).and_return(true)

      # Run performance comparison
      comparison = Darkk::Storage::PerformanceComparator.new(
        backends: [filesystem_storage, s3_storage],
        test_content: large_content
      ).compare

      expect(comparison[:results]).to have_key('filesystem')
      expect(comparison[:results]).to have_key('s3')
      expect(comparison[:recommendation]).to be_a(String)
      expect(comparison[:results]['filesystem'][:avg_duration]).to be > 0
      expect(comparison[:results]['s3'][:avg_duration]).to be > 0
    end
  end

  describe 'Configuration Validation and Error Handling' do
    it 'should validate S3 credentials before attempting operations' do
      # This test will fail since credential validation doesn't exist yet
      invalid_credentials_config = s3_config.dup
      invalid_credentials_config['storage']['s3']['access_key_id'] = 'invalid'

      expect {
        storage = Darkk::Storage.new(backend: 's3', config: invalid_credentials_config)
        storage.validate_credentials!
      }.to raise_error(Darkk::Storage::AuthenticationError)
    end

    it 'should provide detailed error messages for configuration problems' do
      # This test will fail since detailed error reporting doesn't exist yet
      missing_config = { 'storage' => { 'backend' => 's3' } }

      expect {
        Darkk::Storage.new(backend: 's3', config: missing_config)
      }.to raise_error(Darkk::Storage::ConfigurationError) do |error|
        expect(error.message).to include('bucket')
        expect(error.message).to include('region')
        expect(error.details).to be_a(Hash)
        expect(error.details[:missing_keys]).to include('bucket', 'region')
      end
    end

    it 'should handle concurrent access to different backends safely' do
      # This test will fail since concurrent access handling doesn't exist yet
      filesystem_storage = Darkk::Storage.new(backend: 'filesystem', config: filesystem_config)
      s3_storage = Darkk::Storage.new(backend: 's3', config: s3_config)

      allow_any_instance_of(Aws::S3::Client).to receive(:put_object).and_return(true)

      threads = []
      results = []

      10.times do |i|
        threads << Thread.new do
          content = sample_content.dup
          content.url = "https://example.com/test#{i}"
          content.content_hash = "hash#{i}"

          storage = i.even? ? filesystem_storage : s3_storage
          results << storage.save_content(content)
        end
      end

      threads.each(&:join)

      expect(results.all?).to be true
      expect(filesystem_storage.total_scraped_count + s3_storage.total_scraped_count).to eq(10)
    end
  end
end