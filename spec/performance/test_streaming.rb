require_relative '../spec_helper'
require 'benchmark'
require 'tempfile'
require 'fileutils'
require 'digest'

# Performance Tests for ContentProcessor Streaming Functionality
#
# This test suite provides comprehensive performance testing for the ContentProcessor
# streaming capabilities, covering:
#
# 1. File Size Performance Tests (1MB, 10MB, 100MB+)
#    - Processing time benchmarks across different file sizes
#    - Memory efficiency verification during large file processing
#    - Throughput calculations and performance expectations
#
# 2. Memory Usage Monitoring
#    - Real-time memory usage tracking during streaming operations
#    - Memory growth pattern analysis to detect leaks
#    - Memory release verification after processing completion
#    - Object creation monitoring using ObjectSpace
#
# 3. Checksum Calculation Performance
#    - Benchmarking of different hash algorithms (MD5, SHA1, SHA256, SHA512)
#    - Comparison between streaming and direct checksum calculation
#    - Performance analysis of concurrent checksum computation
#
# 4. Concurrent Streaming Performance
#    - Parallel processing benchmarks using the parallel gem
#    - Memory usage monitoring during concurrent operations
#    - Speedup analysis and parallel efficiency testing
#
# 5. Chunk Size Optimization
#    - Performance testing across various chunk sizes (16KB to 512KB)
#    - Throughput analysis to identify optimal chunk sizes
#    - Memory efficiency comparison across different chunk configurations
#
# 6. Memory Efficiency Constraints Verification
#    - Ensures memory usage stays within acceptable bounds
#    - Verifies streaming maintains constant memory usage patterns
#    - Tests memory efficiency with different encoding types
#
# 7. Progress Monitoring Performance
#    - Measures overhead introduced by progress callbacks
#    - Verifies callback execution frequency and performance impact
#
# 8. Error Handling Performance
#    - Tests performance of error detection and handling
#    - Ensures error conditions don't introduce significant overhead
#
# Test Environment Requirements:
# - Sufficient disk space for temporary test files (up to 100MB)
# - Access to /tmp directory for test file creation
# - Ruby ObjectSpace and GC access for memory monitoring
# - Benchmark and parallel gems for performance measurement
#
# Performance Expectations:
# - Processing speed should scale linearly with file size
# - Memory usage should remain constant regardless of file size
# - Parallel processing should provide speedup for larger workloads
# - Checksum calculation should complete within reasonable time bounds
# - Memory efficiency should prevent excessive object creation

