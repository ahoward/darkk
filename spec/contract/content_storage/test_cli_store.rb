require 'spec_helper'
require 'json'

RSpec.describe 'CLI Store Command Contract' do
  let(:test_url) { 'https://example.com' }

  describe 'darkk store command' do
    it 'accepts --url parameter and returns JSON response with required structure' do
      # Execute the CLI store command
      # This will fail initially since the store command doesn't exist yet
      result = `bundle exec darkk store --url #{test_url} --format json 2>&1`
      exit_code = $?.exitstatus

      # Parse JSON response
      expect(exit_code).to eq(0), "Command failed with exit code #{exit_code}: #{result}"

      response = JSON.parse(result)

      # Validate response structure according to contract
      expect(response).to have_key('status')
      expect(response).to have_key('data')
      expect(response).to have_key('errors')

      # Validate status field
      expect(response['status']).to eq('success')

      # Validate errors array
      expect(response['errors']).to be_an(Array)

      # Validate data structure (StoredContent schema)
      data = response['data']
      expect(data).to be_a(Hash)

      # Required fields from StoredContent schema
      expect(data).to have_key('id')
      expect(data).to have_key('url')
      expect(data).to have_key('content_type')
      expect(data).to have_key('file_size')
      expect(data).to have_key('checksum')
      expect(data).to have_key('scraped_at')

      # Validate field types
      expect(data['id']).to be_an(Integer)
      expect(data['url']).to be_a(String)
      expect(data['url']).to eq(test_url)
      expect(data['content_type']).to be_a(String)
      expect(data['file_size']).to be_an(Integer)
      expect(data['checksum']).to be_a(String)
      expect(data['scraped_at']).to be_a(String)

      # Validate date-time format for scraped_at
      expect { DateTime.parse(data['scraped_at']) }.not_to raise_error

      # Validate checksum format (SHA-256 should be 64 hex characters)
      expect(data['checksum']).to match(/\A[a-f0-9]{64}\z/)
    end

    it 'accepts optional storage-backend parameter' do
      result = `bundle exec darkk store --url #{test_url} --storage-backend filesystem --format json 2>&1`
      exit_code = $?.exitstatus

      expect(exit_code).to eq(0), "Command failed with exit code #{exit_code}: #{result}"

      response = JSON.parse(result)
      expect(response['status']).to eq('success')
    end

    it 'accepts optional force-type parameter' do
      result = `bundle exec darkk store --url #{test_url} --force-type text/html --format json 2>&1`
      exit_code = $?.exitstatus

      expect(exit_code).to eq(0), "Command failed with exit code #{exit_code}: #{result}"

      response = JSON.parse(result)
      expect(response['status']).to eq('success')
    end

    it 'returns error response for invalid URL' do
      invalid_url = 'not-a-url'
      result = `bundle exec darkk store --url #{invalid_url} --format json 2>&1`
      exit_code = $?.exitstatus

      # Should return non-zero exit code for invalid input
      expect(exit_code).not_to eq(0)

      # Try to parse as JSON, but may be plain text error
      begin
        response = JSON.parse(result)
        expect(response['status']).to eq('error')
        expect(response['errors']).to be_an(Array)
        expect(response['errors']).not_to be_empty
      rescue JSON::ParserError
        # If not JSON, should at least contain error message
        expect(result).to include('Invalid')
      end
    end

    it 'requires --url parameter' do
      result = `bundle exec darkk store --format json 2>&1`
      exit_code = $?.exitstatus

      expect(exit_code).not_to eq(0), "Command should fail without required --url parameter"
      expect(result).to include('url') # Should mention missing URL in error
    end

    it 'supports human format output by default' do
      result = `bundle exec darkk store --url #{test_url} 2>&1`
      exit_code = $?.exitstatus

      # This will fail initially, but when implemented should succeed
      expect(exit_code).to eq(0), "Command failed with exit code #{exit_code}: #{result}"

      # Human format should be readable text, not JSON
      expect { JSON.parse(result) }.to raise_error(JSON::ParserError)
      expect(result).to include('Success') # Should contain success indicator
    end
  end

  describe 'CLI store command error handling' do
    it 'returns 400-style error for bad parameters' do
      result = `bundle exec darkk store --url #{test_url} --storage-backend invalid --format json 2>&1`
      exit_code = $?.exitstatus

      expect(exit_code).not_to eq(0)

      begin
        response = JSON.parse(result)
        expect(response['status']).to eq('error')
        expect(response['errors']).to include(match(/storage-backend/i))
      rescue JSON::ParserError
        expect(result).to include('storage-backend')
      end
    end

    it 'returns 500-style error for storage failures' do
      # This test assumes we can simulate a storage failure
      # Implementation would need to handle this scenario
      skip "Storage failure simulation not yet implemented"
    end
  end
end