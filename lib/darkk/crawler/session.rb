require 'concurrent'
require_relative '../models/crawl_session'
require_relative '../models/crawl_target'
require_relative 'queue'
require_relative 'worker'

module Darkk
  class Crawler
    class Session
      attr_reader :id, :started_at, :configuration, :status, :progress

      def initialize(seed_urls, options = {})
        @seed_urls = seed_urls
        @options = normalize_options(options)
        @session_record = nil
        @queue = nil
        @workers = []
        @thread_pool = nil
        @running = false
        @stop_requested = false
      end

      def self.from_record(session_record)
        instance = allocate
        instance.instance_variable_set(:@session_record, session_record)
        instance.instance_variable_set(:@seed_urls, session_record.seed_urls)
        instance.instance_variable_set(:@options, session_record.configuration)
        instance.instance_variable_set(:@running, false)
        instance.instance_variable_set(:@stop_requested, false)
        instance
      end

      def start
        create_session_record
        initialize_queue
        initialize_workers
        start_processing

        self
      end

      def wait_for_completion
        while @running && !@stop_requested
          sleep(0.5)
        end
        self
      end

      def resume
        return if @running

        initialize_queue
        initialize_workers
        start_processing

        self
      end

      def stop
        @stop_requested = true
        @running = false

        # Stop all workers
        @workers.each(&:stop) if @workers

        # Shutdown thread pool
        if @thread_pool
          @thread_pool.shutdown
          @thread_pool.wait_for_termination(5)
        end

        # Update session record
        @session_record&.stop!

        self
      end

      def id
        @session_record&.id
      end

      def started_at
        @session_record&.started_at
      end

      def configuration
        @options
      end

      def status
        @session_record&.status&.to_sym
      end

      def progress
        return {} unless @session_record

        Models::CrawlTarget.session_progress(@session_record.id)
      end

      private

      def normalize_options(options)
        {
          max_depth: options[:max_depth] || 3,
          max_breadth: options[:max_breadth] || 100,
          max_urls: options[:max_urls] || 1000,
          max_duration: options[:max_duration] || 3600,
          workers: options[:workers] || 5,
          delay: options[:delay] || 2.0,
          respect_robots: options[:respect_robots] || false,
          follow_external: options[:follow_external] != false,
          include_patterns: options[:include_patterns] || [],
          exclude_patterns: options[:exclude_patterns] || [],
          store_content: options[:store_content] || false,
          storage_backend: options[:storage_backend] || :filesystem,
          progress_callback: options[:progress_callback],
          error_callback: options[:error_callback],
          save_session: options[:save_session] || false
        }
      end

      def create_session_record
        @session_record = Models::CrawlSession.create({
          seed_urls: @seed_urls,
          max_depth: @options[:max_depth],
          max_breadth: @options[:max_breadth],
          max_urls: @options[:max_urls],
          max_duration: @options[:max_duration],
          concurrent_workers: @options[:workers],
          respect_robots: @options[:respect_robots],
          url_filters: {
            include_patterns: @options[:include_patterns],
            exclude_patterns: @options[:exclude_patterns],
            follow_external: @options[:follow_external]
          }
        })
      end

      def initialize_queue
        @queue = Queue.new(@session_record, @options[:progress_callback])

        # Add seed URLs if this is a new session
        if @queue.empty?
          @seed_urls.each do |url|
            @queue.add_url(url, nil, 0)
          end
        end
      end

      def initialize_workers
        @thread_pool = Concurrent::FixedThreadPool.new(@options[:workers])
        @workers = Array.new(@options[:workers]) do |i|
          Worker.new(self, @queue, @options, i)
        end
      end

      def start_processing
        @running = true
        @stop_requested = false

        # Start all workers
        @workers.each do |worker|
          @thread_pool.post { worker.run }
        end

        # Start progress monitoring
        @thread_pool.post { monitor_progress }

        # Start session monitoring
        @thread_pool.post { monitor_session }
      end

      def monitor_progress
        last_report = Time.now

        while @running && !@stop_requested
          sleep(1)

          if Time.now - last_report >= 10 # Report every 10 seconds
            report_progress
            last_report = Time.now
          end
        end
      end

      def monitor_session
        start_time = @session_record.started_at

        while @running && !@stop_requested
          sleep(5)

          # Check time limit
          if Time.now - start_time >= @options[:max_duration]
            stop
            break
          end

          # Check URL limit
          progress = Models::CrawlTarget.session_progress(@session_record.id)
          if progress[:urls_crawled] >= @options[:max_urls]
            @running = false
            @session_record.complete!
            break
          end

          # Check if queue is empty and no workers are processing
          if @queue.empty? && @workers.all?(&:idle?)
            @running = false
            @session_record.complete!
            break
          end
        end
      end

      def report_progress
        return unless @options[:progress_callback]

        progress = Models::CrawlTarget.session_progress(@session_record.id)

        data = {
          session_id: @session_record.id,
          urls_completed: progress[:urls_crawled],
          urls_total: progress[:urls_discovered],
          urls_pending: progress[:urls_pending],
          current_depth: progress[:current_depth],
          errors_count: progress[:errors_count]
        }

        begin
          @options[:progress_callback].call(data)
        rescue => e
          # Ignore callback errors
        end
      end

      def report_error(error_data)
        return unless @options[:error_callback]

        begin
          @options[:error_callback].call(error_data)
        rescue => e
          # Ignore callback errors
        end
      end
    end
  end
end