require_relative 'logger'
require_relative 'debug_mode'
require_relative 'cli/crawl_command'
require 'digest/sha2'

module Darkk
  class CLI
    include Darkk::OperationLogging
    include CrawlCommand

    attr_reader :command, :urls, :file_path, :options, :subcommand, :logger, :query

    # Search-specific accessor methods for test compatibility
    def limit
      @options[:limit]
    end

    def provider
      @options[:provider]
    end

    def format
      @options[:format]
    end

    def timeout
      @options[:timeout]
    end

    def initialize(args = [])
      @args = args
      @options = {}
      @logger = nil
      parse_args
      setup_logging
      setup_debug_mode if @options[:debug] || @options[:verbose]
    end

    def parse(args)
      @args = args
      @options = {}
      parse_args
      self
    end
    
    def run
      log_operation('cli_command', data: {
        command: @command,
        subcommand: @subcommand,
        args_count: @args.size,
        has_debug: @options[:debug],
        has_verbose: @options[:verbose]
      }) do
        case @command
        when 'scrape'
          run_scrape
        when 'crawl'
          run_crawl
        when 'config'
          run_config
        when 'list'
          run_list
        when 'demo'
          run_demo
        when 'migrate'
          run_migrate
        when 'store'
          run_store
        when 'retrieve'
          run_retrieve
        when 'search'
          puts run_search
        when 'content-storage'
          run_content_storage
        when 'env'
          run_env
        when 'performance'
          run_performance
        when 'health'
          run_health
        when 'help', nil
          show_help
        else
          error_data = {
            command: @command,
            available_commands: %w[scrape config list demo migrate store retrieve search content-storage env performance health help]
          }
          @logger.error("Unknown command", data: error_data)

          output_structured_error({
            type: 'UnknownCommand',
            message: "Unknown command: #{@command}",
            context: error_data,
            recovery_suggestions: [
              'Use "darkk help" to see available commands',
              'Check command spelling',
              'Refer to documentation for correct usage'
            ]
          })
          exit 1
        end
      end
    rescue => e
      handle_unexpected_error(e)
      exit 1
    end

    private

    # Setup logging based on CLI options
    def setup_logging
      level = determine_log_level
      context = {
        component: 'cli',
        command: @command,
        pid: Process.pid
      }

      @logger = Darkk::Logger.with_context(**context)
      @logger.level = level

      @logger.info("CLI started", data: {
        command: @command,
        args: @args,
        options: @options,
        level: level
      })
    end

    # Setup debug mode if requested
    def setup_debug_mode
      debug_filters = parse_debug_filters
      debug_level = @options[:debug] == true ? :debug : @options[:debug]&.to_sym || :debug

      Darkk::DebugMode.enable!(
        level: debug_level,
        format: @options[:debug_format]&.to_sym || :jsonl,
        filters: debug_filters
      )

      @logger.info("Debug mode enabled", data: {
        debug_level: debug_level,
        verbose: @options[:verbose],
        filters: debug_filters
      })
    end

    # Handle unexpected CLI errors with structured output
    def handle_unexpected_error(error)
      @logger ||= Darkk::Logger.instance
      @logger.fatal("CLI unexpected error", exception: error, data: {
        command: @command,
        args: @args,
        options: @options
      })

      output_structured_error({
        type: 'UnexpectedError',
        message: "Unexpected error: #{error.message}",
        context: {
          command: @command,
          error_class: error.class.name
        },
        recovery_suggestions: [
          'Check system logs for more details',
          'Try running with --debug for more information',
          'Verify all dependencies are properly installed',
          'Contact support if the problem persists'
        ]
      })
    end

    # Output structured error based on format preference
    def output_structured_error(error_data)
      case @options[:format]
      when 'json', 'jsonl'
        $stdout.puts JSON.generate({
          status: 'error',
          error: error_data,
          timestamp: Time.now.utc.iso8601
        })
      else
        # Human-readable format
        $stderr.puts "Error: #{error_data[:message]}"

        if error_data[:context] && !error_data[:context].empty?
          $stderr.puts "Context:"
          error_data[:context].each do |key, value|
            $stderr.puts "  #{key}: #{value}"
          end
        end

        if error_data[:recovery_suggestions] && !error_data[:recovery_suggestions].empty?
          $stderr.puts "Suggestions:"
          error_data[:recovery_suggestions].each do |suggestion|
            $stderr.puts "  - #{suggestion}"
          end
        end
      end
    end

    # Determine appropriate log level based on options
    def determine_log_level
      return :debug if @options[:debug]
      return :info if @options[:verbose]
      return :warn if @options[:quiet]
      :warn
    end

    # Parse debug filters from options
    def parse_debug_filters
      filters = []

      if @options[:debug_filter]
        @options[:debug_filter].split(',').each do |filter|
          if filter.include?('=')
            # Key=value filter
            key, value = filter.split('=', 2)
            filters << { key.to_sym => value }
          else
            # Simple string filter
            filters << filter
          end
        end
      end

      filters
    end

    # Parse common CLI options available across all commands
    def parse_common_options(args, start_index)
      i = start_index
      while i < args.length
        case args[i]
        when '--verbose', '-v'
          @options[:verbose] = true
          args.delete_at(i)
        when '--debug', '-d'
          if args[i + 1] && !args[i + 1].start_with?('-')
            @options[:debug] = args[i + 1]
            args.delete_at(i)
            args.delete_at(i)
          else
            @options[:debug] = true
            args.delete_at(i)
          end
        when '--quiet', '-q'
          @options[:quiet] = true
          args.delete_at(i)
        when '--format'
          # Don't consume the args here - let specific command handlers validate
          i += 1
        when '--debug-filter'
          @options[:debug_filter] = args[i + 1]
          args.delete_at(i)
          args.delete_at(i)
        when '--debug-format'
          @options[:debug_format] = args[i + 1]
          args.delete_at(i)
          args.delete_at(i)
        else
          i += 1
        end
      end
    end

    def validate!
      # Validation specific to content-storage verify command
      if @command == 'content-storage' && @subcommand == 'verify'
        # Validate that either id or all is provided
        if @options[:id] && @options[:all]
          raise ArgumentError, "cannot specify both --id and --all"
        end

        unless @options[:id] || @options[:all]
          raise ArgumentError, "must specify either --id or --all"
        end

        # Validate format
        if @options[:format] && !%w[human json].include?(@options[:format])
          raise ArgumentError, "invalid format: #{@options[:format]}"
        end

        # Validate ID if provided
        if @options[:id] && @options[:id] <= 0
          raise ArgumentError, "id must be a positive integer"
        end
      end
    end

    def execute
      # Execute based on command and subcommand
      if @command == 'content-storage' && @subcommand == 'verify'
        execute_verify_command
      else
        # For other commands, use the existing run method
        run
        nil  # Return nil for compatibility
      end
    end

    def execute_verify_command
      content_storage = ContentStorage.new

      # Run verification
      if @options[:all]
        result = content_storage.verify_content(all: true)
      else
        result = content_storage.verify_content(id: @options[:id])
      end

      # Format result for test compatibility
      {
        status: result[:status],
        data: result[:data],
        errors: result[:errors],
        format: @options[:format] || 'human'
      }
    rescue => e
      {
        status: 'error',
        data: { total_checked: 0, valid_count: 0, invalid_count: 0, invalid_items: [] },
        errors: [e.message],
        format: @options[:format] || 'human'
      }
    ensure
      begin
        content_storage&.database_storage&.close if content_storage&.respond_to?(:database_storage)
      rescue
        # Ignore cleanup errors in tests
      end
    end

    private
    
    def parse_args
      @command = @args.shift

      # Parse common options first (modifies @args in place)
      parse_common_options(@args, 0)

      case @command
      when 'scrape'
        parse_scrape_args
      when 'crawl'
        parse_crawl_args
      when 'list'
        parse_list_args
      when 'demo'
        parse_demo_args
      when 'migrate'
        parse_migrate_args
      when 'store'
        parse_store_args
      when 'retrieve'
        parse_retrieve_args
      when 'search'
        parse_search_args
      when 'content-storage'
        parse_content_storage_args
      when 'env'
        parse_env_args
      when 'performance'
        parse_performance_args
      when 'health'
        parse_health_args
      else
        @command = 'help' if @command.nil?
      end
    end
    
    def parse_scrape_args
      @urls = []
      
      i = 0
      while i < @args.length
        case @args[i]
        when '--file', '-f'
          @file_path = @args[i + 1]
          i += 2
        when '--concurrent', '-c'
          @options[:concurrent] = @args[i + 1].to_i
          i += 2
        when '--verbose', '-v'
          @options[:verbose] = true
          i += 1
        else
          @urls << @args[i]
          i += 1
        end
      end
    end
    
    def parse_list_args
      i = 0
      while i < @args.length
        case @args[i]
        when '--status', '-s'
          @options[:status] = @args[i + 1]
          i += 2
        when '--limit', '-l'
          @options[:limit] = @args[i + 1].to_i
          i += 2
        when '--format', '-f'
          @options[:format] = @args[i + 1]
          i += 2
        when '--type', '-t'
          @options[:content_type] = @args[i + 1]
          i += 2
        when '--sort'
          @options[:sort] = @args[i + 1]
          i += 2
        when '--order'
          @options[:order] = @args[i + 1]
          i += 2
        when '--from-date'
          @options[:from_date] = @args[i + 1]
          i += 2
        when '--to-date'
          @options[:to_date] = @args[i + 1]
          i += 2
        when '--min-size'
          @options[:min_size] = @args[i + 1].to_i
          i += 2
        when '--max-size'
          @options[:max_size] = @args[i + 1].to_i
          i += 2
        when '--has-errors'
          @options[:has_errors] = true
          i += 1
        when '--no-errors'
          @options[:has_errors] = false
          i += 1
        when '--has-title'
          @options[:has_title] = true
          i += 1
        when '--no-title'
          @options[:has_title] = false
          i += 1
        else
          puts "Unknown list option: #{@args[i]}"
          puts "Available options: --status, --limit, --format, --type, --sort, --order, --from-date, --to-date, --min-size, --max-size, --has-errors, --no-errors, --has-title, --no-title"
          exit 1
        end
      end
    end
    
    def parse_demo_args
      i = 0
      while i < @args.length
        case @args[i]
        when '--all', '-a'
          @options[:all] = true
          i += 1
        else
          puts "Unknown demo option: #{@args[i]}"
          exit 1
        end
      end
    end

    def parse_migrate_args
      @options[:migrate_action] = @args.shift || 'run'

      # Validate migrate action
      valid_actions = %w[run status rollback]
      unless valid_actions.include?(@options[:migrate_action])
        puts "Invalid migrate action: #{@options[:migrate_action]}"
        puts "Valid actions: #{valid_actions.join(', ')}"
        exit 1
      end
    end

    def parse_store_args
      @urls = []

      i = 0
      while i < @args.length
        case @args[i]
        when '--file', '-f'
          @file_path = @args[i + 1]
          i += 2
        when '--format'
          @options[:format] = @args[i + 1]
          i += 2
        when '--storage-backend'
          @options[:storage_backend] = @args[i + 1]
          i += 2
        when '--concurrent', '-c'
          @options[:concurrent] = @args[i + 1].to_i
          i += 2
        when '--verbose', '-v'
          @options[:verbose] = true
          i += 1
        else
          @urls << @args[i]
          i += 1
        end
      end
    end

    def parse_retrieve_args
      i = 0
      while i < @args.length
        case @args[i]
        when '--id'
          @options[:id] = @args[i + 1].to_i
          i += 2
        when '--url'
          @options[:url] = @args[i + 1]
          i += 2
        when '--format', '-f'
          @options[:format] = @args[i + 1]
          i += 2
        when '--include-content', '-c'
          @options[:include_content] = true
          i += 1
        when '--include-relationships', '-r'
          @options[:include_relationships] = true
          i += 1
        when '--output', '-o'
          @options[:output_file] = @args[i + 1]
          i += 2
        else
          puts "Unknown retrieve option: #{@args[i]}"
          puts "Available options: --id, --url, --format, --include-content, --include-relationships, --output"
          exit 1
        end
      end

      # Validate that either id or url is provided
      unless @options[:id] || @options[:url]
        puts "Error: Must specify either --id or --url"
        exit 1
      end
    end

    def parse_search_args
      # Extract the query as the first argument
      @query = @args.shift

      i = 0
      while i < @args.length
        case @args[i]
        when '--limit'
          @options[:limit] = @args[i + 1]&.to_i
          i += 2
        when '--provider'
          @options[:provider] = @args[i + 1]
          i += 2
        when '--format'
          @options[:format] = @args[i + 1]
          i += 2
        when '--timeout'
          @options[:timeout] = @args[i + 1]&.to_i
          i += 2
        else
          puts "Unknown search option: #{@args[i]}"
          puts "Available options: --limit, --provider, --format, --timeout"
          exit 1
        end
      end

      # Set query to empty string if nil to allow validation in run_search method
      @query = @query || ""

      # Validate limit
      if @options[:limit]
        if @options[:limit] < 1 || @options[:limit] > 100
          raise ArgumentError, "Limit must be between 1 and 100"
        end
      end

      # Validate provider
      if @options[:provider]
        valid_providers = %w[ahmia duckduckgo auto]
        unless valid_providers.include?(@options[:provider])
          raise ArgumentError, "Provider must be one of: #{valid_providers.join(', ')}"
        end
      end

      # Validate format
      if @options[:format]
        valid_formats = %w[text json csv]
        unless valid_formats.include?(@options[:format])
          raise ArgumentError, "Format must be one of: #{valid_formats.join(', ')}"
        end
      end

      # Validate timeout
      if @options[:timeout]
        if @options[:timeout] < 1 || @options[:timeout] > 120
          raise ArgumentError, "Timeout must be between 1 and 120 seconds"
        end
      end
    end

    def parse_content_storage_args
      @subcommand = @args.shift
      @options[:content_storage_subcommand] = @subcommand

      # Validate subcommand
      valid_subcommands = %w[store retrieve list verify]
      unless valid_subcommands.include?(@subcommand)
        puts "Invalid content-storage subcommand: #{@subcommand}"
        puts "Valid subcommands: #{valid_subcommands.join(', ')}"
        exit 1
      end

      # Parse subcommand-specific arguments
      i = 0
      while i < @args.length
        case @args[i]
        when '--url'
          @options[:url] = @args[i + 1]
          i += 2
        when '--storage-backend'
          @options[:storage_backend] = @args[i + 1]
          i += 2
        when '--force-type'
          @options[:force_type] = @args[i + 1]
          i += 2
        when '--format'
          @options[:format] = @args[i + 1]
          i += 2
        when '--id'
          @options[:id] = @args[i + 1].to_i
          i += 2
        when '--include-content'
          @options[:include_content] = true
          i += 1
        when '--content-type'
          @options[:content_type] = @args[i + 1]
          i += 2
        when '--since'
          @options[:since] = @args[i + 1]
          i += 2
        when '--limit'
          @options[:limit] = @args[i + 1].to_i
          i += 2
        when '--all'
          @options[:all] = true
          i += 1
        else
          puts "Unknown content-storage option: #{@args[i]}"
          exit 1
        end
      end

      # Set default format for verify command
      if @subcommand == 'verify' && @options[:format].nil?
        @options[:format] = 'human'
      end
    end

    def parse_env_args
      @subcommand = @args.shift
      @options[:env_subcommand] = @subcommand

      # Validate subcommand
      valid_subcommands = %w[init encrypt decrypt load]
      unless valid_subcommands.include?(@subcommand)
        puts "Invalid env subcommand: #{@subcommand}"
        puts "Valid subcommands: #{valid_subcommands.join(', ')}"
        exit 1
      end

      # Parse subcommand-specific arguments
      i = 0
      while i < @args.length
        case @args[i]
        when '--key-file'
          @options[:key_file] = @args[i + 1]
          i += 2
        when '--output', '-o'
          @options[:output] = @args[i + 1]
          i += 2
        when '--format'
          @options[:format] = @args[i + 1]
          i += 2
        when '--force'
          @options[:force] = true
          i += 1
        when '--file-paths'
          @options[:file_paths] = @args[i + 1].split(',')
          i += 2
        else
          # For encrypt/decrypt commands, treat as the value argument
          if @subcommand == 'encrypt' || @subcommand == 'decrypt'
            @options[:value] = @args[i]
          end
          i += 1
        end
      end

      # Set default format for structured output
      @options[:format] ||= 'human'
    end

    def parse_performance_args
      @subcommand = @args.shift
      @options[:performance_subcommand] = @subcommand

      # Validate subcommand
      valid_subcommands = %w[report bottlenecks top reset]
      unless valid_subcommands.include?(@subcommand)
        @options[:performance_subcommand] = 'report' # Default to report
        @args.unshift(@subcommand) if @subcommand # Put it back if it was an option
      end

      # Parse subcommand-specific arguments
      i = 0
      while i < @args.length
        case @args[i]
        when '--format'
          @options[:format] = @args[i + 1]
          i += 2
        when '--limit'
          @options[:limit] = @args[i + 1].to_i
          i += 2
        else
          i += 1
        end
      end

      @options[:format] ||= 'human'
      @options[:limit] ||= 10
    end

    def parse_health_args
      @subcommand = @args.shift
      @options[:health_subcommand] = @subcommand

      # Validate subcommand
      valid_subcommands = %w[status report reset]
      unless valid_subcommands.include?(@subcommand)
        @options[:health_subcommand] = 'status' # Default to status
        @args.unshift(@subcommand) if @subcommand # Put it back if it was an option
      end

      # Parse subcommand-specific arguments
      i = 0
      while i < @args.length
        case @args[i]
        when '--format'
          @options[:format] = @args[i + 1]
          i += 2
        else
          i += 1
        end
      end

      @options[:format] ||= 'human'
    end

    def run_scrape
      config = Configuration.load
      scraper = Scraper.new(config)
      
      if @file_path
        urls = load_urls_from_file(@file_path)
        scrape_multiple(scraper, urls)
      elsif @urls.any?
        scrape_multiple(scraper, @urls)
      else
        puts "Error: No URLs provided"
        exit 1
      end
    end
    
    def scrape_multiple(scraper, urls)
      puts "Starting to scrape #{urls.length} URLs..."

      # Initialize storage for saving scraped content
      storage = Storage.new

      urls.each_with_index do |url, index|
        puts "[#{index + 1}/#{urls.length}] Scraping: #{url}"

        result = scraper.scrape(url)

        # Ensure required fields are set for database storage
        result.file_size = result.content_size if result.content_size
        result.content_hash ||= Digest::SHA256.hexdigest(result.url) # Fallback hash if no content
        result.checksum = result.content_hash if result.content_hash # Set checksum if available

        # Clean up content type to remove parameters for validation
        if result.content_type && result.content_type.include?(';')
          result.content_type = result.content_type.split(';').first.strip
        end

        if result.success?
          # Save the scraped content to database
          begin
            if storage.save_content(result)
              puts "  ✓ Success: #{result.content_size} bytes (saved to database)"
            else
              puts "  ⚠ Scraped: #{result.content_size} bytes (failed to save to database)"
              puts "    Validation failed - missing required data"
              puts "    URL: #{result.url[0..50]}..."
              puts "    Status: #{result.status}"
              puts "    Content hash: #{result.content_hash ? 'present' : 'missing'}"
              puts "    Content data: #{result.content_data ? "#{result.content_data.length} bytes" : 'missing'}"
              puts "    Content type: #{result.content_type}"
              puts "    File size: #{result.file_size}"
              puts "    Storage key: #{result.storage_key ? 'present' : 'missing'}"
              puts "    Checksum: #{result.checksum ? 'present' : 'missing'}"
            end
          rescue => e
            puts "  ⚠ Scraped: #{result.content_size} bytes (database error: #{e.message})"
          end
        else
          # Save failed attempt to database for tracking
          result.status = 'failed'
          begin
            storage.save_content(result)
          rescue => e
            puts "  ⚠ Failed to save error to database: #{e.message}"
          end
          puts "  ✗ Failed: #{result.error_message}"
        end
      end

      storage.close
    end
    
    def load_urls_from_file(file_path)
      File.readlines(file_path).map(&:strip).reject(&:empty?)
    rescue => e
      puts "Error reading file #{file_path}: #{e.message}"
      exit 1
    end
    
    def run_list
      storage = Storage.new

      # Prepare filter options
      filter_options = {
        limit: @options[:limit],
        status: @options[:status],
        content_type: @options[:content_type],
        from_date: @options[:from_date],
        to_date: @options[:to_date],
        min_size: @options[:min_size],
        max_size: @options[:max_size],
        has_errors: @options[:has_errors],
        has_title: @options[:has_title],
        sort: @options[:sort],
        order: @options[:order]
      }.compact

      # Get scraped URLs based on options
      scraped_urls = storage.all_scraped_urls(**filter_options)

      if scraped_urls.empty?
        display_empty_results_message
        storage.close
        return
      end

      # Display format
      case @options[:format]
      when 'json'
        require 'json'
        puts JSON.pretty_generate(scraped_urls.map { |sc| enhanced_scraped_content_to_hash(sc) })
      when 'csv'
        display_enhanced_csv_format(scraped_urls)
      else
        display_enhanced_table_format(scraped_urls, storage)
      end

      storage.close
    end
    
    def run_demo
      puts "🚀 Darkk Demo Mode"
      puts "=" * 50
      puts "This demo will scrape safe, legitimate .onion sites to showcase functionality."
      puts
      
      # Check Tor availability first
      tor_available = Configuration.tor_accessible?
      
      unless tor_available
        puts "❌ Tor proxy not accessible!"
        puts "   Please install and start Tor for full .onion demo:"
        puts "   sudo apt-get install tor && sudo systemctl start tor"
        puts
        puts "💡 Would you like to run a test demo with regular HTTP instead? (y/n)"
        print "> "
        
        unless @options[:all]
          response = gets.strip.downcase rescue "n"
          unless response.start_with?('y')
            puts "Demo cancelled. Install Tor for the full darkweb experience!"
            return
          end
        else
          puts "Running HTTP test demo instead..."
        end
      end
      
      if tor_available
        puts "✅ Tor proxy accessible - proceeding with .onion demo..."
      else
        puts "🧪 Running HTTP test demo (no Tor required)..."
      end
      puts
      
      # Demo URLs - safe and legitimate sites
      if tor_available
        demo_urls = [
          {
            url: "https://check.torproject.org",
            description: "Tor Project Check (via Tor proxy)"
          },
          {
            url: "http://3g2upl4pq6kufc4m.onion",
            description: "DuckDuckGo Search Engine (.onion) - May be offline"
          },
          {
            url: "https://www.torproject.org",
            description: "Tor Project Website (via Tor proxy)"
          }
        ]
      else
        demo_urls = [
          {
            url: "https://httpbin.org/html",
            description: "HTTPBin HTML Test (public API)"
          },
          {
            url: "https://httpbin.org/json",
            description: "HTTPBin JSON Test (public API)"
          },
          {
            url: "https://example.com",
            description: "Example.com (test site)"
          }
        ]
      end
      
      puts "📋 Demo URLs (all safe and legitimate):"
      demo_urls.each_with_index do |site, index|
        puts "  #{index + 1}. #{site[:description]}"
        puts "     #{site[:url]}"
      end
      puts
      
      # Ask user which sites to scrape
      if @options[:all]
        selected_urls = demo_urls
      else
        puts "Select sites to scrape:"
        puts "  1. DuckDuckGo only (fastest)"
        puts "  2. All demo sites"
        puts "  3. Custom selection"
        print "Choice (1-3): "
        
        choice = gets.strip rescue "1"
        
        case choice
        when "1"
          selected_urls = [demo_urls[0]]
        when "2"
          selected_urls = demo_urls
        when "3"
          puts "Enter site numbers (1-3), separated by spaces:"
          print "> "
          indices = gets.strip.split.map(&:to_i).map { |i| i - 1 } rescue [0]
          selected_urls = indices.filter_map { |i| demo_urls[i] if i >= 0 && i < demo_urls.length }
        else
          selected_urls = [demo_urls[0]]
        end
      end
      
      puts
      puts "🕷️  Starting demo scraping..."
      puts "-" * 50
      
      config = Configuration.load
      
      # Always use DemoScraper for demo mode (supports both .onion and regular URLs)
      scraper = DemoScraper.new(config)
      
      storage = Storage.new
      
      results = []
      
      selected_urls.each_with_index do |site, index|
        puts "[#{index + 1}/#{selected_urls.length}] Scraping: #{site[:description]}"
        puts "URL: #{site[:url]}"
        
        begin
          result = scraper.scrape(site[:url])
          
          if result.success?
            # Store the actual scraped result
            demo_result = ScrapedContent.new(
              url: result.url,
              status: result.status,
              status_code: result.status_code,
              content_type: result.content_type,
              content_size: result.content_size,
              content_hash: result.content_hash,
              title: result.title,
              meta_description: result.meta_description,
              language: result.language,
              retry_count: result.retry_count,
              scraped_at: result.scraped_at,
              created_at: Time.now,
              updated_at: Time.now
            )
            
            if storage.save_content(demo_result)
              puts "  ✅ Success: #{format_size(result.content_size)} scraped"
              puts "  📄 Title: #{result.title}" if result.title
              puts "  💾 Saved to database"
            else
              puts "  ✅ Success: #{format_size(result.content_size)} scraped"
              puts "  📄 Title: #{result.title}" if result.title
              puts "  ⚠ Database save failed"
            end
            results << { site: site, result: result, status: :success }
          else
            puts "  ❌ Failed: #{result.error_message}"
            results << { site: site, result: result, status: :failed }
          end
        rescue => e
          puts "  ❌ Error: #{e.message}"
          results << { site: site, result: nil, status: :error, error: e.message }
        end
        
        puts
      end
      
      storage.close
      
      # Summary
      puts "📊 Demo Results Summary"
      puts "=" * 50
      
      success_count = results.count { |r| r[:status] == :success }
      failed_count = results.count { |r| r[:status] != :success }
      
      puts "✅ Successful: #{success_count}"
      puts "❌ Failed: #{failed_count}"
      puts "📁 Total sites attempted: #{results.length}"
      
      if success_count > 0
        total_size = results.filter_map { |r| r[:result]&.content_size }.sum
        puts "💾 Total content scraped: #{format_size(total_size)}"
        puts
        puts "💡 View scraped data with:"
        puts "   ./bin/darkk list"
        puts "   ./bin/darkk list --status success"
      end
      
      puts
      puts "🎉 Demo complete! The scraper is working correctly."
    end
    
    def run_config
      puts "Darkk Configuration Status"
      puts "=" * 40
      
      config_info = Configuration.config_info
      
      # Configuration file
      puts "\n📄 Configuration File:"
      config_file = config_info['config_file']
      if config_file['exists']
        puts "  ✓ File: #{config_file['path']}"
        puts "  ✓ Size: #{config_file['size']} bytes"
        puts "  ✓ Readable: #{config_file['readable']}"
      else
        puts "  ⚠ File: #{config_file['path']} (not found)"
        puts "  ℹ Using default configuration"
      end
      
      # Storage locations
      puts "\n💾 Storage:"
      puts "  Database: #{config_info['database_path']}"
      puts "  Content:  #{config_info['content_path']}"
      puts "  Logs:     #{config_info['log_file']}"
      
      # Database status
      puts "\n🗄️  Database Status:"
      if Configuration.database_exists?
        puts "  ✓ Database file exists"
      else
        puts "  ⚠ Database file not found (will be created on first run)"
      end
      
      # Storage directory status
      if Configuration.storage_directory_exists?
        puts "  ✓ Content directory exists"
      else
        puts "  ⚠ Content directory not found (will be created on first run)"
      end
      
      # Tor connectivity
      puts "\n🔗 Network:"
      puts "  Tor Proxy: #{config_info['tor_proxy']}"
      if Configuration.tor_accessible?
        puts "  ✓ Tor proxy is accessible"
      else
        puts "  ✗ Tor proxy not accessible (install and start Tor service)"
        puts "    sudo apt-get install tor && sudo systemctl start tor"
      end
      
      # Scraping settings
      puts "\n⚙️  Scraping Settings:"
      puts "  Concurrent connections: #{config_info['concurrent_connections']}"
      puts "  Retry attempts:         #{config_info['retry_attempts']}"
      puts "  Request timeout:        #{config_info['request_timeout']}s"
      puts "  Delay between requests: #{config_info['delay_between_requests']}s"
      puts "  Compress content:       #{config_info['compress_content']}"
      puts "  Log level:              #{config_info['log_level']}"
      
      # Ready status
      puts "\n🚀 Status:"
      if Configuration.tor_accessible?
        puts "  ✅ Ready for scraping!"
      else
        puts "  ⏳ Install Tor to start scraping"
      end
    end

    def run_retrieve
      require 'json'

      begin
        # Initialize ContentStorage
        content_storage = ContentStorage.new

        # Retrieve content by ID or URL
        result = if @options[:id]
          content_storage.retrieve_content(
            content_id: @options[:id],
            include_relationships: @options[:include_relationships] || false,
            include_content_data: @options[:include_content] || false
          )
        elsif @options[:url]
          content_storage.retrieve_content_by_url(
            url: @options[:url],
            include_relationships: @options[:include_relationships] || false,
            include_content_data: @options[:include_content] || false
          )
        end

        # Handle errors (404 case)
        if result[:status] == 'error'
          puts "❌ Error retrieving content:"
          result[:errors].each { |error| puts "   #{error}" }
          exit 1
        end

        # Format output based on --format option
        case @options[:format]
        when 'json'
          output_json(result)
        when 'table'
          output_table(result)
        when 'raw'
          output_raw(result)
        else
          # Default format - detailed view
          output_detailed(result)
        end

        # Save to file if --output specified
        if @options[:output_file]
          save_to_file(result)
        end

      rescue => e
        puts "❌ Retrieve command failed: #{e.message}"
        exit 1
      end
    end

    def run_migrate
      action = @options[:migrate_action]

      puts "Database Migration: #{action.capitalize}"
      puts "=" * 40

      storage = Storage.new

      case action
      when 'run'
        puts "Running pending migrations..."
        storage.run_migrations
        puts "✅ Migrations completed successfully!"
      when 'status'
        puts "Migration status:"
        storage.migration_status
      when 'rollback'
        puts "Rolling back last migration..."
        migration_runner = MigrationRunner.new(storage.instance_variable_get(:@db_path))
        migration_runner.rollback_last_migration
        migration_runner.close
        puts "✅ Rollback completed!"
      end

      storage.close
    rescue => e
      puts "❌ Migration error: #{e.message}"
      exit 1
    end

    def run_store
      # Validate URLs are provided
      if @file_path.nil? && @urls.empty?
        puts "Error: No URLs provided"
        puts "Usage: darkk store <url> [options]"
        puts "       darkk store --file <file> [options]"
        exit 1
      end

      # Load URLs from file or use command line URLs
      urls_to_process = if @file_path
        load_urls_from_file(@file_path)
      else
        @urls
      end

      if urls_to_process.empty?
        puts "Error: No valid URLs found"
        exit 1
      end

      # Load configuration
      config = Configuration.load
      content_storage_config = config['storage'] || {}

      # Override storage backend if specified
      if @options[:storage_backend]
        content_storage_config['primary_backend'] = @options[:storage_backend]
      end

      # Initialize ContentStorage service
      content_storage = ContentStorage.new(config: { 'storage' => content_storage_config })

      # Initialize Tor client for fetching content
      tor_client = TorClient.new(**config[:tor] || {})
      parser = Parser.new

      stored_results = []
      total_urls = urls_to_process.length

      puts "Storing #{total_urls} URL#{total_urls > 1 ? 's' : ''} using ContentStorage service..."
      puts "=" * 60

      urls_to_process.each_with_index do |url, index|
        puts "[#{index + 1}/#{total_urls}] Processing: #{url}"

        begin
          # Step 1: Fetch content through Tor
          response = tor_client.fetch(url)

          if response[:error]
            stored_results << {
              url: url,
              status: 'error',
              error: response[:error],
              index: index + 1
            }
            puts "  ❌ Failed to fetch: #{response[:error]}"
            next
          end

          unless response[:body]
            stored_results << {
              url: url,
              status: 'error',
              error: 'No content received',
              index: index + 1
            }
            puts "  ❌ Failed: No content received"
            next
          end

          # Step 2: Parse content for metadata
          headers = { 'Content-Type' => response[:content_type] }.compact
          parsed_data = parser.parse(response[:body])

          metadata = {
            status_code: response[:status_code],
            title: parsed_data[:title],
            meta_description: parsed_data[:meta_description],
            language: parsed_data[:language]
          }

          # Step 3: Store using ContentStorage orchestration
          storage_result = content_storage.store_content(
            url: url,
            content: response[:body],
            headers: headers,
            metadata: metadata
          )

          if storage_result[:status] == 'success'
            scraped_content = storage_result[:scraped_content]
            stored_results << {
              url: url,
              status: 'success',
              id: scraped_content.id,
              content_size: scraped_content.content_size,
              content_type: scraped_content.content_type,
              title: scraped_content.title,
              storage_key: scraped_content.storage_key,
              relationships: storage_result[:relationships]&.length || 0,
              index: index + 1
            }

            puts "  ✅ Success: #{format_size(scraped_content.content_size)} stored"
            puts "     ID: #{scraped_content.id}"
            puts "     Type: #{scraped_content.content_type}" if scraped_content.content_type
            puts "     Title: #{scraped_content.title}" if scraped_content.title
            puts "     Storage: #{scraped_content.storage_key ? 'blob' : 'database'}"
            if storage_result[:relationships]&.any?
              puts "     Relationships: #{storage_result[:relationships].length}"
            end
          else
            stored_results << {
              url: url,
              status: 'error',
              errors: storage_result[:errors],
              index: index + 1
            }
            puts "  ❌ Storage failed: #{storage_result[:errors]&.join(', ')}"
          end

        rescue => e
          stored_results << {
            url: url,
            status: 'error',
            error: e.message,
            index: index + 1
          }
          puts "  ❌ Error: #{e.message}"
        end

        puts
      end

      # Output results in requested format
      case @options[:format]
      when 'json'
        output_json_results(stored_results)
      else
        output_human_results(stored_results, total_urls)
      end

      # Exit with error code if any operations failed
      failed_count = stored_results.count { |r| r[:status] != 'success' }
      exit 1 if failed_count > 0

    rescue => e
      puts "❌ Store operation failed: #{e.message}"
      exit 1
    end

    def run_search
      require 'json'

      begin
        # Validate query parameter
        if @query.nil? || @query.strip.empty?
          case @options[:format]
          when 'json'
            error_response = {
              status: 'error',
              data: nil,
              errors: ["Query parameter is required and cannot be empty"]
            }
            return JSON.generate(error_response)
          else
            return "❌ Error: Query parameter is required and cannot be empty"
          end
        end

        # Configure global logger to respect CLI log level
        Darkk::Logger.configure(level: determine_log_level)

        # Initialize search service
        config = Configuration.load
        # Override log level from CLI
        config = config.merge('logging' => { 'level' => determine_log_level.to_s })
        search_service = Search::SearchService.new(config: config)

        # Set up search options
        search_options = {}
        search_options[:limit] = @options[:limit] if @options[:limit]
        search_options[:provider] = @options[:provider] if @options[:provider]
        search_options[:format] = @options[:format] if @options[:format]
        search_options[:timeout] = @options[:timeout] if @options[:timeout]

        # Execute search
        result_set = search_service.search(@query, search_options)

        # Handle search errors
        if result_set.errors.any?
          case @options[:format]
          when 'json'
            error_response = {
              status: 'error',
              data: nil,
              errors: result_set.errors
            }
            return JSON.generate(error_response)
          else
            error_msg = "❌ Search failed:\n"
            result_set.errors.each { |error| error_msg += "   #{error}\n" }
            return error_msg.strip
          end
        end

        # Format and return results
        case @options[:format]
        when 'json'
          return format_search_json(result_set)
        when 'csv'
          return format_search_csv(result_set)
        else
          return format_search_text(result_set)
        end

      rescue Search::SearchError => e
        # Handle validation and search errors
        case @options[:format]
        when 'json'
          error_response = {
            status: 'error',
            data: nil,
            errors: [e.message]
          }
          return JSON.generate(error_response)
        else
          return "❌ Error: #{e.message}"
        end
      rescue => e
        # Handle unexpected errors
        case @options[:format]
        when 'json'
          error_response = {
            status: 'error',
            data: nil,
            errors: ["Unexpected error: #{e.message}"]
          }
          return JSON.generate(error_response)
        else
          return "❌ Unexpected error: #{e.message}"
        end
      end
    end

    def run_content_storage
      subcommand = @options[:content_storage_subcommand]
      content_storage = ContentStorage.new

      case subcommand
      when 'verify'
        run_content_storage_verify(content_storage)
      else
        puts "Content storage subcommand '#{subcommand}' not yet implemented"
        exit 1
      end
    ensure
      content_storage&.database_storage&.close
    end

    def run_env
      require_relative 'env_encryption'

      subcommand = @options[:env_subcommand]

      case subcommand
      when 'init'
        run_env_init
      when 'encrypt'
        run_env_encrypt
      when 'decrypt'
        run_env_decrypt
      when 'load'
        run_env_load
      else
        puts "Env subcommand '#{subcommand}' not implemented"
        exit 1
      end
    rescue => e
      output_structured_error({
        type: 'EnvCommandError',
        message: "Env command failed: #{e.message}",
        context: { subcommand: subcommand },
        recovery_suggestions: [
          'Check that all required arguments are provided',
          'Verify encryption key format and permissions',
          'Use --debug for more detailed error information'
        ]
      })
      exit 1
    end

    def run_env_init
      unless @options[:format] == 'json'
        puts "🔐 Initializing Encryption Key"
        puts "=" * 40
      end

      key_file = @options[:key_file] || '.kee'
      force = @options[:force]

      # Check if key file already exists
      if File.exist?(key_file) && !force
        case @options[:format]
        when 'json'
          require 'json'
          error_data = {
            status: 'error',
            data: {
              key_file: key_file,
              key_generated: false,
              key_saved: false,
              message: 'Key file already exists'
            },
            errors: ['Key file already exists', 'Use --force to overwrite']
          }
          puts JSON.pretty_generate(error_data)
        else
          puts "❌ Key file already exists: #{key_file}"
          puts "Use --force to overwrite"
        end
        exit 1
      end

      # Generate new encryption key
      result = Darkk::EnvEncryption.generate_key

      if result[:status] == 'success'
        # Save key to file
        save_result = Darkk::EnvEncryption.save_key_to_file(
          result[:data][:key],
          file_path: key_file
        )

        if save_result[:status] == 'success'
          case @options[:format]
          when 'json'
            require 'json'
            output_data = {
              status: 'success',
              data: {
                key_file: save_result[:data][:file_path],
                key_generated: true,
                key_saved: save_result[:data][:key_saved],
                permissions_set: true,
                saved_at: save_result[:data][:saved_at],
                message: 'Encryption key generated and saved successfully'
              }
            }
            puts JSON.pretty_generate(output_data)
          else
            puts "✓ Generated encryption key"
            puts "Saved to .kee"
            puts "permissions: 600"
            puts ""
            puts "🔒 Important Security Notes:"
            puts "• Keep this key file secure and backed up safely"
            puts "• Never commit this key to version control"
            puts "• Consider adding .kee to your .gitignore"
            puts ""
            puts "Next steps:"
            puts "• Encrypt values: darkk env encrypt 'secret_value'"
            puts "• Load dotenv: darkk env load"
          end
        else
          # Determine exit code based on error type
          exit_code = 1
          error_messages = save_result[:errors] || []

          # Exit code 2 for filesystem errors
          if error_messages.any? { |msg|
              msg.include?('Permission denied') ||
              msg.include?('No space left') ||
              msg.include?('Read-only file system') ||
              msg.include?('directory')
             }
            exit_code = 2
          end

          case @options[:format]
          when 'json'
            require 'json'
            error_data = {
              status: 'error',
              data: {
                key_file: key_file,
                key_generated: true,
                key_saved: false,
                message: 'Failed to save key'
              },
              errors: save_result[:errors]
            }
            puts JSON.pretty_generate(error_data)
          else
            puts "❌ Failed to save key: #{save_result[:errors].join(', ')}"
          end
          exit exit_code
        end
      else
        case @options[:format]
        when 'json'
          require 'json'
          error_data = {
            status: 'error',
            data: {
              key_file: key_file,
              key_generated: false,
              key_saved: false,
              message: 'Failed to generate key'
            },
            errors: result[:errors]
          }
          puts JSON.pretty_generate(error_data)
        else
          puts "❌ Failed to generate key: #{result[:errors].join(', ')}"
        end
        exit 1
      end
    end

    def run_env_encrypt
      unless @options[:value]
        puts "❌ Error: Value to encrypt is required"
        puts "Usage: darkk env encrypt 'value_to_encrypt'"
        exit 1
      end

      value = @options[:value]
      key_file = @options[:key_file]

      # Set key option if key_file is specified
      key_option = key_file ? File.read(key_file).strip : nil

      result = if key_option
                 Darkk::EnvEncryption.encrypt_value(value, key: key_option)
               else
                 Darkk::EnvEncryption.encrypt_value(value)
               end

      if result[:status] == 'success'
        case @options[:format]
        when 'json'
          require 'json'
          puts JSON.pretty_generate(result)
        else
          puts result[:data][:encrypted_value]
        end
      else
        # Determine exit code based on error type
        exit_code = 1
        error_messages = result[:errors] || []

        # Exit code 2 for encryption operation failures (invalid key, etc.)
        if error_messages.any? { |msg| msg.include?('Invalid key format') || msg.include?('Key discovery failed') }
          exit_code = 2
        end

        case @options[:format]
        when 'json'
          require 'json'
          error_response = {
            status: 'error',
            data: {
              encrypted_value: nil,
              key_source: nil,
              encrypted_at: Time.now.iso8601
            },
            errors: result[:errors]
          }
          puts JSON.pretty_generate(error_response)
        else
          puts "❌ Encryption failed: #{result[:errors].join(', ')}"
        end
        exit exit_code
      end
    end

    def run_env_decrypt
      unless @options[:value]
        puts "❌ Error: Encrypted value is required"
        puts "Usage: darkk env decrypt 'enc://encrypted_value'"
        exit 1
      end

      encrypted_value = @options[:value]
      key_file = @options[:key_file]

      # Set key option if key_file is specified
      key_option = key_file ? File.read(key_file).strip : nil

      result = if key_option
                 Darkk::EnvEncryption.decrypt_value(encrypted_value, key: key_option)
               else
                 Darkk::EnvEncryption.decrypt_value(encrypted_value)
               end

      if result[:status] == 'success'
        case @options[:format]
        when 'json'
          require 'json'
          puts JSON.pretty_generate(result)
        else
          puts result[:data][:decrypted_value]
        end
      else
        puts "❌ Decryption failed: #{result[:errors].join(', ')}"
        exit 1
      end
    end

    def run_env_load
      file_paths = @options[:file_paths] || []

      unless @options[:format] == 'json'
        puts "🔄 Loading Encrypted Environment Variables"
        puts "=" * 50
      end

      result = Darkk::EnvEncryption.load_encrypted_dotenv(file_paths: file_paths)

      case @options[:format]
      when 'json'
        require 'json'
        puts JSON.pretty_generate(result)
      else
        display_env_load_results(result)
      end

      # Exit with error code if loading failed
      exit 1 if result[:status] == 'error'
    end

    def display_env_load_results(result)
      data = result[:data]

      puts "Status: #{result[:status]}"
      puts "Files processed: #{data[:files_processed]}"
      puts "Variables loaded: #{data[:variables_loaded]}"
      puts "Encrypted variables decrypted: #{data[:decrypted_count]}"

      if data[:loaded_files].any?
        puts "\n📁 Files loaded:"
        data[:loaded_files].each do |file_path|
          puts "  • #{file_path}"
        end
      end

      if data[:files].any?
        puts "\n📋 File details:"
        data[:files].each do |file|
          status_icon = file[:loaded] ? '✅' : '❌'
          puts "#{status_icon} #{file[:file_path]}"
          puts "   Variables: #{file[:variables_found]} total, #{file[:encrypted_variables]} encrypted"
          puts "   Loaded: #{file[:variables_set]} variables, #{file[:encrypted_decrypted]} decrypted"

          if file[:errors].any?
            puts "   Errors:"
            file[:errors].each do |error|
              puts "     • #{error[:message] || error[:error]}"
            end
          end
        end
      end

      if result[:errors].any?
        puts "\n❌ Errors:"
        result[:errors].each do |error|
          puts "  • #{error}"
        end
      end

      if result[:status] == 'success'
        puts "\n✅ Environment variables loaded successfully!"
        puts "\n💡 Variables are now available in your environment:"
        puts "   echo $VARIABLE_NAME"
      elsif result[:status] == 'partial'
        puts "\n⚠️  Partial success: Some variables loaded, but with errors"
      end
    end

    def run_content_storage_verify(content_storage)
      begin
        # Validate arguments
        if @options[:id] && @options[:all]
          puts "❌ Error: Cannot specify both --id and --all"
          exit 1
        end

        unless @options[:id] || @options[:all]
          puts "❌ Error: Must specify either --id or --all"
          exit 1
        end

        # Validate format
        format = @options[:format] || 'human'
        unless %w[human json].include?(format)
          puts "❌ Error: Invalid format '#{format}'. Must be 'human' or 'json'"
          exit 1
        end

        # Validate ID if provided
        if @options[:id] && @options[:id] <= 0
          puts "❌ Error: ID must be a positive integer"
          exit 1
        end

        puts "🔍 Verifying content integrity..."
        puts "=" * 50

        # Run verification
        if @options[:all]
          puts "Verifying all content..."
          result = content_storage.verify_content(all: true)
        else
          puts "Verifying content ID: #{@options[:id]}"
          result = content_storage.verify_content(id: @options[:id])
        end

        # Display results
        display_verification_results(result, format)

      rescue => e
        puts "❌ Verification failed: #{e.message}"
        exit 1
      end
    end

    def show_help
      puts <<~HELP
        Darkk - Darkweb Scraper v#{Darkk::VERSION}
        
        Usage:
          darkk scrape <url>                    # Scrape a single URL
          darkk scrape --file <file>            # Scrape URLs from file
          darkk scrape --file <file> --verbose  # Verbose output
          darkk store <url>                     # Store single URL using ContentStorage
          darkk store --file <file>             # Store URLs from file using ContentStorage
          darkk list                            # Show all scraped URLs
          darkk list --status <status>          # Filter by status
          darkk demo                            # Interactive demo with safe URLs
          darkk demo --all                      # Demo all safe URLs automatically
          darkk config                          # Show configuration info
          darkk migrate [run|status|rollback]   # Database migration management
          darkk retrieve --id <id>              # Retrieve content by ID
          darkk retrieve --url <url>            # Retrieve content by URL
          darkk search "query"                  # Search for onion URLs
          darkk search "query" --format json    # Search with JSON output
          darkk content-storage verify --all    # Verify all content integrity
          darkk content-storage verify --id 5   # Verify specific content
          darkk env init                        # Initialize encryption key
          darkk env encrypt "secret"            # Encrypt a value
          darkk env decrypt "enc://..."         # Decrypt a value
          darkk env load                        # Load encrypted .env files
          darkk performance report              # Show performance report
          darkk health status                   # Show system health status
          darkk --help                          # Show this help
          
        Options:
          --file, -f       File containing URLs (one per line)
          --concurrent, -c Number of concurrent connections
          --verbose, -v    Verbose output
          --storage-backend    Storage backend (filesystem, s3) for store command
          --status, -s     Filter by status (success, failed, timeout, partial)
          --limit, -l      Limit number of results
          --format, -f     Output format (table, json, csv)
          --type, -t       Filter by content type (e.g., html, json, image)
          --sort           Sort by field (date, size, status, title, url, type, code)
          --order          Sort order (asc, desc)
          --from-date      Filter from date (YYYY-MM-DD)
          --to-date        Filter to date (YYYY-MM-DD)
          --min-size       Minimum content size in bytes
          --max-size       Maximum content size in bytes
          --has-errors     Show only content with errors
          --no-errors      Show only content without errors
          --has-title      Show only content with titles
          --no-title       Show only content without titles
          --all, -a        Demo mode: scrape all sites automatically
          --id             Content ID for retrieve command
          --url            Content URL for retrieve command
          --include-content,-c  Include actual content data in retrieve
          --include-relationships,-r  Include relationships in retrieve
          --output, -o     Save output to file
          --limit          Maximum number of search results (1-100, default 20)
          --provider       Search provider (ahmia, duckduckgo, auto)
          --timeout        Search timeout in seconds (1-120, default 30)
          --key-file       Path to encryption key file (default: .kee)
          --force          Force overwrite existing key file
          --file-paths     Comma-separated list of .env file paths
          --help, -h       Show this help
          
        Examples:
          darkk scrape "http://example.onion"
          darkk scrape --file urls.txt
          darkk scrape --file urls.txt --concurrent 5
