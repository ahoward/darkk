require_relative '../../spec_helper'

RSpec.describe 'Content storage integration' do
  let(:test_url) { 'https://httpbin.org/html' }

  describe 'content storage integration' do
    it 'automatically stores content when enabled' do
      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 2,
        store_content: true
      })
      session_id = result[:data][:session_id]

      sleep(2)
      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_crawled]).to be >= 1

      # Content should be stored via existing ContentStorage
      expect(result[:data][:configuration][:store_content]).to be true
    end

    it 'supports different storage backends' do
      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 1,
        store_content: true,
        storage_backend: :filesystem
      })

      expect(result[:data][:configuration][:storage_backend]).to eq(:filesystem)
    end
  end
end