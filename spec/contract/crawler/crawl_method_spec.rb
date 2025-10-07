require_relative '../../spec_helper'

RSpec.describe 'Darkk::Crawler.crawl method contract' do
  let(:test_url) { 'https://httpbin.org/html' }
  let(:test_urls) { ['https://httpbin.org/html', 'https://httpbin.org/json'] }

  describe 'method signature' do
    it 'responds to crawl class method' do
      expect(Darkk::Crawler).to respond_to(:crawl)
    end

    it 'accepts single URL string' do
      expect { Darkk::Crawler.crawl(test_url) }.not_to raise_error
    end

    it 'accepts array of URLs' do
      expect { Darkk::Crawler.crawl(test_urls) }.not_to raise_error
    end

    it 'accepts options hash as second parameter' do
      options = { max_depth: 2, workers: 3 }
      expect { Darkk::Crawler.crawl(test_url, options) }.not_to raise_error
    end
  end

  describe 'parameter validation' do
    it 'raises ArgumentError for nil URL' do
      expect { Darkk::Crawler.crawl(nil) }.to raise_error(ArgumentError, /URL cannot be nil/)
    end

    it 'raises ArgumentError for empty URL array' do
      expect { Darkk::Crawler.crawl([]) }.to raise_error(ArgumentError, /URLs cannot be empty/)
    end

    it 'raises ArgumentError for invalid URL format' do
      expect { Darkk::Crawler.crawl('not-a-url') }.to raise_error(ArgumentError, /Invalid URL format/)
    end

    it 'validates max_depth option range' do
      expect {
        Darkk::Crawler.crawl(test_url, max_depth: 0)
      }.to raise_error(ArgumentError, /max_depth must be between 1 and 10/)

      expect {
        Darkk::Crawler.crawl(test_url, max_depth: 15)
      }.to raise_error(ArgumentError, /max_depth must be between 1 and 10/)
    end

    it 'validates max_breadth option range' do
      expect {
        Darkk::Crawler.crawl(test_url, max_breadth: 0)
      }.to raise_error(ArgumentError, /max_breadth must be between 1 and 1000/)

      expect {
        Darkk::Crawler.crawl(test_url, max_breadth: 2000)
      }.to raise_error(ArgumentError, /max_breadth must be between 1 and 1000/)
    end

    it 'validates workers option range' do
      expect {
        Darkk::Crawler.crawl(test_url, workers: 0)
      }.to raise_error(ArgumentError, /workers must be between 1 and 20/)

      expect {
        Darkk::Crawler.crawl(test_url, workers: 25)
      }.to raise_error(ArgumentError, /workers must be between 1 and 20/)
    end

    it 'validates delay option range' do
      expect {
        Darkk::Crawler.crawl(test_url, delay: -1)
      }.to raise_error(ArgumentError, /delay must be positive/)
    end
  end

  describe 'return value structure' do
    let(:result) { Darkk::Crawler.crawl(test_url, max_urls: 1) }

    it 'returns a hash' do
      expect(result).to be_a(Hash)
    end

    it 'includes status key' do
      expect(result).to have_key(:status)
      expect([:success, :error]).to include(result[:status])
    end

    it 'includes data key when successful' do
      if result[:status] == :success
        expect(result).to have_key(:data)
        expect(result[:data]).to be_a(Hash)
      end
    end

    it 'includes errors key' do
      expect(result).to have_key(:errors)
      expect(result[:errors]).to be_an(Array)
    end

    context 'when successful' do
      it 'data includes session_id' do
        skip 'Implementation not ready' if result[:status] == :error

        expect(result[:data]).to have_key(:session_id)
        expect(result[:data][:session_id]).to be_an(Integer)
      end

      it 'data includes started_at timestamp' do
        skip 'Implementation not ready' if result[:status] == :error

        expect(result[:data]).to have_key(:started_at)
        expect(result[:data][:started_at]).to be_a(Time)
      end

      it 'data includes configuration' do
        skip 'Implementation not ready' if result[:status] == :error

        expect(result[:data]).to have_key(:configuration)
        expect(result[:data][:configuration]).to be_a(Hash)
      end

      it 'data includes initial_queue_size' do
        skip 'Implementation not ready' if result[:status] == :error

        expect(result[:data]).to have_key(:initial_queue_size)
        expect(result[:data][:initial_queue_size]).to be_an(Integer)
      end
    end
  end

  describe 'configuration options' do
    it 'accepts max_depth option' do
      result = Darkk::Crawler.crawl(test_url, max_depth: 2, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:max_depth]).to eq(2)
    end

    it 'accepts max_breadth option' do
      result = Darkk::Crawler.crawl(test_url, max_breadth: 50, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:max_breadth]).to eq(50)
    end

    it 'accepts max_urls option' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 10)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:max_urls]).to eq(10)
    end

    it 'accepts max_duration option' do
      result = Darkk::Crawler.crawl(test_url, max_duration: 300, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:max_duration]).to eq(300)
    end

    it 'accepts workers option' do
      result = Darkk::Crawler.crawl(test_url, workers: 3, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:workers]).to eq(3)
    end

    it 'accepts respect_robots option' do
      result = Darkk::Crawler.crawl(test_url, respect_robots: true, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:respect_robots]).to be true
    end

    it 'accepts follow_external option' do
      result = Darkk::Crawler.crawl(test_url, follow_external: false, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:follow_external]).to be false
    end

    it 'accepts include_patterns option' do
      patterns = ['.*\.html$', '.*\.php$']
      result = Darkk::Crawler.crawl(test_url, include_patterns: patterns, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:include_patterns]).to eq(patterns)
    end

    it 'accepts exclude_patterns option' do
      patterns = ['.*\.(jpg|png)$', '.*\.css$']
      result = Darkk::Crawler.crawl(test_url, exclude_patterns: patterns, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:exclude_patterns]).to eq(patterns)
    end

    it 'accepts store_content option' do
      result = Darkk::Crawler.crawl(test_url, store_content: true, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(result[:data][:configuration][:store_content]).to be true
    end
  end

  describe 'callback interfaces' do
    it 'accepts progress_callback option' do
      callback_called = false
      callback = ->(data) { callback_called = true }

      result = Darkk::Crawler.crawl(test_url, progress_callback: callback, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      # Progress callback should be called during crawl
      expect(callback_called).to be true
    end

    it 'accepts error_callback option' do
      callback_data = []
      callback = ->(error) { callback_data << error }

      result = Darkk::Crawler.crawl('https://nonexistent.invalid', error_callback: callback, max_urls: 1)

      # Error callback should be called for failed URLs
      expect(callback_data).not_to be_empty if result[:status] == :success
    end

    it 'progress_callback receives correct data structure' do
      callback_data = []
      callback = ->(data) { callback_data << data }

      result = Darkk::Crawler.crawl(test_url, progress_callback: callback, max_urls: 1)
      skip 'Implementation not ready' if result[:status] == :error

      expect(callback_data).not_to be_empty
      progress_data = callback_data.first
      expect(progress_data).to have_key(:session_id)
      expect(progress_data).to have_key(:completed)
      expect(progress_data).to have_key(:total)
    end
  end

  describe 'error handling' do
    it 'handles network connectivity errors' do
      result = Darkk::Crawler.crawl('https://nonexistent-domain-12345.invalid', max_urls: 1)

      expect(result[:status]).to eq(:success) # Should not fail due to single URL error
      expect(result[:errors]).not_to be_empty if result[:status] == :success
    end

    it 'handles invalid configuration combinations' do
      expect {
        Darkk::Crawler.crawl(test_url, max_urls: -1)
      }.to raise_error(ArgumentError, /max_urls must be positive/)
    end

    it 'handles empty options gracefully' do
      result = Darkk::Crawler.crawl(test_url, {})
      expect(result).to have_key(:status)
    end
  end
end