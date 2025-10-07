require 'spec_helper'
require 'json'

RSpec.describe 'CLI Content Storage Retrieve Command Contract' do
  describe 'retrieve command with --id parameter' do
    it 'accepts --id parameter and returns proper JSON structure' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--id', '123', '--format', 'json']

      # Expect CLI to parse the retrieve command with id parameter
      cli = Darkk::CLI.new(args)

      expect(cli.command).to eq('content-storage')
      expect(cli.subcommand).to eq('retrieve')
      expect(cli.options[:id]).to eq('123')
      expect(cli.options[:format]).to eq('json')

      # Execute the command and capture output
      output = capture_output { cli.execute }
      response = JSON.parse(output)

      # Validate contract-compliant JSON structure
      expect(response).to have_key('status')
      expect(['success', 'error']).to include(response['status'])
      expect(response).to have_key('data')
      expect(response).to have_key('errors')
      expect(response['errors']).to be_an(Array)

      if response['status'] == 'success'
        # Validate RetrievedContent schema compliance
        data = response['data']
        expect(data).to have_key('id')
        expect(data).to have_key('url')
        expect(data).to have_key('content_type')
        expect(data).to have_key('file_size')
        expect(data).to have_key('checksum')
        expect(data).to have_key('scraped_at')
        expect(data['id']).to be_an(Integer)
        expect(data['url']).to match(URI::regexp)
        expect(data['file_size']).to be_an(Integer)
      end
    end
  end

  describe 'retrieve command with --url parameter' do
    it 'accepts --url parameter and returns proper JSON structure' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--url', 'http://example.onion', '--format', 'json']

      # Expect CLI to parse the retrieve command with url parameter
      cli = Darkk::CLI.new(args)

      expect(cli.command).to eq('content-storage')
      expect(cli.subcommand).to eq('retrieve')
      expect(cli.options[:url]).to eq('http://example.onion')
      expect(cli.options[:format]).to eq('json')
    end
  end

  describe 'retrieve command with --include-content flag' do
    it 'accepts --include-content flag and includes content_data in response' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--id', '123', '--include-content', '--format', 'json']

      cli = Darkk::CLI.new(args)

      expect(cli.command).to eq('content-storage')
      expect(cli.subcommand).to eq('retrieve')
      expect(cli.options[:id]).to eq('123')
      expect(cli.options[:'include-content']).to be_truthy
      expect(cli.options[:format]).to eq('json')

      # Execute and verify content_data is included when flag is present
      output = capture_output { cli.execute }
      response = JSON.parse(output)

      if response['status'] == 'success'
        expect(response['data']).to have_key('content_data')
        expect(response['data']).to have_key('original_headers')
        expect(response['data']['original_headers']).to be_a(Hash)
      end
    end
  end

  describe 'retrieve command without include-content flag' do
    it 'excludes content_data when --include-content flag is not present' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--id', '123', '--format', 'json']

      cli = Darkk::CLI.new(args)

      # Execute and verify content_data is NOT included when flag is absent
      output = capture_output { cli.execute }
      response = JSON.parse(output)

      if response['status'] == 'success'
        expect(response['data']).not_to have_key('content_data')
      end
    end
  end

  describe 'retrieve command error responses' do
    it 'returns 404-equivalent error when content not found' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--id', '999999', '--format', 'json']

      cli = Darkk::CLI.new(args)
      output = capture_output { cli.execute }
      response = JSON.parse(output)

      # Should follow ErrorResponse schema for not found
      expect(response['status']).to eq('error')
      expect(response['errors']).to be_an(Array)
      expect(response['errors']).not_to be_empty
      expect(response['errors'].first).to include('not found')
    end

    it 'validates that either --id or --url is provided' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--format', 'json']

      cli = Darkk::CLI.new(args)
      output = capture_output { cli.execute }
      response = JSON.parse(output)

      # Should return validation error for missing required parameters
      expect(response['status']).to eq('error')
      expect(response['errors']).to be_an(Array)
      expect(response['errors']).not_to be_empty
      expect(response['errors'].first).to match(/id.*url.*required/i)
    end
  end

  describe 'retrieve command format parameter' do
    it 'defaults to human format when format not specified' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--id', '123']

      cli = Darkk::CLI.new(args)

      expect(cli.options[:format]).to eq('human')
    end

    it 'accepts json format parameter' do
      # This test MUST FAIL initially - implementation doesn't exist yet (TDD requirement)

      args = ['content-storage', 'retrieve', '--id', '123', '--format', 'json']

      cli = Darkk::CLI.new(args)

      expect(cli.options[:format]).to eq('json')
    end
  end

  private

  def capture_output
    original_stdout = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original_stdout
  end
end