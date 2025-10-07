require_relative '../../spec_helper'

RSpec.describe 'Crawl limits enforcement integration' do
  let(:test_url) { 'https://httpbin.org/html' }

  describe 'limit enforcement' do
    it 'enforces max_urls limit strictly' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 3)
      session_id = result[:data][:session_id]

      sleep(3)
      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be <= 3
    end

    it 'enforces time limits' do
      result = Darkk::Crawler.crawl(test_url, {
        max_duration: 2,
        max_urls: 50
      })
      session_id = result[:data][:session_id]

      sleep(3)
      status = Darkk::Crawler.session_status(session_id)
      expect([:completed, :stopped]).to include(status[:data][:status])
    end
  end
end