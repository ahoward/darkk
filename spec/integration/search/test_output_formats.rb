require 'spec_helper'
require 'json'
require 'csv'

RSpec.describe 'Search Output Format Options Integration' do
  let(:storage) { Darkk::Storage.new }
  let(:cli) { Darkk::CLI.new([]) }
  let(:sample_urls) do
    [
      'http://example.onion/page1',
      'http://test.onion/document.html',
      'http://search.onion/results?q=test'
    ]
  end

  before(:all) do
    # Setup test data - this will initially fail since search functionality doesn't exist
    @storage = Darkk::Storage.new

    # Create sample scraped content for testing output formats
    @sample_content = []
    ['http://example.onion/page1', 'http://test.onion/document.html', 'http://search.onion/results?q=test'].each_with_index do |url, i|
      content = Darkk::ScrapedContent.new(
        url: url,
        status: 'success',
        status_code: 200,
        content_type: 'text/html',
        content_size: 1024 + (i * 512),
        title: "Test Page #{i + 1}",
        meta_description: "Test description for page #{i + 1}",
        language: 'en',
        scraped_at: Time.now - (i * 3600),
        created_at: Time.now - (i * 3600),
        updated_at: Time.now - (i * 3600)
      )
      @storage.save_content(content)
      @sample_content << content
    end
  end

  after(:all) do
    @storage&.close
  end

  describe 'search command with format options' do
    context 'when format is text (default)' do
      it 'outputs URLs as newline-separated text' do
        # This test should initially fail since 'search' command doesn't exist
        args = ['search', 'onion', '--format', 'text']
        cli = Darkk::CLI.new(args)

        expect { cli.run }.not_to raise_error

        # Capture output to verify format
        output = capture_stdout { cli.run }

        # Should be newline-separated URLs
        lines = output.strip.split("\n")
        expect(lines).not_to be_empty
        lines.each do |line|
          expect(line).to match(%r{^https?://.*\.onion})
        end
      end

      it 'validates text format output contains only URLs' do
        args = ['search', 'test', '--format', 'text']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }
        lines = output.strip.split("\n")

        # Each line should be a valid URL
        lines.each do |line|
          expect(line).to match(/\A#{URI::DEFAULT_PARSER.make_regexp}\z/)
        end
      end
    end

    context 'when format is json' do
      it 'outputs complete SearchResultSet structure as JSON' do
        args = ['search', 'onion', '--format', 'json']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }

        # Should be valid JSON
        expect { JSON.parse(output) }.not_to raise_error

        result = JSON.parse(output)

        # Should have SearchResultSet structure
        expect(result).to have_key('query')
        expect(result).to have_key('total_results')
        expect(result).to have_key('results')
        expect(result).to have_key('metadata')

        # Query should be populated
        expect(result['query']).to eq('onion')

        # Results should be an array
        expect(result['results']).to be_an(Array)

        # Each result should have expected fields
        result['results'].each do |item|
          expect(item).to have_key('id')
          expect(item).to have_key('url')
          expect(item).to have_key('title')
          expect(item).to have_key('status')
          expect(item).to have_key('content_type')
          expect(item).to have_key('content_size')
          expect(item).to have_key('scraped_at')
        end

        # Metadata should contain search information
        expect(result['metadata']).to have_key('search_time_ms')
        expect(result['metadata']).to have_key('format')
        expect(result['metadata']['format']).to eq('json')
      end

      it 'handles empty search results in JSON format' do
        args = ['search', 'nonexistent_term', '--format', 'json']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }
        result = JSON.parse(output)

        expect(result['total_results']).to eq(0)
        expect(result['results']).to be_empty
        expect(result['query']).to eq('nonexistent_term')
      end
    end

    context 'when format is csv' do
      it 'outputs CSV format with proper headers and escaping' do
        args = ['search', 'test', '--format', 'csv']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }

        # Parse as CSV
        csv_data = CSV.parse(output)

        # Should have header row
        headers = csv_data.first
        expected_headers = %w[id url title status content_type content_size scraped_at]
        expect(headers).to eq(expected_headers)

        # Should have data rows
        expect(csv_data.length).to be > 1

        # Each data row should have correct number of columns
        csv_data[1..-1].each do |row|
          expect(row.length).to eq(expected_headers.length)

          # Verify URL format
          expect(row[1]).to match(%r{^https?://.*\.onion})
        end
      end

      it 'properly escapes special characters in CSV output' do
        # Create content with special characters that need CSV escaping
        special_content = Darkk::ScrapedContent.new(
          url: 'http://special.onion',
          status: 'success',
          title: 'Title with "quotes" and, commas',
          meta_description: 'Description with\nnewlines and "quotes"',
          content_type: 'text/html',
          content_size: 2048,
          scraped_at: Time.now,
          created_at: Time.now,
          updated_at: Time.now
        )
        storage.save_content(special_content)

        args = ['search', 'special', '--format', 'csv']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }
        csv_data = CSV.parse(output)

        # Find the row with special characters
        special_row = csv_data.find { |row| row[1] == 'http://special.onion' }
        expect(special_row).not_to be_nil

        # Title should be properly parsed despite quotes and commas
        expect(special_row[2]).to eq('Title with "quotes" and, commas')
      end
    end

    context 'format validation and error handling' do
      it 'handles invalid format with appropriate error message' do
        args = ['search', 'test', '--format', 'invalid_format']
        cli = Darkk::CLI.new(args)

        expect { cli.run }.to output(/Invalid format.*invalid_format/).to_stderr
      end

      it 'defaults to text format when no format specified' do
        args = ['search', 'onion']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }

        # Should output URLs as text (newline-separated)
        lines = output.strip.split("\n")
        lines.each do |line|
          expect(line).to match(%r{^https?://.*\.onion})
        end
      end

      it 'supports case-insensitive format options' do
        %w[JSON Text CSV json text csv].each do |format|
          args = ['search', 'test', '--format', format]
          cli = Darkk::CLI.new(args)

          expect { cli.run }.not_to raise_error
        end
      end
    end

    context 'output compatibility with existing darkk CLI patterns' do
      it 'maintains consistent error output format across search and other commands' do
        # Test error consistency with list command error format
        args = ['search', 'test', '--invalid-option']
        cli = Darkk::CLI.new(args)

        error_output = capture_stderr {
          expect { cli.run }.to raise_error(SystemExit)
        }

        # Should match CLI error patterns from other commands
        expect(error_output).to match(/Error:|❌|Unknown.*option/)
      end

      it 'supports verbose output option like other commands' do
        args = ['search', 'test', '--verbose', '--format', 'json']
        cli = Darkk::CLI.new(args)

        # Should not fail with verbose option
        expect { cli.run }.not_to raise_error
      end

      it 'respects quiet mode for suppressing non-essential output' do
        args = ['search', 'test', '--quiet', '--format', 'text']
        cli = Darkk::CLI.new(args)

        output = capture_stdout { cli.run }

        # In quiet mode, should only output the results, no extra messages
        lines = output.strip.split("\n")
        lines.each do |line|
          expect(line).to match(%r{^https?://}) # Only URLs, no status messages
        end
      end
    end
  end

  describe 'SearchResultSet data structure' do
    it 'provides complete metadata for programmatic consumption' do
      # This tests the expected SearchResultSet structure that should be implemented
      args = ['search', 'onion', '--format', 'json']
      cli = Darkk::CLI.new(args)

      output = capture_stdout { cli.run }
      result = JSON.parse(output)

      # Comprehensive metadata validation
      metadata = result['metadata']
      expect(metadata).to include(
        'search_time_ms',
        'format',
        'total_pages',
        'current_page',
        'results_per_page',
        'search_engine_version',
        'query_normalized'
      )

      # Performance metadata
      expect(metadata['search_time_ms']).to be_a(Numeric)
      expect(metadata['search_time_ms']).to be > 0

      # Pagination metadata (even if not used initially)
      expect(metadata['total_pages']).to be_a(Numeric)
      expect(metadata['current_page']).to be_a(Numeric)

      # Version tracking for API compatibility
      expect(metadata['search_engine_version']).to match(/^\d+\.\d+/)
    end
  end

  private

  def capture_stdout
    original_stdout = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original_stdout
  end

  def capture_stderr
    original_stderr = $stderr
    $stderr = StringIO.new
    yield
    $stderr.string
  ensure
    $stderr = original_stderr
  end
end