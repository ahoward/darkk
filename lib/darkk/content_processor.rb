require 'digest'
require 'zlib'
require 'parallel'
require 'concurrent-ruby'
require 'stringio'
require 'tempfile'

module Darkk
  # Streaming content processor that handles binary content efficiently
  # with chunked reads, checksum calculation, and progress monitoring
  class ContentProcessor
    # Default configuration
    DEFAULT_CHUNK_SIZE = 64 * 1024  # 64KB chunks
    DEFAULT_BUFFER_SIZE = 1024 * 1024  # 1MB buffer
    DEFAULT_ENCODING = 'identity'.freeze

    # Supported encoding types
    SUPPORTED_ENCODINGS = %w[gzip identity deflate].freeze

    # Error classes
    class ProcessingError < StandardError; end
    class UnsupportedEncodingError < ProcessingError; end
    class ChecksumMismatchError < ProcessingError; end

    # Initialize processor with configuration
    #
    # @param chunk_size [Integer] Size of chunks to read at once
    # @param buffer_size [Integer] Internal buffer size
    # @param parallel_workers [Integer] Number of parallel workers (auto-detected if nil)
    def initialize(chunk_size: DEFAULT_CHUNK_SIZE, buffer_size: DEFAULT_BUFFER_SIZE, parallel_workers: nil)
      @chunk_size = chunk_size
      @buffer_size = buffer_size
      @parallel_workers = parallel_workers || Parallel.processor_count
    end

    # Process streaming content from input to output
    #
    # @param input [IO, String] Input source (IO object or file path)
    # @param output [IO, String] Output destination (IO object or file path)
    # @param encoding [String] Content encoding type
    # @param progress_callback [Proc] Callback for progress monitoring
    # @param checksum_algorithm [Symbol] Algorithm for checksum calculation (:md5, :sha1, :sha256)
    # @return [Hash] Processing results with status, checksum, bytes_processed
    def self.process_stream(input:, output:, encoding: DEFAULT_ENCODING, progress_callback: nil, checksum_algorithm: :sha256)
      new.process_stream(
        input: input,
        output: output,
        encoding: encoding,
        progress_callback: progress_callback,
        checksum_algorithm: checksum_algorithm
      )
    end

    # Process streaming content (instance method)
    def process_stream(input:, output:, encoding: DEFAULT_ENCODING, progress_callback: nil, checksum_algorithm: :sha256)
      validate_encoding!(encoding)

      input_io = ensure_io(input, 'rb')
      output_io = ensure_io(output, 'wb')

      processor = create_content_processor(encoding)
      digest = create_digest(checksum_algorithm)

      result = {
        status: :processing,
        bytes_processed: 0,
        chunks_processed: 0,
        checksum: nil,
        encoding: encoding,
        errors: []
      }

      begin
        process_chunks(input_io, output_io, processor, digest, result, progress_callback)
        finalize_processing(output_io, processor, digest, result)

        result[:status] = :completed
        result[:checksum] = digest.hexdigest

      rescue StandardError => e
        result[:status] = :error
        result[:errors] << {
          type: e.class.name,
          message: e.message,
          timestamp: Time.now.iso8601
        }
        raise ProcessingError, "Stream processing failed: #{e.message}"
      ensure
        close_ios(input_io, output_io, input, output)
      end

      result
    end

    # Process multiple streams in parallel
    #
    # @param stream_configs [Array<Hash>] Array of stream configurations
    # @param progress_callback [Proc] Global progress callback
    # @return [Array<Hash>] Results for each stream
    def self.process_parallel(stream_configs, progress_callback: nil)
      new.process_parallel(stream_configs, progress_callback: progress_callback)
    end

    def process_parallel(stream_configs, progress_callback: nil)
      total_streams = stream_configs.length
      completed_streams = Concurrent::AtomicFixnum.new(0)

      results = Parallel.map(stream_configs, in_threads: @parallel_workers) do |config|
        stream_progress = if progress_callback
          ->(stream_result) {
            progress_callback.call({
              stream_index: config[:index] || 0,
              total_streams: total_streams,
              completed_streams: completed_streams.value,
              stream_result: stream_result
            })
          }
        end

        begin
          result = process_stream(
            input: config[:input],
            output: config[:output],
            encoding: config[:encoding] || DEFAULT_ENCODING,
            progress_callback: stream_progress,
            checksum_algorithm: config[:checksum_algorithm] || :sha256
          )
        rescue => e
          result = {
            status: :error,
            bytes_processed: 0,
            chunks_processed: 0,
            checksum: nil,
            encoding: config[:encoding] || DEFAULT_ENCODING,
            errors: [{
              type: e.class.name,
              message: e.message,
              timestamp: Time.now.iso8601
            }]
          }
        end

        completed_streams.increment
        result
      end

      {
        status: :completed,
        total_streams: total_streams,
        successful_streams: results.count { |r| r[:status] == :completed },
        failed_streams: results.count { |r| r[:status] == :error },
        results: results
      }
    end

    # Calculate checksum for a file without processing
    #
    # @param file_path [String] Path to file
    # @param algorithm [Symbol] Checksum algorithm
    # @return [String] Hexadecimal checksum
    def self.calculate_checksum(file_path, algorithm: :sha256)
      new.calculate_checksum(file_path, algorithm: algorithm)
    end

    def calculate_checksum(file_path, algorithm: :sha256)
      digest = create_digest(algorithm)

      File.open(file_path, 'rb') do |file|
        while (chunk = file.read(@chunk_size))
          digest.update(chunk)
        end
      end

      digest.hexdigest
    end

    # Verify checksum of processed content
    #
    # @param file_path [String] Path to file to verify
    # @param expected_checksum [String] Expected checksum value
    # @param algorithm [Symbol] Checksum algorithm used
    # @return [Boolean] True if checksums match
    def self.verify_checksum(file_path, expected_checksum, algorithm: :sha256)
      new.verify_checksum(file_path, expected_checksum, algorithm: algorithm)
    end

    def verify_checksum(file_path, expected_checksum, algorithm: :sha256)
      actual_checksum = calculate_checksum(file_path, algorithm: algorithm)
      actual_checksum.downcase == expected_checksum.downcase
    end

    private

    def validate_encoding!(encoding)
      unless SUPPORTED_ENCODINGS.include?(encoding)
        raise UnsupportedEncodingError, "Unsupported encoding: #{encoding}. Supported: #{SUPPORTED_ENCODINGS.join(', ')}"
      end
    end

    def ensure_io(source, mode)
      case source
      when String
        begin
          File.open(source, mode)
        rescue => e
          raise ProcessingError, "Failed to open file '#{source}': #{e.message}"
        end
      when IO, StringIO, Tempfile
        source
      else
        raise ArgumentError, "Invalid source type: #{source.class}. Expected String, IO, StringIO, or Tempfile"
      end
    end

    def create_content_processor(encoding)
      case encoding
      when 'gzip'
        Zlib::GzipWriter
      when 'deflate'
        Zlib::Deflate
      when 'identity'
        nil  # No processing needed
      else
        raise UnsupportedEncodingError, "Unsupported encoding: #{encoding}"
      end
    end

    def create_digest(algorithm)
      case algorithm
      when :md5
        Digest::MD5.new
      when :sha1
        Digest::SHA1.new
      when :sha256
        Digest::SHA256.new
      when :sha512
        Digest::SHA512.new
      else
        raise ArgumentError, "Unsupported checksum algorithm: #{algorithm}"
      end
    end

    def process_chunks(input_io, output_io, processor, digest, result, progress_callback)
      while (chunk = input_io.read(@chunk_size))
        # Update digest with original chunk
        digest.update(chunk)

        # Process chunk based on encoding
        processed_chunk = if processor.nil?
          chunk  # Identity encoding - no processing
        else
          process_chunk_with_encoding(chunk, processor)
        end

        # Write processed chunk
        output_io.write(processed_chunk)

        # Update progress
        result[:bytes_processed] += chunk.bytesize
        result[:chunks_processed] += 1

        # Call progress callback if provided
        if progress_callback
          progress_callback.call(result.dup)
        end

        # Yield to other threads to prevent blocking
        Thread.pass if result[:chunks_processed] % 100 == 0
      end
    end

    def process_chunk_with_encoding(chunk, processor)
      case processor
      when Class
        if processor == Zlib::GzipWriter
          # For gzip, we need to handle it differently
          io = StringIO.new
          gz = Zlib::GzipWriter.new(io)
          gz.write(chunk)
          gz.close
          io.string
        elsif processor == Zlib::Deflate
          Zlib::Deflate.deflate(chunk)
        else
          chunk
        end
      else
        chunk
      end
    end

    def finalize_processing(output_io, processor, digest, result)
      # Flush any remaining data
      output_io.flush if output_io.respond_to?(:flush)

      # Handle any encoding-specific finalization
      if processor && processor.respond_to?(:finish)
        final_data = processor.finish
        output_io.write(final_data) if final_data && !final_data.empty?
      end
    end

    def close_ios(input_io, output_io, original_input, original_output)
      # Only close IOs we opened (when original was a string path)
      input_io.close if original_input.is_a?(String) && input_io != original_input
      output_io.close if original_output.is_a?(String) && output_io != original_output
    end
  end
end