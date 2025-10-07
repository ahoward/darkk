require 'spec_helper'

# Integration Test: Basic Search Functionality (T007)
#
# This test validates end-to-end search functionality for discovering onion URLs
# through web search engines, filtering results, and formatting output for further
# processing by the darkk scraping pipeline.
#
# Key Features Tested:
# - End-to-end search functionality with real or mocked providers
# - Query processing and parameter validation
# - Onion URL filtering from mixed search results
# - Result formatting and validation for downstream processing
# - Basic error handling for network issues and provider unavailability
# - Real Tor connections as required by constitution
# - Search provider configuration and health checking
# - Rate limiting and timeout handling
# - Result deduplication and ranking
#
# Implementation Requirements:
# - CLI command: `darkk search "query terms"`
# - Search providers: Ahmia.fi and DuckDuckGo integration
# - Onion URL validation using .onion domain filtering
# - Result output compatible with existing scraping commands
# - Tor proxy usage for privacy-preserving search
# - Provider health checking and fallback mechanisms
# - Configurable result limits and timeouts
#
# This test MUST FAIL initially (TDD requirement) since search implementation
# doesn't exist yet.

RSpec.describe 'Basic Search Functionality', type: :integration do
  let(:config) { Darkk::Configuration.load }
  let(:tor_client) { Darkk::TorClient.new(**config[:tor] || {}) }

  before(:each) do
    # Skip tests if Tor is not available (as per constitution requirements)
    skip "Tor proxy not accessible - search tests require Tor" unless Darkk::Configuration.tor_accessible?
  end

  context 'when performing basic search operations' do
    it 'searches for onion URLs and returns filtered results' do
      query = "bitcoin marketplace"

      # This will fail initially since Darkk::SearchEngine doesn't exist
      search_engine = Darkk::SearchEngine.new(config: config)

      # Execute search through Tor proxy
      results = search_engine.search(query, limit: 10)

      # Validate search results structure
      expect(results).to be_a(Darkk::SearchResults)
      expect(results.status).to eq('success')
      expect(results.query).to eq(query)
      expect(results.total_found).to be >= 0
      expect(results.onion_urls).to be_an(Array)

      # All returned URLs should be onion addresses
      results.onion_urls.each do |url_result|
        expect(url_result.url).to match(/\.onion/i)
        expect(url_result.url).to match(/^https?:\/\/[a-z2-7]{16,56}\.onion/i)
        expect(url_result).to respond_to(:title)
        expect(url_result).to respond_to(:description)
        expect(url_result).to respond_to(:rank)
      end

      # Results should be properly ranked
      if results.onion_urls.length > 1
        ranks = results.onion_urls.map(&:rank)
        expect(ranks).to eq(ranks.sort)
      end
    end

    it 'handles empty search results gracefully' do
      query = "nonexistentterms123456789"

      search_engine = Darkk::SearchEngine.new(config: config)
      results = search_engine.search(query, limit: 10)

      expect(results.status).to eq('success')
      expect(results.onion_urls).to be_empty
      expect(results.total_found).to eq(0)
      expect(results.response_time).to be > 0
    end

    it 'validates and sanitizes search queries' do
      # Test query validation
      search_engine = Darkk::SearchEngine.new(config: config)

      # Empty query should be rejected
      expect { search_engine.search("", limit: 10) }.to raise_error(Darkk::SearchError, /Query cannot be empty/)

      # Extremely long query should be rejected
      long_query = "a" * 1000
      expect { search_engine.search(long_query, limit: 10) }.to raise_error(Darkk::SearchError, /Query too long/)

      # Query with special characters should be sanitized
      special_query = "bitcoin & marketplace <script>"
      results = search_engine.search(special_query, limit: 5)

      expect(results.sanitized_query).not_to include('<script>')
      expect(results.query).to eq(special_query)  # Original preserved
      expect(results.sanitized_query).to be_a(String)
    end

    it 'filters onion URLs from mixed search provider results' do
      query = "search test"

      search_engine = Darkk::SearchEngine.new(config: config)

      # Mock mixed results that include both onion and regular URLs
      allow(search_engine).to receive(:fetch_raw_results).and_return([
        { url: 'https://example.com/test', title: 'Regular Site', description: 'Not onion', rank: 1 },
        { url: 'http://test1234567890123456.onion', title: 'Onion Site 1', description: 'Valid onion', rank: 2 },
        { url: 'https://another-example.com/', title: 'Another Regular', description: 'Not onion', rank: 3 },
        { url: 'http://another123456789012345.onion', title: 'Onion Site 2', description: 'Another onion', rank: 4 }
      ])

      results = search_engine.search(query, limit: 10)

      # Should only return onion URLs
      expect(results.onion_urls.length).to eq(2)
      results.onion_urls.each do |url_result|
        expect(url_result.url).to include('.onion')
      end

      # Should preserve original ranking
      expect(results.onion_urls.first.rank).to eq(2)
      expect(results.onion_urls.last.rank).to eq(4)
    end

    it 'formats results for compatibility with scraping pipeline' do
      query = "marketplace"

      search_engine = Darkk::SearchEngine.new(config: config)
      results = search_engine.search(query, limit: 5)

      # Should provide URL list format compatible with scraper
      url_list = results.to_url_list
      expect(url_list).to be_an(Array)
      url_list.each do |url|
        expect(url).to be_a(String)
        expect(url).to match(/^https?:\/\//)
      end

      # Should provide structured format for further processing
      structured_results = results.to_hash
      expect(structured_results).to include(:query, :total_found, :onion_urls, :response_time)
      expect(structured_results[:onion_urls]).to be_an(Array)

      # Should support JSON serialization
      json_output = results.to_json
      expect(json_output).to be_a(String)
      parsed = JSON.parse(json_output)
      expect(parsed['query']).to eq(query)
      expect(parsed['onion_urls']).to be_an(Array)
    end
  end

  context 'when handling search provider interactions' do
    it 'uses Tor proxy for privacy-preserving search' do
      query = "privacy test"

      # Verify Tor is being used for search requests
      search_engine = Darkk::SearchEngine.new(config: config)

      # Mock the Tor client to verify it's being used
      expect(search_engine.tor_client).to receive(:fetch).at_least(:once).and_call_original

      results = search_engine.search(query, limit: 3)
      expect(results.used_tor_proxy).to be true
    end

    it 'handles provider health checking' do
      search_engine = Darkk::SearchEngine.new(config: config)

      # Check Ahmia provider health
      ahmia_health = search_engine.check_provider_health('ahmia')
      expect(ahmia_health).to include(:status, :response_time, :available)

      # Check DuckDuckGo provider health
      ddg_health = search_engine.check_provider_health('duckduckgo')
      expect(ddg_health).to include(:status, :response_time, :available)

      # At least one provider should be available
      expect([ahmia_health[:available], ddg_health[:available]]).to include(true)
    end

    it 'implements provider fallback mechanisms' do
      search_engine = Darkk::SearchEngine.new(config: config)
      query = "fallback test"

      # Mock primary provider failure
      allow(search_engine).to receive(:search_with_provider)
        .with('ahmia', query, anything)
        .and_raise(Darkk::ProviderError.new("Provider unavailable"))

      # Should fall back to secondary provider
      results = search_engine.search(query, limit: 5)

      expect(results.status).to eq('success')
      expect(results.provider_used).to eq('duckduckgo')  # fallback provider
      expect(results.fallback_used).to be true
    end

    it 'respects rate limiting and timeouts' do
      search_engine = Darkk::SearchEngine.new(config: config)

      # Configure with short timeout for testing
      search_engine.configure(timeout: 5, rate_limit: 1)

      query = "timeout test"
      start_time = Time.now

      results = search_engine.search(query, limit: 3)
      end_time = Time.now

      # Should complete within reasonable time
      expect(end_time - start_time).to be < 30  # seconds
      expect(results.response_time).to be > 0
      expect(results.response_time).to be < 30

      # Should respect rate limiting on subsequent requests
      expect {
        search_engine.search(query, limit: 1)
        search_engine.search(query, limit: 1)  # This should be rate limited
      }.not_to raise_error  # Should handle rate limiting gracefully
    end
  end

  context 'when handling error conditions' do
    it 'handles network connectivity issues gracefully' do
      search_engine = Darkk::SearchEngine.new(config: config)

      # Mock network failure
      allow(search_engine.tor_client).to receive(:fetch)
        .and_raise(Errno::ECONNREFUSED.new("Connection refused"))

      results = search_engine.search("network test", limit: 5)

      expect(results.status).to eq('error')
      expect(results.errors).to include(/Connection refused|Network error/)
      expect(results.onion_urls).to be_empty
      expect(results.total_found).to eq(0)
    end

    it 'handles malformed provider responses' do
      search_engine = Darkk::SearchEngine.new(config: config)

      # Mock malformed JSON response
      allow(search_engine.tor_client).to receive(:fetch)
        .and_return({ body: "invalid json {", status_code: 200, content_type: 'application/json' })

      results = search_engine.search("malformed test", limit: 3)

      expect(results.status).to eq('error')
      expect(results.errors).to include(/Invalid response format|Parse error/)
      expect(results.onion_urls).to be_empty
    end

    it 'handles provider service unavailability' do
      search_engine = Darkk::SearchEngine.new(config: config)

      # Mock 503 Service Unavailable
      allow(search_engine.tor_client).to receive(:fetch)
        .and_return({ body: nil, status_code: 503, error: "Service Unavailable" })

      results = search_engine.search("unavailable test", limit: 2)

      expect(results.status).to eq('error')
      expect(results.errors).to include(/Service unavailable|Provider error/)
      expect(results.provider_errors).to include('503')
    end

    it 'validates search parameters and provides helpful errors' do
      search_engine = Darkk::SearchEngine.new(config: config)

      # Invalid limit parameter
      expect {
        search_engine.search("test", limit: 0)
      }.to raise_error(Darkk::SearchError, /Invalid limit/)

      expect {
        search_engine.search("test", limit: 1000)
      }.to raise_error(Darkk::SearchError, /Limit too high/)

      # Invalid timeout
      expect {
        search_engine.search("test", limit: 5, timeout: -1)
      }.to raise_error(Darkk::SearchError, /Invalid timeout/)
    end
  end

  context 'when integrating with CLI interface' do
    it 'supports CLI command interface' do
      # This tests the CLI integration (will fail initially)
      cli_args = ['search', 'bitcoin marketplace', '--limit', '5', '--format', 'json']
      cli = Darkk::CLI.new(cli_args)

      expect(cli.command).to eq('search')
      expect(cli.search_query).to eq('bitcoin marketplace')
      expect(cli.options[:limit]).to eq(5)
      expect(cli.options[:format]).to eq('json')

      # Should be able to execute search command
      output = capture_stdout { cli.run }

      expect(output).to include('"query"')
      expect(output).to include('"onion_urls"')
      expect(output).to include('"total_found"')

      parsed_output = JSON.parse(output)
      expect(parsed_output['query']).to eq('bitcoin marketplace')
      expect(parsed_output['onion_urls']).to be_an(Array)
    end

    it 'outputs results in multiple formats' do
      search_engine = Darkk::SearchEngine.new(config: config)
      results = search_engine.search("format test", limit: 3)

      # Human-readable format (default)
      human_output = results.format(:human)
      expect(human_output).to include("Search Results")
      expect(human_output).to include("Query:")
      expect(human_output).to include("Total found:")

      # JSON format
      json_output = results.format(:json)
      parsed = JSON.parse(json_output)
      expect(parsed).to include('query', 'onion_urls', 'total_found')

      # URL list format (for piping to scraper)
      url_list_output = results.format(:urls)
      lines = url_list_output.strip.split("\n")
      lines.each do |line|
        expect(line).to match(/^https?:\/\/.*\.onion/)
      end
    end
  end

  # Helper method to capture stdout during CLI execution
  def capture_stdout
    original_stdout = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original_stdout
  end
end