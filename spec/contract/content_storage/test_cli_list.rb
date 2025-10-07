require 'spec_helper'
require 'json'
require 'time'

RSpec.describe 'CLI List Command Contract', type: :contract do
  describe 'darkk list' do
    let(:cli_command) { File.join(File.dirname(__FILE__), '../../../bin/darkk') }

    context 'basic list command' do
      it 'accepts no parameters and returns content summaries' do
        # This test MUST FAIL initially since implementation doesn't exist
        result = `ruby #{cli_command} list --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Command failed with output: #{result}"

        response = JSON.parse(result)
        expect(response).to have_key('status')
        expect(response['status']).to eq('success')
        expect(response).to have_key('data')
        expect(response['data']).to be_an(Array)
        expect(response).to have_key('errors')
        expect(response['errors']).to be_an(Array)
      end
    end

    context 'filtering parameters' do
      it 'accepts --content-type parameter' do
        result = `ruby #{cli_command} list --content-type "text/html" --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Command failed with content-type filter: #{result}"

        response = JSON.parse(result)
        expect(response['status']).to eq('success')
        expect(response['data']).to be_an(Array)
      end

      it 'accepts --since parameter with ISO 8601 datetime' do
        since_time = Time.now.utc.iso8601
        result = `ruby #{cli_command} list --since "#{since_time}" --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Command failed with since filter: #{result}"

        response = JSON.parse(result)
        expect(response['status']).to eq('success')
        expect(response['data']).to be_an(Array)
      end

      it 'accepts --limit parameter' do
        result = `ruby #{cli_command} list --limit 50 --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Command failed with limit: #{result}"

        response = JSON.parse(result)
        expect(response['status']).to eq('success')
        expect(response['data']).to be_an(Array)
      end

      it 'enforces limit range (1-1000)' do
        # Test minimum limit
        result = `ruby #{cli_command} list --limit 1 --format json 2>&1`
        exit_code = $?.exitstatus
        expect(exit_code).to eq(0)

        # Test maximum limit
        result = `ruby #{cli_command} list --limit 1000 --format json 2>&1`
        exit_code = $?.exitstatus
        expect(exit_code).to eq(0)

        # Test invalid limit (should fail)
        result = `ruby #{cli_command} list --limit 0 --format json 2>&1`
        exit_code = $?.exitstatus
        expect(exit_code).not_to eq(0)

        result = `ruby #{cli_command} list --limit 1001 --format json 2>&1`
        exit_code = $?.exitstatus
        expect(exit_code).not_to eq(0)
      end

      it 'accepts combined filtering parameters' do
        since_time = Time.now.utc.iso8601
        result = `ruby #{cli_command} list --content-type "text/*" --since "#{since_time}" --limit 10 --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Command failed with combined filters: #{result}"

        response = JSON.parse(result)
        expect(response['status']).to eq('success')
        expect(response['data']).to be_an(Array)
      end
    end

    context 'output formats' do
      it 'supports json format' do
        result = `ruby #{cli_command} list --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "JSON format failed: #{result}"

        response = JSON.parse(result)
        expect(response).to have_key('status')
        expect(response).to have_key('data')
        expect(response).to have_key('errors')
      end

      it 'supports human format' do
        result = `ruby #{cli_command} list --format human 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Human format failed: #{result}"
        expect(result).to be_a(String)
        expect(result.length).to be > 0
      end

      it 'supports csv format' do
        result = `ruby #{cli_command} list --format csv 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "CSV format failed: #{result}"
        expect(result).to be_a(String)
        # CSV should have headers
        expect(result).to include('id,url,content_type,file_size,scraped_at')
      end

      it 'defaults to human format when no format specified' do
        result = `ruby #{cli_command} list 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0), "Default format failed: #{result}"
        expect(result).to be_a(String)
      end

      it 'rejects invalid format' do
        result = `ruby #{cli_command} list --format xml 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).not_to eq(0), "Should reject invalid format"
        expect(result).to include('format')
      end
    end

    context 'content summary structure' do
      it 'returns content summaries with required fields in JSON format' do
        result = `ruby #{cli_command} list --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0)

        response = JSON.parse(result)
        expect(response['status']).to eq('success')

        # Each content summary should have required fields per contract
        response['data'].each do |summary|
          expect(summary).to have_key('id')
          expect(summary['id']).to be_an(Integer)

          expect(summary).to have_key('url')
          expect(summary['url']).to be_a(String)
          expect(summary['url']).to match(/\Ahttps?:\/\//)

          expect(summary).to have_key('content_type')
          expect(summary['content_type']).to be_a(String)

          expect(summary).to have_key('file_size')
          expect(summary['file_size']).to be_an(Integer)
          expect(summary['file_size']).to be >= 0

          expect(summary).to have_key('scraped_at')
          expect(summary['scraped_at']).to be_a(String)
          expect { Time.iso8601(summary['scraped_at']) }.not_to raise_error
        end
      end
    end

    context 'error handling' do
      it 'returns proper error response for invalid since parameter' do
        result = `ruby #{cli_command} list --since "invalid-date" --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).not_to eq(0)

        if exit_code == 0
          # If command succeeds, check for error in response
          response = JSON.parse(result)
          expect(response['status']).to eq('error')
          expect(response['errors']).not_to be_empty
        end
      end

      it 'returns proper error response for invalid content-type pattern' do
        # Test with invalid MIME type pattern
        result = `ruby #{cli_command} list --content-type "[invalid" --format json 2>&1`
        exit_code = $?.exitstatus

        # Should either fail with non-zero exit code or return error response
        if exit_code == 0
          response = JSON.parse(result)
          expect(response['status']).to eq('error')
          expect(response['errors']).not_to be_empty
        else
          expect(exit_code).not_to eq(0)
        end
      end
    end

    context 'integration with storage backend' do
      it 'handles empty storage gracefully' do
        result = `ruby #{cli_command} list --format json 2>&1`
        exit_code = $?.exitstatus

        expect(exit_code).to eq(0)

        response = JSON.parse(result)
        expect(response['status']).to eq('success')
        expect(response['data']).to be_an(Array)
        # Empty storage should return empty array
        expect(response['data']).to eq([])
      end
    end
  end
end