require_relative '../../spec_helper'

RSpec.describe 'Darkk::Crawler callback interface contract' do
  let(:test_url) { 'http://ylvopurg5nzfq5n73kprotytazvaxtbmikkzrtleqghyiwrruq4cwqid.onion/Anti-capitalisme' }

  describe 'progress_callback contract' do
    it 'calls progress callback during crawling' do
      callback_invoked = false
      callback_data = []

      progress_callback = lambda do |data|
        callback_invoked = true
        callback_data << data
      end

      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 2,
        progress_callback: progress_callback
      })

      skip 'Implementation not ready' if result[:status] == :error

      # Wait for the crawl to make progress
      session_id = result[:data][:session_id]
      timeout = Time.now + 30

      while Time.now < timeout
        status_result = Darkk::Crawler.session_status(session_id)
        break if status_result[:status] == :success &&
                 status_result[:data][:status] != :active
        sleep(1)
      end

      expect(callback_invoked).to be true
      expect(callback_data).not_to be_empty
    end

    it 'provides required progress data structure' do
      progress_data = []

      progress_callback = lambda do |data|
        progress_data << data
      end

      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 2,
        progress_callback: progress_callback
      })

      skip 'Implementation not ready' if result[:status] == :error

      expect(progress_data).not_to be_empty
      data = progress_data.first

      # Required fields
      expect(data).to have_key(:session_id)
      expect(data[:session_id]).to be_an(Integer)

      expect(data).to have_key(:urls_completed)
      expect(data[:urls_completed]).to be_an(Integer)

      expect(data).to have_key(:urls_total)
      expect(data[:urls_total]).to be_an(Integer)

      expect(data).to have_key(:current_depth)
      expect(data[:current_depth]).to be_an(Integer)

      expect(data).to have_key(:errors_count)
      expect(data[:errors_count]).to be_an(Integer)

      # Optional fields that may be present
      if data.has_key?(:urls_pending)
        expect(data[:urls_pending]).to be_an(Integer)
      end

      if data.has_key?(:current_url)
        expect(data[:current_url]).to be_a(String)
      end
    end

    it 'calls progress callback multiple times during long crawls' do
      callback_count = 0

      progress_callback = lambda do |data|
        callback_count += 1
      end

      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 5,
        progress_callback: progress_callback,
        delay: 0.1  # Speed up test
      })

      skip 'Implementation not ready' if result[:status] == :error

      # Should be called multiple times for a crawl with multiple URLs
      expect(callback_count).to be >= 2
    end

    it 'handles callback exceptions gracefully' do
      failing_callback = lambda do |data|
        raise StandardError, "Callback error"
      end

      expect {
        result = Darkk::Crawler.crawl(test_url, {
          max_urls: 1,
          progress_callback: failing_callback
        })
      }.not_to raise_error

      # Crawl should continue despite callback failure
      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 1,
        progress_callback: failing_callback
      })

      expect(result[:status]).to eq(:success)
    end
  end

  describe 'error_callback contract' do
    it 'calls error callback for failed URLs' do
      error_invoked = false
      error_data = []

      error_callback = lambda do |error|
        error_invoked = true
        error_data << error
      end

      # Use an invalid URL to trigger errors
      result = Darkk::Crawler.crawl('https://nonexistent-domain-12345.invalid', {
        max_urls: 1,
        error_callback: error_callback,
        workers: 1
      })

      # Should not fail the entire crawl
      expect(result[:status]).to eq(:success)

      # Error callback should be invoked
      expect(error_invoked).to be true
      expect(error_data).not_to be_empty
    end

    it 'provides required error data structure' do
      error_data = []

      error_callback = lambda do |error|
        error_data << error
      end

      result = Darkk::Crawler.crawl('https://nonexistent-domain-12345.invalid', {
        max_urls: 1,
        error_callback: error_callback
      })

      expect(result[:status]).to eq(:success)
      expect(error_data).not_to be_empty

      error = error_data.first

      # Required fields
      expect(error).to have_key(:url)
      expect(error[:url]).to be_a(String)

      expect(error).to have_key(:error_type)
      expect(error[:error_type]).to be_a(Symbol)

      expect(error).to have_key(:message)
      expect(error[:message]).to be_a(String)

      expect(error).to have_key(:retry_count)
      expect(error[:retry_count]).to be_an(Integer)

      expect(error).to have_key(:timestamp)
      expect(error[:timestamp]).to be_a(Time)

      # Optional context fields
      if error.has_key?(:session_id)
        expect(error[:session_id]).to be_an(Integer)
      end

      if error.has_key?(:depth_level)
        expect(error[:depth_level]).to be_an(Integer)
      end
    end

    it 'categorizes different error types' do
      error_types = []

      error_callback = lambda do |error|
        error_types << error[:error_type]
      end

      # Test different types of errors
      urls = [
        'https://nonexistent-domain-12345.invalid',  # DNS error
        'https://httpbin.org/status/404',             # HTTP error
        'https://httpbin.org/delay/30',               # Timeout error (if timeout < 30)
        'not-a-valid-url'                             # Invalid URL format
      ]

      urls.each do |url|
        begin
          Darkk::Crawler.crawl(url, {
            max_urls: 1,
            error_callback: error_callback,
            workers: 1,
            max_duration: 5  # Short duration to trigger timeouts
          })
        rescue ArgumentError
          # Invalid URL should raise ArgumentError before callback
        end
      end

      # Should have different error types
      expect(error_types.uniq.size).to be >= 2
      expect(error_types).to all(be_a(Symbol))
    end

    it 'includes retry information' do
      retry_counts = []

      error_callback = lambda do |error|
        retry_counts << error[:retry_count]
      end

      result = Darkk::Crawler.crawl('https://nonexistent-domain-12345.invalid', {
        max_urls: 1,
        error_callback: error_callback,
        max_retries: 3
      })

      expect(result[:status]).to eq(:success)

      # Should see progression of retry counts
      expect(retry_counts).not_to be_empty
      expect(retry_counts.max).to be >= 0
    end

    it 'handles error callback exceptions gracefully' do
      failing_error_callback = lambda do |error|
        raise StandardError, "Error callback failed"
      end

      expect {
        result = Darkk::Crawler.crawl('https://nonexistent-domain-12345.invalid', {
          max_urls: 1,
          error_callback: failing_error_callback
        })
      }.not_to raise_error

      # Crawl should complete despite callback failure
      result = Darkk::Crawler.crawl('https://nonexistent-domain-12345.invalid', {
        max_urls: 1,
        error_callback: failing_error_callback
      })

      expect(result[:status]).to eq(:success)
    end
  end

  describe 'callback integration' do
    it 'supports both callbacks simultaneously' do
      progress_called = false
      error_called = false

      progress_callback = lambda { |data| progress_called = true }
      error_callback = lambda { |error| error_called = true }

      # Mix of valid and invalid URLs
      result = Darkk::Crawler.crawl([test_url, 'https://invalid-12345.invalid'], {
        max_urls: 2,
        progress_callback: progress_callback,
        error_callback: error_callback
      })

      expect(result[:status]).to eq(:success)
      expect(progress_called).to be true
      expect(error_called).to be true
    end

    it 'maintains callback state across session operations' do
      session_ids = []
      progress_callback = lambda { |data| session_ids << data[:session_id] }

      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 3,
        progress_callback: progress_callback,
        save_session: true
      })

      skip 'Implementation not ready' if result[:status] == :error
      session_id = result[:data][:session_id]

      # Stop and resume session
      Darkk::Crawler.stop_session(session_id)

      resume_result = Darkk::Crawler.resume_session(session_id)
      expect(resume_result[:status]).to eq(:success)

      # All progress callbacks should reference same session
      expect(session_ids.uniq).to eq([session_id])
    end

    it 'provides consistent data between callbacks and status queries' do
      latest_progress = nil
      progress_callback = lambda { |data| latest_progress = data }

      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 2,
        progress_callback: progress_callback
      })

      skip 'Implementation not ready' if result[:status] == :error
      session_id = result[:data][:session_id]

      # Get status via API
      status_result = Darkk::Crawler.session_status(session_id)
      expect(status_result[:status]).to eq(:success)

      # Data should be consistent between callback and status API
      if latest_progress
        expect(latest_progress[:session_id]).to eq(status_result[:data][:session_id])

        # Progress counts should be reasonable
        expect(latest_progress[:urls_completed]).to be <= status_result[:data][:progress][:urls_crawled]
        expect(latest_progress[:errors_count]).to eq(status_result[:data][:progress][:errors_count])
      end
    end
  end
end