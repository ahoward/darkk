require 'spec_helper'

RSpec.describe 'Single URL Scraping' do
  let(:mock_tor_client) { instance_double(Darkk::TorClient) }

  before do
    allow(Darkk::TorClient).to receive(:new).and_return(mock_tor_client)
  end

  it 'scrapes a single .onion URL successfully' do
    url = 'http://example.onion'

    # Mock successful response
    allow(mock_tor_client).to receive(:fetch).with(url).and_return({
      body: '<html><head><title>Example</title></head><body>Content</body></html>',
      status_code: 200,
      content_type: 'text/html'
    })

    result = Darkk::Scraper.new.scrape(url)

    expect(result).to be_success
    expect(result.url).to eq(url)
    expect(result.content_data).not_to be_empty
    expect(result.scraped_at).to be_within(5).of(Time.now)
  end

  it 'handles connection timeouts gracefully' do
    url = 'http://nonexistent.onion'

    # Mock timeout error
    allow(mock_tor_client).to receive(:fetch).with(url).and_return({
      body: nil,
      status_code: 0,
      error: 'Connection timeout'
    })

    result = Darkk::Scraper.new.scrape(url)

    expect(result).to be_failed
    expect(result.error_message).to include('timeout')
  end
end