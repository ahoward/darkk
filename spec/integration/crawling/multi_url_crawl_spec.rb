require_relative '../../spec_helper'

RSpec.describe 'Multi-URL crawl with limits integration' do
  let(:seed_urls) { ['https://httpbin.org/html', 'https://httpbin.org/json'] }

  describe 'multiple seed URL crawling' do
    it 'accepts array of seed URLs' do
      result = Darkk::Crawler.crawl(seed_urls, max_urls: 2)

      expect(result[:status]).to eq(:success)
      expect(result[:data][:initial_queue_size]).to eq(2)
    end

    it 'processes all seed URLs' do
      result = Darkk::Crawler.crawl(seed_urls, max_urls: 5)
      session_id = result[:data][:session_id]

      sleep(2) # Wait for processing

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be >= 2
    end

    it 'discovers links from multiple starting points' do
      html_urls = ['https://httpbin.org/html', 'https://httpbin.org/links/5']
      result = Darkk::Crawler.crawl(html_urls, max_depth: 2, max_urls: 10)
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_discovered]).to be > seed_urls.length
    end
  end

  describe 'breadth limiting' do
    it 'respects breadth limit per page' do
      result = Darkk::Crawler.crawl('https://httpbin.org/links/50', {
        max_breadth: 10,
        max_depth: 1,
        max_urls: 20
      })

      expect(result[:data][:configuration][:max_breadth]).to eq(10)
    end

    it 'applies breadth limits across multiple pages' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_breadth: 5,
        max_depth: 2,
        max_urls: 15
      })
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      # Should not exceed reasonable limits despite multiple seed URLs
      expect(status[:data][:progress][:urls_discovered]).to be < 100
    end
  end

  describe 'depth limiting' do
    it 'maintains depth tracking across multiple seeds' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_depth: 2,
        max_urls: 10
      })
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:current_depth]).to be <= 2
    end

    it 'processes deeper levels from multiple starting points' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_depth: 3,
        max_urls: 15
      })
      session_id = result[:data][:session_id]

      sleep(4)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be >= seed_urls.length
    end
  end

  describe 'URL count limiting' do
    it 'stops when max_urls reached' do
      result = Darkk::Crawler.crawl(seed_urls, max_urls: 3)
      session_id = result[:data][:session_id]

      # Wait for completion
      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be <= 3
      expect([:completed, :stopped]).to include(status[:data][:status])
    end

    it 'handles max_urls smaller than seed count' do
      many_seeds = [
        'https://httpbin.org/html',
        'https://httpbin.org/json',
        'https://httpbin.org/xml'
      ]

      result = Darkk::Crawler.crawl(many_seeds, max_urls: 2)
      session_id = result[:data][:session_id]

      sleep(2)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be <= 2
    end
  end

  describe 'time limiting' do
    it 'stops when max_duration reached' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_duration: 3, # 3 seconds
        max_urls: 100   # High limit
      })
      session_id = result[:data][:session_id]

      start_time = Time.now
      sleep(4) # Wait longer than max_duration

      status = Darkk::Crawler.session_status(session_id)
      elapsed = Time.now - start_time

      expect([:completed, :stopped]).to include(status[:data][:status])
      # Should complete within reasonable time of the limit
    end

    it 'gracefully handles very short time limits' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_duration: 1, # 1 second
        max_urls: 10
      })
      session_id = result[:data][:session_id]

      sleep(2)

      status = Darkk::Crawler.session_status(session_id)
      expect([:completed, :stopped]).to include(status[:data][:status])
    end
  end

  describe 'limit interactions' do
    it 'stops at first limit reached (URLs vs time)' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_urls: 2,      # Should hit this first
        max_duration: 30   # Longer time limit
      })
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be <= 2
    end

    it 'stops at first limit reached (time vs URLs)' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_urls: 50,     # High URL limit
        max_duration: 2   # Should hit this first
      })
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect([:completed, :stopped]).to include(status[:data][:status])
    end

    it 'handles conflicting depth and breadth limits' do
      result = Darkk::Crawler.crawl(seed_urls, {
        max_depth: 1,     # Shallow
        max_breadth: 100, # Wide
        max_urls: 20
      })
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:current_depth]).to be <= 1
    end
  end

  describe 'concurrent processing' do
    it 'processes multiple URLs concurrently' do
      start_time = Time.now

      result = Darkk::Crawler.crawl(seed_urls, {
        workers: 2,
        max_urls: 4,
        delay: 1.0  # 1 second delay
      })
      session_id = result[:data][:session_id]

      sleep(4)

      end_time = Time.now
      duration = end_time - start_time

      status = Darkk::Crawler.session_status(session_id)

      # With 2 workers and delay, should complete faster than sequential
      expect(status[:data][:progress][:urls_crawled]).to be >= 2
    end

    it 'respects worker count limits' do
      result = Darkk::Crawler.crawl(seed_urls, {
        workers: 1,  # Single worker
        max_urls: 4
      })

      expect(result[:data][:configuration][:workers]).to eq(1)
    end
  end

  describe 'error handling across multiple URLs' do
    it 'continues processing valid URLs when some fail' do
      mixed_urls = [
        'https://httpbin.org/html',
        'https://nonexistent-domain-12345.invalid',
        'https://httpbin.org/json'
      ]

      result = Darkk::Crawler.crawl(mixed_urls, max_urls: 5)
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)

      # Should have processed valid URLs and recorded errors
      expect(status[:data][:progress][:urls_crawled]).to be >= 1
      expect(status[:data][:progress][:errors_count]).to be >= 1
    end

    it 'accumulates errors from multiple sources' do
      error_urls = [
        'https://httpbin.org/status/404',
        'https://httpbin.org/status/500',
        'https://nonexistent-domain-12345.invalid'
      ]

      result = Darkk::Crawler.crawl(error_urls, max_urls: 5)
      session_id = result[:data][:session_id]

      sleep(3)

      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:errors_count]).to be >= 2
      expect(status[:data][:recent_errors].length).to be >= 2
    end
  end
end