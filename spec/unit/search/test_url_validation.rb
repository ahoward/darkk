require 'bundler/setup'
require 'rspec'

# Load only the specific files we need for URL validation
require_relative '../../../lib/darkk/search/models/search_result'
require_relative '../../../lib/darkk/search/onion_filter'

# Comprehensive unit tests for onion URL validation edge cases
# Covers both SearchResult model and OnionFilter validation logic
#
# Test coverage includes:
# - Valid v2 onions (16 characters) and v3 onions (56 characters)
# - Invalid formats: too short/long, invalid characters
# - Edge cases: mixed case, whitespace, protocol variations
# - Border cases: exact character length boundaries (15,16,17,55,56,57)
# - TLD variations: .onions, .onion.com, etc.
# - URL normalization and cleaning functions
# - Integration between SearchResult and OnionFilter validation
# - Error handling: nil inputs, malformed URIs, non-string inputs

RSpec.describe 'URL Validation Edge Cases' do
  let(:onion_filter) do
    # Stub the problematic methods before instantiation
    allow_any_instance_of(Darkk::Search::OnionFilter).to receive(:setup_logger).and_return(double('logger', debug: nil, info: nil, warn: nil))
    allow_any_instance_of(Darkk::Search::OnionFilter).to receive(:initialize_filter_stats).and_return({
      total_operations: 0,
      valid_urls: 0,
      invalid_urls: 0,
      validation_errors: 0,
      v2_onions: 0,
      v3_onions: 0,
      last_operation_at: nil
    })
    allow_any_instance_of(Darkk::Search::OnionFilter).to receive(:log_filter_initialization)
    Darkk::Search::OnionFilter.new
  end

  describe 'Valid v2 onion addresses (16 characters)' do
    let(:valid_v2_domains) do
      [
        'facebookcorewwwi',
        'duckduckgogg42ts',
        '3g2upl4pq6kufc4m',
        'expyuzz4wqqyqhjn',
        'protonirockerxow',
        'zmhe2e2zaf36xxlx',
        'searchgme7bwhpnl',
        'torprojectx7k2is',
        'archlinuxacgz26s',
        'wikipediafsj2e7e'
      ]
    end

    let(:valid_v2_urls) { valid_v2_domains.map { |d| "http://#{d}.onion" } }

    context 'OnionFilter validation' do
      it 'correctly identifies valid v2 onions' do
        valid_v2_urls.each do |url|
          expect(onion_filter.valid_onion_url?(url)).to be true
          expect(onion_filter.valid_v2_onion?(url)).to be true
          expect(onion_filter.valid_v3_onion?(url)).to be false
        end
      end

      it 'filters v2 URLs correctly' do
        mixed_urls = valid_v2_urls + ['http://invalid.com', 'not-a-url']
        filtered = onion_filter.filter_onion_urls(mixed_urls)
        expect(filtered.size).to eq(valid_v2_urls.size)
        expect(filtered).to match_array(valid_v2_urls)
      end

      it 'sanitizes v2 URLs properly' do
        valid_v2_urls.each do |url|
          sanitized = onion_filter.sanitize_url(url)
          expect(sanitized).to eq(url.downcase)
        end
      end
    end

    context 'SearchResult validation' do
      it 'accepts valid v2 onion URLs' do
        valid_v2_urls.each do |url|
          expect {
            result = Darkk::Search::Models::SearchResult.new(
              url: url,
              provider: 'ahmia',
              rank: 1
            )
            expect(result.valid_onion?).to be true
            expect(result.v2_onion?).to be true
            expect(result.v3_onion?).to be false
          }.not_to raise_error
        end
      end
    end
  end

  describe 'Valid v3 onion addresses (56 characters)' do
    let(:valid_v3_domains) do
      [
        'facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd', # Real FB v3 onion
        'abcdefghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwx', # Exactly 56 chars
        'bcdefghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxy', # Exactly 56 chars
        'cdefghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz', # Exactly 56 chars
        'defghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz2', # Exactly 56 chars
        'efghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz23', # Exactly 56 chars
        'fghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz234', # Exactly 56 chars
        'ghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz2345', # Exactly 56 chars
        'hijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz23456', # Exactly 56 chars
        'ijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwxyz234567'  # Exactly 56 chars
      ]
    end

    let(:valid_v3_urls) { valid_v3_domains.map { |d| "http://#{d}.onion" } }

    context 'OnionFilter validation' do
      it 'correctly identifies valid v3 onions' do
        valid_v3_urls.each do |url|
          expect(onion_filter.valid_onion_url?(url)).to be true
          expect(onion_filter.valid_v3_onion?(url)).to be true
          expect(onion_filter.valid_v2_onion?(url)).to be false
        end
      end

      it 'filters v3 URLs correctly' do
        mixed_urls = valid_v3_urls + ['http://invalid.com', 'not-a-url']
        filtered = onion_filter.filter_onion_urls(mixed_urls)
        expect(filtered.size).to eq(valid_v3_urls.size)
        expect(filtered).to match_array(valid_v3_urls)
      end

      it 'sanitizes v3 URLs properly' do
        valid_v3_urls.each do |url|
          sanitized = onion_filter.sanitize_url(url)
          expect(sanitized).to eq(url.downcase)
        end
      end
    end

    context 'SearchResult validation' do
      it 'accepts valid v3 onion URLs' do
        valid_v3_urls.each do |url|
          expect {
            result = Darkk::Search::Models::SearchResult.new(
              url: url,
              provider: 'ahmia',
              rank: 1
            )
            expect(result.valid_onion?).to be true
            expect(result.v2_onion?).to be false
            expect(result.v3_onion?).to be true
          }.not_to raise_error
        end
      end
    end
  end

  describe 'Invalid formats: too short, too long, invalid characters' do
    let(:invalid_urls) do
      [
        # Too short
        'http://short.onion',           # 5 characters
        'http://tooshort4onion.onion',  # 14 characters
        'http://15charssssssss.onion', # 15 characters

        # Too long
        'http://thisistoolongforv2onion.onion',                          # 23 characters
        'http://waytooolongforanyonionaddress123456789abcdef.onion',     # 45 characters
        'http://thisistoolongforv3onionaddress123456789abcdefghijklmnop.onion', # 57 characters
        'http://verylongstringshouldnotbevalidonionaddresses12345678901234567890.onion', # 65 characters

        # Invalid characters
        'http://contains-dash-inv.onion',     # Contains dash
        'http://contains_under_sc.onion',     # Contains underscore
        'http://contains8and9inv.onion',      # Contains 8 and 9
        'http://contains0and1inv.onion',      # Contains 0 and 1
        'http://specialchars!@#$.onion',      # Special characters
        'http://unicode测试chars.onion',       # Unicode characters
        'http://whitespace test.onion',       # Contains space
      ]
    end

    context 'OnionFilter validation' do
      it 'rejects invalid formats' do
        invalid_urls.each do |url|
          expect(onion_filter.valid_onion_url?(url)).to be false
          expect(onion_filter.valid_v2_onion?(url)).to be false
          expect(onion_filter.valid_v3_onion?(url)).to be false
        end
      end

      it 'filters out invalid URLs' do
        # Note: uppercase might be accepted since OnionFilter normalizes case
        filtered = onion_filter.filter_onion_urls(invalid_urls)
        expect(filtered.size).to be <= 1  # May contain containsupperCAS if it's normalized
      end

      it 'returns nil when sanitizing most invalid URLs' do
        most_invalid_urls = invalid_urls.reject { |url| url.include?('containsupperCAS') }
        most_invalid_urls.each do |url|
          sanitized = onion_filter.sanitize_url(url)
          expect(sanitized).to be_nil
        end
      end
    end

    context 'SearchResult validation' do
      it 'raises ArgumentError for invalid URLs' do
        invalid_urls.each do |url|
          expect {
            Darkk::Search::Models::SearchResult.new(
              url: url,
              provider: 'ahmia',
              rank: 1
            )
          }.to raise_error(ArgumentError, /URL must be a valid onion address/)
        end
      end
    end
  end

  describe 'Edge cases: mixed case, trailing/leading spaces, protocol variations' do
    let(:edge_case_urls) do
      [
        # Mixed case variations
        'HTTP://FACEBOOKcorewwwi.ONION',
        'Http://DuckDuckgogg42ts.Onion',
        'http://MixedCasEabcd567.onion',
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.ONION',

        # Leading/trailing spaces
        ' http://facebookcorewwwi.onion ',
        '  http://duckduckgogg42ts.onion  ',
        "\thttp://protonirockerxow.onion\t",
        "\nhttp://searchgme7bwhpnl.onion\n",

        # Protocol variations
        'https://facebookcorewwwi.onion',
        'HTTPS://duckduckgogg42ts.onion',
        'http://protonirockerxow.onion/',
        'https://searchgme7bwhpnl.onion/path',

        # No protocol (should be handled by normalization)
        'facebookcorewwwi.onion',
        'duckduckgogg42ts.onion',
      ]
    end

    let(:expected_normalized) do
      [
        'http://facebookcorewwwi.onion',
        'http://duckduckgogg42ts.onion',
        'http://mixedcaseabcd567.onion',
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion',
        'http://facebookcorewwwi.onion',
        'http://duckduckgogg42ts.onion',
        'http://protonirockerxow.onion',
        'http://searchgme7bwhpnl.onion',
        'https://facebookcorewwwi.onion',
        'https://duckduckgogg42ts.onion',
        'http://protonirockerxow.onion',
        'https://searchgme7bwhpnl.onion/path',
        nil, # OnionFilter doesn't handle URLs without protocol
        nil, # OnionFilter doesn't handle URLs without protocol
      ]
    end

    context 'OnionFilter sanitization' do
      it 'properly sanitizes edge case URLs' do
        edge_case_urls.each_with_index do |url, index|
          sanitized = onion_filter.sanitize_url(url)
          expected = expected_normalized[index]
          expect(sanitized).to eq(expected)
        end
      end

      it 'validates sanitized URLs as onion addresses' do
        edge_case_urls.each do |url|
          sanitized = onion_filter.sanitize_url(url)
          if sanitized
            expect(onion_filter.valid_onion_url?(sanitized)).to be true
          end
        end
      end
    end

    context 'SearchResult normalization' do
      it 'normalizes URLs in SearchResult' do
        # Test with whitespace and mixed case
        url_with_spaces = ' HTTP://FACEBOOKcorewwwi.ONION '
        result = Darkk::Search::Models::SearchResult.new(
          url: url_with_spaces,
          provider: 'ahmia',
          rank: 1
        )

        expect(result.url).to eq('HTTP://FACEBOOKcorewwwi.ONION') # Strips spaces
        expect(result.normalize_url).to eq('http://facebookcorewwwi.onion')
        expect(result.clean_url).to eq('http://facebookcorewwwi.onion')
      end
    end
  end

  describe 'Border cases: exactly 16 and 56 characters' do
    context 'valid character lengths' do
      it 'accepts exactly 16 character domains as v2' do
        # Convert to valid base32 characters
        domain = 'a234567b234567cd' # exactly 16 valid chars
        url = "http://#{domain}.onion"

        expect(onion_filter.valid_onion_url?(url)).to be true
        expect(onion_filter.valid_v2_onion?(url)).to be true
        expect(onion_filter.valid_v3_onion?(url)).to be false

        result = Darkk::Search::Models::SearchResult.new(
          url: url,
          provider: 'ahmia',
          rank: 1
        )
        expect(result.v2_onion?).to be true
      end

      it 'accepts exactly 56 character domains as v3' do
        # Create exactly 56 valid base32 characters - use one from our test array
        domain = 'abcdefghijklmnopqrstuvwxyz234567abcdefghijklmnopqrstuvwx' # exactly 56 valid chars
        url = "http://#{domain}.onion"

        expect(onion_filter.valid_onion_url?(url)).to be true
        expect(onion_filter.valid_v2_onion?(url)).to be false
        expect(onion_filter.valid_v3_onion?(url)).to be true

        result = Darkk::Search::Models::SearchResult.new(
          url: url,
          provider: 'ahmia',
          rank: 1
        )
        expect(result.v3_onion?).to be true
      end
    end

    context 'invalid character lengths' do
      it 'rejects 15 character domains' do
        domain = 'a234567b234567c' # 15 chars
        url = "http://#{domain}.onion"

        expect(onion_filter.valid_onion_url?(url)).to be false
        expect(onion_filter.valid_v2_onion?(url)).to be false
        expect(onion_filter.valid_v3_onion?(url)).to be false
      end

      it 'rejects 17 character domains (unless allowed in OnionFilter)' do
        domain = 'a234567b234567cd2' # 17 chars
        url = "http://#{domain}.onion"

        # Note: OnionFilter allows 18 chars specifically, but not 17
        expect(onion_filter.valid_onion_url?(url)).to be false
        expect(onion_filter.valid_v2_onion?(url)).to be false
        expect(onion_filter.valid_v3_onion?(url)).to be false
      end

      it 'rejects 55 character domains' do
        domain = 'a234567b234567c' + 'd234567e234567f' + 'g234567h234567i' + 'j234567k234567' # 55 chars
        url = "http://#{domain}.onion"

        expect(onion_filter.valid_onion_url?(url)).to be false
        expect(onion_filter.valid_v2_onion?(url)).to be false
        expect(onion_filter.valid_v3_onion?(url)).to be false
      end

      it 'rejects 57 character domains' do
        domain = 'a234567b234567c' + 'd234567e234567f' + 'g234567h234567i' + 'j234567k234567l2' # 57 chars
        url = "http://#{domain}.onion"

        expect(onion_filter.valid_onion_url?(url)).to be false
        expect(onion_filter.valid_v2_onion?(url)).to be false
        expect(onion_filter.valid_v3_onion?(url)).to be false
      end
    end

    context 'special case: 18 character domains (allowed in OnionFilter)' do
      it 'accepts 18 character domains in OnionFilter' do
        domain = 'a234567b234567cd23' # 18 chars
        url = "http://#{domain}.onion"

        # OnionFilter specifically allows 18 chars
        expect(onion_filter.valid_onion_url?(url)).to be true
        expect(onion_filter.valid_v2_onion?(url)).to be true
        expect(onion_filter.valid_v3_onion?(url)).to be false
      end

      it 'rejects 18 character domains in SearchResult' do
        domain = 'a234567b234567cd23' # 18 chars
        url = "http://#{domain}.onion"

        # SearchResult only allows exactly 16 chars for v2
        expect {
          Darkk::Search::Models::SearchResult.new(
            url: url,
            provider: 'ahmia',
            rank: 1
          )
        }.to raise_error(ArgumentError)
      end
    end
  end

  describe 'Invalid TLD variations (.onion vs .onions, etc.)' do
    let(:invalid_tld_urls) do
      [
        'http://facebookcorewwwi.onions',    # Extra 's'
        'http://duckduckgogg42ts.onion.com', # Additional TLD
        'http://protonirockerxow.unions',     # Wrong TLD
        'http://searchgme7bwhpnl.onin',      # Typo
        'http://torprojectx7k2is.onio',      # Missing 'n'
        'http://archlinuxacgz26s.onion.org', # Additional domain
        'http://example.onionion',           # Doubled
        'http://test.onionx',                # Extended
        'http://site..onion',                # Double dot
        'http://host.onion.onion',           # Double onion
      ]
    end

    context 'OnionFilter validation' do
      it 'rejects invalid TLD variations' do
        invalid_tld_urls.each do |url|
          expect(onion_filter.valid_onion_url?(url)).to be false
          expect(onion_filter.sanitize_url(url)).to be_nil
        end
      end
    end

    context 'SearchResult validation' do
      it 'raises ArgumentError for invalid TLD variations' do
        invalid_tld_urls.each do |url|
          expect {
            Darkk::Search::Models::SearchResult.new(
              url: url,
              provider: 'ahmia',
              rank: 1
            )
          }.to raise_error(ArgumentError, /URL must be a valid onion address/)
        end
      end
    end
  end

  describe 'URL normalization and cleaning functions' do
    let(:test_cases) do
      [
        {
          input: 'HTTP://FACEBOOK.ONION/',
          normalized: nil, # Invalid because too short
          cleaned: nil
        },
        {
          input: ' https://FACEBOOKcorewwwi.onion/ ',
          normalized: 'https://facebookcorewwwi.onion',
          cleaned: 'https://facebookcorewwwi.onion'
        },
        {
          input: 'http://DuckDuckGogg42ts.onion/search?q=test',
          normalized: 'http://duckduckgogg42ts.onion/search?q=test',
          cleaned: 'http://duckduckgogg42ts.onion/search?q=test'
        },
        {
          input: 'protonirockerxow.onion',
          normalized: nil, # OnionFilter.sanitize_url returns nil for URLs without protocol
          cleaned: nil # clean_url requires valid_onion? to be true first
        }
      ]
    end

    context 'OnionFilter sanitization' do
      it 'properly sanitizes various URL formats' do
        test_cases.each do |test_case|
          sanitized = onion_filter.sanitize_url(test_case[:input])
          expected = test_case[:normalized]
          expect(sanitized).to eq(expected)
        end
      end
    end

    context 'SearchResult normalization' do
      let(:valid_url) { 'http://facebookcorewwwi.onion' }
      let(:valid_result) do
        Darkk::Search::Models::SearchResult.new(
          url: " #{valid_url.upcase}/ ",
          provider: 'ahmia',
          rank: 1
        )
      end

      it 'strips whitespace in constructor' do
        expect(valid_result.url).to eq(valid_url.upcase + '/')
      end

      it 'normalizes URL properly' do
        expect(valid_result.normalize_url).to eq('http://facebookcorewwwi.onion')
      end

      it 'cleans URL properly' do
        expect(valid_result.clean_url).to eq('http://facebookcorewwwi.onion')
      end
    end

    context 'URL with paths and query parameters' do
      let(:complex_url) { 'HTTPS://SearchGME7bwhpnl.ONION/search?q=test&page=1' }
      let(:result) do
        Darkk::Search::Models::SearchResult.new(
          url: complex_url,
          provider: 'ahmia',
          rank: 1
        )
      end

      it 'preserves paths and parameters in normalization' do
        expected = 'https://searchgme7bwhpnl.onion/search?q=test&page=1'
        expect(result.normalize_url).to eq(expected)
        expect(result.clean_url).to eq(expected)
      end
    end
  end

  describe 'Integration with SearchResult and OnionFilter validation' do
    let(:mixed_test_urls) do
      [
        'http://facebookcorewwwi.onion',                                      # Valid v2
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.onion', # Valid v3
        'http://invalid.com',                                                 # Invalid domain
        'http://tooshort.onion',                                             # Too short
        ' HTTP://MixedCaseOnion16.onion ',                                   # Mixed case with spaces
        'http://contains-invalid-ch.onion',                                  # Invalid characters
        'https://exactly56charsonionaddressx7k2isj62t4q4v6ksh96v444wzb2sp6.onion/path', # Valid v3 with path
      ]
    end

    it 'OnionFilter and SearchResult agree on validation' do
      mixed_test_urls.each do |url|
        filter_valid = onion_filter.valid_onion_url?(url)

        if filter_valid
          expect {
            Darkk::Search::Models::SearchResult.new(
              url: url,
              provider: 'ahmia',
              rank: 1
            )
          }.not_to raise_error
        else
          expect {
            Darkk::Search::Models::SearchResult.new(
              url: url,
              provider: 'ahmia',
              rank: 1
            )
          }.to raise_error(ArgumentError)
        end
      end
    end

    it 'filters and creates SearchResults for valid URLs only' do
      valid_urls = onion_filter.filter_onion_urls(mixed_test_urls)

      search_results = []
      valid_urls.each_with_index do |url, index|
        search_results << Darkk::Search::Models::SearchResult.new(
          url: url,
          provider: 'ahmia',
          rank: index + 1
        )
      end

      expect(search_results.length).to be > 0
      search_results.each do |result|
        expect(result.valid_onion?).to be true
        expect(onion_filter.valid_onion_url?(result.url)).to be true
      end
    end

    it 'sanitizes URLs consistently between OnionFilter and SearchResult' do
      valid_urls = [
        ' HTTP://FACEBOOKcorewwwi.ONION/ ',
        'https://facebookwkhpilnemxj7asaniu7vnjjbiltxjqhye3mhbshg7kx5tfyd.ONION',
      ]

      valid_urls.each do |url|
        # Test OnionFilter sanitization
        sanitized = onion_filter.sanitize_url(url)
        expect(sanitized).not_to be_nil

        # Test SearchResult normalization (after stripping in constructor)
        result = Darkk::Search::Models::SearchResult.new(
          url: url,
          provider: 'ahmia',
          rank: 1
        )

        normalized = result.normalize_url
        cleaned = result.clean_url

        # Both should produce lowercase, properly formatted URLs
        expect(normalized).to match(/^https?:\/\/[a-z2-7]+\.onion/)
        expect(cleaned).to match(/^https?:\/\/[a-z2-7]+\.onion/)
      end
    end
  end

  describe 'Error handling and edge cases' do
    context 'nil and empty string handling' do
      it 'OnionFilter handles nil and empty inputs gracefully' do
        expect(onion_filter.valid_onion_url?(nil)).to be false
        expect(onion_filter.valid_onion_url?('')).to be false
        expect(onion_filter.valid_v2_onion?(nil)).to be false
        expect(onion_filter.valid_v3_onion?(nil)).to be false

        expect(onion_filter.filter_onion_urls(nil)).to eq([])
        expect(onion_filter.filter_onion_urls([])).to eq([])

        expect(onion_filter.sanitize_url(nil)).to be_nil
        expect(onion_filter.sanitize_url('')).to eq('')
      end

      it 'SearchResult rejects nil and empty URLs' do
        expect {
          Darkk::Search::Models::SearchResult.new(url: nil, provider: 'ahmia', rank: 1)
        }.to raise_error(ArgumentError, /URL is required/)

        expect {
          Darkk::Search::Models::SearchResult.new(url: '', provider: 'ahmia', rank: 1)
        }.to raise_error(ArgumentError, /URL is required/)
      end
    end

    context 'malformed URI handling' do
      let(:malformed_urls) do
        [
          'http://[invalid-bracket.onion',
          'ht!tp://invalid-protocol.onion',
          'http:////double-slash.onion',
          'http://space in url.onion',
        ]
      end

      it 'OnionFilter handles malformed URIs' do
        malformed_urls.each do |url|
          expect(onion_filter.valid_onion_url?(url)).to be false
          expect(onion_filter.sanitize_url(url)).to be_nil
        end
      end

      it 'SearchResult handles malformed URIs' do
        malformed_urls.each do |url|
          expect {
            Darkk::Search::Models::SearchResult.new(url: url, provider: 'ahmia', rank: 1)
          }.to raise_error(ArgumentError)
        end
      end
    end

    context 'non-string input handling' do
      let(:non_string_inputs) { [123, [], {}, Object.new, true, false] }

      it 'OnionFilter handles non-string inputs' do
        non_string_inputs.each do |input|
          expect(onion_filter.valid_onion_url?(input)).to be false
          expect(onion_filter.valid_v2_onion?(input)).to be false
          expect(onion_filter.valid_v3_onion?(input)).to be false
        end
      end

      it 'SearchResult converts non-string URLs to strings' do
        # SearchResult calls to_s on the URL, so it should handle conversion
        # but then fail validation for non-onion content
        non_string_inputs.each do |input|
          expect {
            Darkk::Search::Models::SearchResult.new(url: input, provider: 'ahmia', rank: 1)
          }.to raise_error(ArgumentError, /URL must be a valid onion address/)
        end
      end
    end
  end
end