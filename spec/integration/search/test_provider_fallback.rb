# Integration test for search provider fallback mechanism
#
# This test validates the search system's ability to automatically fallback
# from a primary search provider (Ahmia) to a fallback provider (DuckDuckGo)
# when the primary provider fails.
#
# Test Requirements (TDD - MUST FAIL initially):
# - SearchClient class doesn't exist yet
# - Search provider classes don't exist yet
# - Provider fallback logic doesn't exist yet
# - Search result normalization doesn't exist yet
#
# Expected Implementation Components:
# - Darkk::SearchClient - Main search orchestration class
# - Darkk::Search::ProviderTimeoutError - Provider-specific error classes
# - Darkk::Search::ProviderNetworkError - Network error handling
# - Darkk::Search::SearchResult - Normalized search result structure
# - Provider availability checking logic
# - Exponential backoff retry mechanism
# - Configuration-driven fallback behavior

require 'spec_helper'
require 'vcr'

RSpec.describe 'Search Provider Fallback Integration', type: :integration do
  let(:config) do
    {
      search: {
        providers: {
          primary: 'ahmia',
          fallback: 'duckduckgo'
        },
        fallback: {
          enabled: true,
          max_retries: 3,
          retry_delay: 1.0
        },
        timeout: 30
      },
      tor: {
        host: '127.0.0.1',
        port: 9050,
        timeout: 30
      }
    }
  end

  let(:search_term) { 'privacy tools' }

  before(:each) do
    # Ensure clean state before each test
    @search_client = nil
  end

  after(:each) do
    # Clean up any client connections
    @search_client&.close if @search_client&.respond_to?(:close)
  end

  describe 'automatic provider fallback' do
    it 'falls back from Ahmia to DuckDuckGo when primary provider fails' do
      VCR.use_cassette('search_provider_fallback_ahmia_to_duckduckgo') do
        # This test expects SearchClient class that doesn't exist yet
        expect {
          @search_client = Darkk::SearchClient.new(config)
        }.not_to raise_error

        # Mock Ahmia provider failure
        allow(@search_client.providers[:ahmia]).to receive(:search)
          .with(search_term)
          .and_raise(Darkk::Search::ProviderTimeoutError.new('Ahmia timeout'))

        # Perform search - should automatically fallback to DuckDuckGo
        result = @search_client.search(search_term)

        # Verify fallback occurred
        expect(result).to be_successful
        expect(result.provider_used).to eq('duckduckgo')
        expect(result.fallback_occurred).to be true
        expect(result.primary_provider_error).to include('Ahmia timeout')

        # Verify results quality
        expect(result.results).to be_an(Array)
        expect(result.results.length).to be > 0
        expect(result.results.first).to have_key(:title)
        expect(result.results.first).to have_key(:url)
        expect(result.results.first).to have_key(:description)

        # Verify search metadata
        expect(result.search_term).to eq(search_term)
        expect(result.total_results).to be > 0
        expect(result.search_time).to be > 0
      end
    end

    it 'maintains search quality across different providers' do
      VCR.use_cassette('search_quality_comparison') do
        @search_client = Darkk::SearchClient.new(config)

        # Search using primary provider (Ahmia)
        primary_result = @search_client.search_with_provider('ahmia', search_term)

        # Search using fallback provider (DuckDuckGo)
        fallback_result = @search_client.search_with_provider('duckduckgo', search_term)

        # Both should return valid results
        expect(primary_result).to be_successful
        expect(fallback_result).to be_successful

        # Results should have similar structure
        expect(primary_result.results.first.keys).to eq(fallback_result.results.first.keys)

        # Quality metrics should be within acceptable range
        expect(fallback_result.results.length).to be >= (primary_result.results.length * 0.7)

        # Verify result relevance (basic check for search term presence)
        primary_relevant = primary_result.results.count do |r|
          "#{r[:title]} #{r[:description]}".downcase.include?(search_term.downcase)
        end

        fallback_relevant = fallback_result.results.count do |r|
          "#{r[:title]} #{r[:description]}".downcase.include?(search_term.downcase)
        end

        expect(fallback_relevant.to_f / fallback_result.results.length).to be >= 0.3
      end
    end
  end

  describe 'provider availability checking' do
    it 'correctly identifies when primary provider is unavailable' do
      @search_client = Darkk::SearchClient.new(config)

      # Simulate Ahmia being completely unavailable
      allow(@search_client.providers[:ahmia]).to receive(:available?)
        .and_return(false)

      availability_check = @search_client.check_provider_availability

      expect(availability_check[:ahmia][:available]).to be false
      expect(availability_check[:duckduckgo][:available]).to be true
    end

    it 'performs health checks on all configured providers' do
      @search_client = Darkk::SearchClient.new(config)

      health_status = @search_client.provider_health_check

      expect(health_status).to have_key(:ahmia)
      expect(health_status).to have_key(:duckduckgo)

      health_status.each do |provider, status|
        expect(status).to have_key(:available)
        expect(status).to have_key(:response_time)
        expect(status).to have_key(:last_checked)
        expect(status[:response_time]).to be_a(Numeric) if status[:available]
      end
    end
  end

  describe 'error handling and retry logic' do
    it 'retries failed providers with exponential backoff' do
      @search_client = Darkk::SearchClient.new(config)

      call_times = []
      allow(@search_client.providers[:ahmia]).to receive(:search) do |term|
        call_times << Time.now
        if call_times.length < 3
          raise Darkk::Search::ProviderNetworkError.new('Network error')
        else
          # Succeed on third attempt
          Darkk::Search::SearchResult.new(
            provider: 'ahmia',
            search_term: term,
            results: [{ title: 'Test Result', url: 'http://test.onion', description: 'Test' }]
          )
        end
      end

      start_time = Time.now
      result = @search_client.search(search_term)

      expect(result).to be_successful
      expect(call_times.length).to eq(3)

      # Verify exponential backoff (approximate timing)
      expect(call_times[1] - call_times[0]).to be >= 1.0  # First retry delay
      expect(call_times[2] - call_times[1]).to be >= 2.0  # Second retry delay (doubled)
    end

    it 'handles complete provider failure gracefully' do
      @search_client = Darkk::SearchClient.new(config)

      # Make both providers fail
      allow(@search_client.providers[:ahmia]).to receive(:search)
        .and_raise(Darkk::Search::ProviderTimeoutError.new('Ahmia failed'))

      allow(@search_client.providers[:duckduckgo]).to receive(:search)
        .and_raise(Darkk::Search::ProviderNetworkError.new('DuckDuckGo failed'))

      result = @search_client.search(search_term)

      expect(result).not_to be_successful
      expect(result.error_type).to eq('all_providers_failed')
      expect(result.provider_errors).to have_key(:ahmia)
      expect(result.provider_errors).to have_key(:duckduckgo)
      expect(result.provider_errors[:ahmia]).to include('Ahmia failed')
      expect(result.provider_errors[:duckduckgo]).to include('DuckDuckGo failed')
    end

    it 'respects maximum retry attempts configuration' do
      config_with_max_retries = config.dup
      config_with_max_retries[:search][:fallback][:max_retries] = 2

      @search_client = Darkk::SearchClient.new(config_with_max_retries)

      retry_count = 0
      allow(@search_client.providers[:ahmia]).to receive(:search) do |term|
        retry_count += 1
        raise Darkk::Search::ProviderTimeoutError.new('Persistent failure')
      end

      # Should fallback to DuckDuckGo after max retries exceeded
      allow(@search_client.providers[:duckduckgo]).to receive(:search)
        .and_return(Darkk::Search::SearchResult.new(
          provider: 'duckduckgo',
          search_term: search_term,
          results: [{ title: 'Fallback Result', url: 'http://fallback.onion', description: 'Fallback' }]
        ))

      result = @search_client.search(search_term)

      expect(retry_count).to eq(2)  # Only 2 retries, then fallback
      expect(result).to be_successful
      expect(result.provider_used).to eq('duckduckgo')
    end
  end

  describe 'fallback configuration behavior' do
    it 'respects disabled fallback configuration' do
      config_no_fallback = config.dup
      config_no_fallback[:search][:fallback][:enabled] = false

      @search_client = Darkk::SearchClient.new(config_no_fallback)

      allow(@search_client.providers[:ahmia]).to receive(:search)
        .and_raise(Darkk::Search::ProviderTimeoutError.new('Ahmia failed'))

      result = @search_client.search(search_term)

      expect(result).not_to be_successful
      expect(result.fallback_occurred).to be false
      expect(result.error_type).to eq('primary_provider_failed')
    end

    it 'handles custom retry delay configuration' do
      config_custom_delay = config.dup
      config_custom_delay[:search][:fallback][:retry_delay] = 0.5

      @search_client = Darkk::SearchClient.new(config_custom_delay)

      call_times = []
      allow(@search_client.providers[:ahmia]).to receive(:search) do |term|
        call_times << Time.now
        if call_times.length < 2
          raise Darkk::Search::ProviderNetworkError.new('Network error')
        else
          Darkk::Search::SearchResult.new(
            provider: 'ahmia',
            search_term: term,
            results: [{ title: 'Test Result', url: 'http://test.onion', description: 'Test' }]
          )
        end
      end

      result = @search_client.search(search_term)

      expect(result).to be_successful
      expect(call_times[1] - call_times[0]).to be >= 0.5
      expect(call_times[1] - call_times[0]).to be < 1.0  # Should use custom delay, not default
    end

    it 'supports provider priority configuration' do
      config_custom_priority = config.dup
      config_custom_priority[:search][:providers] = {
        primary: 'duckduckgo',
        fallback: 'ahmia'
      }

      @search_client = Darkk::SearchClient.new(config_custom_priority)

      # Make DuckDuckGo (now primary) fail
      allow(@search_client.providers[:duckduckgo]).to receive(:search)
        .and_raise(Darkk::Search::ProviderTimeoutError.new('DuckDuckGo failed'))

      # Ahmia (now fallback) should succeed
      allow(@search_client.providers[:ahmia]).to receive(:search)
        .and_return(Darkk::Search::SearchResult.new(
          provider: 'ahmia',
          search_term: search_term,
          results: [{ title: 'Ahmia Result', url: 'http://ahmia.onion', description: 'From Ahmia' }]
        ))

      result = @search_client.search(search_term)

      expect(result).to be_successful
      expect(result.provider_used).to eq('ahmia')
      expect(result.fallback_occurred).to be true
    end
  end

  describe 'search result consistency' do
    it 'normalizes search results from different providers' do
      @search_client = Darkk::SearchClient.new(config)

      # Mock different result formats from providers
      allow(@search_client.providers[:ahmia]).to receive(:search)
        .and_return(Darkk::Search::SearchResult.new(
          provider: 'ahmia',
          search_term: search_term,
          results: [
            { title: 'Ahmia Result', url: 'http://ahmia-result.onion', description: 'Ahmia description' }
          ]
        ))

      allow(@search_client.providers[:duckduckgo]).to receive(:search)
        .and_return(Darkk::Search::SearchResult.new(
          provider: 'duckduckgo',
          search_term: search_term,
          results: [
            { title: 'DDG Result', url: 'http://ddg-result.onion', description: 'DDG description' }
          ]
        ))

      # Test with primary provider
      primary_result = @search_client.search_with_provider('ahmia', search_term)

      # Force fallback by making primary fail, then test fallback
      allow(@search_client.providers[:ahmia]).to receive(:search)
        .and_raise(Darkk::Search::ProviderTimeoutError.new('Forced failure'))

      fallback_result = @search_client.search(search_term)

      # Both should have consistent result structure
      expect(primary_result.results.first.keys.sort).to eq(fallback_result.results.first.keys.sort)

      # Both should have required fields
      [primary_result, fallback_result].each do |result|
        expect(result.results.first).to have_key(:title)
        expect(result.results.first).to have_key(:url)
        expect(result.results.first).to have_key(:description)
      end
    end
  end
end