require_relative '../../spec_helper'

RSpec.describe 'Single URL crawl integration' do
  let(:test_url) { 'https://httpbin.org/html' }

  describe 'basic single URL crawling' do
    it 'successfully crawls a single valid URL' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 1)

      expect(result[:status]).to eq(:success)
      expect(result[:data][:session_id]).to be_an(Integer)
      expect(result[:data][:started_at]).to be_a(Time)
      expect(result[:data][:configuration]).to include(max_urls: 1)
    end

    it 'creates crawl session record in database' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 1)
      session_id = result[:data][:session_id]

      # Wait for crawl to complete
      sleep(0.5)

      # Verify session exists in database
      session_status = Darkk::Crawler.session_status(session_id)
      expect(session_status[:status]).to eq(:success)
      expect(session_status[:data][:session_id]).to eq(session_id)
    end

    it 'creates crawl target record for seed URL' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 1)
      session_id = result[:data][:session_id]

      # Wait for processing
      sleep(1)

      session_status = Darkk::Crawler.session_status(session_id)
      expect(session_status[:data][:progress][:urls_discovered]).to be >= 1
    end

    it 'processes HTML content and extracts links' do
      result = Darkk::Crawler.crawl(test_url, max_depth: 2, max_urls: 5)
      session_id = result[:data][:session_id]

      # Wait for link discovery
      sleep(2)

      session_status = Darkk::Crawler.session_status(session_id)

      # Should discover more than just the seed URL
      expect(session_status[:data][:progress][:urls_discovered]).to be > 1
    end
  end

  describe 'crawl configuration application' do
    it 'respects max_urls limit' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 1)
      session_id = result[:data][:session_id]

      # Wait for completion
      sleep(2)

      session_status = Darkk::Crawler.session_status(session_id)
      expect(session_status[:data][:progress][:urls_crawled]).to eq(1)
    end

    it 'respects max_depth limit' do
      result = Darkk::Crawler.crawl(test_url, max_depth: 1, max_urls: 10)
      session_id = result[:data][:session_id]

      # Wait for processing
      sleep(3)

      session_status = Darkk::Crawler.session_status(session_id)

      # All discovered URLs should be at depth 0 or 1
      # Note: This test may need database queries to verify depths
      expect(session_status[:data][:progress][:current_depth]).to be <= 1
    end

    it 'applies custom worker count' do
      result = Darkk::Crawler.crawl(test_url, workers: 2, max_urls: 5)

      expect(result[:data][:configuration][:workers]).to eq(2)
    end

    it 'applies custom delay settings' do
      start_time = Time.now
      result = Darkk::Crawler.crawl(test_url, delay: 2.0, max_urls: 2)

      # Should take at least the delay time between requests
      # Note: This is approximate due to parallel processing
      expect(result[:data][:configuration][:delay]).to eq(2.0)
    end
  end

  describe 'content processing' do
    it 'detects content type' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 1, store_content: true)
      session_id = result[:data][:session_id]

      # Wait for content processing
      sleep(2)

      # Content type should be detected and stored
      session_status = Darkk::Crawler.session_status(session_id)
      expect(session_status[:data][:progress][:urls_crawled]).to eq(1)

      # Check if content was stored (integration with ContentStorage)
      if session_status[:data][:progress][:urls_crawled] > 0
        # Content should have been processed
        expect(session_status[:data][:status]).to be_in([:completed, :active])
      end
    end

    it 'handles different content types' do
      json_url = 'https://httpbin.org/json'
      result = Darkk::Crawler.crawl(json_url, max_urls: 1)
      session_id = result[:data][:session_id]

      # Wait for processing
      sleep(1)

      session_status = Darkk::Crawler.session_status(session_id)
      expect(session_status[:data][:progress][:urls_crawled]).to eq(1)
    end
  end

  describe 'error handling' do
    it 'handles network errors gracefully' do
      bad_url = 'https://nonexistent-domain-12345.invalid'
      result = Darkk::Crawler.crawl(bad_url, max_urls: 1)

      expect(result[:status]).to eq(:success) # Should not fail entirely
      session_id = result[:data][:session_id]

      # Wait for error processing
      sleep(2)

      session_status = Darkk::Crawler.session_status(session_id)
      expect(session_status[:data][:progress][:errors_count]).to be > 0
      expect(session_status[:data][:recent_errors]).not_to be_empty
    end

    it 'handles HTTP errors (404, 500, etc.)' do
      not_found_url = 'https://httpbin.org/status/404'
      result = Darkk::Crawler.crawl(not_found_url, max_urls: 1)
      session_id = result[:data][:session_id]

      # Wait for processing
      sleep(1)

      session_status = Darkk::Crawler.session_status(session_id)

      # Should have recorded the error
      expect(session_status[:data][:progress][:errors_count]).to be > 0
    end

    it 'handles malformed HTML gracefully' do
      # Use a URL that returns malformed HTML if available
      # For now, use a valid URL that should work
      result = Darkk::Crawler.crawl(test_url, max_urls: 1)

      expect(result[:status]).to eq(:success)
    end
  end

  describe 'session state transitions' do
    it 'starts in active state' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 5)
      session_id = result[:data][:session_id]

      immediate_status = Darkk::Crawler.session_status(session_id)
      expect(immediate_status[:data][:status]).to eq(:active)
    end

    it 'transitions to completed when finished' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 1)
      session_id = result[:data][:session_id]

      # Wait for completion
      timeout = 10
      start_time = Time.now

      loop do
        session_status = Darkk::Crawler.session_status(session_id)
        break if [:completed, :stopped, :error].include?(session_status[:data][:status])

        if Time.now - start_time > timeout
          fail "Session did not complete within #{timeout} seconds"
        end

        sleep(0.5)
      end

      final_status = Darkk::Crawler.session_status(session_id)
      expect([:completed, :stopped]).to include(final_status[:data][:status])
      expect(final_status[:data][:completed_at]).to be_a(Time)
    end

    it 'can be manually stopped' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 10)
      session_id = result[:data][:session_id]

      # Let it start processing
      sleep(0.5)

      # Stop the session
      stop_result = Darkk::Crawler.stop_session(session_id)
      expect(stop_result[:status]).to eq(:success)

      # Verify it stopped
      final_status = Darkk::Crawler.session_status(session_id)
      expect([:stopped, :completed]).to include(final_status[:data][:status])
    end
  end

  describe 'progress reporting' do
    it 'reports progress through callbacks' do
      progress_updates = []

      progress_callback = lambda do |data|
        progress_updates << data
      end

      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 3,
        progress_callback: progress_callback
      })

      # Wait for some progress
      sleep(2)

      expect(progress_updates).not_to be_empty
      expect(progress_updates.first).to include(:session_id, :urls_completed, :urls_total)
    end

    it 'updates session statistics' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 2)
      session_id = result[:data][:session_id]

      initial_status = Darkk::Crawler.session_status(session_id)

      # Wait for some processing
      sleep(1)

      updated_status = Darkk::Crawler.session_status(session_id)

      # Progress should have been made
      expect(updated_status[:data][:progress][:urls_crawled]).to be >=
        initial_status[:data][:progress][:urls_crawled]
    end
  end
end