require 'spec_helper'
require 'tempfile'
require 'stringio'
require 'digest'
require 'zlib'

RSpec.describe Darkk::ContentProcessor do
  let(:processor) { described_class.new }
  let(:test_content) { "Hello, World! This is test content for streaming." }
  let(:large_content) { "A" * 1_000_000 }  # 1MB of data

  describe '.new' do
    it 'initializes with default configuration' do
      processor = described_class.new
      expect(processor).to be_a(described_class)
    end

    it 'accepts custom chunk and buffer sizes' do
      custom_processor = described_class.new(
        chunk_size: 1024,
        buffer_size: 2048,
        parallel_workers: 2
      )
      expect(custom_processor).to be_a(described_class)
    end
  end

  describe '#process_stream' do
    let(:input_file) { Tempfile.new('input') }
    let(:output_file) { Tempfile.new('output') }

    before do
      input_file.write(test_content)
      input_file.rewind
    end

    after do
      input_file.close
      output_file.close
    end

    it 'processes content with identity encoding' do
      result = processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity',
        checksum_algorithm: :sha256
      )

      expect(result[:status]).to eq(:completed)
      expect(result[:bytes_processed]).to eq(test_content.bytesize)
      expect(result[:chunks_processed]).to be > 0
      expect(result[:checksum]).to be_a(String)
      expect(result[:encoding]).to eq('identity')

      output_file.rewind
      processed_content = output_file.read
      expect(processed_content).to eq(test_content)
    end

    it 'calculates correct SHA256 checksum' do
      expected_checksum = Digest::SHA256.hexdigest(test_content)

      result = processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity',
        checksum_algorithm: :sha256
      )

      expect(result[:checksum]).to eq(expected_checksum)
    end

    it 'supports different checksum algorithms' do
      %i[md5 sha1 sha256 sha512].each do |algorithm|
        input_file.rewind
        output_file.rewind
        output_file.truncate(0)

        result = processor.process_stream(
          input: input_file,
          output: output_file,
          encoding: 'identity',
          checksum_algorithm: algorithm
        )

        expect(result[:checksum]).to be_a(String)
        expect(result[:checksum].length).to be > 0
      end
    end

    it 'works with file paths as strings' do
      input_path = input_file.path
      output_path = output_file.path

      result = processor.process_stream(
        input: input_path,
        output: output_path,
        encoding: 'identity'
      )

      expect(result[:status]).to eq(:completed)

      processed_content = File.read(output_path)
      expect(processed_content).to eq(test_content)
    end

    it 'calls progress callback during processing' do
      progress_calls = []
      progress_callback = ->(progress) { progress_calls << progress.dup }

      processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity',
        progress_callback: progress_callback
      )

      expect(progress_calls).not_to be_empty
      expect(progress_calls.last[:status]).to eq(:processing)
      expect(progress_calls.last[:bytes_processed]).to eq(test_content.bytesize)
    end

    it 'handles large files efficiently' do
      large_input = Tempfile.new('large_input')
      large_output = Tempfile.new('large_output')

      begin
        large_input.write(large_content)
        large_input.rewind

        result = processor.process_stream(
          input: large_input,
          output: large_output,
          encoding: 'identity'
        )

        expect(result[:status]).to eq(:completed)
        expect(result[:bytes_processed]).to eq(large_content.bytesize)

        large_output.rewind
        processed_content = large_output.read
        expect(processed_content).to eq(large_content)
      ensure
        large_input.close
        large_output.close
      end
    end

    it 'raises error for unsupported encoding' do
      expect {
        processor.process_stream(
          input: input_file,
          output: output_file,
          encoding: 'unsupported'
        )
      }.to raise_error(Darkk::ContentProcessor::UnsupportedEncodingError)
    end

    it 'handles IO errors gracefully' do
      bad_input = StringIO.new
      bad_input.close

      expect {
        processor.process_stream(
          input: bad_input,
          output: output_file,
          encoding: 'identity'
        )
      }.to raise_error(Darkk::ContentProcessor::ProcessingError)
    end
  end

  describe '.process_stream (class method)' do
    it 'delegates to instance method' do
      input_file = Tempfile.new('input')
      output_file = Tempfile.new('output')

      begin
        input_file.write(test_content)
        input_file.rewind

        result = described_class.process_stream(
          input: input_file,
          output: output_file,
          encoding: 'identity'
        )

        expect(result[:status]).to eq(:completed)
      ensure
        input_file.close
        output_file.close
      end
    end
  end

  describe '#process_parallel' do
    let(:stream_configs) do
      3.times.map do |i|
        input_file = Tempfile.new("input_#{i}")
        output_file = Tempfile.new("output_#{i}")
        input_file.write("Content #{i}: #{test_content}")
        input_file.rewind

        {
          index: i,
          input: input_file,
          output: output_file,
          encoding: 'identity',
          checksum_algorithm: :sha256
        }
      end
    end

    after do
      stream_configs.each do |config|
        config[:input].close
        config[:output].close
      end
    end

    it 'processes multiple streams in parallel' do
      result = processor.process_parallel(stream_configs)

      expect(result[:status]).to eq(:completed)
      expect(result[:total_streams]).to eq(3)
      expect(result[:successful_streams]).to eq(3)
      expect(result[:failed_streams]).to eq(0)
      expect(result[:results]).to have_attributes(size: 3)

      result[:results].each do |stream_result|
        expect(stream_result[:status]).to eq(:completed)
        expect(stream_result[:checksum]).to be_a(String)
      end
    end

    it 'calls global progress callback' do
      progress_calls = []
      progress_callback = ->(progress) { progress_calls << progress }

      processor.process_parallel(stream_configs, progress_callback: progress_callback)

      expect(progress_calls).not_to be_empty
      expect(progress_calls.any? { |call| call[:total_streams] == 3 }).to be true
    end
  end

  describe '.process_parallel (class method)' do
    it 'delegates to instance method' do
      stream_configs = [
        {
          input: StringIO.new(test_content),
          output: StringIO.new,
          encoding: 'identity'
        }
      ]

      result = described_class.process_parallel(stream_configs)

      expect(result[:status]).to eq(:completed)
      expect(result[:total_streams]).to eq(1)
    end
  end

  describe '#calculate_checksum' do
    let(:test_file) { Tempfile.new('checksum_test') }

    before do
      test_file.write(test_content)
      test_file.close
    end

    after do
      test_file.unlink
    end

    it 'calculates correct checksum for file' do
      expected_checksum = Digest::SHA256.hexdigest(test_content)
      actual_checksum = processor.calculate_checksum(test_file.path)

      expect(actual_checksum).to eq(expected_checksum)
    end

    it 'supports different algorithms' do
      %i[md5 sha1 sha256 sha512].each do |algorithm|
        checksum = processor.calculate_checksum(test_file.path, algorithm: algorithm)
        expect(checksum).to be_a(String)
        expect(checksum.length).to be > 0
      end
    end
  end

  describe '.calculate_checksum (class method)' do
    it 'delegates to instance method' do
      test_file = Tempfile.new('checksum_test')
      test_file.write(test_content)
      test_file.close

      begin
        checksum = described_class.calculate_checksum(test_file.path)
        expect(checksum).to be_a(String)
      ensure
        test_file.unlink
      end
    end
  end

  describe '#verify_checksum' do
    let(:test_file) { Tempfile.new('verify_test') }
    let(:correct_checksum) { Digest::SHA256.hexdigest(test_content) }

    before do
      test_file.write(test_content)
      test_file.close
    end

    after do
      test_file.unlink
    end

    it 'returns true for correct checksum' do
      result = processor.verify_checksum(test_file.path, correct_checksum)
      expect(result).to be true
    end

    it 'returns false for incorrect checksum' do
      wrong_checksum = Digest::SHA256.hexdigest("wrong content")
      result = processor.verify_checksum(test_file.path, wrong_checksum)
      expect(result).to be false
    end

    it 'is case insensitive' do
      uppercase_checksum = correct_checksum.upcase
      result = processor.verify_checksum(test_file.path, uppercase_checksum)
      expect(result).to be true
    end
  end

  describe '.verify_checksum (class method)' do
    it 'delegates to instance method' do
      test_file = Tempfile.new('verify_test')
      test_file.write(test_content)
      test_file.close

      begin
        checksum = Digest::SHA256.hexdigest(test_content)
        result = described_class.verify_checksum(test_file.path, checksum)
        expect(result).to be true
      ensure
        test_file.unlink
      end
    end
  end

  describe 'memory efficiency' do
    it 'processes large files without excessive memory usage' do
      # This test verifies that we don't load entire files into memory
      large_file = Tempfile.new('large_memory_test')
      output_file = Tempfile.new('large_output')

      begin
        # Write 10MB of data in chunks to avoid memory issues in test setup
        10_000.times { large_file.write("A" * 1000) }
        large_file.rewind

        initial_memory = memory_usage

        processor.process_stream(
          input: large_file,
          output: output_file,
          encoding: 'identity'
        )

        final_memory = memory_usage
        memory_increase = final_memory - initial_memory

        # Memory increase should be minimal (less than 10MB for processing 10MB file)
        expect(memory_increase).to be < 10_000_000
      ensure
        large_file.close
        output_file.close
      end
    end

    private

    def memory_usage
      # Simple memory usage check using /proc/self/status
      if File.exist?('/proc/self/status')
        status = File.read('/proc/self/status')
        if match = status.match(/VmRSS:\s+(\d+)\s+kB/)
          match[1].to_i * 1024  # Convert to bytes
        else
          0
        end
      else
        0  # Skip on systems without /proc
      end
    end
  end

  describe 'error handling' do
    it 'includes error details in result when processing fails' do
      bad_input = "/nonexistent/file/path"
      output_file = Tempfile.new('error_output')

      begin
        expect {
          processor.process_stream(
            input: bad_input,
            output: output_file,
            encoding: 'identity'
          )
        }.to raise_error(Darkk::ContentProcessor::ProcessingError)
      ensure
        output_file.close
      end
    end

    it 'validates encoding before processing' do
      input_file = StringIO.new(test_content)
      output_file = StringIO.new

      expect {
        processor.process_stream(
          input: input_file,
          output: output_file,
          encoding: 'invalid'
        )
      }.to raise_error(Darkk::ContentProcessor::UnsupportedEncodingError)
    end

    it 'handles invalid checksum algorithms' do
      expect {
        processor.calculate_checksum('nonexistent', algorithm: :invalid)
      }.to raise_error(ArgumentError)
    end
  end

  describe 'encoding support' do
    let(:input_file) { Tempfile.new('encoding_input') }
    let(:output_file) { Tempfile.new('encoding_output') }

    before do
      input_file.write(test_content)
      input_file.rewind
    end

    after do
      input_file.close
      output_file.close
    end

    it 'supports identity encoding (passthrough)' do
      result = processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity'
      )

      expect(result[:status]).to eq(:completed)

      output_file.rewind
      processed_content = output_file.read
      expect(processed_content).to eq(test_content)
    end

    it 'lists supported encodings' do
      expect(described_class::SUPPORTED_ENCODINGS).to include('identity', 'gzip', 'deflate')
    end

    it 'raises error for unsupported encodings' do
      expect {
        processor.process_stream(
          input: input_file,
          output: output_file,
          encoding: 'brotli'
        )
      }.to raise_error(Darkk::ContentProcessor::UnsupportedEncodingError)
    end
  end
end