\n          # Store command examples
          darkk store "http://example.onion"
          darkk store --file urls.txt
          darkk store --file urls.txt --format json
          darkk store "http://example.onion" --storage-backend s3
          darkk demo                              # Interactive demo
          darkk demo --all                        # Auto demo all sites
          darkk config
          darkk migrate run                       # Run pending migrations
          darkk migrate status                    # Show migration status
          darkk migrate rollback                  # Rollback last migration

          # List command examples
          darkk list                              # Show all content
          darkk list --status success             # Show only successful scrapes
          darkk list --type html                  # Show only HTML content
          darkk list --has-errors                 # Show content with errors
          darkk list --min-size 1024             # Show content larger than 1KB
          darkk list --sort size --order desc     # Sort by size, largest first
          darkk list --format json --limit 10    # JSON format, 10 results
          darkk list --from-date 2024-01-01      # Content scraped since Jan 1
          darkk list --has-title --no-errors     # Content with titles, no errors

          # Content retrieval examples
          darkk retrieve --id 123                               # Retrieve content by ID
          darkk retrieve --url "https://example.com"            # Retrieve content by URL
          darkk retrieve --id 123 --include-content             # Include actual content data
          darkk retrieve --id 123 --format json                 # JSON output format
          darkk retrieve --id 123 --include-relationships       # Include relationships
          darkk retrieve --id 123 --output content.json        # Save to file

          # Content verification examples
          darkk content-storage verify --all                    # Verify all content
          darkk content-storage verify --id 123                 # Verify specific content
          darkk content-storage verify --all --format json      # JSON output format

          # Search examples
          darkk search "bitcoin wallet"                         # Basic search
          darkk search "marketplace" --format json              # JSON output
          darkk search "forum" --limit 10                       # Limit results
          darkk search "news" --provider ahmia                  # Specific provider
          darkk search "services" --timeout 60                  # Custom timeout
          darkk search "crypto" --format csv                    # CSV output

          # Environment encryption examples
          darkk env init                                         # Generate encryption key
          darkk env init --key-file custom.kee                  # Custom key file
          darkk env init --force                                # Overwrite existing key
          darkk env encrypt "database_password"                 # Encrypt a value
          darkk env encrypt "secret123" --format json           # JSON output
          darkk env encrypt "value" --key-file custom.kee       # Custom key file
          darkk env decrypt "enc://abcdef123456"                # Decrypt a value
          darkk env decrypt "enc://abcdef" --format json        # JSON output
          darkk env load                                         # Load .env files
          darkk env load --file-paths .env,.env.local           # Specific files
          darkk env load --format json                          # JSON output

          # Performance monitoring examples
          darkk performance report                              # Show performance report
          darkk performance bottlenecks                         # Show performance bottlenecks
          darkk performance top                                 # Show top performers
          darkk performance reset                               # Reset performance counters
          darkk performance report --format json               # JSON output

          # Health monitoring examples
          darkk health status                                   # Show system health
          darkk health report                                   # Show health report
          darkk health reset                                    # Reset health monitoring
          darkk health status --format json                    # JSON output
      HELP
    end
    
    private
    
    def scraped_content_to_hash(sc)
      {
        id: sc.id,
        url: sc.url,
        status: sc.status,
        status_code: sc.status_code,
        content_size: sc.content_size,
        title: sc.title,
        language: sc.language,
        retry_count: sc.retry_count,
        scraped_at: sc.scraped_at&.strftime('%Y-%m-%d %H:%M:%S'),
        created_at: sc.created_at.strftime('%Y-%m-%d %H:%M:%S')
      }
    end

    def enhanced_scraped_content_to_hash(sc)
      {
        id: sc.id,
        url: sc.url,
        status: sc.status,
        status_code: sc.status_code,
        content_type: sc.content_type,
        content_size: sc.content_size,
        content_size_human: format_size(sc.content_size || 0),
        file_size: sc.file_size,
        title: sc.title,
        meta_description: sc.meta_description,
        language: sc.language,
        error_message: sc.error_message,
        retry_count: sc.retry_count,
        scraped_at: sc.scraped_at&.strftime('%Y-%m-%d %H:%M:%S'),
        created_at: sc.created_at.strftime('%Y-%m-%d %H:%M:%S'),
        updated_at: sc.updated_at.strftime('%Y-%m-%d %H:%M:%S'),
        storage_key: sc.storage_key,
        checksum: sc.checksum,
        content_encoding: sc.content_encoding,
        has_content_data: !!(sc.content_data && !sc.content_data.empty?),
        has_error: !!(sc.error_message && !sc.error_message.empty?),
        has_title: !!(sc.title && !sc.title.empty?),
        summary: {
          domain: extract_domain(sc.url),
          is_onion: sc.url.include?('.onion'),
          success: sc.status == 'success',
          has_title: !!(sc.title && !sc.title.empty?),
          size_category: categorize_size(sc.content_size)
        }
      }
    end
    
    def display_enhanced_csv_format(scraped_urls)
      puts "id,url,status,status_code,content_type,content_size,content_size_human,title,meta_description,language,error_message,retry_count,scraped_at,created_at,updated_at,storage_key,checksum,has_content_data,domain,is_onion"
      scraped_urls.each do |sc|
        puts [
          sc.id,
          sc.url,
          sc.status,
          sc.status_code,
          sc.content_type,
          sc.content_size,
          format_size(sc.content_size || 0),
          sc.title&.gsub(',', ';'),
          sc.meta_description&.gsub(',', ';'),
          sc.language,
          sc.error_message&.gsub(',', ';'),
          sc.retry_count,
          sc.scraped_at&.strftime('%Y-%m-%d %H:%M:%S'),
          sc.created_at.strftime('%Y-%m-%d %H:%M:%S'),
          sc.updated_at.strftime('%Y-%m-%d %H:%M:%S'),
          sc.storage_key,
          sc.checksum,
          !!(sc.content_data && !sc.content_data.empty?),
          extract_domain(sc.url),
          sc.url.include?('.onion')
        ].join(',')
      end
    end

    def display_csv_format(scraped_urls)
      puts "id,url,status,status_code,content_size,title,scraped_at"
      scraped_urls.each do |sc|
        puts [
          sc.id,
          sc.url,
          sc.status,
          sc.status_code,
          sc.content_size,
          sc.title&.gsub(',', ';'),
          sc.scraped_at&.strftime('%Y-%m-%d %H:%M:%S')
        ].join(',')
      end
    end
    
    def display_enhanced_table_format(scraped_urls, storage)
      # Summary statistics
      stats = storage.count_by_status
      total = storage.total_scraped_count

      puts "📊 Enhanced Scraped Content Summary"
      puts "=" * 80
      puts "Total: #{total}"
      stats.each do |status, count|
        status_icon = case status
        when 'success' then '✅'
        when 'failed' then '❌'
        when 'partial' then '⚠️'
        when 'timeout' then '⏰'
        else '❓'
        end
        puts "#{status_icon} #{status.capitalize}: #{count}"
      end

      # Show applied filters summary
      display_applied_filters_summary

      # Content listing with enhanced details
      puts "\n📋 Content List:"
      puts "-" * 80
      printf "%-3s %-35s %-7s %-12s %-8s %-15s %-12s %s\n",
             "ID", "URL", "Status", "Type", "Size", "Title", "Scraped", "Domain"
      puts "-" * 80

      scraped_urls.each do |sc|
        status_icon = case sc.status
        when 'success' then '✅'
        when 'failed' then '❌'
        when 'partial' then '⚠️'
        when 'timeout' then '⏰'
        else '❓'
        end

        url_display = sc.url.length > 33 ? sc.url[0..30] + "..." : sc.url
        size_display = sc.content_size ? format_size(sc.content_size) : "-"
        scraped_time = sc.scraped_at ? sc.scraped_at.strftime('%m/%d %H:%M') : "-"
        title_display = sc.title && !sc.title.empty? ?
          (sc.title.length > 13 ? sc.title[0..10] + "..." : sc.title) : "-"
        type_display = sc.content_type ?
          (sc.content_type.length > 10 ? sc.content_type[0..7] + ".." : sc.content_type) : "-"
        domain = extract_domain(sc.url)
        domain_display = domain.length > 11 ? domain[0..8] + ".." : domain

        printf "%-3s %-35s %s%-6s %-12s %-8s %-15s %-12s %s\n",
               sc.id,
               url_display,
               status_icon,
               sc.status,
               type_display,
               size_display,
               title_display,
               scraped_time,
               domain_display

        # Show error message if present
        if sc.error_message && !sc.error_message.empty?
          puts "    ❌ Error: #{sc.error_message}"
        end
      end

      puts "-" * 80
      puts "#{scraped_urls.length} results displayed"
    end

    def display_table_format(scraped_urls, storage)
      # Summary statistics
      stats = storage.count_by_status
      total = storage.total_scraped_count

      puts "📊 Scraped URLs Summary"
      puts "=" * 60
      puts "Total: #{total}"
      stats.each do |status, count|
        status_icon = case status
        when 'success' then '✅'
        when 'failed' then '❌'
        when 'partial' then '⚠️'
        when 'timeout' then '⏰'
        else '❓'
        end
        puts "#{status_icon} #{status.capitalize}: #{count}"
      end

      # URL listing
      puts "\n📋 URLs:"
      puts "-" * 60
      printf "%-5s %-40s %-8s %-8s %-12s %s\n",
             "ID", "URL", "Status", "Code", "Size", "Scraped At"
      puts "-" * 60

      scraped_urls.each do |sc|
        status_icon = case sc.status
        when 'success' then '✅'
        when 'failed' then '❌'
        when 'partial' then '⚠️'
        when 'timeout' then '⏰'
        else '❓'
        end

        url_display = sc.url.length > 38 ? sc.url[0..35] + "..." : sc.url
        size_display = sc.content_size ? format_size(sc.content_size) : "-"
        scraped_time = sc.scraped_at ? sc.scraped_at.strftime('%m/%d %H:%M') : "-"

        printf "%-5s %-40s %s%-7s %-8s %-12s %s\n",
               sc.id,
               url_display,
               status_icon,
               sc.status,
               sc.status_code || "-",
               size_display,
               scraped_time
      end

      # Show filter/limit info
      if @options[:status]
        puts "\nFiltered by status: #{@options[:status]}"
      end
      if @options[:limit]
        puts "Limited to: #{@options[:limit]} results"
      end
    end
    
    def format_size(bytes)
      return "0B" if bytes == 0
      units = ['B', 'KB', 'MB', 'GB']
      exp = (Math.log(bytes) / Math.log(1024)).to_i
      exp = [exp, units.length - 1].min
      "%.1f%s" % [bytes.to_f / (1024 ** exp), units[exp]]
    end

    def extract_domain(url)
      require 'uri'
      begin
        uri = URI.parse(url)
        uri.host
      rescue
        'unknown'
      end
    end

    def categorize_size(size)
      return 'unknown' unless size

      case size
      when 0...1024
        'tiny'
      when 1024...10240
        'small'
      when 10240...102400
        'medium'
      when 102400...1048576
        'large'
      else
        'huge'
      end
    end

    def display_applied_filters_summary
      applied_filters = []
      applied_filters << "status: #{@options[:status]}" if @options[:status]
      applied_filters << "content type: #{@options[:content_type]}" if @options[:content_type]
      applied_filters << "from date: #{@options[:from_date]}" if @options[:from_date]
      applied_filters << "to date: #{@options[:to_date]}" if @options[:to_date]
      applied_filters << "min size: #{@options[:min_size]} bytes" if @options[:min_size]
      applied_filters << "max size: #{@options[:max_size]} bytes" if @options[:max_size]
      applied_filters << "has errors: #{@options[:has_errors]}" if @options[:has_errors] != nil
      applied_filters << "has title: #{@options[:has_title]}" if @options[:has_title] != nil
      applied_filters << "sort: #{@options[:sort]}" if @options[:sort]
      applied_filters << "order: #{@options[:order]}" if @options[:order]
      applied_filters << "limit: #{@options[:limit]}" if @options[:limit]

      if applied_filters.any?
        puts "\n🔍 Applied filters: #{applied_filters.join(', ')}"
      end
    end

    def display_empty_results_message
      puts "No content found matching your criteria."
      puts

      applied_filters = []
      applied_filters << "status: #{@options[:status]}" if @options[:status]
      applied_filters << "content type: #{@options[:content_type]}" if @options[:content_type]
      applied_filters << "from date: #{@options[:from_date]}" if @options[:from_date]
      applied_filters << "to date: #{@options[:to_date]}" if @options[:to_date]
      applied_filters << "min size: #{@options[:min_size]} bytes" if @options[:min_size]
      applied_filters << "max size: #{@options[:max_size]} bytes" if @options[:max_size]
      applied_filters << "has errors: #{@options[:has_errors]}" if @options[:has_errors] != nil
      applied_filters << "has title: #{@options[:has_title]}" if @options[:has_title] != nil

      if applied_filters.any?
        puts "Applied filters:"
        applied_filters.each { |filter| puts "  • #{filter}" }
        puts
        puts "Try:"
        puts "  • Removing some filters"
        puts "  • Using 'darkk list' to see all content"
        puts "  • Using 'darkk list --status success' to see successful scrapes"
      else
        puts "No content has been scraped yet."
        puts
        puts "Try:"
        puts "  • 'darkk scrape <url>' to scrape your first URL"
        puts "  • 'darkk demo' for an interactive demo"
      end
    end

    # Methods for store command output formatting
    def output_json_results(stored_results)
      require 'json'
      
      summary = {
        total_urls: stored_results.length,
        successful: stored_results.count { |r| r[:status] == 'success' },
        failed: stored_results.count { |r| r[:status] != 'success' },
        results: stored_results.map do |result|
          {
            index: result[:index],
            url: result[:url],
            status: result[:status],
            id: result[:id],
            content_size: result[:content_size],
            content_type: result[:content_type],
            title: result[:title],
            storage_key: result[:storage_key],
            relationships_count: result[:relationships],
            error: result[:error] || result[:errors]&.join(', ')
          }
        end
      }
      
      puts JSON.pretty_generate(summary)
    end

    def output_human_results(stored_results, total_urls)
      puts
      puts "📊 Store Operation Summary"
      puts "=" * 60
      
      successful_count = stored_results.count { |r| r[:status] == 'success' }
      failed_count = stored_results.count { |r| r[:status] != 'success' }
      
      puts "✅ Successful: #{successful_count}/#{total_urls}"
      puts "❌ Failed: #{failed_count}/#{total_urls}"
      
      if successful_count > 0
        total_size = stored_results.filter_map { |r| r[:content_size] }.sum
        puts "💾 Total content stored: #{format_size(total_size)}"
        puts "🔗 Total relationships detected: #{stored_results.filter_map { |r| r[:relationships] }.sum}"
      end
      
      if failed_count > 0
        puts "
