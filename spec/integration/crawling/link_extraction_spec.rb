require_relative '../../spec_helper'

RSpec.describe 'Link extraction integration' do
  describe 'HTML link discovery' do
    it 'extracts links from HTML pages' do
      result = Darkk::Crawler.crawl('https://httpbin.org/links/5', {
        max_depth: 2,
        max_urls: 10
      })
      session_id = result[:data][:session_id]

      sleep(3)
      status = Darkk::Crawler.session_status(session_id)
      expect(status[:data][:progress][:urls_discovered]).to be > 1
    end

    it 'applies include/exclude filters' do
      result = Darkk::Crawler.crawl('https://httpbin.org/html', {
        include_patterns: ['.*httpbin.*'],
        exclude_patterns: ['.*\.(css|js|png)$'],
        max_depth: 2,
        max_urls: 10
      })

      expect(result[:data][:configuration][:include_patterns]).to eq(['.*httpbin.*'])
      expect(result[:data][:configuration][:exclude_patterns]).to eq(['.*\.(css|js|png)$'])
    end
  end
end