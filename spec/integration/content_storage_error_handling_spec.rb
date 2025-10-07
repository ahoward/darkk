require 'spec_helper'
require 'stringio'
require 'json'
require_relative '../../lib/darkk/content_storage'
require_relative '../../lib/darkk/logger'

RSpec.describe 'ContentStorage Error Handling Integration' do
  let(:original_stderr) { $stderr }
  let(:captured_stderr) { StringIO.new }
  let(:temp_db_path) { 'spec/tmp/test_error_handling.db' }
  let(:logger) { Darkk::Logger.new(level: :debug) }
  let(:content_storage) { Darkk::ContentStorage.new(database_path: temp_db_path, logger: logger) }

  before do
    $stderr = captured_stderr
    FileUtils.mkdir_p('spec/tmp')
    FileUtils.rm_f(temp_db_path)
  end

  after do
    $stderr = original_stderr
    FileUtils.rm_f(temp_db_path) if File.exist?(temp_db_path)
  end

  describe 'store_content error scenarios' do
    it 'handles validation errors with structured logging' do
      # Mock validator to always fail
      validator = double('validator')
      validation_result = double('validation_result')
      allow(validation_result).to receive(:valid?).and_return(false)
      allow(validation_result).to receive(:message).and_return('Content is corrupted')
      allow(validation_result).to receive(:to_h).and_return({ status: 'invalid', reason: 'corruption' })
      allow(validator).to receive(:validate_for_storage).and_return(validation_result)

      # Properly mock the validator instance variable
      content_storage.instance_variable_set(:@content_validator, validator)

      result = content_storage.store_content(
        url: 'https://example.com/test',
        content: 'test content',
        headers: { 'content-type' => 'text/html' }
      )

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to be_an(Array)
      expect(result[:errors].first).to be_a(Hash)
      expect(result[:errors].first[:error][:type]).to eq('ValidationError')
      expect(result[:errors].first[:error][:code]).to eq('VALIDATION_ERROR')

      # Check logging output
      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      error_log = lines.find { |line| JSON.parse(line)['message'] == 'Content validation failed' rescue false }
      expect(error_log).not_to be_nil

      json_log = JSON.parse(error_log)
      expect(json_log['level']).to eq('ERROR')
      expect(json_log['data']['url']).to eq('https://example.com/test')
      expect(json_log['data']['validation_error']).to eq('Content is corrupted')
    end

    it 'handles storage backend errors with recovery suggestions' do
      # Mock all backends to fail
      filesystem_backend = double('filesystem_backend')
      allow(filesystem_backend).to receive(:store).and_return({
        status: 'error',
        errors: ['Disk full']
      })

      content_storage.instance_variable_set(:@blob_backends, {
        'filesystem' => filesystem_backend
      })

      result = content_storage.store_content(
        url: 'https://example.com/large-file',
        content: 'x' * 1000000,  # Large content to trigger blob storage
        headers: { 'content-type' => 'application/octet-stream' }
      )

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to be_an(Array)
      expect(result[:errors].first[:message]).to eq('Disk full')

      # Check logging includes operation tracking
      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      operation_start = lines.find { |line|
        JSON.parse(line)['message'] == 'Operation started: store_content' rescue false
      }
      expect(operation_start).not_to be_nil

      error_log = lines.find { |line| JSON.parse(line)['message'] == 'Content storage failed' rescue false }
      expect(error_log).not_to be_nil
    end

    it 'handles unexpected exceptions with structured error response' do
      # Force an unexpected error during content creation
      allow(content_storage).to receive(:create_scraped_content).and_raise(
        StandardError, 'Unexpected database error'
      )

      result = content_storage.store_content(
        url: 'https://example.com/test',
        content: 'test content'
      )

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to be_an(Array)
      expect(result[:errors].first[:type]).to eq('UnexpectedError')
      expect(result[:errors].first[:message]).to include('Content storage failed: Unexpected database error')
      expect(result[:errors].first[:recovery_suggestions]).to include('Check system logs for more details')

      # Check error logging
      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      error_log = lines.find { |line|
        JSON.parse(line)['message'] == 'Unexpected error during content storage' rescue false
      }
      expect(error_log).not_to be_nil

      json_log = JSON.parse(error_log)
      expect(json_log['level']).to eq('ERROR')
      expect(json_log['data']['error_class']).to eq('StandardError')
    end
  end

  describe 'retrieve_content error scenarios' do
    it 'handles content not found with structured error' do
      result = content_storage.retrieve_content(content_id: 99999)

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to include('Content not found with ID: 99999')

      # Check that operation is logged
      captured_stderr.rewind
      output = captured_stderr.read

      expect(output).to include('retrieve_content')
    end

    it 'handles database errors during retrieval' do
      # Mock find_content_by_id to raise an error directly
      allow(content_storage).to receive(:find_content_by_id).and_raise(
        StandardError, 'Database connection lost'
      )

      result = content_storage.retrieve_content(content_id: 1)

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to include('Content retrieval failed: Database connection lost')

      # Check error logging
      captured_stderr.rewind
      output = captured_stderr.read

      expect(output).to include('Database connection lost')
    end
  end

  describe 'delete_content error scenarios' do
    it 'handles content not found during deletion' do
      result = content_storage.delete_content(content_id: 99999)

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to include('Content not found with ID: 99999')
    end

    it 'handles deletion of referenced content without force' do
      # Mock content_has_references to return true
      allow(content_storage).to receive(:content_has_references?).and_return(true)
      allow(content_storage).to receive(:find_content_by_id).and_return(
        double('content', id: 1, url: 'test.com')
      )

      result = content_storage.delete_content(content_id: 1)

      expect(result[:status]).to eq('error')
      expect(result[:errors]).to include(
        'Content is referenced by other content and cannot be deleted without force=true'
      )
    end
  end

  describe 'operation logging and timing' do
    it 'logs operation start and completion with timing' do
      # Create a simple successful operation
      result = content_storage.store_content(
        url: 'https://example.com/test',
        content: 'small content',
        headers: { 'content-type' => 'text/plain' }
      )

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      # Find operation start and completion logs
      start_log = lines.find { |line|
        JSON.parse(line)['message'] == 'Operation started: store_content' rescue false
      }
      complete_log = lines.find { |line|
        JSON.parse(line)['message'] == 'Operation completed: store_content' rescue false
      }

      expect(start_log).not_to be_nil
      expect(complete_log).not_to be_nil

      start_json = JSON.parse(start_log)
      complete_json = JSON.parse(complete_log)

      expect(start_json['data']['operation_status']).to eq('started')
      expect(complete_json['data']['operation_status']).to eq('completed')
      expect(complete_json['data']['duration_ms']).to be_a(Numeric)
      expect(complete_json['data']['duration_ms']).to be > 0
    end

    it 'logs sub-operations with detailed context' do
      content_storage.store_content(
        url: 'https://example.com/test',
        content: 'test content',
        headers: { 'content-type' => 'text/html' }
      )

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      # Check for sub-operation logs
      sub_operations = [
        'create_scraped_content',
        'store_content_with_strategy',
        'save_to_database'
      ]

      sub_operations.each do |operation|
        operation_log = lines.find { |line|
          JSON.parse(line)['message'] == "Operation started: #{operation}" rescue false
        }
        expect(operation_log).not_to be_nil, "Expected to find log for operation: #{operation}"
      end
    end
  end

  describe 'error recovery and suggestions' do
    it 'provides context-aware recovery suggestions for storage errors' do
      # Mock insufficient space error
      backend = double('backend')
      allow(backend).to receive(:store).and_raise(
        Darkk::Storage::InsufficientSpaceError.new(
          'Disk full',
          context: { available_space: 100, required_space: 1000 }
        )
      )

      content_storage.instance_variable_set(:@blob_backends, {
        'filesystem' => backend
      })

      result = content_storage.store_content(
        url: 'https://example.com/large-file',
        content: 'x' * 1000000,
        headers: { 'content-type' => 'application/octet-stream' }
      )

      expect(result[:status]).to eq('error')
      error_response = result[:errors].first

      expect(error_response[:error][:recovery_suggestions]).to include('Free up disk space')
      expect(error_response[:error][:context][:available_space]).to eq(100)
      expect(error_response[:error][:context][:required_space]).to eq(1000)
    end

    it 'tracks error handling and recovery attempts' do
      error = Darkk::Storage::ChecksumMismatchError.new(
        'expected_hash', 'actual_hash',
        context: { file_path: '/test/file' }
      )

      # Test error handling logging
      error.log_handling(handler: 'ContentStorage', action: 'checksum_verification')
      error.log_recovery(strategy: 'retry_with_fresh_download')

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      handling_log = lines.find { |line|
        JSON.parse(line)['message'] == 'Error handled: Darkk::Storage::ChecksumMismatchError' rescue false
      }
      recovery_log = lines.find { |line|
        JSON.parse(line)['message'] == 'Error recovery attempted: Darkk::Storage::ChecksumMismatchError' rescue false
      }

      expect(handling_log).not_to be_nil
      expect(recovery_log).not_to be_nil

      handling_json = JSON.parse(handling_log)
      recovery_json = JSON.parse(recovery_log)

      expect(handling_json['data']['handler']).to eq('ContentStorage')
      expect(handling_json['data']['action']).to eq('checksum_verification')
      expect(recovery_json['data']['recovery_strategy']).to eq('retry_with_fresh_download')
    end
  end

  describe 'performance and resource monitoring' do
    it 'logs memory usage for large operations' do
      # Enable debug mode for memory logging
      Darkk::DebugMode.enable!

      begin
        content_storage.store_content(
          url: 'https://example.com/large-content',
          content: 'x' * 100000,  # 100KB content
          headers: { 'content-type' => 'text/plain' }
        )

        captured_stderr.rewind
        output = captured_stderr.read

        # Debug mode should log memory information
        expect(output).to include('debug_session')
      ensure
        Darkk::DebugMode.disable!
      end
    end
  end
end