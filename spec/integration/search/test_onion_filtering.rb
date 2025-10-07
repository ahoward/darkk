require 'spec_helper'

RSpec.describe 'Onion URL Filtering Integration', type: :integration do
  describe 'Search Result Filtering' do
    let(:mixed_search_results) do
      [
        'http://example.com/page1',
        'http://3g2upl4pq6kufc4m.onion',                    # DuckDuckGo v2 onion
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion', # Facebook v3 onion
        'https://www.google.com/search?q=test',
        'http://invalid-onion.onion',                       # Invalid v2 length
        'https://duckduckgogg42ts72.onion',                 # DuckDuckGo v2 onion
        'ftp://file-server.com/downloads',
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion/login', # v3 with path
        '',                                                 # Empty string
        'not-a-url-at-all',                                # Malformed
        'https://7rmath4ro2of2a42.onion',                   # Valid v2 onion
        'https://test.onion',                               # Too short to be valid
        'http://www.clearnet-site.org',
        'https://longinvalidonionaddressthatistoolongtobevalidv3onionaddress.onion' # Too long
      ]
    end

    let(:expected_v2_onions) do
      [
        'http://3g2upl4pq6kufc4m.onion',
        'https://duckduckgogg42ts72.onion',
        'https://7rmath4ro2of2a42.onion'
      ]
    end

    let(:expected_v3_onions) do
      [
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion',
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion/login'
      ]
    end

    context 'when filtering mixed search results to only onion URLs' do
      it 'returns only valid onion addresses from mixed results' do
        # This test MUST FAIL initially - the OnionFilter class doesn't exist yet
        expect { Darkk::Search::OnionFilter.new }.not_to raise_error

        filter = Darkk::Search::OnionFilter.new
        filtered_results = filter.filter_onion_urls(mixed_search_results)

        expect(filtered_results).to be_an(Array)
        expect(filtered_results.length).to eq(5) # 3 v2 + 2 v3 onions

        # Should contain all valid onion URLs
        expected_onions = expected_v2_onions + expected_v3_onions
        expect(filtered_results).to match_array(expected_onions)

        # Should not contain any clearnet URLs
        filtered_results.each do |url|
          expect(url).to include('.onion')
        end
      end

      it 'excludes invalid or malformed URLs' do
        filter = Darkk::Search::OnionFilter.new
        filtered_results = filter.filter_onion_urls(mixed_search_results)

        # Should not include empty strings
        expect(filtered_results).not_to include('')

        # Should not include malformed URLs
        expect(filtered_results).not_to include('not-a-url-at-all')

        # Should not include clearnet sites
        expect(filtered_results).not_to include('http://example.com/page1')
        expect(filtered_results).not_to include('https://www.google.com/search?q=test')
        expect(filtered_results).not_to include('http://www.clearnet-site.org')

        # Should not include non-HTTP protocols
        expect(filtered_results).not_to include('ftp://file-server.com/downloads')
      end
    end

    context 'v2 onion address validation' do
      let(:valid_v2_addresses) do
        [
          'http://3g2upl4pq6kufc4m.onion',                    # 16 chars
          'https://duckduckgogg42ts72.onion',                 # 16 chars
          'http://7rmath4ro2of2a42.onion',                    # 16 chars
          'https://facebookcorewwwi.onion'                    # 16 chars
        ]
      end

      let(:invalid_v2_addresses) do
        [
          'http://short.onion',                               # Too short
          'https://toolongforthisformat.onion',               # Too long for v2
          'http://invalid-chars!.onion',                      # Invalid characters
          'https://UPPERCASE.onion'                           # Uppercase (should be lowercase)
        ]
      end

      it 'validates correct v2 onion address format' do
        filter = Darkk::Search::OnionFilter.new

        valid_v2_addresses.each do |address|
          expect(filter.valid_v2_onion?(address)).to be(true), "Expected #{address} to be valid v2"
        end
      end

      it 'rejects invalid v2 onion addresses' do
        filter = Darkk::Search::OnionFilter.new

        invalid_v2_addresses.each do |address|
          expect(filter.valid_v2_onion?(address)).to be(false), "Expected #{address} to be invalid v2"
        end
      end
    end

    context 'v3 onion address validation' do
      let(:valid_v3_addresses) do
        [
          'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion',
          'http://duckduckgogg42ts72.onion',                  # This is actually v2, should fail v3 validation
          'https://3g2upl4pq6kufc4m.onion'                    # This is v2, should fail v3 validation
        ]
      end

      let(:invalid_v3_addresses) do
        [
          'https://tooshortforv3.onion',                      # Too short for v3
          'https://waytoolongtobeavalidv3onionaddressthisistoolongforanystandard.onion', # Too long
          'https://invalid-chars-in-base32!@#.onion',         # Invalid base32 characters
          'https://UPPERCASESHOULDNOTWORK.onion'              # Uppercase
        ]
      end

      it 'validates correct v3 onion address format' do
        filter = Darkk::Search::OnionFilter.new

        # Only the first address should be valid v3 (56 chars)
        expect(filter.valid_v3_onion?(valid_v3_addresses[0])).to be true

        # The v2 addresses should not validate as v3
        expect(filter.valid_v3_onion?(valid_v3_addresses[1])).to be false
        expect(filter.valid_v3_onion?(valid_v3_addresses[2])).to be false
      end

      it 'rejects invalid v3 onion addresses' do
        filter = Darkk::Search::OnionFilter.new

        invalid_v3_addresses.each do |address|
          expect(filter.valid_v3_onion?(address)).to be(false), "Expected #{address} to be invalid v3"
        end
      end
    end

    context 'URL format validation and sanitization' do
      let(:urls_needing_sanitization) do
        [
          '  https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion  ', # Leading/trailing spaces
          'HTTPS://3G2UPL4PQ6KUFC4M.ONION',                  # Uppercase
          'http://duckduckgogg42ts72.onion/',                 # Trailing slash
          'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion?ref=test' # Query params
        ]
      end

      it 'sanitizes and normalizes valid onion URLs' do
        filter = Darkk::Search::OnionFilter.new

        sanitized = filter.sanitize_url(urls_needing_sanitization[0])
        expect(sanitized).to eq('https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion')

        sanitized = filter.sanitize_url(urls_needing_sanitization[1])
        expect(sanitized).to eq('https://3g2upl4pq6kufc4m.onion')

        sanitized = filter.sanitize_url(urls_needing_sanitization[2])
        expect(sanitized).to eq('http://duckduckgogg42ts72.onion')
      end

      it 'preserves valid paths and fragments in onion URLs' do
        filter = Darkk::Search::OnionFilter.new

        url_with_path = 'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion/login/page'
        sanitized = filter.sanitize_url(url_with_path)
        expect(sanitized).to eq(url_with_path)

        url_with_fragment = 'https://3g2upl4pq6kufc4m.onion#section1'
        sanitized = filter.sanitize_url(url_with_fragment)
        expect(sanitized).to eq(url_with_fragment)
      end

      it 'handles edge cases gracefully' do
        filter = Darkk::Search::OnionFilter.new

        # Nil input
        expect(filter.sanitize_url(nil)).to be_nil

        # Empty string
        expect(filter.sanitize_url('')).to eq('')

        # Non-onion URL should return nil or be rejected
        expect(filter.sanitize_url('https://google.com')).to be_nil
      end
    end

    context 'edge cases with malformed URLs' do
      let(:malformed_urls) do
        [
          'ht tp://broken-protocol.onion',                    # Space in protocol
          'https://.onion',                                   # Missing hostname
          'https://double..dots.onion',                       # Double dots
          'https://ends-with-dash-.onion',                    # Ends with dash
          'https://-starts-with-dash.onion',                  # Starts with dash
          'https://has space.onion',                          # Space in hostname
          'onion-without-protocol.onion',                     # Missing protocol
          'https://validonion.onion.fake.com',                # Onion as subdomain
          'https://invalidonion..onion',                      # Double dots before .onion
          'javascript:alert("xss").onion'                     # JavaScript protocol
        ]
      end

      it 'rejects all malformed URLs' do
        filter = Darkk::Search::OnionFilter.new

        malformed_urls.each do |url|
          expect(filter.valid_onion_url?(url)).to be(false), "Expected #{url} to be rejected"
        end
      end

      it 'handles malformed URLs in batch filtering without errors' do
        filter = Darkk::Search::OnionFilter.new

        expect { filter.filter_onion_urls(malformed_urls) }.not_to raise_error

        filtered = filter.filter_onion_urls(malformed_urls)
        expect(filtered).to be_empty
      end
    end

    context 'comprehensive integration test' do
      it 'processes large batches of mixed URLs efficiently' do
        filter = Darkk::Search::OnionFilter.new

        # Create a large batch with mixed content
        large_batch = []
        100.times do |i|
          large_batch += [
            "https://clearnet-site-#{i}.com",
            "https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion/page#{i}",
            "http://3g2upl4pq6kufc4m.onion",
            "invalid-url-#{i}",
            "",
            nil
          ].compact
        end

        start_time = Time.now
        filtered = filter.filter_onion_urls(large_batch)
        processing_time = Time.now - start_time

        # Should complete in reasonable time (under 1 second for this batch size)
        expect(processing_time).to be < 1.0

        # Should return only valid onion URLs
        expect(filtered.length).to eq(200) # 2 onions * 100 iterations

        filtered.each do |url|
          expect(url).to include('.onion')
          expect(filter.valid_onion_url?(url)).to be true
        end
      end
    end
  end
end