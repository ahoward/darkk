require 'spec_helper'
require 'json'

RSpec.describe Darkk::ContentTypeDetector do
  let(:detector) { described_class.new }

  describe '.new' do
    it 'initializes with default configuration' do
      expect(detector).to be_a(described_class)
      expect(detector.confidence).to eq(0)
      expect(detector.detection_method).to be_nil
      expect(detector.override_type).to be_nil
    end

    it 'accepts content type override' do
      override_detector = described_class.new(override_type: 'application/custom')
      expect(override_detector.override_type).to eq('application/custom')
    end
  end

  describe '#detect' do
    context 'with content type override' do
      let(:override_detector) { described_class.new(override_type: 'application/force-type') }

      it 'returns override type with highest confidence' do
        result = override_detector.detect(
          url: 'http://example.com/test.pdf',
          headers: { 'Content-Type' => 'text/html' },
          content: "\xFF\xD8\xFF".b
        )

        expect(result).to eq('application/force-type')
        expect(override_detector.confidence).to eq(100)
        expect(override_detector.detection_method).to eq(:override)
      end

      it 'normalizes override type' do
        unnormalized_detector = described_class.new(override_type: 'TEXT/JAVASCRIPT')
        result = unnormalized_detector.detect

        expect(result).to eq('application/javascript')
        expect(unnormalized_detector.confidence).to eq(100)
      end

      it 'handles invalid override type' do
        invalid_detector = described_class.new(override_type: 'invalid-mime')
        result = invalid_detector.detect

        expect(result).to eq('application/octet-stream')
        expect(invalid_detector.confidence).to eq(100)
      end
    end

    context 'with HTTP headers' do
      it 'detects from standard Content-Type header' do
        result = detector.detect(headers: { 'Content-Type' => 'image/jpeg' })

        expect(result).to eq('image/jpeg')
        expect(detector.confidence).to eq(90)
        expect(detector.detection_method).to eq(:http_header)
      end

      it 'extracts MIME type from header with parameters' do
        result = detector.detect(headers: {
          'Content-Type' => 'text/html; charset=utf-8; boundary=something'
        })

        expect(result).to eq('text/html')
        expect(detector.confidence).to eq(90)
      end

      it 'handles case-insensitive header names' do
        result = detector.detect(headers: { 'content-type' => 'application/json' })
        expect(result).to eq('application/json')

        result = detector.detect(headers: { 'CONTENT-TYPE' => 'application/json' })
        expect(result).to eq('application/json')

        result = detector.detect(headers: { 'Content-type' => 'application/json' })
        expect(result).to eq('application/json')
      end

      it 'handles headers as JSON string' do
        headers_json = JSON.generate({ 'Content-Type' => 'application/pdf' })
        result = detector.detect(headers: headers_json)

        expect(result).to eq('application/pdf')
        expect(detector.confidence).to eq(90)
      end

      it 'handles malformed JSON headers gracefully' do
        result = detector.detect(headers: '{invalid json}')

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
        expect(detector.detection_method).to eq(:fallback)
      end

      it 'handles empty Content-Type header' do
        result = detector.detect(headers: { 'Content-Type' => '' })

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles whitespace-only Content-Type header' do
        result = detector.detect(headers: { 'Content-Type' => '   ' })

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles Content-Type with only semicolon' do
        result = detector.detect(headers: { 'Content-Type' => ';charset=utf-8' })

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'normalizes common MIME type variations' do
        result = detector.detect(headers: { 'Content-Type' => 'text/javascript' })
        expect(result).to eq('application/javascript')

        result = detector.detect(headers: { 'Content-Type' => 'image/jpg' })
        expect(result).to eq('image/jpeg')

        result = detector.detect(headers: { 'Content-Type' => 'text/htm' })
        expect(result).to eq('text/html')
      end

      it 'handles nil headers' do
        result = detector.detect(headers: nil)

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles non-hash, non-string headers' do
        result = detector.detect(headers: 123)

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end
    end

    context 'with magic number detection' do
      it 'detects JPEG from magic numbers' do
        jpeg_content = "\xFF\xD8\xFF\xE0\x00\x10JFIF".b
        result = detector.detect(content: jpeg_content)

        expect(result).to eq('image/jpeg')
        expect(detector.confidence).to eq(80)
        expect(detector.detection_method).to eq(:magic_number)
      end

      it 'detects PNG from magic numbers' do
        png_content = "\x89PNG\r\n\x1A\n\x00\x00\x00\rIHDR".b
        result = detector.detect(content: png_content)

        expect(result).to eq('image/png')
        expect(detector.confidence).to eq(80)
      end

      it 'detects PDF from magic numbers' do
        pdf_content = "%PDF-1.4\n%âãÏÓ".b
        result = detector.detect(content: pdf_content)

        expect(result).to eq('application/pdf')
        expect(detector.confidence).to eq(80)
      end

      it 'detects GIF87a format' do
        gif_content = "GIF87a\x01\x00\x01\x00".b
        result = detector.detect(content: gif_content)

        expect(result).to eq('image/gif')
        expect(detector.confidence).to eq(80)
      end

      it 'detects GIF89a format' do
        gif_content = "GIF89a\x01\x00\x01\x00".b
        result = detector.detect(content: gif_content)

        expect(result).to eq('image/gif')
        expect(detector.confidence).to eq(80)
      end

      it 'detects ZIP files' do
        zip_content = "PK\x03\x04\x14\x00\x00\x00".b
        result = detector.detect(content: zip_content)

        expect(result).to eq('application/zip')
        expect(detector.confidence).to eq(80)
      end

      it 'detects WebP from RIFF format' do
        webp_content = "RIFF\x00\x00\x00\x00WEBPVP8 ".b
        result = detector.detect(content: webp_content)

        expect(result).to eq('image/webp')
        expect(detector.confidence).to eq(80)
      end

      it 'detects WAV from RIFF format' do
        wav_content = "RIFF\x00\x00\x00\x00WAVEfmt ".b
        result = detector.detect(content: wav_content)

        expect(result).to eq('audio/wav')
        expect(detector.confidence).to eq(80)
      end

      it 'detects AVI from RIFF format' do
        avi_content = "RIFF\x00\x00\x00\x00AVI LIST".b
        result = detector.detect(content: avi_content)

        expect(result).to eq('video/avi')
        expect(detector.confidence).to eq(80)
      end

      it 'handles unrecognized RIFF format' do
        unknown_riff = "RIFF\x00\x00\x00\x00UNKN".b
        result = detector.detect(content: unknown_riff)

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(80)
      end

      it 'detects MP4 video files' do
        mp4_content = "\x00\x00\x00\x20ftypmp4\x00\x00\x00\x00".b
        result = detector.detect(content: mp4_content)

        expect(result).to eq('video/mp4')
        expect(detector.confidence).to eq(80)
      end

      it 'detects MP3 audio files' do
        mp3_content = "ID3\x03\x00\x00\x00".b
        result = detector.detect(content: mp3_content)

        expect(result).to eq('audio/mpeg')
        expect(detector.confidence).to eq(80)
      end

      it 'detects executable files' do
        exe_content = "MZ\x90\x00\x03\x00\x00\x00".b
        result = detector.detect(content: exe_content)

        expect(result).to eq('application/x-msdownload')
        expect(detector.confidence).to eq(80)
      end

      it 'detects ELF binaries' do
        elf_content = "\x7FELF\x02\x01\x01\x00".b
        result = detector.detect(content: elf_content)

        expect(result).to eq('application/x-executable')
        expect(detector.confidence).to eq(80)
      end

      it 'handles empty content' do
        result = detector.detect(content: '')

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles nil content' do
        result = detector.detect(content: nil)

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles very short content' do
        result = detector.detect(content: 'A')

        expect(result).to eq('text/plain')
        expect(detector.confidence).to eq(80)
      end
    end

    context 'with text content detection' do
      it 'detects HTML content' do
        html_content = '<!DOCTYPE html><html><head><title>Test</title></head></html>'
        result = detector.detect(content: html_content)

        expect(result).to eq('text/html')
        expect(detector.confidence).to eq(80)
      end

      it 'detects HTML with case variations' do
        html_content = '<HTML><HEAD><TITLE>Test</TITLE></HEAD></HTML>'
        result = detector.detect(content: html_content)

        expect(result).to eq('text/html')
        expect(detector.confidence).to eq(80)
      end

      it 'detects XML content' do
        xml_content = '<?xml version="1.0" encoding="UTF-8"?><root><item>test</item></root>'
        result = detector.detect(content: xml_content)

        expect(result).to eq('text/xml')
        expect(detector.confidence).to eq(80)
      end

      it 'detects XML without declaration' do
        xml_content = '<root><item id="1">test</item></root>'
        result = detector.detect(content: xml_content)

        expect(result).to eq('text/xml')
        expect(detector.confidence).to eq(80)
      end

      it 'detects CSS content' do
        css_content = 'body { margin: 0; padding: 10px; } .class { color: red; }'
        result = detector.detect(content: css_content)

        expect(result).to eq('text/css')
        expect(detector.confidence).to eq(80)
      end

      it 'detects JavaScript content' do
        js_content = 'function test() { console.log("hello"); if (true) { var x = 1; } }'
        result = detector.detect(content: js_content)

        expect(result).to eq('application/javascript')
        expect(detector.confidence).to eq(80)
      end

      it 'detects JavaScript with modern syntax' do
        js_content = 'const test = () => { let x = 1; for (const item of items) { console.log(item); } }'
        result = detector.detect(content: js_content)

        expect(result).to eq('application/javascript')
        expect(detector.confidence).to eq(80)
      end

      it 'detects JSON content' do
        json_content = '{"name": "test", "value": 123, "items": [1, 2, 3]}'
        result = detector.detect(content: json_content)

        expect(result).to eq('application/json')
        expect(detector.confidence).to eq(80)
      end

      it 'detects valid JSON array' do
        json_content = '[{"id": 1}, {"id": 2}]'
        result = detector.detect(content: json_content)

        expect(result).to eq('application/json')
        expect(detector.confidence).to eq(80)
      end

      it 'detects plain text for non-specific content' do
        text_content = 'This is just plain text content with some words and numbers 123.'
        result = detector.detect(content: text_content)

        expect(result).to eq('text/plain')
        expect(detector.confidence).to eq(80)
      end

      it 'handles invalid JSON that looks like text' do
        invalid_json = '{"name": "test", invalid}'
        result = detector.detect(content: invalid_json)

        expect(result).to eq('text/plain')
        expect(detector.confidence).to eq(80)
      end

      it 'handles UTF-8 BOM content' do
        bom_content = "\xEF\xBB\xBFThis is text with BOM"
        result = detector.detect(content: bom_content)

        expect(result).to eq('text/plain')
        expect(detector.confidence).to eq(80)
      end

      it 'handles binary content with low printable ratio' do
        binary_content = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0A\x0B\x0C\x0D\x0E\x0F" * 100
        result = detector.detect(content: binary_content)

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end
    end

    context 'with file extension detection' do
      it 'detects from URL with file extension' do
        result = detector.detect(url: 'http://example.com/document.pdf')

        expect(result).to eq('application/pdf')
        expect(detector.confidence).to eq(60)
        expect(detector.detection_method).to eq(:file_extension)
      end

      it 'detects from filename parameter' do
        result = detector.detect(filename: 'image.jpg')

        expect(result).to eq('image/jpeg')
        expect(detector.confidence).to eq(60)
      end

      it 'prioritizes filename over URL' do
        result = detector.detect(
          url: 'http://example.com/document.pdf',
          filename: 'image.png'
        )

        expect(result).to eq('image/png')
        expect(detector.confidence).to eq(60)
      end

      it 'handles URL with query parameters' do
        result = detector.detect(url: 'http://example.com/file.jpg?v=1&size=large')

        expect(result).to eq('image/jpeg')
        expect(detector.confidence).to eq(60)
      end

      it 'handles URL with fragments' do
        result = detector.detect(url: 'http://example.com/file.css#section1')

        expect(result).to eq('text/css')
        expect(detector.confidence).to eq(60)
      end

      it 'handles URL without extension' do
        result = detector.detect(url: 'http://example.com/api/endpoint')

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles malformed URL gracefully' do
        result = detector.detect(url: 'not-a-valid-url')

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles case-insensitive extensions' do
        result = detector.detect(filename: 'IMAGE.JPG')

        expect(result).to eq('image/jpeg')
        expect(detector.confidence).to eq(60)
      end

      it 'handles unknown file extensions' do
        result = detector.detect(filename: 'file.trulyunknownext123')

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles filename without extension' do
        result = detector.detect(filename: 'README')

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end
    end

    context 'with detection priority' do
      it 'prioritizes HTTP headers over magic numbers' do
        jpeg_content = "\xFF\xD8\xFF\xE0\x00\x10JFIF".b
        result = detector.detect(
          headers: { 'Content-Type' => 'text/plain' },
          content: jpeg_content
        )

        expect(result).to eq('text/plain')
        expect(detector.confidence).to eq(90)
        expect(detector.detection_method).to eq(:http_header)
      end

      it 'prioritizes magic numbers over file extension' do
        jpeg_content = "\xFF\xD8\xFF\xE0\x00\x10JFIF".b
        result = detector.detect(
          url: 'http://example.com/file.txt',
          content: jpeg_content
        )

        expect(result).to eq('image/jpeg')
        expect(detector.confidence).to eq(80)
        expect(detector.detection_method).to eq(:magic_number)
      end

      it 'uses file extension when no headers or magic numbers' do
        # Use binary content that won't be detected as text
        binary_content = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0A\x0B\x0C\x0D\x0E\x0F" * 10
        result = detector.detect(
          url: 'http://example.com/style.css',
          content: binary_content
        )

        expect(result).to eq('text/css')
        expect(detector.confidence).to eq(60)
        expect(detector.detection_method).to eq(:file_extension)
      end
    end

    context 'with edge cases and error handling' do
      it 'handles all nil parameters' do
        result = detector.detect(url: nil, headers: nil, content: nil, filename: nil)

        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
        expect(detector.detection_method).to eq(:fallback)
      end

      it 'handles corrupt binary content' do
        corrupt_content = (0..255).map(&:chr).join.force_encoding('BINARY') * 10
        result = detector.detect(content: corrupt_content)

        # Should fall back to binary detection
        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end

      it 'handles very large content efficiently' do
        large_text = 'A' * 1_000_000  # 1MB of text
        start_time = Time.now
        result = detector.detect(content: large_text)
        end_time = Time.now

        expect(result).to eq('text/plain')
        expect(detector.confidence).to eq(80)
        expect(end_time - start_time).to be < 1.0  # Should complete within 1 second
      end

      it 'handles mixed text and binary content' do
        mixed_content = "Some text\x00\x01\x02binary\xFF\xFEmore text"
        result = detector.detect(content: mixed_content)

        # Should detect as binary due to low printable ratio
        expect(result).to eq('application/octet-stream')
        expect(detector.confidence).to eq(10)
      end
    end
  end

  describe '#detect_from_headers' do
    it 'detects only from headers' do
      result = detector.detect_from_headers({ 'Content-Type' => 'application/json' })

      expect(result).to eq('application/json')
      expect(detector.confidence).to eq(90)
      expect(detector.detection_method).to eq(:http_header)
    end

    it 'returns nil when headers have no content type' do
      result = detector.detect_from_headers({ 'X-Custom-Header' => 'value' })

      expect(result).to be_nil
      expect(detector.confidence).to eq(0)
    end

    it 'returns nil for nil headers' do
      result = detector.detect_from_headers(nil)

      expect(result).to be_nil
      expect(detector.confidence).to eq(0)
    end
  end

  describe '#detect_from_extension' do
    it 'detects from file extension only' do
      result = detector.detect_from_extension('document.pdf')

      expect(result).to eq('application/pdf')
      expect(detector.confidence).to eq(60)
      expect(detector.detection_method).to eq(:file_extension)
    end

    it 'detects from URL extension' do
      result = detector.detect_from_extension('http://example.com/image.png')

      expect(result).to eq('image/png')
      expect(detector.confidence).to eq(60)
    end

    it 'returns nil for unknown extension' do
      result = detector.detect_from_extension('file.trulyunknownext123')

      expect(result).to be_nil
      expect(detector.confidence).to eq(0)
    end

    it 'returns nil for no extension' do
      result = detector.detect_from_extension('filename')

      expect(result).to be_nil
      expect(detector.confidence).to eq(0)
    end
  end

  describe '#detect_from_content' do
    it 'detects from content magic numbers only' do
      jpeg_content = "\xFF\xD8\xFF\xE0\x00\x10JFIF".b
      result = detector.detect_from_content(jpeg_content)

      expect(result).to eq('image/jpeg')
      expect(detector.confidence).to eq(80)
      expect(detector.detection_method).to eq(:magic_number)
    end

    it 'detects from text content patterns' do
      html_content = '<!DOCTYPE html><html></html>'
      result = detector.detect_from_content(html_content)

      expect(result).to eq('text/html')
      expect(detector.confidence).to eq(80)
    end

    it 'returns nil for undetectable content' do
      binary_content = "\x00\x01\x02\x03" * 100
      result = detector.detect_from_content(binary_content)

      expect(result).to be_nil
      expect(detector.confidence).to eq(0)
    end

    it 'returns nil for nil content' do
      result = detector.detect_from_content(nil)

      expect(result).to be_nil
      expect(detector.confidence).to eq(0)
    end
  end

  describe '#confident?' do
    it 'returns true when confidence is above default threshold' do
      detector.detect(headers: { 'Content-Type' => 'text/html' })
      expect(detector.confident?).to be true
    end

    it 'returns false when confidence is below default threshold' do
      detector.detect(url: 'http://example.com/file.txt')
      expect(detector.confident?).to be false
    end

    it 'accepts custom confidence threshold' do
      detector.detect(url: 'http://example.com/file.txt')
      expect(detector.confident?(50)).to be true
      expect(detector.confident?(70)).to be false
    end
  end

  describe '#reliable?' do
    it 'returns true for high-reliability methods' do
      detector.detect(headers: { 'Content-Type' => 'text/html' })
      expect(detector.reliable?).to be true

      jpeg_content = "\xFF\xD8\xFF\xE0\x00\x10JFIF".b
      detector.detect(content: jpeg_content)
      expect(detector.reliable?).to be true

      override_detector = described_class.new(override_type: 'application/custom')
      override_detector.detect
      expect(override_detector.reliable?).to be true
    end

    it 'returns false for low-reliability methods' do
      detector.detect(url: 'http://example.com/file.txt')
      expect(detector.reliable?).to be false

      detector.detect
      expect(detector.reliable?).to be false
    end
  end

  describe '#detection_info' do
    it 'returns complete detection metadata' do
      detector.detect(headers: { 'Content-Type' => 'application/json' })
      info = detector.detection_info

      expect(info).to include(
        confidence: 90,
        method: :http_header,
        reliable: true,
        confident: true
      )
    end

    it 'provides info for low-confidence detection' do
      detector.detect(url: 'http://example.com/unknown')
      info = detector.detection_info

      expect(info).to include(
        confidence: 10,
        method: :fallback,
        reliable: false,
        confident: false
      )
    end
  end

  describe 'state management' do
    it 'resets state between detections' do
      # First detection
      detector.detect(headers: { 'Content-Type' => 'text/html' })
      expect(detector.confidence).to eq(90)
      expect(detector.detection_method).to eq(:http_header)

      # Second detection should reset state
      detector.detect(url: 'http://example.com/file.txt')
      expect(detector.confidence).to eq(60)
      expect(detector.detection_method).to eq(:file_extension)
    end

    it 'maintains state until next detection' do
      detector.detect(headers: { 'Content-Type' => 'application/pdf' })

      # Multiple calls to accessors should return same values
      expect(detector.confidence).to eq(90)
      expect(detector.confidence).to eq(90)
      expect(detector.detection_method).to eq(:http_header)
      expect(detector.detection_method).to eq(:http_header)
    end
  end

  describe 'confidence scoring accuracy' do
    it 'assigns correct confidence levels' do
      override_detector = described_class.new(override_type: 'application/test')
      override_detector.detect
      expect(override_detector.confidence).to eq(100)

      detector.detect(headers: { 'Content-Type' => 'text/html' })
      expect(detector.confidence).to eq(90)

      detector.detect(content: "\xFF\xD8\xFF".b)
      expect(detector.confidence).to eq(80)

      detector.detect(url: 'http://example.com/file.txt')
      expect(detector.confidence).to eq(60)

      detector.detect
      expect(detector.confidence).to eq(10)
    end

    it 'maintains confidence ordering' do
      confidence_levels = []

      override_detector = described_class.new(override_type: 'test')
      override_detector.detect
      confidence_levels << override_detector.confidence

      detector.detect(headers: { 'Content-Type' => 'text/html' })
      confidence_levels << detector.confidence

      detector.detect(content: "\xFF\xD8\xFF".b)
      confidence_levels << detector.confidence

      detector.detect(url: 'http://example.com/file.txt')
      confidence_levels << detector.confidence

      detector.detect
      confidence_levels << detector.confidence

      # Should be in descending order
      expect(confidence_levels).to eq(confidence_levels.sort.reverse)
    end
  end
end