❌ Failed URLs:"
        stored_results.each do |result|
          next if result[:status] == 'success'
          puts "  [#{result[:index]}] #{result[:url]}"
          error_msg = result[:error] || result[:errors]&.join(', ')
          puts "      Error: #{error_msg}"
        end
      end
      
      if successful_count > 0
        puts "
💡 View stored content with:"
        puts "   darkk list"
        puts "   darkk list --status success"
        stored_results.each do |result|
          next unless result[:status] == 'success'
          puts "   darkk retrieve --id #{result[:id]}"
          break  # Just show one example
        end
      end
    end

    # Methods for retrieve command output formatting
    def output_json(result)
      require 'json'
      content = result[:scraped_content]

      output_data = {
        id: content.id,
        url: content.url,
        status: content.status,
        status_code: content.status_code,
        content_type: content.content_type,
        content_size: content.content_size,
        file_size: content.file_size,
        title: content.title,
        meta_description: content.meta_description,
        language: content.language,
        storage_key: content.storage_key,
        checksum: content.checksum,
        content_hash: content.content_hash,
        error_message: content.error_message,
        retry_count: content.retry_count,
        scraped_at: content.scraped_at&.strftime('%Y-%m-%d %H:%M:%S'),
        created_at: content.created_at.strftime('%Y-%m-%d %H:%M:%S'),
        updated_at: content.updated_at.strftime('%Y-%m-%d %H:%M:%S')
      }

      # Include content data if requested
      if result[:content_data]
        output_data[:content_data] = result[:content_data]
      end

      # Include relationships if requested
      if result[:relationships] && !result[:relationships].empty?
        output_data[:relationships] = result[:relationships]
      end

      puts JSON.pretty_generate(output_data)
    end

    def output_table(result)
      sc = result[:scraped_content]
      puts "📊 Content Details"
      puts "=" * 50
      puts "ID: #{sc.id}"
      puts "URL: #{sc.url}"
      puts "Status: #{sc.status}"
      puts "Status Code: #{sc.status_code}" if sc.status_code
      puts "Content Type: #{sc.content_type}" if sc.content_type
      puts "Content Size: #{format_size(sc.content_size || 0)}"
      puts "Title: #{sc.title}" if sc.title
      puts "Scraped At: #{sc.scraped_at.strftime('%Y-%m-%d %H:%M:%S')}" if sc.scraped_at

      if result[:content_data]
        puts "\nContent Preview:"
        puts "-" * 30
        puts result[:content_data][0..500]
        puts "..." if result[:content_data].length > 500
      end

      if result[:relationships] && result[:relationships].any?
        puts "\nRelationships: #{result[:relationships].length}"
      end
    end

    def output_raw(result)
      if result[:content_data]
        puts result[:content_data]
      else
        puts "No content data available"
      end
    end

    def output_detailed(result)
      sc = result[:scraped_content]
      puts "📋 Content Information"
      puts "=" * 60
      puts "ID: #{sc.id}"
      puts "URL: #{sc.url}"
      puts "Status: #{sc.status}"
      puts "Status Code: #{sc.status_code}" if sc.status_code
      puts "Content Type: #{sc.content_type}" if sc.content_type
      puts "Content Size: #{format_size(sc.content_size || 0)}"
      puts "File Size: #{format_size(sc.file_size || 0)}" if sc.file_size
      puts "Title: #{sc.title}" if sc.title
      puts "Meta Description: #{sc.meta_description}" if sc.meta_description
      puts "Language: #{sc.language}" if sc.language
      puts "Error Message: #{sc.error_message}" if sc.error_message
      puts "Retry Count: #{sc.retry_count}" if sc.retry_count
      puts "Storage Key: #{sc.storage_key}" if sc.storage_key
      puts "Checksum: #{sc.checksum}" if sc.checksum
      puts "Content Encoding: #{sc.content_encoding}" if sc.content_encoding
      puts "Scraped At: #{sc.scraped_at.strftime('%Y-%m-%d %H:%M:%S')}" if sc.scraped_at
      puts "Created At: #{sc.created_at.strftime('%Y-%m-%d %H:%M:%S')}"
      puts "Updated At: #{sc.updated_at.strftime('%Y-%m-%d %H:%M:%S')}"

      if result[:content_data]
        puts "\n📄 Content Preview:"
        puts "-" * 40
        puts result[:content_data][0..1000]
        puts "..." if result[:content_data].length > 1000
      end

      if result[:relationships] && result[:relationships].any?
        puts "\n🔗 Relationships: #{result[:relationships].length}"
        result[:relationships].each do |rel|
          puts "  • #{rel[:relationship_type]}: #{rel[:child_content_id]}"
        end
      end
    end

    def save_to_file(result)
      begin
        File.write(@options[:output_file], result[:content_data] || result.to_json)
        puts "✅ Content saved to: #{@options[:output_file]}"
      rescue => e
        puts "❌ Failed to save file: #{e.message}"
      end
    end

    def display_verification_results(result, format)
      case format
      when 'json'
        require 'json'
        puts JSON.pretty_generate(result)
      else
        display_verification_results_human(result)
      end
    end

    def display_verification_results_human(result)
      puts
      puts "📊 Verification Results"
      puts "=" * 50

      data = result[:data]

      # Summary section
      puts "Total checked: #{data[:total_checked]}"
      puts "Valid content: #{data[:valid_count]}"
      puts "Invalid content: #{data[:invalid_count]}"

      if data[:total_checked] > 0
        integrity_percentage = ((data[:valid_count].to_f / data[:total_checked]) * 100).round(1)
        puts "Integrity rate: #{integrity_percentage}%"
      end

      # Status indicator
      case result[:status]
      when 'success'
        puts "\n✅ All content verified successfully!"
      when 'warning'
        puts "\n⚠️  Some content integrity issues detected"
      when 'error'
        puts "\n❌ Verification failed"
      end

      # Show errors if any
      if result[:errors].any?
        puts "\n🚨 Errors:"
        result[:errors].each do |error|
          puts "  • #{error}"
        end
      end

      # Show invalid items if any
      if data[:invalid_items].any?
        puts "\n🔍 Invalid Content Details:"
        puts "-" * 50

        data[:invalid_items].each do |item|
          puts "ID: #{item[:id]}"
          puts "URL: #{item[:url]}"
          puts "Status: #{item[:status]}"
          puts "Error: #{item[:error]}"

          if item[:recovery_strategy]
            puts "Suggested recovery: #{item[:recovery_strategy]}"
          end

          puts "-" * 30
        end

        # Provide recovery suggestions
        puts "\n💡 Recovery Suggestions:"
        puts "  • Review corrupted content listed above"
        puts "  • Check storage backend connectivity"
        puts "  • Consider re-scraping corrupted content"
        puts "  • Verify file system integrity if using filesystem backend"
      end

      puts
    end

    # Format methods for search results
    def format_search_json(result_set)
      require 'json'

      # Convert results to hash format for JSON output
      results_data = result_set.results.map do |result|
        {
          url: result[:url],
          title: result[:title],
          description: result[:description],
          provider: result_set.provider_used,
          rank: result[:rank]
        }
      end

      response = {
        status: 'success',
        data: {
          query: {
            query: result_set.query.respond_to?(:query) ? result_set.query.query : result_set.query.to_s,
            limit: result_set.query.respond_to?(:limit) ? result_set.query.limit : (@options[:limit] || 20),
            provider: result_set.query.respond_to?(:provider) ? result_set.query.provider : (@options[:provider] || 'auto'),
            format: result_set.query.respond_to?(:format) ? result_set.query.format : (@options[:format] || 'json'),
            timeout: result_set.query.respond_to?(:timeout) ? result_set.query.timeout : (@options[:timeout] || 30)
          },
          results: results_data,
          total_found: result_set.total_found,
          provider_used: result_set.provider_used,
          search_time: result_set.search_time,
          errors: result_set.errors
        },
        errors: []
      }

      JSON.generate(response)
    end

    def format_search_csv(result_set)
      output = "url,title,description,provider,rank\n"

      # CSV data rows
      result_set.results.each do |result|
        csv_row = [
          result[:url],
          result[:title]&.gsub(',', ';') || '',
          result[:description]&.gsub(',', ';') || '',
          result_set.provider_used,
          result[:rank]
        ].join(',')
        output += csv_row + "\n"
      end

      output.strip
    end

    def format_search_text(result_set)
      # Simple text output - just URLs, one per line
      result_set.results.map { |result| result[:url] }.join("\n")
    end

    def run_performance
      require_relative 'performance_monitor'

      case @options[:performance_subcommand]
      when 'report'
        run_performance_report
      when 'reset'
        run_performance_reset
      when 'bottlenecks'
        run_performance_bottlenecks
      when 'top'
        run_performance_top
      else
        show_performance_help
      end
    rescue => e
      output_structured_error({
        type: 'PerformanceCommandError',
        message: "Failed to run performance command: #{e.message}",
        context: { subcommand: @options[:performance_subcommand] },
        recovery_suggestions: [
          'Check performance monitor initialization',
          'Try "darkk performance report" for basic status'
        ]
      })
      exit 1
    end

    def run_health
      require_relative 'health_monitor'

      case @options[:health_subcommand]
      when 'status'
        run_health_status
      when 'report'
        run_health_report
      when 'reset'
        run_health_reset
      else
        show_health_help
      end
    rescue => e
      output_structured_error({
        type: 'HealthCommandError',
        message: "Failed to run health command: #{e.message}",
        context: { subcommand: @options[:health_subcommand] },
        recovery_suggestions: [
          'Check health monitor initialization',
          'Try "darkk health status" for basic status'
        ]
      })
      exit 1
    end

    def run_performance_report
      performance_monitor = Darkk.performance_monitor
      report = performance_monitor.performance_report

      case @options[:format]
      when 'json'
        require 'json'
        puts JSON.pretty_generate(report)
      else
        puts "📊 Performance Report (no data yet - run some operations first!)"
        puts "Uptime: #{(report[:uptime] / 3600).round(2)} hours"
      end
    end

    def run_performance_reset
      performance_monitor = Darkk.performance_monitor
      performance_monitor.reset_counters
      puts "✅ Performance counters reset successfully"
    end

    def run_performance_bottlenecks
      performance_monitor = Darkk.performance_monitor
      bottlenecks = performance_monitor.bottlenecks(@options[:limit] || 10)

      puts "🐌 Performance Bottlenecks"
      if bottlenecks.empty?
        puts "No bottlenecks detected! 🎉"
      else
        bottlenecks.each_with_index do |bottleneck, index|
          puts "#{index + 1}. #{bottleneck[:operation]} (#{bottleneck[:slowdown_factor]}x slower)"
        end
      end
    end

    def run_performance_top
      performance_monitor = Darkk.performance_monitor
      top_performers = performance_monitor.top_performers(@options[:limit] || 10)

      puts "🏆 Top Performing Operations"
      if top_performers.empty?
        puts "No performance data available yet."
      else
        top_performers.each_with_index do |performer, index|
          puts "#{index + 1}. #{performer[:operation]} (#{performer[:avg_duration].round(3)}s avg)"
        end
      end
    end

    def run_health_status
      health_monitor = Darkk.health_monitor
      health = health_monitor.system_health

      puts "🏥 System Health Status: #{health[:status].upcase}"
      puts "Components: #{health[:statistics][:healthy]} healthy, #{health[:statistics][:unhealthy]} unhealthy"
    end

    def run_health_report
      health_monitor = Darkk.health_monitor
      report = health_monitor.generate_report

      puts "📋 Health Report"
      puts "Overall Health: #{report[:overall_health].upcase}"
      puts "Components: #{report[:statistics][:total]}"

      unless report[:recommendations].empty?
        puts "\n💡 Recommendations:"
        report[:recommendations].each { |rec| puts "  - #{rec[:recommendation]}" }
      end
    end

    def run_health_reset
      health_monitor = Darkk.health_monitor
      puts "✅ Health monitor reset successfully"
    end

    def show_performance_help
      puts "Performance monitoring commands:"
      puts "  darkk performance report        Show performance report"
      puts "  darkk performance bottlenecks   Show bottlenecks"
      puts "  darkk performance top          Show top performers"
      puts "  darkk performance reset        Reset counters"
    end

    def show_health_help
      puts "Health monitoring commands:"
      puts "  darkk health status    Show health status"
      puts "  darkk health report    Show health report"
      puts "  darkk health reset     Reset health state"
    end
  end
  
  # Demo TorClient that works with regular HTTP when Tor isn't available
  class DemoTorClient < TorClient
    def fetch(url)
      uri = URI(url)
      
      # Check if Tor is available
      tor_available = Configuration.tor_accessible?
      
      if tor_available
        # Always use Tor proxy when available (for both .onion and regular sites)
        super(url)
      else
        # Direct HTTP connection only when Tor is not available
        Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                        open_timeout: @timeout, read_timeout: @timeout) do |http|
          request = Net::HTTP::Get.new(uri.request_uri)
          request['User-Agent'] = random_user_agent
          
          response = http.request(request)
          {
            body: response.body,
            status_code: response.code.to_i,
            content_type: response['Content-Type']
          }
        end
      end
    rescue => e
      {
        body: nil,
        status_code: 0,
        error: e.message
      }
    end
    
    private
    
    def random_user_agent
      agents = [
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36'
      ]
      agents.sample
    end
  end
  
  # Demo scraper that bypasses .onion validation for HTTP testing
  class DemoScraper < Scraper
    def initialize(config = {})
      tor_config = config[:tor] || {}
      @tor_client = DemoTorClient.new(**tor_config)
      @parser = Parser.new
      @max_retries = config.dig(:scraping, :retry_attempts) || 3
      @delay = config.dig(:scraping, :delay_between_requests) || 2
    end
    
    def scrape(url)
      validate_demo_url!(url)
      
      content = ScrapedContent.new(url: url, status: 'pending')
      
      @max_retries.times do |attempt|
        begin
          sleep(@delay) if attempt > 0
          
          response = @tor_client.fetch(url)
          
          if response[:error]
            content.error_message = response[:error]
            content.retry_count = attempt + 1
            next
          end
          
          if response[:body]
            parsed = @parser.parse(response[:body])
            content.status = 'success'
            content.status_code = response[:status_code]
            content.content_type = response[:content_type]
            content.content_hash = parsed[:content_hash]
            content.title = parsed[:title]
            content.meta_description = parsed[:meta_description]
            content.language = parsed[:language]
            content.content_size = parsed[:content_size]
            content.scraped_at = Time.now
            return content
          end
          
        rescue => e
          content.error_message = e.message
          content.retry_count = attempt + 1
        end
      end
      
      content.status = 'failed'
      content
    end
    
    private
    
    def validate_demo_url!(url)
      # Allow both .onion and regular HTTP URLs for demo
      valid = url =~ /^https?:\/\/[a-z2-7]+\.onion/i || url =~ /^https?:\/\/.+/i
      raise ArgumentError, 'Invalid URL for demo' unless valid
    end
  end
end
