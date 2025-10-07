require 'spec_helper'
require 'stringio'
require 'json'
require_relative '../../lib/darkk/debug_mode'

RSpec.describe Darkk::DebugMode do
  let(:original_stderr) { $stderr }
  let(:captured_stderr) { StringIO.new }

  before do
    $stderr = captured_stderr
    described_class.disable!
  end

  after do
    $stderr = original_stderr
    described_class.disable!
  end

  describe '.configure' do
    it 'configures debug mode settings' do
      described_class.configure(
        enabled: true,
        level: :debug,
        output_format: :jsonl,
        filters: ['test_filter']
      )

      expect(described_class.enabled?).to be(true)
      expect(described_class.level).to eq(:debug)
      expect(described_class.output_format).to eq(:jsonl)
      expect(described_class.filters).to eq(['test_filter'])
    end
  end

  describe '.enable!' do
    it 'enables debug mode with default settings' do
      described_class.enable!

      expect(described_class.enabled?).to be(true)

      captured_stderr.rewind
      output = captured_stderr.read
      json_line = JSON.parse(output.strip)

      expect(json_line['message']).to eq('Debug mode enabled')
      expect(json_line['data']['level']).to eq('debug')
    end

    it 'enables debug mode with custom settings' do
      described_class.enable!(level: :warn, format: :text, filters: ['custom'])

      expect(described_class.enabled?).to be(true)
      expect(described_class.level).to eq(:warn)
      expect(described_class.output_format).to eq(:text)
      expect(described_class.filters).to eq(['custom'])
    end
  end

  describe '.disable!' do
    it 'disables debug mode' do
      described_class.enable!
      described_class.disable!

      expect(described_class.enabled?).to be(false)
    end

    it 'logs disable message when debug was enabled' do
      described_class.enable!
      captured_stderr.rewind
      captured_stderr.truncate(0)

      described_class.disable!

      captured_stderr.rewind
      output = captured_stderr.read
      json_line = JSON.parse(output.strip)

      expect(json_line['message']).to eq('Debug mode disabled')
    end
  end

  describe '.debug' do
    it 'logs debug message when enabled' do
      described_class.enable!

      described_class.debug('Test debug message', data: { key: 'value' })

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      # Find the debug message (not the enable message)
      debug_line = lines.find { |line| JSON.parse(line)['message'] == 'Test debug message' }
      expect(debug_line).not_to be_nil

      json_line = JSON.parse(debug_line)
      expect(json_line['level']).to eq('DEBUG')
      expect(json_line['data']['key']).to eq('value')
    end

    it 'does not log when disabled' do
      described_class.disable!

      described_class.debug('Should not appear')

      captured_stderr.rewind
      output = captured_stderr.read
      expect(output).to be_empty
    end
  end

  describe '.verbose' do
    it 'logs verbose message when enabled' do
      described_class.enable!

      described_class.verbose('Verbose operation', data: { operation: 'test' })

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      verbose_line = lines.find { |line| JSON.parse(line)['message'] == 'Verbose operation' }
      expect(verbose_line).not_to be_nil

      json_line = JSON.parse(verbose_line)
      expect(json_line['level']).to eq('INFO')
      expect(json_line['data']['verbose']).to be(true)
      expect(json_line['data']['operation']).to eq('test')
    end
  end

  describe '.perf' do
    it 'logs performance metrics when enabled' do
      described_class.enable!

      described_class.perf('database_query', 125.5, data: { rows: 100 })

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      perf_line = lines.find { |line| JSON.parse(line)['message'] == 'Performance: database_query' }
      expect(perf_line).not_to be_nil

      json_line = JSON.parse(perf_line)
      expect(json_line['data']['duration_ms']).to eq(125.5)
      expect(json_line['data']['performance_metric']).to be(true)
      expect(json_line['data']['rows']).to eq(100)
    end
  end

  describe '.memory' do
    it 'logs memory usage when enabled' do
      described_class.enable!

      described_class.memory('after_allocation', data: { allocations: 50 })

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      memory_line = lines.find { |line| JSON.parse(line)['message'] == 'Memory usage: after_allocation' }
      expect(memory_line).not_to be_nil

      json_line = JSON.parse(memory_line)
      expect(json_line['data']['memory_metric']).to be(true)
      expect(json_line['data']['allocations']).to eq(50)
      expect(json_line['data']['memory']).to be_a(Hash)
    end
  end

  describe '.error_context' do
    it 'logs detailed error context when enabled' do
      described_class.enable!

      begin
        raise StandardError, 'Test error'
      rescue => e
        described_class.error_context(e, operation: 'test_operation', data: { context: 'test' })
      end

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      error_line = lines.find { |line| JSON.parse(line)['message'] == 'Error context: test_operation' }
      expect(error_line).not_to be_nil

      json_line = JSON.parse(error_line)
      expect(json_line['level']).to eq('ERROR')
      expect(json_line['data']['error_class']).to eq('StandardError')
      expect(json_line['data']['error_message']).to eq('Test error')
      expect(json_line['data']['operation']).to eq('test_operation')
      expect(json_line['data']['backtrace_context']).to be_a(Hash)
      expect(json_line['data']['environment_context']).to be_a(Hash)
    end
  end

  describe '.profile' do
    it 'profiles code execution when enabled' do
      described_class.enable!

      result = described_class.profile('test_operation', data: { param: 'value' }) do
        sleep(0.01)  # Small delay to ensure measurable duration
        'operation_result'
      end

      expect(result).to eq('operation_result')

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      start_line = lines.find { |line| JSON.parse(line)['message'] == 'Operation started: test_operation' }
      complete_line = lines.find { |line| JSON.parse(line)['message'] == 'Operation completed: test_operation' }

      expect(start_line).not_to be_nil
      expect(complete_line).not_to be_nil

      start_json = JSON.parse(start_line)
      complete_json = JSON.parse(complete_line)

      expect(start_json['data']['profiling']).to be(true)
      expect(complete_json['data']['profiling']).to be(true)
      expect(complete_json['data']['duration_ms']).to be > 0
    end

    it 'profiles code execution with error when enabled' do
      described_class.enable!

      expect {
        described_class.profile('failing_operation') do
          raise StandardError, 'Operation failed'
        end
      }.to raise_error(StandardError, 'Operation failed')

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      failed_line = lines.find { |line| JSON.parse(line)['message'] == 'Operation failed: failing_operation' }
      expect(failed_line).not_to be_nil

      json_line = JSON.parse(failed_line)
      expect(json_line['data']['profiling']).to be(true)
      expect(json_line['data']['duration_ms']).to be > 0
    end

    it 'returns result without profiling when disabled' do
      described_class.disable!

      result = described_class.profile('test_operation') do
        'operation_result'
      end

      expect(result).to eq('operation_result')

      captured_stderr.rewind
      output = captured_stderr.read
      expect(output).to be_empty
    end
  end

  describe '.dump_state' do
    it 'dumps current state when enabled' do
      described_class.enable!

      state = described_class.dump_state('test_context', include_system: true, include_memory: true)

      expect(state[:context]).to eq('test_context')
      expect(state[:process_id]).to eq(Process.pid)
      expect(state[:thread_id]).to be_a(Integer)
      expect(state[:system]).to be_a(Hash)
      expect(state[:memory]).to be_a(Hash)

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      dump_line = lines.find { |line| JSON.parse(line)['message'] == 'State dump: test_context' }
      expect(dump_line).not_to be_nil
    end
  end

  describe 'instance methods' do
    let(:debug_instance) { described_class.new(component: 'test_component', context: { key: 'value' }) }

    before do
      described_class.enable!
    end

    describe '#debug' do
      it 'logs with instance context' do
        debug_instance.debug('Instance message', data: { extra: 'data' })

        captured_stderr.rewind
        output = captured_stderr.read
        lines = output.strip.split("\n")

        debug_line = lines.find { |line| JSON.parse(line)['message'] == 'Instance message' }
        expect(debug_line).not_to be_nil

        json_line = JSON.parse(debug_line)
        expect(json_line['component']).to eq('test_component')
        expect(json_line['data']['key']).to eq('value')
        expect(json_line['data']['extra']).to eq('data')
      end
    end

    describe '#with_debug_context' do
      it 'creates new instance with merged context' do
        new_instance = debug_instance.with_debug_context(additional: 'context')

        expect(new_instance.context).to eq({ key: 'value', additional: 'context' })
        expect(new_instance.component).to eq('test_component')
        expect(debug_instance.context).to eq({ key: 'value' })
      end
    end
  end

  describe 'error handling' do
    it 'handles memory collection errors gracefully' do
      described_class.enable!

      # Mock ObjectSpace to raise an error
      allow(ObjectSpace).to receive(:count_objects).and_raise(StandardError, 'Memory error')

      expect { described_class.memory('test_context') }.not_to raise_error

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      memory_line = lines.find { |line| JSON.parse(line)['message'] == 'Memory usage: test_context' }
      expect(memory_line).not_to be_nil

      json_line = JSON.parse(memory_line)
      expect(json_line['data']['memory']['error']).to eq('Unable to collect memory info')
    end

    it 'handles system info collection errors gracefully' do
      described_class.enable!

      # Stub the collect_system_info method to return an error
      allow(described_class).to receive(:collect_system_info).and_return({ error: 'Unable to collect system info' })

      expect { described_class.system_state('test_context') }.not_to raise_error

      captured_stderr.rewind
      output = captured_stderr.read
      lines = output.strip.split("\n")

      system_line = lines.find { |line| JSON.parse(line)['message'] == 'System state: test_context' }
      expect(system_line).not_to be_nil

      json_line = JSON.parse(system_line)
      expect(json_line['data']['system']['error']).to eq('Unable to collect system info')
    end
  end
end