require 'spec_helper'
require 'digest'
require 'tempfile'
require 'fileutils'

RSpec.describe 'Content Integrity Verification' do
  let(:storage) { Darkk::Storage.new }
  let(:test_content) { "This is test content for integrity verification\nLine 2\nLine 3" }
  let(:test_url) { 'http://test.onion/page1' }
  let(:test_url_2) { 'http://test.onion/page2' }
  let(:expected_sha256) { Digest::SHA256.hexdigest(test_content) }

  before(:each) do
    # Clean up any existing test data
    storage.instance_variable_get(:@db).execute('DELETE FROM scraped_contents')
  end

  after(:each) do
    storage.close
  end

  describe 'SHA-256 checksum generation during storage' do
    it 'automatically generates and stores SHA-256 checksums for content' do
      # Create content with known checksum
      scraped_content = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: 'placeholder', # Will be replaced by actual checksum
        status: 'success',
        content_size: test_content.bytesize,
        scraped_at: Time.now
      )

      # This should fail initially - checksum generation not implemented
      expect(storage).to respond_to(:generate_content_checksum)

      actual_checksum = storage.generate_content_checksum(test_content)
      expect(actual_checksum).to eq(expected_sha256)
      expect(actual_checksum).to match(/^[a-f0-9]{64}$/) # Valid SHA-256 format

      # Update the scraped content with the generated checksum
      scraped_content.content_hash = actual_checksum

      # Save and verify checksum is stored
      expect(storage.save_content(scraped_content)).to be true

      retrieved = storage.find_by_url(test_url)
      expect(retrieved.content_hash).to eq(expected_sha256)
    end

    it 'stores file content with checksums for verification' do
      # This should fail initially - file storage with checksums not implemented
      expect(storage).to respond_to(:store_content_with_checksum)

      result = storage.store_content_with_checksum(test_url, test_content)

      expect(result).to be_a(Hash)
      expect(result[:content_path]).to be_a(String)
      expect(result[:checksum]).to eq(expected_sha256)
      expect(File.exist?(result[:content_path])).to be true

      # Verify file content matches
      stored_content = File.read(result[:content_path])
      expect(stored_content).to eq(test_content)
      expect(Digest::SHA256.hexdigest(stored_content)).to eq(expected_sha256)
    end
  end

  describe 'Content integrity verification on retrieval' do
    it 'verifies content integrity using stored checksums' do
      # Setup: Store content with checksum
      temp_file = Tempfile.new('darkk_test')
      temp_file.write(test_content)
      temp_file.close

      scraped_content = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: expected_sha256,
        status: 'success',
        content_path: temp_file.path,
        content_size: test_content.bytesize,
        scraped_at: Time.now
      )

      storage.save_content(scraped_content)

      # This should fail initially - integrity verification not implemented
      expect(storage).to respond_to(:verify_content_integrity)

      verification_result = storage.verify_content_integrity(test_url)

      expect(verification_result).to be_a(Hash)
      expect(verification_result[:valid]).to be true
      expect(verification_result[:stored_checksum]).to eq(expected_sha256)
      expect(verification_result[:calculated_checksum]).to eq(expected_sha256)
      expect(verification_result[:file_exists]).to be true

      temp_file.unlink
    end

    it 'detects when content does not match stored checksum' do
      # Setup: Store content with one checksum but modify file
      temp_file = Tempfile.new('darkk_test')
      temp_file.write(test_content)
      temp_file.close

      scraped_content = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: expected_sha256,
        status: 'success',
        content_path: temp_file.path,
        content_size: test_content.bytesize,
        scraped_at: Time.now
      )

      storage.save_content(scraped_content)

      # Modify the file to create corruption
      File.write(temp_file.path, "CORRUPTED CONTENT")

      verification_result = storage.verify_content_integrity(test_url)

      expect(verification_result[:valid]).to be false
      expect(verification_result[:stored_checksum]).to eq(expected_sha256)
      expect(verification_result[:calculated_checksum]).not_to eq(expected_sha256)
      expect(verification_result[:error]).to include('checksum mismatch')

      temp_file.unlink
    end
  end

  describe 'Corruption detection and reporting' do
    it 'detects missing files during verification' do
      scraped_content = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: expected_sha256,
        status: 'success',
        content_path: '/nonexistent/file/path.txt',
        content_size: test_content.bytesize,
        scraped_at: Time.now
      )

      storage.save_content(scraped_content)

      verification_result = storage.verify_content_integrity(test_url)

      expect(verification_result[:valid]).to be false
      expect(verification_result[:file_exists]).to be false
      expect(verification_result[:error]).to include('file not found')
    end

    it 'generates detailed corruption reports' do
      # This should fail initially - corruption reporting not implemented
      expect(storage).to respond_to(:generate_corruption_report)

      # Setup multiple files with different issues
      temp_file_1 = Tempfile.new('darkk_test_1')
      temp_file_1.write(test_content)
      temp_file_1.close

      temp_file_2 = Tempfile.new('darkk_test_2')
      temp_file_2.write("Different content")
      temp_file_2.close

      # Store first file normally
      scraped_content_1 = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: expected_sha256,
        status: 'success',
        content_path: temp_file_1.path,
        scraped_at: Time.now
      )
      storage.save_content(scraped_content_1)

      # Store second file with wrong checksum
      scraped_content_2 = Darkk::ScrapedContent.new(
        url: test_url_2,
        content_hash: expected_sha256, # Wrong checksum
        status: 'success',
        content_path: temp_file_2.path,
        scraped_at: Time.now
      )
      storage.save_content(scraped_content_2)

      report = storage.generate_corruption_report

      expect(report).to be_a(Hash)
      expect(report[:total_files]).to eq(2)
      expect(report[:valid_files]).to eq(1)
      expect(report[:corrupted_files]).to eq(1)
      expect(report[:missing_files]).to eq(0)
      expect(report[:corruption_details]).to be_an(Array)
      expect(report[:corruption_details].first[:url]).to eq(test_url_2)

      temp_file_1.unlink
      temp_file_2.unlink
    end
  end

  describe 'Batch verification of multiple files' do
    it 'verifies integrity of multiple files efficiently' do
      # This should fail initially - batch verification not implemented
      expect(storage).to respond_to(:batch_verify_integrity)

      # Setup multiple test files
      test_files = []
      test_urls = []

      3.times do |i|
        content = "Test content for file #{i}\nMultiple lines\nWith data"
        url = "http://test.onion/page#{i}"

        temp_file = Tempfile.new("darkk_test_#{i}")
        temp_file.write(content)
        temp_file.close

        scraped_content = Darkk::ScrapedContent.new(
          url: url,
          content_hash: Digest::SHA256.hexdigest(content),
          status: 'success',
          content_path: temp_file.path,
          content_size: content.bytesize,
          scraped_at: Time.now
        )

        storage.save_content(scraped_content)

        test_files << temp_file
        test_urls << url
      end

      # Corrupt one file
      File.write(test_files[1].path, "CORRUPTED")

      batch_result = storage.batch_verify_integrity(test_urls)

      expect(batch_result).to be_a(Hash)
      expect(batch_result[:total]).to eq(3)
      expect(batch_result[:valid]).to eq(2)
      expect(batch_result[:invalid]).to eq(1)
      expect(batch_result[:results]).to be_an(Array)
      expect(batch_result[:results].length).to eq(3)

      # Check specific results
      valid_results = batch_result[:results].select { |r| r[:valid] }
      invalid_results = batch_result[:results].reject { |r| r[:valid] }

      expect(valid_results.length).to eq(2)
      expect(invalid_results.length).to eq(1)
      expect(invalid_results.first[:url]).to eq(test_urls[1])

      test_files.each(&:unlink)
    end

    it 'provides progress reporting for large batch operations' do
      # This should fail initially - progress reporting not implemented
      expect(storage).to respond_to(:batch_verify_with_progress)

      # Setup larger batch for progress testing
      test_files = []
      test_urls = []

      10.times do |i|
        content = "Progress test content #{i}"
        url = "http://test.onion/progress#{i}"

        temp_file = Tempfile.new("darkk_progress_#{i}")
        temp_file.write(content)
        temp_file.close

        scraped_content = Darkk::ScrapedContent.new(
          url: url,
          content_hash: Digest::SHA256.hexdigest(content),
          status: 'success',
          content_path: temp_file.path,
          scraped_at: Time.now
        )

        storage.save_content(scraped_content)

        test_files << temp_file
        test_urls << url
      end

      progress_updates = []

      result = storage.batch_verify_with_progress(test_urls) do |progress|
        progress_updates << progress
      end

      expect(result[:total]).to eq(10)
      expect(progress_updates).not_to be_empty
      expect(progress_updates.first).to include(:completed, :total, :percentage)
      expect(progress_updates.last[:completed]).to eq(10)
      expect(progress_updates.last[:percentage]).to eq(100.0)

      test_files.each(&:unlink)
    end
  end

  describe 'Recovery strategies for corrupted content' do
    it 'provides recovery options for corrupted files' do
      # This should fail initially - recovery strategies not implemented
      expect(storage).to respond_to(:get_recovery_options)

      temp_file = Tempfile.new('darkk_corrupted')
      temp_file.write("CORRUPTED CONTENT")
      temp_file.close

      scraped_content = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: expected_sha256, # Doesn't match actual content
        status: 'success',
        content_path: temp_file.path,
        scraped_at: Time.now
      )

      storage.save_content(scraped_content)

      recovery_options = storage.get_recovery_options(test_url)

      expect(recovery_options).to be_a(Hash)
      expect(recovery_options[:can_re_scrape]).to be true
      expect(recovery_options[:has_backup]).to be false
      expect(recovery_options[:strategies]).to include('re_scrape')
      expect(recovery_options[:strategies]).to include('mark_as_corrupted')
      expect(recovery_options[:last_known_good]).to be_nil

      temp_file.unlink
    end

    it 'can mark content as corrupted and schedule re-scraping' do
      # This should fail initially - corruption marking not implemented
      expect(storage).to respond_to(:mark_as_corrupted)
      expect(storage).to respond_to(:schedule_re_scrape)

      scraped_content = Darkk::ScrapedContent.new(
        url: test_url,
        content_hash: expected_sha256,
        status: 'success',
        scraped_at: Time.now
      )

      storage.save_content(scraped_content)

      # Mark as corrupted
      result = storage.mark_as_corrupted(test_url, "Checksum mismatch detected")
      expect(result).to be true

      # Verify status changed
      retrieved = storage.find_by_url(test_url)
      expect(retrieved.status).to eq('corrupted')
      expect(retrieved.error_message).to include('Checksum mismatch')

      # Schedule re-scrape
      re_scrape_result = storage.schedule_re_scrape(test_url)
      expect(re_scrape_result).to be true

      # Verify re-scrape flag is set
      retrieved_again = storage.find_by_url(test_url)
      expect(retrieved_again.retry_count).to be > 0
    end

    it 'maintains history of corruption events' do
      # This should fail initially - corruption history not implemented
      expect(storage).to respond_to(:record_corruption_event)
      expect(storage).to respond_to(:get_corruption_history)

      # Record multiple corruption events
      event_1 = {
        url: test_url,
        corruption_type: 'checksum_mismatch',
        detected_at: Time.now,
        details: 'SHA-256 checksum does not match stored value'
      }

      event_2 = {
        url: test_url,
        corruption_type: 'file_missing',
        detected_at: Time.now + 1,
        details: 'Content file not found at expected path'
      }

      storage.record_corruption_event(event_1)
      storage.record_corruption_event(event_2)

      history = storage.get_corruption_history(test_url)

      expect(history).to be_an(Array)
      expect(history.length).to eq(2)
      expect(history.first[:corruption_type]).to eq('checksum_mismatch')
      expect(history.last[:corruption_type]).to eq('file_missing')
    end
  end
end