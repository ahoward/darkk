require 'json'
require 'csv'

module Darkk
  class CLI
    module CrawlCommand
      def parse_crawl_args
        return if @command != 'crawl'

        # Handle special flags first
        if @args.include?('--help') || @args.include?('-h')
          @subcommand = 'help'
          return
        end

        if @args.include?('--list-sessions')
          @subcommand = 'list-sessions'
          return
        end

        if session_id_index = @args.find_index('--session-id')
          @options[:session_id] = @args[session_id_index + 1].to_i
          @subcommand = 'resume'
          return
        end

        # Parse seed URL or file
        if @args.include?('--file')
          file_index = @args.find_index('--file')
          @options[:file_path] = @args[file_index + 1]
        else
          # First non-flag argument should be seed URL
          seed_url = @args.find { |arg| !arg.start_with?('--') }
          if seed_url.nil?
            raise ArgumentError, "Must provide either seed_url or --file option"
          end

          # Validate URL format
          validate_url(seed_url)
          @options[:seed_url] = seed_url
        end

        # Parse crawl limits
        parse_option('--depth', :depth, :integer, 1..10)
        parse_option('--breadth', :breadth, :integer, 1..1000)
        parse_option('--max-urls', :max_urls, :integer, 1..Float::INFINITY)
        parse_option('--max-time', :max_time, :integer, 60..Float::INFINITY)

        # Parse concurrency options
        parse_option('--workers', :workers, :integer, 1..20)
        parse_option('--delay', :delay, :float, 0.1..60.0)

        # Parse behavior flags
        @options[:respect_robots] = @args.include?('--respect-robots')
        @options[:follow_external] = !@args.include?('--no-external') # Default true
        parse_option('--include-pattern', :include_patterns, :array)
        parse_option('--exclude-pattern', :exclude_patterns, :array)

        # Parse output options
        parse_option('--format', :format, :string, %w[text json csv])
        parse_option('--output', :output_file, :string)
        @options[:progress] = @args.include?('--progress')
        @options[:verbose] = @args.include?('--verbose')

        # Parse session options
        @options[:save_session] = @args.include?('--save-session')
      end

      def run_crawl
        case @subcommand
        when 'help'
          show_crawl_help
        when 'list-sessions'
          run_crawl_list_sessions
        when 'resume'
          run_crawl_resume
        else
          run_crawl_start
        end
      end

      private

      def show_crawl_help
        puts <<~HELP
          darkk crawl - Web crawler for onion sites

          Usage:
            darkk crawl <url> [options]
            darkk crawl --file <file> [options]
            darkk crawl --list-sessions
            darkk crawl --session-id <id>

          Crawl Limits:
            --depth N          Maximum depth to crawl (1-10, default: 3)
            --breadth N        Maximum links per page (1-1000, default: 100)
            --max-urls N       Maximum total URLs (default: 1000)
            --max-time SEC     Maximum crawl duration (default: 3600)

          Concurrency:
            --workers N        Number of concurrent workers (1-20, default: 5)
            --delay SEC        Delay between requests (default: 2.0)

          Behavior:
            --respect-robots   Respect robots.txt files
            --include-pattern REGEX   Include URLs matching pattern
            --exclude-pattern REGEX   Exclude URLs matching pattern

          Output:
            --format FORMAT    Output format: text, json, csv (default: text)
            --output FILE      Save results to file
            --progress         Show progress updates
            --verbose          Show detailed information

          Session Management:
            --save-session     Save session for later resumption
            --list-sessions    List active/recent sessions
            --session-id ID    Resume specific session

          Examples:
            darkk crawl https://example.onion
            darkk crawl --file urls.txt --depth 2 --workers 10
            darkk crawl https://site.onion --format json --output results.json
        HELP
      end

      def run_crawl_start
        # Get seed URLs
        seed_urls = get_seed_urls

        # Prepare crawl options
        crawl_options = build_crawl_options

        # Start crawl
        result = Darkk::Crawler.crawl(seed_urls, crawl_options)

        if result[:status] == :success
          handle_crawl_success(result)
        else
          handle_crawl_error(result)
        end
      end

      def run_crawl_resume
        session_id = @options[:session_id]
        result = Darkk::Crawler.resume_session(session_id)

        if result[:status] == :success
          puts "Resuming crawl session #{session_id}..."
          puts "Queue: #{result[:data][:queue_size]} pending URLs remaining"

          # Monitor progress if requested
          if @options[:progress]
            monitor_session_progress(session_id)
          end
        else
          puts "Error: #{result[:errors].join(', ')}"
          exit 1
        end
      end

      def run_crawl_list_sessions
        result = Darkk::Crawler.list_sessions

        if result[:status] == :success && !result[:data].empty?
          puts format_session_list(result[:data])
        else
          puts "No crawl sessions found."
        end
      end

      def get_seed_urls
        if @options[:file_path]
          File.readlines(@options[:file_path]).map(&:strip).reject(&:empty?)
        else
          [@options[:seed_url]]
        end
      end

      def build_crawl_options
        options = {}

        # Limits
        options[:max_depth] = @options[:depth] if @options[:depth]
        options[:max_breadth] = @options[:breadth] if @options[:breadth]
        options[:max_urls] = @options[:max_urls] if @options[:max_urls]
        options[:max_duration] = @options[:max_time] if @options[:max_time]

        # Concurrency
        options[:workers] = @options[:workers] if @options[:workers]
        options[:delay] = @options[:delay] if @options[:delay]

        # Behavior
        options[:respect_robots] = @options[:respect_robots]
        options[:follow_external] = @options[:follow_external]
        options[:include_patterns] = @options[:include_patterns] if @options[:include_patterns]
        options[:exclude_patterns] = @options[:exclude_patterns] if @options[:exclude_patterns]

        # Session management
        options[:save_session] = @options[:save_session]

        # Callbacks
        if @options[:progress]
          options[:progress_callback] = method(:handle_progress_update)
        end

        options
      end

      def handle_crawl_success(result)
        session_id = result[:data][:session_id]
        puts "Crawl started with session ID: #{session_id}" if @options[:verbose]

        if @options[:progress]
          monitor_session_progress(session_id)
        else
          # Wait for completion and show results
          wait_for_completion(session_id)
        end
      end

      def handle_crawl_error(result)
        puts "Error starting crawl: #{result[:errors].join(', ')}"
        exit 1
      end

      def monitor_session_progress(session_id)
        puts "[#{Time.now.strftime('%H:%M:%S')}] Crawl started"

        loop do
          status_result = Darkk::Crawler.session_status(session_id)
          break unless status_result[:status] == :success

          status_data = status_result[:data]
          break unless status_data[:status] == :active

          progress = status_data[:progress]
          puts "[#{Time.now.strftime('%H:%M:%S')}] Queue: #{progress[:urls_pending]} pending, #{progress[:urls_processing]} processing, #{progress[:urls_crawled]} completed"

          sleep(5)
        end

        # Show final results
        show_final_results(session_id)
      end

      def wait_for_completion(session_id)
        loop do
          status_result = Darkk::Crawler.session_status(session_id)
          break unless status_result[:status] == :success

          status_data = status_result[:data]
          break unless status_data[:status] == :active

          sleep(1)
        end

        show_final_results(session_id)
      end

      def show_final_results(session_id)
        status_result = Darkk::Crawler.session_status(session_id)
        return unless status_result[:status] == :success

        status_data = status_result[:data]
        progress = status_data[:progress]

        case @options[:format]
        when 'json'
          output_json_results(status_data)
        when 'csv'
          output_csv_results(session_id, status_data)
        else
          output_text_results(status_data, progress)
        end
      end

      def output_text_results(status_data, progress)
        puts "\nCrawl Session: #{status_data[:session_id]}"
        puts "Started: #{status_data[:started_at].strftime('%Y-%m-%d %H:%M:%S')}"
        puts "Status: #{status_data[:status]}"
        puts "Total URLs Crawled: #{progress[:urls_crawled]}"
        puts "Total URLs Discovered: #{progress[:urls_discovered]}"
        puts "Errors: #{progress[:errors_count]}"

        if status_data[:completed_at]
          duration = status_data[:completed_at] - status_data[:started_at]
          puts "Duration: #{format_duration(duration)}"
        end

        unless status_data[:recent_errors].empty?
          puts "\nRecent Errors:"
          status_data[:recent_errors].each do |error|
            puts "  #{error[:url]} - #{error[:message]}"
          end
        end
      end

      def output_json_results(status_data)
        output = {
          session: {
            id: status_data[:session_id],
            started_at: status_data[:started_at].iso8601,
            completed_at: status_data[:completed_at]&.iso8601,
            status: status_data[:status],
            configuration: status_data[:configuration]
          },
          results: status_data[:progress],
          errors: status_data[:recent_errors]
        }

        json_output = JSON.pretty_generate(output)

        if @options[:output_file]
          File.write(@options[:output_file], json_output)
          puts "Results saved to #{@options[:output_file]}"
        else
          puts json_output
        end
      end

      def output_csv_results(session_id, status_data)
        # This would require querying the database for detailed URL information
        # For now, output basic information
        csv_data = [
          ['session_id', 'status', 'urls_crawled', 'urls_discovered', 'errors'],
          [
            session_id,
            status_data[:status],
            status_data[:progress][:urls_crawled],
            status_data[:progress][:urls_discovered],
            status_data[:progress][:errors_count]
          ]
        ]

        csv_output = csv_data.map { |row| row.join(',') }.join("\n")

        if @options[:output_file]
          File.write(@options[:output_file], csv_output)
          puts "Results saved to #{@options[:output_file]}"
        else
          puts csv_output
        end
      end

      def format_session_list(sessions)
        output = ["Active Sessions:"]

        active_sessions = sessions.select { |s| s[:status] == :active }
        if active_sessions.empty?
          output << "  No active sessions"
        else
          active_sessions.each do |session|
            output << "  #{session[:session_id]}: Started #{session[:started_at].strftime('%Y-%m-%d %H:%M:%S')} (#{session[:urls_crawled]} URLs crawled)"
          end
        end

        output << "\nRecent Completed:"
        completed_sessions = sessions.select { |s| [:completed, :stopped].include?(s[:status]) }.first(5)
        if completed_sessions.empty?
          output << "  No completed sessions"
        else
          completed_sessions.each do |session|
            output << "  #{session[:session_id]}: #{session[:status].to_s.capitalize} #{session[:started_at].strftime('%Y-%m-%d %H:%M:%S')} (#{session[:urls_crawled]} URLs)"
          end
        end

        output.join("\n")
      end

      def handle_progress_update(data)
        # This is called from the crawler's progress callback
        # Output is handled in monitor_session_progress
      end

      def format_duration(seconds)
        if seconds < 60
          "#{seconds.round(1)}s"
        elsif seconds < 3600
          "#{(seconds / 60).round(1)}m"
        else
          hours = seconds / 3600
          minutes = (seconds % 3600) / 60
          "#{hours.round(1)}h #{minutes.round(1)}m"
        end
      end

      def parse_option(flag, option_key, type, valid_values = nil)
        index = @args.find_index(flag)
        return unless index

        raw_value = @args[index + 1]
        return if raw_value.nil?

        case type
        when :integer
          value = raw_value.to_i
          if valid_values.is_a?(Range) && !valid_values.include?(value)
            if flag == '--max-time' && value < 60
              raise ArgumentError, "max-time must be at least 60 seconds"
            else
              raise ArgumentError, "#{flag.gsub('--', '')} must be between #{valid_values.min} and #{valid_values.max}"
            end
          end
          @options[option_key] = value
        when :float
          value = raw_value.to_f
          if valid_values.is_a?(Range) && !valid_values.include?(value)
            raise ArgumentError, "#{flag.gsub('--', '')} must be between #{valid_values.min} and #{valid_values.max}"
          end
          @options[option_key] = value
        when :string
          if valid_values.is_a?(Array) && !valid_values.include?(raw_value)
            raise ArgumentError, "Invalid #{flag.gsub('--', '')}: #{raw_value}. Must be one of: #{valid_values.join(', ')}"
          end
          @options[option_key] = raw_value
        when :array
          @options[option_key] ||= []
          @options[option_key] << raw_value
        end
      end

      def validate_url(url)
        require 'uri'

        begin
          uri = URI.parse(url)
        rescue URI::InvalidURIError
          raise ArgumentError, "Invalid URL format: #{url}"
        end

        # Check if scheme is missing (invalid URL)
        if uri.scheme.nil? || uri.scheme.empty?
          raise ArgumentError, "Invalid URL format: #{url}"
        end

        # Check for supported schemes
        unless ['http', 'https'].include?(uri.scheme.downcase)
          raise ArgumentError, "Unsupported URL scheme: #{uri.scheme}. Only http and https are supported."
        end

        # Check for missing host
        if uri.host.nil? || uri.host.empty?
          raise ArgumentError, "Invalid URL format: #{url}"
        end
      end
    end
  end
end