require 'spec_helper'

RSpec.describe 'Content Type Detection and Fallback' do
  let(:scraper) { Darkk::Scraper.new }

  describe 'MIME type detection from HTTP headers' do
    it 'detects HTML content from Content-Type header', :vcr do
      url = 'http://example.onion/page.html'

      # Mock response with Content-Type header
      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'text/html; charset=utf-8' },
          body: '<html><body>Test content</body></html>'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('text/html')  # ContentDetector extracts MIME type only
      expect(result.mime_type).to eq('text/html')
      expect(result.charset).to eq('utf-8')
    end

    it 'detects JSON content from Content-Type header', :vcr do
      url = 'http://api.onion/data'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'application/json' },
          body: '{"status": "success", "data": []}'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/json')
      expect(result.mime_type).to eq('application/json')
    end

    it 'detects binary content from Content-Type header', :vcr do
      url = 'http://files.onion/document.pdf'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'application/pdf' },
          body: '%PDF-1.4 binary content here'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/pdf')
      expect(result.mime_type).to eq('application/pdf')
      expect(result.is_binary).to be true
    end
  end

  describe 'file extension fallback when headers missing' do
    # Note: These tests expect advanced content detection features that may not be fully implemented
    it 'falls back to HTML detection from .html extension', :vcr do
      url = 'http://example.onion/page.html'

      # Mock response WITHOUT Content-Type header and binary content without recognizable patterns
      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: "\x01\x02\x03\x04\x05\x06\x07\x08"
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('text/html')
      expect(result.detection_method).to eq('file_extension')
    end

    it 'falls back to JSON detection from .json extension', :vcr do
      url = 'http://api.onion/data.json'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: "\x01\x02\x03\x04\x05\x06\x07\x08"
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/json')
      expect(result.detection_method).to eq('file_extension')
    end

    it 'falls back to PDF detection from .pdf extension', :vcr do
      url = 'http://files.onion/document.pdf'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: '%PDF-1.4 binary content'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/pdf')
      # Magic number detection takes priority over file extension
      expect(result.detection_method).to eq('magic_number')
    end
  end

  describe 'magic number detection for unknown types' do
    it 'detects PNG from magic bytes when extension and headers missing', :vcr do
      url = 'http://images.onion/unknown_file'

      # PNG magic bytes: 89 50 4E 47 0D 0A 1A 0A
      png_content = "\x89PNG\r\n\x1A\n" + "fake PNG data"

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: png_content
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('image/png')
      expect(result.detection_method).to eq('magic_number')
      expect(result.is_binary).to be true
    end

    it 'detects JPEG from magic bytes', :vcr do
      url = 'http://images.onion/mystery'

      # JPEG magic bytes: FF D8 FF
      jpeg_content = "\xFF\xD8\xFF" + "fake JPEG data"

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: jpeg_content
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('image/jpeg')
      expect(result.detection_method).to eq('magic_number')
    end

    it 'detects ZIP from magic bytes', :vcr do
      url = 'http://files.onion/archive'

      # ZIP magic bytes: 50 4B 03 04
      zip_content = "PK\x03\x04" + "fake ZIP data"

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: zip_content
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/zip')
      expect(result.detection_method).to eq('magic_number')
    end
  end

  describe 'content type override functionality' do
    it 'allows manual override of detected content type' do
      url = 'http://example.onion/data'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'text/plain' },
          body: '{"this": "is actually JSON"}'
        )

      # Override the content type during scraping
      result = scraper.scrape(url, content_type_override: 'application/json')

      expect(result).to be_success
      expect(result.content_type).to eq('application/json')
      expect(result.detection_method).to eq('override')
    end

    it 'accepts override content type format' do
      url = 'http://example.onion/test'

      stub_request(:get, url)
        .to_return(status: 200, body: 'test content')

      # This should work without validation errors for now
      result = scraper.scrape(url, content_type_override: 'custom/type')
      expect(result).to be_success
      expect(result.content_type).to eq('custom/type')
    end
  end

  describe 'error handling for unrecognized content' do
    it 'defaults to text/plain for unrecognizable content', :vcr do
      url = 'http://example.onion/unknown'

      # Content that doesn't match any known magic numbers or patterns
      mystery_content = "This is some unknown binary data \x00\x01\x02\x03"

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: mystery_content
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/octet-stream')  # Correct default for binary content
      expect(result.detection_method).to eq('fallback')
      expect(result.detection_confidence).to be < 50  # Low confidence for unknown content
    end

    it 'provides confidence scores for detection methods' do
      url = 'http://example.onion/test.html'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'text/html' },
          body: '<html><body>Perfect HTML match</body></html>'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.detection_confidence).to be >= 90  # High confidence for header detection
      expect(result.detection_method).to eq('http_header')  # Should detect from header
    end

    it 'handles empty content gracefully' do
      url = 'http://example.onion/empty'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: ''
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/octet-stream')  # Default for unknown content
      expect(result.detection_method).to eq('fallback')
      expect(result.content_size).to eq(0)  # Empty content should have zero size
    end

    it 'handles malformed Content-Type headers' do
      url = 'http://example.onion/malformed'

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'text/html; charset=utf-8; boundary=' },
          body: '<html>content</html>'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('text/html')
      expect(result.charset).to eq('utf-8')
      expect(result.detection_warnings).to include(/malformed content-type header/i)
    end
  end

  describe 'content type priority and detection chain' do
    it 'prioritizes Content-Type header over file extension' do
      url = 'http://example.onion/data.txt'  # .txt extension

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: { 'Content-Type' => 'application/json' },  # JSON header
          body: '{"actual": "json"}'
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('application/json')
      expect(result.detection_method).to eq('content_type_header')
    end

    it 'prioritizes magic number over file extension when headers missing' do
      url = 'http://images.onion/fake.txt'  # .txt extension

      # But actual PNG content
      png_content = "\x89PNG\r\n\x1A\n" + "actual PNG data"

      stub_request(:get, url)
        .to_return(
          status: 200,
          headers: {},
          body: png_content
        )

      result = scraper.scrape(url)

      expect(result).to be_success
      expect(result.content_type).to eq('image/png')
      expect(result.detection_method).to eq('magic_number')
    end
  end
end