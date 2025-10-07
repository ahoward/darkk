    def run_store
      unless @urls.any? || @file_path
        puts "Error: No URLs provided"
        exit 1
      end

      format = @options[:format] || 'human'

      begin
        # Initialize ContentStorage with optional backend configuration
        config = {}
        if @options[:storage_backend] && @options[:storage_backend] != 'auto'
          config['storage'] = { 'primary_backend' => @options[:storage_backend] }
        end

        content_storage = ContentStorage.new(config: config)

        # Get URLs from file or command line
        urls = @file_path ? load_urls_from_file(@file_path) : @urls

        puts "Starting to store #{urls.length} URLs..."

        urls.each_with_index do |url, index|
          puts "[#{index + 1}/#{urls.length}] Storing: #{url}"

          # Fetch content using existing scraper infrastructure
          scraper_config = Configuration.load
          scraper = Scraper.new(scraper_config)
          scrape_result = scraper.scrape(url)

          unless scrape_result.success?
            puts "  ❌ Failed to fetch content: #{scrape_result.error_message}"
            next
          end

          # Build headers hash
          headers = {}
          headers['Content-Type'] = scrape_result.content_type if scrape_result.content_type

          # Store content using ContentStorage
          metadata = {
            status_code: scrape_result.status_code,
            title: scrape_result.title,
            meta_description: scrape_result.meta_description,
            language: scrape_result.language
          }

          # Get content data - for now use a simple approach
          content_data = scrape_result.respond_to?(:content_data) ? scrape_result.content_data : ""

          result = content_storage.store_content(
            url: url,
            content: content_data,
            headers: headers,
            metadata: metadata
          )

          if result[:status] == 'success'
            puts "  ✅ Success: Content stored with ID #{result[:scraped_content].id}"
          else
            puts "  ❌ Storage failed: #{result[:errors].join(', ')}"
          end
        end

      rescue => e
        puts "❌ Content storage error: #{e.message}"
        exit 1
      ensure
        content_storage&.database_storage&.close
      end
    end

    # Methods for content-storage subcommands
    def run_content_storage_store(content_storage)
      unless @options[:url]
        puts "❌ Error: --url is required for store command"
        exit 1
      end

      format = @options[:format] || 'human'

      begin
        # Fetch content using existing scraper infrastructure
        scraper_config = Configuration.load
        scraper = Scraper.new(scraper_config)
        scrape_result = scraper.scrape(@options[:url])

        unless scrape_result.success?
          output_error("Failed to fetch content: #{scrape_result.error_message}", format)
          exit 1
        end

        # Build headers hash
        headers = {}
        headers['Content-Type'] = @options[:force_type] if @options[:force_type]
        headers['Content-Type'] ||= scrape_result.content_type if scrape_result.content_type

        # Store content using ContentStorage
        metadata = {
          status_code: scrape_result.status_code,
          title: scrape_result.title,
          meta_description: scrape_result.meta_description,
          language: scrape_result.language
        }

        # Get content data
        content_data = scrape_result.respond_to?(:content_data) ? scrape_result.content_data : ""

        result = content_storage.store_content(
          url: @options[:url],
          content: content_data,
          headers: headers,
          metadata: metadata
        )

        if result[:status] == 'success'
          output_store_result(result, format)
        else
          output_error("Storage failed: #{result[:errors].join(', ')}", format)
          exit 1
        end

      rescue => e
        output_error("Content storage error: #{e.message}", format)
        exit 1
      end
    end

    def run_content_storage_retrieve(content_storage)
      unless @options[:id] || @options[:url]
        puts "❌ Error: Either --id or --url is required for retrieve command"
        exit 1
      end

      format = @options[:format] || 'human'
      include_content = @options[:include_content] || false

      begin
        if @options[:id]
          result = content_storage.retrieve_content(
            content_id: @options[:id],
            include_relationships: true,
            include_content_data: include_content
          )
        else
          # Use the retrieve_content_by_url method
          result = content_storage.retrieve_content_by_url(
            url: @options[:url],
            include_relationships: true,
            include_content_data: include_content
          )
        end

        if result[:status] == 'success'
          output_retrieve_result(result, format)
        else
          output_error("Retrieval failed: #{result[:errors].join(', ')}", format)
          exit 1
        end

      rescue => e
        output_error("Content retrieval error: #{e.message}", format)
        exit 1
      end
    end

    def run_content_storage_list(content_storage)
      format = @options[:format] || 'human'
      limit = @options[:limit] || 100

      begin
        # Build query options based on CLI arguments
        query_options = { limit: limit }

        if @options[:content_type]
          query_options[:content_type] = @options[:content_type]
        end

        if @options[:since]
          # Parse since timestamp
          begin
            query_options[:since] = Time.parse(@options[:since])
          rescue ArgumentError
            output_error("Invalid date format for --since: #{@options[:since]}", format)
            exit 1
          end
        end

        # Get content list using the storage instance from content_storage
        content_list = content_storage.database_storage.all_scraped_urls(query_options)

        result = {
          status: 'success',
          data: content_list.map { |sc| content_to_summary(sc) }
        }

        output_list_result(result, format)

      rescue => e
        output_error("Content listing error: #{e.message}", format)
        exit 1
      end
    end

    # Helper methods for output formatting
    def output_error(message, format)
      case format
      when 'json'
        require 'json'
        puts JSON.pretty_generate({
          status: 'error',
          errors: [message]
        })
      else
        puts "❌ #{message}"
      end
    end

    def output_store_result(result, format)
      case format
      when 'json'
        require 'json'
        puts JSON.pretty_generate({
          status: 'success',
          data: {
            id: result[:scraped_content].id,
            url: result[:scraped_content].url,
            content_type: result[:scraped_content].content_type,
            file_size: result[:scraped_content].file_size,
            checksum: result[:scraped_content].checksum,
            scraped_at: result[:scraped_content].scraped_at&.strftime('%Y-%m-%d %H:%M:%S')
          }
        })
      else
        puts "✅ Content stored successfully"
        puts "   ID: #{result[:scraped_content].id}"
        puts "   URL: #{result[:scraped_content].url}"
        puts "   Type: #{result[:scraped_content].content_type}"
        puts "   Size: #{format_size(result[:scraped_content].file_size || 0)}"
        puts "   Checksum: #{result[:scraped_content].checksum}"
        puts "   Scraped: #{result[:scraped_content].scraped_at&.strftime('%Y-%m-%d %H:%M:%S')}"
      end
    end

    def output_retrieve_result(result, format)
      case format
      when 'json'
        require 'json'
        output_data = {
          status: 'success',
          data: {
            id: result[:scraped_content].id,
            url: result[:scraped_content].url,
            content_type: result[:scraped_content].content_type,
            file_size: result[:scraped_content].file_size,
            checksum: result[:scraped_content].checksum,
            scraped_at: result[:scraped_content].scraped_at&.strftime('%Y-%m-%d %H:%M:%S'),
            relationships: result[:relationships]
          }
        }
        output_data[:data][:content_data] = result[:content_data] if result[:content_data]
        puts JSON.pretty_generate(output_data)
      else
        puts "📄 Content Details"
        puts "=" * 50
        puts "   ID: #{result[:scraped_content].id}"
        puts "   URL: #{result[:scraped_content].url}"
        puts "   Type: #{result[:scraped_content].content_type}"
        puts "   Size: #{format_size(result[:scraped_content].file_size || 0)}"
        puts "   Checksum: #{result[:scraped_content].checksum}"
        puts "   Scraped: #{result[:scraped_content].scraped_at&.strftime('%Y-%m-%d %H:%M:%S')}"

        if result[:relationships] && result[:relationships].any?
          puts "\n🔗 Relationships:"
          result[:relationships].each do |rel|
            puts "   #{rel.relationship_type}: #{rel.child_content_id}"
          end
        end

        if result[:content_data]
          puts "\n📝 Content:"
          puts result[:content_data][0..500] + (result[:content_data].length > 500 ? "..." : "")
        end
      end
    end

    def output_list_result(result, format)
      case format
      when 'json'
        require 'json'
        puts JSON.pretty_generate(result)
      when 'csv'
        puts "id,url,content_type,file_size,scraped_at"
        result[:data].each do |item|
          puts [
            item[:id],
            item[:url],
            item[:content_type],
            item[:file_size],
            item[:scraped_at]
          ].join(',')
        end
      else
        puts "📋 Content List"
        puts "=" * 60
        printf "%-5s %-40s %-15s %-10s %s\n", "ID", "URL", "Type", "Size", "Scraped"
        puts "-" * 60

        result[:data].each do |item|
          url_display = item[:url].length > 38 ? item[:url][0..35] + "..." : item[:url]
          type_display = item[:content_type].length > 13 ? item[:content_type][0..10] + "..." : item[:content_type]
          size_display = format_size(item[:file_size] || 0)

          printf "%-5s %-40s %-15s %-10s %s\n",
                 item[:id],
                 url_display,
                 type_display,
                 size_display,
                 item[:scraped_at] || "-"
        end

        puts "-" * 60
        puts "#{result[:data].length} items"
      end
    end

    def content_to_summary(scraped_content)
      {
        id: scraped_content.id,
        url: scraped_content.url,
        content_type: scraped_content.content_type,
        file_size: scraped_content.file_size,
        scraped_at: scraped_content.scraped_at&.strftime('%Y-%m-%d %H:%M:%S')
      }
    end