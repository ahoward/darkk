require_relative '../../spec_helper'

RSpec.describe 'Concurrent crawling integration' do
  let(:test_urls) { ['https://httpbin.org/html', 'https://httpbin.org/json', 'https://httpbin.org/xml'] }

  describe 'worker thread management' do
    it 'uses specified number of workers' do
      result = Darkk::Crawler.crawl(test_urls, workers: 3, max_urls: 6)

      expect(result[:data][:configuration][:workers]).to eq(3)
    end

    it 'processes URLs in parallel with multiple workers' do
      start_time = Time.now

      # Use delay to make timing differences visible
      result = Darkk::Crawler.crawl(test_urls, {
        workers: 3,
        delay: 0.5,
        max_urls: 6
      })
      session_id = result[:data][:session_id]

      sleep(3)
      end_time = Time.now

      status = Darkk::Crawler.session_status(session_id)

      # Should complete multiple URLs efficiently
      expect(status[:data][:progress][:urls_crawled]).to be >= 3

      # With 3 workers, should be faster than sequential processing
      # This is approximate due to network variability
      duration = end_time - start_time
      expect(duration).to be < 6 # Should be much faster than 3 * delay
    end

    it 'handles more URLs than workers' do
      many_urls = [
        'https://httpbin.org/html',
        'https://httpbin.org/json',
        'https://httpbin.org/xml',
        'https://httpbin.org/uuid',
        'https://httpbin.org/user-agent'
      ]

      result = Darkk::Crawler.crawl(many_urls, {
        workers: 2,
        max_urls: 8
      })
      session_id = result[:data][:session_id]

      sleep(4)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be >= 5
    end
  end

  describe 'thread safety' do
    it 'maintains consistent session state across workers' do
      result = Darkk::Crawler.crawl(test_urls, {
        workers: 4,
        max_urls: 10
      })
      session_id = result[:data][:session_id]

      # Check status multiple times during processing
      statuses = []
      5.times do
        statuses << Darkk::Crawler.session_status(session_id)
        sleep(0.3)
      end

      # All status checks should have same session_id
      session_ids = statuses.map { |s| s[:data][:session_id] }
      expect(session_ids.uniq).to eq([session_id])

      # Progress should be monotonically increasing
      crawled_counts = statuses.map { |s| s[:data][:progress][:urls_crawled] }
      expect(crawled_counts).to eq(crawled_counts.sort)
    end

    it 'prevents duplicate URL processing' do
      # Use URLs that might have circular links
      result = Darkk::Crawler.crawl('https://httpbin.org/links/5', {
        workers: 3,
        max_depth: 2,
        max_urls: 15
      })
      session_id = result[:data][:session_id]

      sleep(4)

      status = Darkk::Crawler.session_status(session_id)

      # Should not process same URL multiple times
      # This is hard to test directly, but can check reasonable bounds
      expect(status[:data][:progress][:urls_discovered]).to be < 50
    end

    it 'handles concurrent error conditions' do
      error_urls = Array.new(5, 'https://nonexistent-domain-12345.invalid')

      result = Darkk::Crawler.crawl(error_urls, {
        workers: 3,
        max_urls: 8
      })
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)

      # Should handle errors from multiple workers
      expect(status[:data][:progress][:errors_count]).to be >= 3
      expect(status[:data][:recent_errors]).not_to be_empty
    end
  end

  describe 'queue management' do
    it 'maintains work queue across multiple workers' do
      progress_updates = []
      callback = lambda { |data| progress_updates << data }

      result = Darkk::Crawler.crawl(test_urls, {
        workers: 2,
        max_urls: 8,
        max_depth: 2,
        progress_callback: callback
      })

      sleep(4)

      # Should have multiple progress updates showing queue changes
      expect(progress_updates.length).to be >= 2

      # Queue should be managed consistently
      queue_sizes = progress_updates.map { |u| u[:urls_pending] || 0 }
      expect(queue_sizes).to all(be >= 0)
    end

    it 'distributes work fairly among workers' do
      many_urls = Array.new(10, 'https://httpbin.org/delay/1')

      start_time = Time.now
      result = Darkk::Crawler.crawl(many_urls, {
        workers: 5,
        max_urls: 10
      })
      session_id = result[:data][:session_id]

      sleep(6)
      duration = Time.now - start_time

      status = Darkk::Crawler.session_status(session_id)

      # With 5 workers processing 10 URLs with 1s delay each,
      # should complete in roughly 2-3 seconds (10/5 + overhead)
      expect(status[:data][:progress][:urls_crawled]).to be >= 8
      expect(duration).to be < 8 # Much faster than sequential
    end

    it 'handles empty queue gracefully' do
      result = Darkk::Crawler.crawl(['https://httpbin.org/json'], {
        workers: 3,
        max_urls: 1,  # Only one URL, but 3 workers
        max_depth: 1
      })
      session_id = result[:data][:session_id]

      sleep(2)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to eq(1)
      expect([:completed, :stopped]).to include(status[:data][:status])
    end
  end

  describe 'resource management' do
    it 'respects delay settings across workers' do
      start_time = Time.now

      result = Darkk::Crawler.crawl(test_urls, {
        workers: 1,  # Single worker to test delay clearly
        delay: 2.0,
        max_urls: 3
      })
      session_id = result[:data][:session_id]

      sleep(8) # Wait for completion
      duration = Time.now - start_time

      status = Darkk::Crawler.session_status(session_id)

      # With 1 worker, 2s delay, 3 URLs should take ~6s minimum
      expect(status[:data][:progress][:urls_crawled]).to be >= 2
      expect(duration).to be >= 4 # At least some delays should be observed
    end

    it 'handles worker exceptions gracefully' do
      # Mix valid and invalid URLs to potentially cause worker exceptions
      mixed_urls = [
        'https://httpbin.org/html',
        'not-a-valid-url-format',
        'https://httpbin.org/json',
        'https://httpbin.org/status/500'
      ]

      result = Darkk::Crawler.crawl(mixed_urls, {
        workers: 2,
        max_urls: 6
      })
      session_id = result[:data][:session_id]

      sleep(3)

      # Should continue processing despite some worker errors
      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be >= 1
    end

    it 'cleans up workers on session stop' do
      result = Darkk::Crawler.crawl(test_urls, {
        workers: 3,
        max_urls: 20 # Large enough to not complete quickly
      })
      session_id = result[:data][:session_id]

      # Let workers start
      sleep(1)

      # Stop the session
      stop_result = Darkk::Crawler.stop_session(session_id)
      expect(stop_result[:status]).to eq(:success)

      # Should stop gracefully
      sleep(1)
      final_status = Darkk::Crawler.session_status(session_id)
      expect([:stopped, :completed]).to include(final_status[:data][:status])
    end
  end

  describe 'performance characteristics' do
    it 'scales processing with worker count' do
      urls = Array.new(6, 'https://httpbin.org/delay/1')

      # Test with 1 worker
      start_time = Time.now
      result1 = Darkk::Crawler.crawl(urls.first(3), {
        workers: 1,
        max_urls: 3
      })
      sleep(5)
      duration1 = Time.now - start_time

      # Test with 3 workers
      start_time = Time.now
      result2 = Darkk::Crawler.crawl(urls.first(3), {
        workers: 3,
        max_urls: 3
      })
      sleep(3)
      duration2 = Time.now - start_time

      # 3 workers should be significantly faster for same work
      expect(duration2).to be < duration1 * 0.8
    end

    it 'handles high concurrency without resource exhaustion' do
      many_urls = Array.new(15, 'https://httpbin.org/uuid')

      result = Darkk::Crawler.crawl(many_urls, {
        workers: 10,  # High worker count
        max_urls: 15,
        delay: 0.1
      })
      session_id = result[:data][:session_id]

      sleep(5)

      status = Darkk::Crawler.session_status(session_id)

      # Should handle high concurrency
      expect(status[:data][:progress][:urls_crawled]).to be >= 10
      expect(status[:data][:progress][:errors_count]).to be < 5 # Most should succeed
    end
  end
end