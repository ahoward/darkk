require 'thread'
require_relative '../models/crawl_target'

module Darkk
  class Crawler
    class Queue
      def initialize(session_record, progress_callback = nil)
        @session_record = session_record
        @progress_callback = progress_callback
        @mutex = Mutex.new
      end

      def add_url(url, parent_url, depth_level, priority_score = 1.0)
        @mutex.synchronize do
          # Check if URL already exists in this session
          return false if Models::CrawlTarget.exists_in_session?(@session_record.id, url)

          # Create new target
          Models::CrawlTarget.create({
            crawl_session_id: @session_record.id,
            url: url,
            parent_url: parent_url,
            depth_level: depth_level,
            priority_score: priority_score,
            status: 'pending'
          })

          # Update session discovered count
          current_progress = Models::CrawlTarget.session_progress(@session_record.id)
          @session_record.update_progress(
            discovered: current_progress[:urls_discovered]
          )

          true
        end
      end

      def add_urls(urls, parent_url, depth_level)
        urls.each do |url|
          add_url(url, parent_url, depth_level)
        end
      end

      def next_url
        @mutex.synchronize do
          targets = Models::CrawlTarget.next_pending(@session_record.id, 1)
          return nil if targets.empty?

          target = targets.first
          target.start_processing!
          target
        end
      end

      def mark_completed(target, content_type: nil, content_size: nil, scraped_content_id: nil)
        @mutex.synchronize do
          target.complete!(
            content_type: content_type,
            content_size: content_size,
            scraped_content_id: scraped_content_id
          )

          # Update session progress
          current_progress = Models::CrawlTarget.session_progress(@session_record.id)
          @session_record.update_progress(
            crawled: current_progress[:urls_crawled],
            discovered: current_progress[:urls_discovered]
          )

          # Report progress if callback is available
          if @progress_callback
            begin
              data = {
                session_id: @session_record.id,
                urls_completed: current_progress[:urls_crawled],
                urls_total: current_progress[:urls_discovered],
                urls_pending: current_progress[:urls_pending],
                current_depth: current_progress[:current_depth],
                errors_count: current_progress[:errors_count]
              }
              @progress_callback.call(data)
            rescue => e
              # Ignore callback errors
            end
          end
        end
      end

      def mark_error(target, error_message)
        @mutex.synchronize do
          target.error!(error_message)

          # Update session error count
          current_progress = Models::CrawlTarget.session_progress(@session_record.id)
          @session_record.update_progress(
            errors: current_progress[:errors_count]
          )
        end
      end

      def mark_skipped(target, reason)
        @mutex.synchronize do
          target.skip!(reason)
        end
      end

      def empty?
        pending_count = Models::CrawlTarget.session_progress(@session_record.id)[:urls_pending]
        pending_count == 0
      end

      def size
        Models::CrawlTarget.session_progress(@session_record.id)[:urls_pending] || 0
      end

      def pending_targets
        Models::CrawlTarget.find_by_session_and_status(@session_record.id, 'pending')
      end
    end
  end
end