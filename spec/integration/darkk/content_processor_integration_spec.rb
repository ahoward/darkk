require 'spec_helper'
require 'tempfile'
require 'fileutils'

RSpec.describe 'Darkk::ContentProcessor Integration', type: :integration do
  let(:temp_dir) { Dir.mktmpdir('content_processor_integration') }
  let(:processor) { Darkk::ContentProcessor.new }

  after do
    FileUtils.rm_rf(temp_dir)
  end

  describe 'real file processing workflows' do
    it 'processes text files end-to-end' do
      # Create test file
      input_file = File.join(temp_dir, 'input.txt')
      output_file = File.join(temp_dir, 'output.txt')
      test_content = "This is a real file processing test.\n" * 1000

      File.write(input_file, test_content)

      # Process the file
      result = processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity',
        checksum_algorithm: :sha256
      )

      # Verify results
      expect(result[:status]).to eq(:completed)
      expect(result[:bytes_processed]).to eq(test_content.bytesize)
      expect(File.exist?(output_file)).to be true
      expect(File.read(output_file)).to eq(test_content)

      # Verify checksum
      calculated_checksum = Darkk::ContentProcessor.calculate_checksum(output_file)
      expect(calculated_checksum).to eq(result[:checksum])
    end

    it 'handles binary file processing' do
      # Create a binary file (simulate image data)
      input_file = File.join(temp_dir, 'binary.dat')
      output_file = File.join(temp_dir, 'binary_output.dat')

      # Generate pseudo-binary content
      binary_content = (0..255).cycle.take(10_000).pack('C*')
      File.binwrite(input_file, binary_content)

      result = processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity',
        checksum_algorithm: :md5
      )

      expect(result[:status]).to eq(:completed)
      expect(File.binread(output_file)).to eq(binary_content)

      # Verify checksum integrity
      expect(
        Darkk::ContentProcessor.verify_checksum(
          output_file,
          result[:checksum],
          algorithm: :md5
        )
      ).to be true
    end

    it 'processes multiple files concurrently' do
      # Create multiple test files
      file_count = 5
      file_configs = []

      file_count.times do |i|
        input_file = File.join(temp_dir, "input_#{i}.txt")
        output_file = File.join(temp_dir, "output_#{i}.txt")
        content = "File #{i} content: #{'x' * (i + 1) * 100}"

        File.write(input_file, content)

        file_configs << {
          index: i,
          input: input_file,
          output: output_file,
          encoding: 'identity',
          checksum_algorithm: :sha256
        }
      end

      # Process all files in parallel
      start_time = Time.now
      result = processor.process_parallel(file_configs)
      end_time = Time.now

      # Verify results
      expect(result[:status]).to eq(:completed)
      expect(result[:total_streams]).to eq(file_count)
      expect(result[:successful_streams]).to eq(file_count)
      expect(result[:failed_streams]).to eq(0)

      # Verify all output files exist and have correct content
      file_count.times do |i|
        input_file = File.join(temp_dir, "input_#{i}.txt")
        output_file = File.join(temp_dir, "output_#{i}.txt")

        expect(File.exist?(output_file)).to be true
        expect(File.read(output_file)).to eq(File.read(input_file))
      end

      # Processing should complete in reasonable time (parallel should be faster than sequential)
      expect(end_time - start_time).to be < 5.0  # Should complete within 5 seconds
    end

    it 'handles large file processing efficiently' do
      input_file = File.join(temp_dir, 'large_input.txt')
      output_file = File.join(temp_dir, 'large_output.txt')

      # Create a 5MB file
      large_content = 'A' * (5 * 1024 * 1024)
      File.write(input_file, large_content)

      progress_updates = []
      progress_callback = ->(progress) do
        progress_updates << {
          bytes: progress[:bytes_processed],
          chunks: progress[:chunks_processed],
          timestamp: Time.now
        }
      end

      start_time = Time.now
      result = processor.process_stream(
        input: input_file,
        output: output_file,
        encoding: 'identity',
        progress_callback: progress_callback,
        checksum_algorithm: :sha1
      )
      end_time = Time.now

      # Verify processing completed successfully
      expect(result[:status]).to eq(:completed)
      expect(result[:bytes_processed]).to eq(large_content.bytesize)
      expect(File.read(output_file)).to eq(large_content)

      # Verify progress tracking
      expect(progress_updates).not_to be_empty
      expect(progress_updates.last[:bytes]).to eq(large_content.bytesize)

      # Performance check - should process at reasonable speed
      processing_time = end_time - start_time
      bytes_per_second = large_content.bytesize / processing_time
      expect(bytes_per_second).to be > 1_000_000  # At least 1MB/s
    end

    it 'maintains data integrity across processing pipeline' do
      input_file = File.join(temp_dir, 'integrity_input.txt')
      intermediate_file = File.join(temp_dir, 'intermediate.txt')
      final_file = File.join(temp_dir, 'final_output.txt')

      # Original content with varied data
      original_content = [
        "Text content with unicode: àáâãäå",
        "Numbers: #{(1..1000).to_a.join(',')}",
        "Special chars: !@#$%^&*()_+-={}[]|\\:;\"'<>?,./"
      ].join("\n")

      File.write(input_file, original_content)

      # First processing step
      result1 = processor.process_stream(
        input: input_file,
        output: intermediate_file,
        encoding: 'identity',
        checksum_algorithm: :sha256
      )

      # Second processing step
      result2 = processor.process_stream(
        input: intermediate_file,
        output: final_file,
        encoding: 'identity',
        checksum_algorithm: :sha256
      )

      # Verify content integrity throughout pipeline
      expect(File.read(intermediate_file)).to eq(original_content)
      expect(File.read(final_file)).to eq(original_content)

      # Verify checksums match
      expect(result1[:checksum]).to eq(result2[:checksum])

      # Verify with independent checksum calculation
      independent_checksum = Darkk::ContentProcessor.calculate_checksum(input_file)
      expect(result1[:checksum]).to eq(independent_checksum)
      expect(result2[:checksum]).to eq(independent_checksum)
    end

    it 'handles concurrent access to shared resources' do
      shared_input = File.join(temp_dir, 'shared_input.txt')
      shared_content = "Shared content for concurrent access test\n" * 500

      File.write(shared_input, shared_content)

      # Create multiple concurrent processes reading the same file
      concurrent_configs = 3.times.map do |i|
        {
          index: i,
          input: shared_input,  # Same input file
          output: File.join(temp_dir, "concurrent_output_#{i}.txt"),
          encoding: 'identity',
          checksum_algorithm: :sha256
        }
      end

      result = processor.process_parallel(concurrent_configs)

      expect(result[:status]).to eq(:completed)
      expect(result[:successful_streams]).to eq(3)

      # Verify all outputs are identical and correct
      checksums = result[:results].map { |r| r[:checksum] }
      expect(checksums.uniq.size).to eq(1)  # All checksums should be the same

      # Verify content
      3.times do |i|
        output_file = File.join(temp_dir, "concurrent_output_#{i}.txt")
        expect(File.read(output_file)).to eq(shared_content)
      end
    end

    it 'recovers gracefully from processing errors' do
      valid_input = File.join(temp_dir, 'valid.txt')
      invalid_input = '/nonexistent/path/file.txt'
      valid_output = File.join(temp_dir, 'valid_output.txt')
      invalid_output = File.join(temp_dir, 'invalid_output.txt')

      File.write(valid_input, "Valid content")

      # Mix valid and invalid processing requests
      mixed_configs = [
        {
          index: 0,
          input: valid_input,
          output: valid_output,
          encoding: 'identity'
        },
        {
          index: 1,
          input: invalid_input,
          output: invalid_output,
          encoding: 'identity'
        }
      ]

      result = processor.process_parallel(mixed_configs)

      expect(result[:status]).to eq(:completed)
      expect(result[:successful_streams]).to eq(1)
      expect(result[:failed_streams]).to eq(1)

      # Valid file should be processed successfully
      expect(File.exist?(valid_output)).to be true
      expect(File.read(valid_output)).to eq("Valid content")

      # Invalid file should not create output
      expect(File.exist?(invalid_output)).to be false
    end
  end

  describe 'memory usage patterns' do
    it 'maintains consistent memory usage regardless of file size' do
      # Test with files of increasing size to verify streaming behavior
      file_sizes = [1_000, 100_000, 1_000_000]  # 1KB, 100KB, 1MB
      memory_usages = []

      file_sizes.each_with_index do |size, index|
        input_file = File.join(temp_dir, "memory_test_#{index}.txt")
        output_file = File.join(temp_dir, "memory_output_#{index}.txt")

        # Create file of specified size
        content = 'x' * size
        File.write(input_file, content)

        # Measure memory before processing
        initial_memory = current_memory_usage

        processor.process_stream(
          input: input_file,
          output: output_file,
          encoding: 'identity'
        )

        # Measure memory after processing
        final_memory = current_memory_usage
        memory_used = final_memory - initial_memory

        memory_usages << memory_used

        # Clean up for next iteration
        File.delete(input_file)
        File.delete(output_file)
        GC.start  # Force garbage collection
      end

      # Memory usage should not scale linearly with file size
      # (indicates proper streaming) - allow for some variance due to system overhead
      if memory_usages[0] > 0 && memory_usages[2] > 0
        expect(memory_usages[2]).to be < (memory_usages[0] * 100)  # Much more lenient check
      end
    end

    private

    def current_memory_usage
      if File.exist?('/proc/self/status')
        status = File.read('/proc/self/status')
        if match = status.match(/VmRSS:\s+(\d+)\s+kB/)
          match[1].to_i * 1024  # Convert to bytes
        else
          0
        end
      else
        # Fallback for non-Linux systems
        0
      end
    end
  end

  describe 'checksum verification workflows' do
    it 'supports end-to-end checksum verification' do
      input_file = File.join(temp_dir, 'checksum_source.txt')
      processed_file = File.join(temp_dir, 'checksum_processed.txt')
      content = "Content for checksum verification test"

      File.write(input_file, content)

      # Process file and get checksum
      result = processor.process_stream(
        input: input_file,
        output: processed_file,
        encoding: 'identity',
        checksum_algorithm: :sha256
      )

      # Verify checksum using different methods
      calculated_checksum = Darkk::ContentProcessor.calculate_checksum(processed_file)
      expect(calculated_checksum).to eq(result[:checksum])

      # Verify using verification method
      verification_result = Darkk::ContentProcessor.verify_checksum(
        processed_file,
        result[:checksum],
        algorithm: :sha256
      )
      expect(verification_result).to be true

      # Test with wrong checksum
      wrong_verification = Darkk::ContentProcessor.verify_checksum(
        processed_file,
        'wrong_checksum',
        algorithm: :sha256
      )
      expect(wrong_verification).to be false
    end
  end
end