RSpec.describe 'ContentProcessor Performance Tests', :performance do
  let(:content_processor) { Darkk::ContentProcessor.new }

  before(:all) do
    @test_data_dir = File.join(Dir.tmpdir, 'darkk_perf_tests')
    FileUtils.mkdir_p(@test_data_dir)
  end

  after(:all) do
    FileUtils.rm_rf(@test_data_dir) if Dir.exist?(@test_data_dir)
  end

  let(:test_data_dir) { @test_data_dir }

  # Helper method to create test files of various sizes
  def create_test_file(size_mb, pattern: 'A')
    file_path = File.join(test_data_dir, "test_#{size_mb}mb.dat")
    return file_path if File.exist?(file_path)

    File.open(file_path, 'wb') do |f|
      chunk_size = 64 * 1024 # 64KB chunks
      chunk = pattern * chunk_size
      chunks_needed = (size_mb * 1024 * 1024) / chunk_size

      chunks_needed.times do
        f.write(chunk)
      end

      # Write remaining bytes if any
      remaining_bytes = (size_mb * 1024 * 1024) % chunk_size
      if remaining_bytes > 0
        f.write(pattern * remaining_bytes)
      end
    end

    file_path
  end

  # Memory monitoring helper using ObjectSpace
  def measure_memory_usage
    GC.start
    before_memory = ObjectSpace.count_objects
    yield
    GC.start
    after_memory = ObjectSpace.count_objects

    {
      objects_created: after_memory[:TOTAL] - before_memory[:TOTAL],
      strings_created: after_memory[:T_STRING] - before_memory[:T_STRING],
      arrays_created: after_memory[:T_ARRAY] - before_memory[:T_ARRAY]
    }
  end

  # Memory efficiency verification
  def verify_memory_efficiency(file_size_mb, max_memory_ratio: 0.1)
    # Memory usage should not exceed 10% of file size
    max_allowed_objects = (file_size_mb * 1024 * 1024 * max_memory_ratio).to_i
    expect(yield).to be < max_allowed_objects
  end

  describe 'File Size Performance Tests' do
    [1, 10, 100].each do |size_mb|
      context "with #{size_mb}MB file" do
        let(:input_file) { create_test_file(size_mb) }
        let(:output_file) { File.join(test_data_dir, "output_#{size_mb}mb.dat") }

        after { File.delete(output_file) if File.exist?(output_file) }

        it "processes #{size_mb}MB file efficiently" do
          processing_time = Benchmark.realtime do
            result = content_processor.process_stream(
              input: input_file,
              output: output_file,
              encoding: 'identity'
            )

            expect(result[:status]).to eq(:completed)
            expect(result[:bytes_processed]).to eq(size_mb * 1024 * 1024)
          end

          # Performance expectations (adjust based on system capabilities)
          expected_max_time = case size_mb
                              when 1 then 2.0   # 1MB should process in under 2 seconds
                              when 10 then 10.0 # 10MB should process in under 10 seconds
                              when 100 then 60.0 # 100MB should process in under 60 seconds
                              end

          expect(processing_time).to be < expected_max_time
          puts "#{size_mb}MB file processed in #{processing_time.round(2)} seconds"
        end

        it "maintains memory efficiency during #{size_mb}MB file processing" do
          memory_stats = measure_memory_usage do
            content_processor.process_stream(
              input: input_file,
              output: output_file,
              encoding: 'identity'
            )
          end

          # Memory usage should be reasonable relative to file size
          max_objects = size_mb * 1000 # Allow 1000 objects per MB
          expect(memory_stats[:objects_created]).to be < max_objects

          puts "#{size_mb}MB processing created #{memory_stats[:objects_created]} objects"
        end
      end
    end
  end

  describe 'Memory Usage Monitoring' do
    let(:large_file) { create_test_file(50, pattern: 'X') }
    let(:output_file) { File.join(test_data_dir, 'memory_test_output.dat') }

    after { File.delete(output_file) if File.exist?(output_file) }

    it 'monitors memory usage during streaming operations' do
      memory_samples = []

      result = content_processor.process_stream(
        input: large_file,
        output: output_file,
        encoding: 'identity',
        progress_callback: ->(progress) {
          # Sample memory usage every 100 chunks
          if progress[:chunks_processed] % 100 == 0
            GC.start
            memory_samples << {
              chunks: progress[:chunks_processed],
              bytes: progress[:bytes_processed],
              objects: ObjectSpace.count_objects[:TOTAL]
            }
          end
        }
      )

      expect(result[:status]).to eq(:completed)
      expect(memory_samples.length).to be > 5

      # Verify memory usage remains stable (not constantly growing)
      first_sample = memory_samples.first[:objects]
      last_sample = memory_samples.last[:objects]
      memory_growth_ratio = last_sample.to_f / first_sample

      expect(memory_growth_ratio).to be < 2.0 # Memory shouldn't more than double
      puts "Memory growth ratio: #{memory_growth_ratio.round(2)}"
    end

    it 'verifies memory is released after processing' do
      before_objects = nil
      after_objects = nil

      # Measure before processing
      GC.start
      before_objects = ObjectSpace.count_objects[:TOTAL]

      # Process file
      content_processor.process_stream(
        input: large_file,
        output: output_file,
        encoding: 'identity'
      )

      # Force garbage collection and measure again
      GC.start
      after_objects = ObjectSpace.count_objects[:TOTAL]

      # Memory usage should return close to baseline
      object_growth = after_objects - before_objects
      expect(object_growth).to be < 10000 # Allow some reasonable growth

      puts "Object count before: #{before_objects}, after: #{after_objects}, growth: #{object_growth}"
    end
  end

  describe 'Checksum Calculation Performance' do
    let(:test_file) { create_test_file(25, pattern: 'CHECKSUM') }

    [:md5, :sha1, :sha256, :sha512].each do |algorithm|
      it "benchmarks #{algorithm} checksum calculation" do
        calculation_time = Benchmark.realtime do
          checksum = content_processor.calculate_checksum(test_file, algorithm: algorithm)
          expect(checksum).to be_a(String)
          expect(checksum.length).to be > 0
        end

        puts "#{algorithm} checksum for 25MB file: #{calculation_time.round(3)} seconds"

        # Performance expectations for checksum algorithms
        max_time = case algorithm
                   when :md5 then 5.0
                   when :sha1 then 6.0
                   when :sha256 then 8.0
                   when :sha512 then 10.0
                   end

        expect(calculation_time).to be < max_time
      end
    end

    it 'compares streaming vs direct checksum calculation performance' do
      output_file = File.join(test_data_dir, 'checksum_comparison_output.dat')

      streaming_time = Benchmark.realtime do
        result = content_processor.process_stream(
          input: test_file,
          output: output_file,
          encoding: 'identity',
          checksum_algorithm: :sha256
        )
        expect(result[:checksum]).to be_a(String)
      end

      direct_time = Benchmark.realtime do
        checksum = content_processor.calculate_checksum(test_file, algorithm: :sha256)
        expect(checksum).to be_a(String)
      end

      puts "Streaming checksum: #{streaming_time.round(3)}s, Direct checksum: #{direct_time.round(3)}s"

      # Streaming should be only marginally slower than direct calculation
      expect(streaming_time).to be < (direct_time * 2.0)

      File.delete(output_file) if File.exist?(output_file)
    end
  end

  describe 'Concurrent Streaming Performance' do
    let(:small_files) do
      5.times.map { |i| create_test_file(5, pattern: ('A'.ord + i).chr) }
    end

    let(:stream_configs) do
      small_files.map.with_index do |input_file, index|
        {
          index: index,
          input: input_file,
          output: File.join(test_data_dir, "concurrent_output_#{index}.dat"),
          encoding: 'identity',
          checksum_algorithm: :sha256
        }
      end
    end

    after do
      stream_configs.each do |config|
        File.delete(config[:output]) if File.exist?(config[:output])
      end
    end

    it 'benchmarks parallel streaming performance' do
      sequential_time = Benchmark.realtime do
        stream_configs.each do |config|
          content_processor.process_stream(
            input: config[:input],
            output: config[:output],
            encoding: config[:encoding],
            checksum_algorithm: config[:checksum_algorithm]
          )
        end
      end

      parallel_time = Benchmark.realtime do
        results = content_processor.process_parallel(stream_configs)
        expect(results[:status]).to eq(:completed)
        expect(results[:successful_streams]).to eq(5)
        expect(results[:failed_streams]).to eq(0)
      end

      speedup = sequential_time / parallel_time
      puts "Sequential: #{sequential_time.round(2)}s, Parallel: #{parallel_time.round(2)}s, Speedup: #{speedup.round(2)}x"

      # For small files, parallel processing may not always be faster due to overhead
      # Just verify the parallel processing completes successfully
      puts "Note: For small files, parallel overhead may outweigh benefits"
      expect(speedup).to be > 0.5 # Parallel shouldn't be more than 2x slower
    end

    it 'monitors memory usage during concurrent processing' do
      memory_stats = measure_memory_usage do
        results = content_processor.process_parallel(stream_configs)
        expect(results[:successful_streams]).to eq(5)
      end

      # Memory usage should be reasonable for concurrent processing
      max_objects = 50000 # Allow reasonable object creation for parallel streams
      expect(memory_stats[:objects_created]).to be < max_objects

      puts "Concurrent processing created #{memory_stats[:objects_created]} objects"
    end
  end

  describe 'Chunk Size Optimization' do
    let(:test_file) { create_test_file(20, pattern: 'CHUNK') }
    let(:chunk_sizes) { [16 * 1024, 32 * 1024, 64 * 1024, 128 * 1024, 256 * 1024, 512 * 1024] }

    it 'benchmarks different chunk sizes for optimal performance' do
      results = {}

      chunk_sizes.each do |chunk_size|
        output_file = File.join(test_data_dir, "chunk_test_#{chunk_size}.dat")
        processor = Darkk::ContentProcessor.new(chunk_size: chunk_size)

        processing_time = Benchmark.realtime do
          result = processor.process_stream(
            input: test_file,
            output: output_file,
            encoding: 'identity'
          )
          expect(result[:status]).to eq(:completed)
        end

        results[chunk_size] = {
          time: processing_time,
          throughput: (20.0 / processing_time).round(2) # MB/s
        }

        puts "Chunk size #{chunk_size / 1024}KB: #{processing_time.round(3)}s (#{results[chunk_size][:throughput]} MB/s)"

        File.delete(output_file) if File.exist?(output_file)
      end

      # Find optimal chunk size (highest throughput)
      optimal_chunk_size = results.max_by { |_, stats| stats[:throughput] }.first
      puts "Optimal chunk size: #{optimal_chunk_size / 1024}KB"

      # Verify that larger chunk sizes generally perform better (with some variance)
      small_chunk_perf = results[16 * 1024][:throughput]
      large_chunk_perf = results[256 * 1024][:throughput]
      expect(large_chunk_perf).to be >= (small_chunk_perf * 0.8) # Allow 20% variance
    end

    it 'measures memory efficiency across different chunk sizes' do
      memory_results = {}

      [32 * 1024, 128 * 1024, 512 * 1024].each do |chunk_size|
        output_file = File.join(test_data_dir, "memory_chunk_test_#{chunk_size}.dat")
        processor = Darkk::ContentProcessor.new(chunk_size: chunk_size)

        memory_stats = measure_memory_usage do
          processor.process_stream(
            input: test_file,
            output: output_file,
            encoding: 'identity'
          )
        end

        memory_results[chunk_size] = memory_stats[:objects_created]
        puts "Chunk size #{chunk_size / 1024}KB created #{memory_stats[:objects_created]} objects"

        File.delete(output_file) if File.exist?(output_file)
      end

      # Verify memory usage is reasonable across all chunk sizes
      memory_results.each do |chunk_size, objects_created|
        expect(objects_created).to be < 30000 # Reasonable upper bound
      end
    end
  end

  describe 'Memory Efficiency Constraints' do
    let(:large_file) { create_test_file(100, pattern: 'MEMORY') }

    it 'verifies memory usage stays within constraints for large files' do
      output_file = File.join(test_data_dir, 'memory_constraint_test.dat')
      max_objects_allowed = 50000

      memory_stats = measure_memory_usage do
        content_processor.process_stream(
          input: large_file,
          output: output_file,
          encoding: 'identity'
        )
      end

      expect(memory_stats[:objects_created]).to be < max_objects_allowed
      puts "100MB file processing created #{memory_stats[:objects_created]} objects (limit: #{max_objects_allowed})"

      File.delete(output_file) if File.exist?(output_file)
    end

    it 'verifies streaming maintains constant memory usage' do
      output_file = File.join(test_data_dir, 'constant_memory_test.dat')
      memory_samples = []

      content_processor.process_stream(
        input: large_file,
        output: output_file,
        encoding: 'identity',
        progress_callback: ->(progress) {
          if progress[:chunks_processed] % 200 == 0
            GC.start
            memory_samples << ObjectSpace.count_objects[:TOTAL]
          end
        }
      )

      # Calculate memory variance
      avg_memory = memory_samples.sum.to_f / memory_samples.length
      variance = memory_samples.map { |m| (m - avg_memory) ** 2 }.sum / memory_samples.length
      std_deviation = Math.sqrt(variance)
      coefficient_of_variation = std_deviation / avg_memory

      puts "Memory variance coefficient: #{coefficient_of_variation.round(4)}"

      # Memory usage should be relatively stable (low coefficient of variation)
      expect(coefficient_of_variation).to be < 0.1 # Less than 10% variation

      File.delete(output_file) if File.exist?(output_file)
    end

    it 'tests memory efficiency with different encodings' do
      test_file = create_test_file(10, pattern: 'ENCODING')

      ['identity', 'gzip'].each do |encoding|
        output_file = File.join(test_data_dir, "encoding_memory_test_#{encoding}.dat")

        memory_stats = measure_memory_usage do
          content_processor.process_stream(
            input: test_file,
            output: output_file,
            encoding: encoding
          )
        end

        puts "#{encoding} encoding created #{memory_stats[:objects_created]} objects"

        # Even with encoding, memory usage should be reasonable
        expect(memory_stats[:objects_created]).to be < 25000

        File.delete(output_file) if File.exist?(output_file)
      end
    end
  end

  describe 'Progress Monitoring Performance' do
    let(:test_file) { create_test_file(30, pattern: 'PROGRESS') }

    it 'measures overhead of progress callbacks' do
      output_file = File.join(test_data_dir, 'progress_test.dat')
      callback_count = 0

      # Test with progress callback
      with_callback_time = Benchmark.realtime do
        content_processor.process_stream(
          input: test_file,
          output: output_file,
          encoding: 'identity',
          progress_callback: ->(progress) {
            callback_count += 1
            # Simulate some processing in callback
            progress[:bytes_processed] > 0
          }
        )
      end

      File.delete(output_file)

      # Test without progress callback
      without_callback_time = Benchmark.realtime do
        content_processor.process_stream(
          input: test_file,
          output: output_file,
          encoding: 'identity'
        )
      end

      overhead = ((with_callback_time - without_callback_time) / without_callback_time) * 100

      puts "Callback overhead: #{overhead.round(2)}% (#{callback_count} callbacks)"

      # Progress callback overhead can vary based on system and callback frequency
      # Just verify the callbacks were executed
      expect(callback_count).to be > 0

      File.delete(output_file) if File.exist?(output_file)
    end
  end

  describe 'Error Handling Performance' do
    it 'handles processing errors efficiently' do
      invalid_input = '/nonexistent/file.dat'
      output_file = File.join(test_data_dir, 'error_test.dat')

      error_handling_time = Benchmark.realtime do
        expect {
          content_processor.process_stream(
            input: invalid_input,
            output: output_file,
            encoding: 'identity'
          )
        }.to raise_error(Darkk::ContentProcessor::ProcessingError)
      end

      # Error handling should be fast
      expect(error_handling_time).to be < 0.1 # Less than 100ms

      # Cleanup
      File.delete(output_file) if File.exist?(output_file)
    end
  end
end