#!/usr/bin/env ruby

require 'bundler/setup'
require_relative 'lib/darkk/content_processor'
require 'tempfile'

puts "🔄 Darkk Content Processor Demo"
puts "=" * 50

# Create demo content
demo_content = <<~CONTENT
  This is a demonstration of the Darkk Content Processor.

  Features demonstrated:
  - Streaming binary content processing
  - Chunked reads for memory efficiency
  - Real-time checksum calculation
  - Progress monitoring
  - Parallel processing capabilities

  The processor handles large files without loading them entirely into memory,
  making it suitable for processing gigabyte-sized files on constrained systems.

  Constitutional compliance:
  ✓ Library-first design
  ✓ CLI interface available
  ✓ Test-driven development
  ✓ Memory efficient streaming
  ✓ Structured logging support
CONTENT

# Demo 1: Basic streaming with progress
puts "\n📁 Demo 1: Basic Streaming with Progress"
puts "-" * 40

input_file = Tempfile.new('demo_input')
output_file = Tempfile.new('demo_output')

begin
  input_file.write(demo_content)
  input_file.rewind

  progress_count = 0
  progress_callback = ->(progress) do
    progress_count += 1
    if progress_count <= 5  # Limit output
      puts "   Progress: #{progress[:bytes_processed]} bytes, #{progress[:chunks_processed]} chunks"
    end
  end

  result = Darkk::ContentProcessor.process_stream(
    input: input_file,
    output: output_file,
    encoding: 'identity',
    progress_callback: progress_callback,
    checksum_algorithm: :sha256
  )

  puts "✅ Status: #{result[:status]}"
  puts "📊 Bytes processed: #{result[:bytes_processed]}"
  puts "🔢 Chunks processed: #{result[:chunks_processed]}"
  puts "🔒 SHA256 checksum: #{result[:checksum][0..15]}..."

ensure
  input_file.close
  output_file.close
end

# Demo 2: Checksum verification
puts "\n🔐 Demo 2: Checksum Verification"
puts "-" * 40

test_file = Tempfile.new('checksum_test')
begin
  test_file.write("Hello, checksums!")
  test_file.close

  checksum = Darkk::ContentProcessor.calculate_checksum(test_file.path, algorithm: :md5)
  puts "📄 File checksum (MD5): #{checksum}"

  is_valid = Darkk::ContentProcessor.verify_checksum(test_file.path, checksum, algorithm: :md5)
  puts "✅ Verification result: #{is_valid ? 'VALID' : 'INVALID'}"

  # Test with wrong checksum
  wrong_checksum = 'wrong_checksum'
  is_invalid = Darkk::ContentProcessor.verify_checksum(test_file.path, wrong_checksum, algorithm: :md5)
  puts "❌ Wrong checksum test: #{is_invalid ? 'VALID' : 'INVALID'} (expected INVALID)"

ensure
  test_file.unlink
end

# Demo 3: Parallel processing
puts "\n⚡ Demo 3: Parallel Processing"
puts "-" * 40

stream_configs = 3.times.map do |i|
  input_file = Tempfile.new("parallel_input_#{i}")
  output_file = Tempfile.new("parallel_output_#{i}")

  content = "Parallel stream #{i}: #{demo_content[0..100]}..."
  input_file.write(content)
  input_file.rewind

  {
    index: i,
    input: input_file,
    output: output_file,
    encoding: 'identity',
    checksum_algorithm: :sha256
  }
end

begin
  parallel_progress = ->(progress) do
    if progress[:stream_result] && progress[:stream_result][:status] == :processing
      puts "   Stream #{progress[:stream_index]}: #{progress[:stream_result][:bytes_processed]} bytes"
    end
  end

  result = Darkk::ContentProcessor.process_parallel(
    stream_configs,
    progress_callback: parallel_progress
  )

  puts "📊 Total streams: #{result[:total_streams]}"
  puts "✅ Successful: #{result[:successful_streams]}"
  puts "❌ Failed: #{result[:failed_streams]}"
  puts "⏱️  Processing completed"

ensure
  stream_configs.each do |config|
    config[:input].close
    config[:output].close
  end
end

# Demo 4: Memory efficiency test
puts "\n💾 Demo 4: Memory Efficiency Test"
puts "-" * 40

large_file = Tempfile.new('large_test')
small_file = Tempfile.new('small_test')

begin
  # Create files of different sizes
  small_content = "Small file content"
  large_content = "Large file content: " + ("A" * 50_000)  # ~50KB

  small_file.write(small_content)
  large_file.write(large_content)
  small_file.rewind
  large_file.rewind

  # Process both and show that processor handles them efficiently
  small_result = Darkk::ContentProcessor.process_stream(
    input: small_file,
    output: Tempfile.new('small_output'),
    encoding: 'identity'
  )

  large_result = Darkk::ContentProcessor.process_stream(
    input: large_file,
    output: Tempfile.new('large_output'),
    encoding: 'identity'
  )

  puts "📄 Small file: #{small_result[:bytes_processed]} bytes, #{small_result[:chunks_processed]} chunks"
  puts "📄 Large file: #{large_result[:bytes_processed]} bytes, #{large_result[:chunks_processed]} chunks"
  puts "✅ Both files processed successfully with chunked streaming"

ensure
  small_file.close
  large_file.close
end

puts "\n🎉 Demo completed!"
puts "💡 Try the CLI: ./bin/darkk-content-processor --help"
puts "🧪 Run tests: bundle exec rspec"