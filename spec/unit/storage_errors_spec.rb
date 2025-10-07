require 'spec_helper'
require 'stringio'
require_relative '../../lib/darkk/storage/errors'

RSpec.describe Darkk::Storage do
  let(:original_stderr) { $stderr }
  let(:captured_stderr) { StringIO.new }

  before do
    $stderr = captured_stderr
  end

  after do
    $stderr = original_stderr
  end

  describe Darkk::Storage::StorageError do
    it 'includes error logging functionality' do
      expect(described_class.included_modules).to include(Darkk::ErrorLogging)
    end

    describe '#initialize' do
      it 'creates error with structured context' do
        error = described_class.new(
          'Test error',
          context: { operation: 'test_op', key: 'value' },
          error_code: 'TEST_ERROR',
          recovery_suggestions: ['Try again', 'Check config']
        )

        expect(error.message).to eq('Test error')
        expect(error.error_code).to eq('TEST_ERROR')
        expect(error.recovery_suggestions).to eq(['Try again', 'Check config'])
        expect(error.operation_context).to eq('test_op')
        expect(error.context[:key]).to eq('value')
      end
    end

    describe '#to_error_response' do
      it 'returns structured error response' do
        error = described_class.new(
          'Test error',
          context: { key: 'value' },
          error_code: 'TEST_ERROR',
          recovery_suggestions: ['Try again']
        )

        response = error.to_error_response

        expect(response[:status]).to eq('error')
        expect(response[:error][:type]).to eq('StorageError')
        expect(response[:error][:code]).to eq('TEST_ERROR')
        expect(response[:error][:message]).to eq('Test error')
        expect(response[:error][:context][:key]).to eq('value')
        expect(response[:error][:recovery_suggestions]).to eq(['Try again'])
        expect(response[:error][:timestamp]).to be_a(String)
      end
    end

    describe '#recoverable?' do
      it 'returns true when recovery suggestions exist' do
        error = described_class.new('Test', recovery_suggestions: ['Try again'])
        expect(error.recoverable?).to be(true)
      end

      it 'returns false when no recovery suggestions exist' do
        error = described_class.new('Test', recovery_suggestions: [])
        expect(error.recoverable?).to be(false)
      end
    end

    describe '#primary_recovery_action' do
      it 'returns first recovery suggestion' do
        error = described_class.new('Test', recovery_suggestions: ['First', 'Second'])
        expect(error.primary_recovery_action).to eq('First')
      end
    end
  end

  describe Darkk::Storage::ContentNotFoundError do
    describe '#initialize' do
      it 'creates error with storage key context' do
        error = described_class.new('test_key_123', context: { backend: 'filesystem' })

        expect(error.message).to eq('Content not found for storage key: test_key_123')
        expect(error.error_code).to eq('CONTENT_NOT_FOUND')
        expect(error.storage_key).to eq('test_key_123')
        expect(error.context[:backend]).to eq('filesystem')
        expect(error.recovery_suggestions).to include('Verify storage key is correct')
      end
    end

    it 'logs error creation' do
      described_class.new('test_key')

      captured_stderr.rewind
      output = captured_stderr.read

      # Parse JSON log output
      expect(output).to include('ContentNotFoundError')
      expect(output).to include('Error created')
    end
  end

  describe Darkk::Storage::ChecksumMismatchError do
    describe '#initialize' do
      it 'creates error with checksum context' do
        error = described_class.new(
          'expected_checksum',
          'actual_checksum',
          context: { algorithm: 'md5', file_path: '/test' }
        )

        expect(error.message).to include('expected: expected_checksum')
        expect(error.message).to include('actual: actual_checksum')
        expect(error.error_code).to eq('CHECKSUM_MISMATCH')
        expect(error.expected_checksum).to eq('expected_checksum')
        expect(error.actual_checksum).to eq('actual_checksum')
        expect(error.checksum_algorithm).to eq('md5')
        expect(error.recovery_suggestions).to include('Re-download and store content again')
      end

      it 'defaults to sha256 algorithm when not specified' do
        error = described_class.new('exp', 'act')
        expect(error.checksum_algorithm).to eq('sha256')
      end
    end
  end

  describe Darkk::Storage::InsufficientSpaceError do
    describe '#initialize' do
      it 'creates error with space information' do
        error = described_class.new(
          'Custom space error',
          context: {
            available_space: 1000,
            required_space: 2000,
            backend: 'filesystem'
          }
        )

        expect(error.message).to eq('Custom space error')
        expect(error.error_code).to eq('INSUFFICIENT_SPACE')
        expect(error.available_space).to eq(1000)
        expect(error.required_space).to eq(2000)
        expect(error.space_deficit).to eq(1000)
        expect(error.recovery_suggestions).to include('Free up disk space')
      end

      it 'uses default message when none provided' do
        error = described_class.new
        expect(error.message).to eq('Insufficient storage space available')
      end

      it 'calculates space deficit when both values are provided' do
        error = described_class.new(
          nil,
          context: { available_space: 100, required_space: 300 }
        )
        expect(error.space_deficit).to eq(200)
      end
    end
  end

  describe Darkk::Storage::AccessDeniedError do
    describe '#initialize' do
      it 'creates error with path information' do
        error = described_class.new('/restricted/path', context: { user: 'test' })

        expect(error.message).to eq('Access denied to path: /restricted/path')
        expect(error.error_code).to eq('ACCESS_DENIED')
        expect(error.path).to eq('/restricted/path')
        expect(error.recovery_suggestions).to include('Check file/directory permissions')
      end

      it 'creates generic error when no path provided' do
        error = described_class.new
        expect(error.message).to eq('Access denied')
        expect(error.path).to be_nil
      end
    end
  end

  describe Darkk::Storage::BackendError do
    describe '#initialize' do
      it 'creates error with backend information' do
        original_error = StandardError.new('Original error')
        error = described_class.new('s3', original_error, context: { region: 'us-east-1' })

        expect(error.message).to eq("Backend 's3' error: Original error")
        expect(error.error_code).to eq('BACKEND_ERROR')
        expect(error.backend_name).to eq('s3')
        expect(error.backend_error_class).to eq('StandardError')
        expect(error.recovery_suggestions).to include('Check backend configuration')
      end

      it 'creates error without original error' do
        error = described_class.new('filesystem')
        expect(error.message).to eq("Backend 'filesystem' error")
        expect(error.backend_error_class).to be_nil
      end
    end
  end

  describe Darkk::Storage::ValidationError do
    describe '#initialize' do
      it 'creates error with validation context' do
        error = described_class.new(
          'content_format',
          'Invalid JSON structure',
          context: { file_type: 'json', size: 1024 }
        )

        expect(error.message).to eq('Content validation failed: content_format - Invalid JSON structure')
        expect(error.error_code).to eq('VALIDATION_ERROR')
        expect(error.validation_type).to eq('content_format')
        expect(error.validation_details).to eq('Invalid JSON structure')
        expect(error.recovery_suggestions).to include('Verify content format and structure')
      end

      it 'creates error without details' do
        error = described_class.new('size_check')
        expect(error.message).to eq('Content validation failed: size_check')
        expect(error.validation_details).to be_nil
      end
    end
  end

  describe Darkk::Storage::OperationTimeoutError do
    describe '#initialize' do
      it 'creates error with timeout information' do
        error = described_class.new(
          'upload_file',
          120,
          context: { file_size: 1000000 }
        )

        expect(error.message).to eq("Operation 'upload_file' timed out after 120 seconds")
        expect(error.error_code).to eq('OPERATION_TIMEOUT')
        expect(error.operation).to eq('upload_file')
        expect(error.timeout_seconds).to eq(120)
        expect(error.recovery_suggestions).to include('Increase operation timeout value')
      end
    end
  end

  describe Darkk::Storage::ConcurrencyError do
    describe '#initialize' do
      it 'creates error with resource information' do
        error = described_class.new('/tmp/file.lock', context: { process_id: 1234 })

        expect(error.message).to eq('Concurrency conflict accessing resource: /tmp/file.lock')
        expect(error.error_code).to eq('CONCURRENCY_ERROR')
        expect(error.resource).to eq('/tmp/file.lock')
        expect(error.recovery_suggestions).to include('Retry operation with exponential backoff')
      end
    end
  end

  describe Darkk::Storage::IntegrityError do
    describe '#initialize' do
      it 'creates error with integrity check information' do
        error = described_class.new(
          'checksum_verification',
          'File corruption detected',
          context: { file_path: '/data/file.txt' }
        )

        expect(error.message).to eq('Data integrity violation: checksum_verification - File corruption detected')
        expect(error.error_code).to eq('INTEGRITY_ERROR')
        expect(error.integrity_check).to eq('checksum_verification')
        expect(error.integrity_details).to eq('File corruption detected')
        expect(error.recovery_suggestions).to include('Verify source data integrity')
      end

      it 'creates error without details' do
        error = described_class.new('structure_check')
        expect(error.message).to eq('Data integrity violation: structure_check')
        expect(error.integrity_details).to be_nil
      end
    end
  end

  describe 'error logging integration' do
    it 'logs error handling when log_handling is called' do
      error = Darkk::Storage::StorageError.new('Test error')
      error.log_handling(handler: 'TestHandler', action: 'test_action')

      captured_stderr.rewind
      output = captured_stderr.read

      # Check for JSON log components
      expect(output).to include('Error handled')
      expect(output).to include('StorageError')
    end

    it 'logs error recovery when log_recovery is called' do
      error = Darkk::Storage::StorageError.new('Test error')
      error.log_recovery(strategy: 'retry_with_backoff')

      captured_stderr.rewind
      output = captured_stderr.read

      # Check for JSON log components
      expect(output).to include('Error recovery attempted')
      expect(output).to include('StorageError')
    end
  end
end