require 'spec_helper'
require 'json'
require 'stringio'
require_relative '../../lib/darkk/logger'

RSpec.describe Darkk::Logger do
  let(:original_stderr) { $stderr }
  let(:captured_stderr) { StringIO.new }

  before do
    $stderr = captured_stderr
  end

  after do
    $stderr = original_stderr
  end

  describe '#initialize' do
    it 'initializes with default settings' do
      logger = described_class.new
      expect(logger.level).to eq(:info)
      expect(logger.context).to eq({})
    end

    it 'initializes with custom level and context' do
      logger = described_class.new(level: :debug, context: { component: 'test' })
      expect(logger.level).to eq(:debug)
      expect(logger.context).to eq({ component: 'test' })
    end
  end

  describe '#log' do
    let(:logger) { described_class.new(level: :debug) }

    it 'outputs JSONL format to stderr' do
      logger.info('Test message', data: { key: 'value' })

      captured_stderr.rewind
      output = captured_stderr.read

      expect(output).not_to be_empty
      json_line = JSON.parse(output.strip)

      expect(json_line['level']).to eq('INFO')
      expect(json_line['message']).to eq('Test message')
      expect(json_line['data']['key']).to eq('value')
      expect(json_line['timestamp']).to match(/\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z/)
    end

    it 'respects log level filtering' do
      logger = described_class.new(level: :warn)

      logger.debug('Debug message')
      logger.info('Info message')
      logger.warn('Warning message')

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      expect(lines.length).to eq(1)
      json_line = JSON.parse(lines.first)
      expect(json_line['level']).to eq('WARN')
      expect(json_line['message']).to eq('Warning message')
    end
  end

  describe '#error' do
    let(:logger) { described_class.new(level: :debug) }

    it 'includes exception information when provided' do
      begin
        raise StandardError, 'Test error'
      rescue => e
        logger.error('Error occurred', exception: e)
      end

      captured_stderr.rewind
      output = captured_stderr.read
      json_line = JSON.parse(output.strip)

      expect(json_line['data']['exception']['class']).to eq('StandardError')
      expect(json_line['data']['exception']['message']).to eq('Test error')
      expect(json_line['data']['exception']['backtrace']).to be_an(Array)
    end
  end

  describe '#operation_start and #operation_complete' do
    let(:logger) { described_class.new(level: :debug) }

    it 'logs operation lifecycle' do
      operation_id = logger.operation_start('test_operation', data: { param: 'value' })

      expect(operation_id).to match(/\d+\.\d+-\d+/)

      logger.operation_complete('test_operation', operation_id: operation_id, duration: 100.5)

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      expect(lines.length).to eq(2)

      start_log = JSON.parse(lines[0])
      expect(start_log['message']).to eq('Operation started: test_operation')
      expect(start_log['data']['operation_status']).to eq('started')
      expect(start_log['data']['operation_id']).to eq(operation_id)

      complete_log = JSON.parse(lines[1])
      expect(complete_log['message']).to eq('Operation completed: test_operation')
      expect(complete_log['data']['operation_status']).to eq('completed')
      expect(complete_log['data']['duration_ms']).to eq(100.5)
    end
  end

  describe '#operation_failed' do
    let(:logger) { described_class.new(level: :debug) }

    it 'logs operation failure with exception' do
      operation_id = logger.operation_start('failing_operation')

      begin
        raise StandardError, 'Operation failed'
      rescue => e
        logger.operation_failed('failing_operation', operation_id: operation_id, exception: e)
      end

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      failure_log = JSON.parse(lines[1])
      expect(failure_log['message']).to eq('Operation failed: failing_operation')
      expect(failure_log['data']['operation_status']).to eq('failed')
      expect(failure_log['data']['exception']['class']).to eq('StandardError')
    end
  end

  describe '#with_context' do
    let(:logger) { described_class.new(context: { base: 'context' }) }

    it 'creates child logger with merged context' do
      child_logger = logger.with_context(additional: 'context')

      expect(child_logger.context).to eq({ base: 'context', additional: 'context' })
      expect(logger.context).to eq({ base: 'context' })
    end
  end

  describe '.configure' do
    it 'sets global logger configuration' do
      described_class.configure(level: :warn, context: { app: 'test' })

      logger = described_class.instance
      expect(logger.level).to eq(:warn)
      expect(logger.context).to eq({ app: 'test' })
    end
  end

  describe 'class methods delegation' do
    it 'delegates logging methods to global instance' do
      described_class.configure(level: :debug)
      described_class.info('Global message')

      captured_stderr.rewind
      output = captured_stderr.read
      json_line = JSON.parse(output.strip)

      expect(json_line['message']).to eq('Global message')
      expect(json_line['level']).to eq('INFO')
    end
  end

  describe 'thread safety' do
    let(:logger) { described_class.new(level: :debug) }

    it 'handles concurrent logging safely' do
      threads = []

      10.times do |i|
        threads << Thread.new do
          logger.info("Thread message #{i}", data: { thread_id: i })
        end
      end

      threads.each(&:join)

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      expect(lines.length).to eq(10)
      lines.each_with_index do |line, i|
        json_line = JSON.parse(line)
        expect(json_line['message']).to match(/Thread message \d+/)
      end
    end
  end

  describe 'error handling' do
    let(:logger) { described_class.new(level: :debug) }

    it 'handles JSON serialization errors gracefully' do
      # Create an object that can't be serialized to JSON
      problematic_data = { circular: nil }
      problematic_data[:circular] = problematic_data

      # This should not raise an error
      expect { logger.info('Test', data: problematic_data) }.not_to raise_error

      captured_stderr.rewind
      output = captured_stderr.read

      # Should contain fallback error message
      expect(output).to include('LOGGER_ERROR')
      expect(output).to include('ORIGINAL_MESSAGE: Test')
    end
  end
end