require 'spec_helper'
require 'tempfile'
require 'digest'

RSpec.describe 'Binary Content Storage Integration', :vcr do
  let(:storage) { Darkk::Storage.new }
  let(:scraper) { Darkk::Scraper.new }

  # Test URLs pointing to real binary content over Tor
  # These should be accessible .onion URLs serving binary files
  let(:pdf_url) { 'http://example.onion/sample.pdf' }
  let(:image_url) { 'http://example.onion/sample.jpg' }
  let(:video_url) { 'http://example.onion/sample.mp4' }
  let(:large_file_url) { 'http://example.onion/large_video.mkv' } # >100MB file

  before do
    # Ensure we have a clean test database
    storage.close if storage
    @test_db_path = '/tmp/test_darkk_binary.db'
    File.delete(@test_db_path) if File.exist?(@test_db_path)
    @storage = Darkk::Storage.new(@test_db_path)
  end

  after do
    @storage&.close
    File.delete(@test_db_path) if File.exist?(@test_db_path)
  end

  describe 'PDF file storage' do
    it 'downloads and stores PDF content via Tor' do
      # This test MUST FAIL initially - the binary streaming functionality doesn't exist yet

      result = scraper.scrape_binary(pdf_url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/pdf')
      expect(result.content_size).to be > 0
      expect(result.content_path).to match(/\.pdf$/)

      # Verify file was actually saved to disk
      expect(File.exist?(result.content_path)).to be true
      expect(File.size(result.content_path)).to eq(result.content_size)

      # Verify content hash integrity
      file_hash = Digest::SHA256.hexdigest(File.read(result.content_path))
      expect(result.content_hash).to eq(file_hash)

      # Verify storage in database
      stored_content = @storage.save_content(result)
      expect(stored_content).to be true

      retrieved = @storage.find_by_url(pdf_url)
      expect(retrieved.content_type).to eq('application/pdf')
      expect(retrieved.content_path).to eq(result.content_path)
    end

    it 'handles corrupted PDF downloads gracefully' do
      # Test incomplete/corrupted binary download handling
      corrupted_pdf_url = 'http://example.onion/corrupted.pdf'

      result = scraper.scrape_binary(corrupted_pdf_url)

      expect(result.status).to eq('partial')
      expect(result.error_message).to include('integrity check failed')
    end
  end

  describe 'Image file storage' do
    it 'downloads and stores image content with proper MIME detection' do
      result = scraper.scrape_binary(image_url)

      expect(result).to be_success
      expect(result.content_type).to match(/^image\//)
      expect(result.content_size).to be > 0

      # Test multiple image formats
      %w[jpg jpeg png gif webp].each do |format|
        next unless result.content_type.include?(format)
        expect(result.content_path).to match(/\.#{format}$/i)
      end

      # Verify image file integrity
      expect(File.exist?(result.content_path)).to be true
      file_content = File.read(result.content_path, mode: 'rb')
      expect(file_content.length).to eq(result.content_size)

      # Verify magic bytes for common image formats
      magic_bytes = file_content[0..3]
      case result.content_type
      when /jpeg/
        expect(magic_bytes[0..1]).to eq("\xFF\xD8".force_encoding('ASCII-8BIT'))
      when /png/
        expect(magic_bytes).to eq("\x89PNG".force_encoding('ASCII-8BIT'))
      when /gif/
        expect(magic_bytes[0..2]).to eq("GIF".force_encoding('ASCII-8BIT'))
      end
    end
  end

  describe 'Video file storage' do
    it 'downloads and stores video content with streaming' do
      result = scraper.scrape_binary(video_url)

      expect(result).to be_success
      expect(result.content_type).to match(/^video\//)
      expect(result.content_size).to be > 0
      expect(result.content_path).to match(/\.(mp4|mkv|avi|webm)$/i)

      # Verify streaming was used (should have progress callbacks)
      expect(result.download_metadata).to have_key(:chunks_received)
      expect(result.download_metadata[:chunks_received]).to be > 1

      # Verify file integrity
      expect(File.exist?(result.content_path)).to be true
      expect(File.size(result.content_path)).to eq(result.content_size)
    end
  end

  describe 'Large file handling' do
    it 'handles large files without memory overflow' do
      # Test downloading a file >100MB to ensure streaming works

      # Monitor memory usage during download
      start_memory = get_memory_usage

      result = scraper.scrape_binary(large_file_url) do |progress|
        # Progress callback should be called during streaming
        expect(progress).to have_key(:bytes_downloaded)
        expect(progress).to have_key(:total_bytes)
        expect(progress).to have_key(:percentage)

        # Memory should not grow significantly during streaming
        current_memory = get_memory_usage
        memory_growth = current_memory - start_memory
        expect(memory_growth).to be < 50_000_000 # Less than 50MB memory growth
      end

      expect(result).to be_success
      expect(result.content_size).to be > 100_000_000 # >100MB

      # Verify chunked processing was used
      expect(result.download_metadata[:streaming_used]).to be true
      expect(result.download_metadata[:chunk_size]).to be > 0
    end

    it 'resumes interrupted large file downloads' do
      # Test download resumption for large files
      large_file_url_2 = 'http://example.onion/another_large_file.bin'

      # Start download and simulate interruption
      partial_result = scraper.scrape_binary_partial(large_file_url_2, max_bytes: 50_000_000)
      expect(partial_result.status).to eq('partial')
      expect(File.size(partial_result.content_path)).to eq(50_000_000)

      # Resume download
      resumed_result = scraper.resume_binary_download(partial_result)
      expect(resumed_result).to be_success
      expect(File.size(resumed_result.content_path)).to be > 50_000_000

      # Verify integrity of complete file
      complete_hash = Digest::SHA256.hexdigest(File.read(resumed_result.content_path, mode: 'rb'))
      expect(resumed_result.content_hash).to eq(complete_hash)
    end
  end

  describe 'Content type detection' do
    it 'correctly identifies content types for various binary formats' do
      test_cases = [
        { url: 'http://example.onion/document.pdf', expected_type: 'application/pdf' },
        { url: 'http://example.onion/archive.zip', expected_type: 'application/zip' },
        { url: 'http://example.onion/image.png', expected_type: 'image/png' },
        { url: 'http://example.onion/video.mp4', expected_type: 'video/mp4' },
        { url: 'http://example.onion/audio.mp3', expected_type: 'audio/mpeg' },
        { url: 'http://example.onion/data.bin', expected_type: 'application/octet-stream' }
      ]

      test_cases.each do |test_case|
        result = scraper.scrape_binary(test_case[:url])
        expect(result.content_type).to eq(test_case[:expected_type])

        # Verify content type was detected both from headers and magic bytes
        expect(result.detection_metadata[:header_content_type]).to be_present
        expect(result.detection_metadata[:magic_byte_detection]).to be_present
      end
    end

    it 'handles conflicting content type information gracefully' do
      # Test URL where HTTP header says one type but magic bytes indicate another
      conflicting_url = 'http://example.onion/fake_extension.txt' # Actually a PNG

      result = scraper.scrape_binary(conflicting_url)

      # Should prefer magic byte detection over HTTP headers for binary files
      expect(result.content_type).to eq('image/png')
      expect(result.detection_metadata[:content_type_conflict]).to be true
      expect(result.detection_metadata[:resolved_via]).to eq('magic_bytes')
    end
  end

  describe 'Error handling and recovery' do
    it 'handles network timeouts during binary downloads' do
      slow_url = 'http://slow-example.onion/large_file.bin'

      result = scraper.scrape_binary(slow_url, timeout: 5)

      expect(result.status).to eq('timeout')
      expect(result.error_message).to include('timeout')

      # Partial file should be cleaned up on timeout
      expect(result.content_path).to be_nil
    end

    it 'handles disk space exhaustion gracefully' do
      # Mock disk space exhaustion
      allow(File).to receive(:write).and_raise(Errno::ENOSPC)

      result = scraper.scrape_binary(video_url)

      expect(result.status).to eq('failed')
      expect(result.error_message).to include('disk space')
    end
  end

  describe 'Real Tor connection requirements' do
    it 'uses actual Tor SOCKS proxy for all requests' do
      # Verify that requests are actually going through Tor
      # This test ensures we're following the constitution requirement

      original_tor_proxy = ENV['TOR_PROXY_HOST']
      ENV['TOR_PROXY_HOST'] = '127.0.0.1'

      # Capture network requests to verify they go through SOCKS proxy
      tor_requests = []
      allow_any_instance_of(Net::HTTP).to receive(:start) do |instance, *args, &block|
        tor_requests << { host: instance.address, port: instance.port }
        instance.start(*args, &block)
      end

      result = scraper.scrape_binary(pdf_url)

      # Verify SOCKS proxy was used
      expect(tor_requests).not_to be_empty
      expect(tor_requests.first[:port]).to eq(9050) # Default Tor SOCKS port

      ENV['TOR_PROXY_HOST'] = original_tor_proxy
    end

    it 'rotates Tor circuits between large downloads' do
      # Test that circuit rotation happens for multiple large downloads
      large_files = [
        'http://example.onion/file1.bin',
        'http://example.onion/file2.bin',
        'http://example.onion/file3.bin'
      ]

      circuits_used = []

      large_files.each do |url|
        result = scraper.scrape_binary(url)
        circuits_used << result.tor_metadata[:circuit_id]
      end

      # Should use different circuits for different downloads
      expect(circuits_used.uniq.length).to be > 1
    end
  end

  private

  def get_memory_usage
    # Simple memory usage check for Linux systems
    if File.exist?('/proc/self/status')
      File.read('/proc/self/status').match(/VmRSS:\s+(\d+)/)[1].to_i * 1024
    else
      # Fallback for non-Linux systems
      `ps -o rss -p #{Process.pid}`.strip.split.last.to_i * 1024
    end
  rescue
    0 # Fallback if memory detection fails
  end
end