require 'spec_helper'
require 'darkk/search/models/search_query'

RSpec.describe Darkk::Search::Models::SearchQuery do
  let(:valid_query) { 'bitcoin marketplace' }
  let(:valid_params) do
    {
      query: valid_query,
      limit: 20,
      provider: 'auto',
      format: 'text',
      timeout: 30
    }
  end

  describe 'constants and configuration' do
    it 'defines correct valid providers' do
      expect(described_class::VALID_PROVIDERS).to eq(%w[ahmia duckduckgo auto])
    end

    it 'defines correct valid formats' do
      expect(described_class::VALID_FORMATS).to eq(%w[text json csv])
    end

    it 'defines correct validation ranges' do
      expect(described_class::MIN_LIMIT).to eq(1)
      expect(described_class::MAX_LIMIT).to eq(100)
      expect(described_class::MIN_TIMEOUT).to eq(1)
      expect(described_class::MAX_TIMEOUT).to eq(120)
      expect(described_class::MIN_QUERY_LENGTH).to eq(1)
      expect(described_class::MAX_QUERY_LENGTH).to eq(500)
    end

    it 'defines correct default values' do
      expect(described_class::DEFAULT_LIMIT).to eq(20)
      expect(described_class::DEFAULT_PROVIDER).to eq('auto')
      expect(described_class::DEFAULT_FORMAT).to eq('text')
      expect(described_class::DEFAULT_TIMEOUT).to eq(30)
    end
  end

  describe '#initialize' do
    context 'with valid parameter combinations' do
      it 'accepts minimal required parameters' do
        query = described_class.new(query: 'test')

        expect(query.query).to eq('test')
        expect(query.limit).to eq(20)
        expect(query.provider).to eq('auto')
        expect(query.format).to eq('text')
        expect(query.timeout).to eq(30)
      end

      it 'accepts all custom parameters' do
        query = described_class.new(
          query: 'custom search',
          limit: 50,
          provider: 'ahmia',
          format: 'json',
          timeout: 60
        )

        expect(query.query).to eq('custom search')
        expect(query.limit).to eq(50)
        expect(query.provider).to eq('ahmia')
        expect(query.format).to eq('json')
        expect(query.timeout).to eq(60)
      end

      it 'handles maximum boundary values' do
        query = described_class.new(
          query: 'a' * 500,
          limit: 100,
          timeout: 120
        )

        expect(query.query).to eq('a' * 500)
        expect(query.limit).to eq(100)
        expect(query.timeout).to eq(120)
      end

      it 'handles minimum boundary values' do
        query = described_class.new(
          query: 'a',
          limit: 1,
          timeout: 1
        )

        expect(query.query).to eq('a')
        expect(query.limit).to eq(1)
        expect(query.timeout).to eq(1)
      end

      it 'accepts all valid providers' do
        described_class::VALID_PROVIDERS.each do |provider|
          query = described_class.new(query: 'test', provider: provider)
          expect(query.provider).to eq(provider)
        end
      end

      it 'accepts all valid formats' do
        described_class::VALID_FORMATS.each do |format|
          query = described_class.new(query: 'test', format: format)
          expect(query.format).to eq(format)
        end
      end

      it 'handles complex Unicode queries' do
        unicode_query = 'bitcoin 比特币 биткойн'
        query = described_class.new(query: unicode_query)
        expect(query.query).to eq(unicode_query)
      end

      it 'handles queries with special characters' do
        special_query = 'search with spaces & symbols!'
        query = described_class.new(query: special_query)
        expect(query.query).to eq(special_query)
      end
    end

    context 'with data type conversions' do
      it 'converts string numbers to integers for limit' do
        query = described_class.new(query: 'test', limit: '25')
        expect(query.limit).to eq(25)
        expect(query.limit).to be_a(Integer)
      end

      it 'converts string numbers to integers for timeout' do
        query = described_class.new(query: 'test', timeout: '45')
        expect(query.timeout).to eq(45)
        expect(query.timeout).to be_a(Integer)
      end

      it 'converts float numbers to integers for limit' do
        query = described_class.new(query: 'test', limit: 25.7)
        expect(query.limit).to eq(25)
      end

      it 'converts float numbers to integers for timeout' do
        query = described_class.new(query: 'test', timeout: 45.9)
        expect(query.timeout).to eq(45)
      end

      it 'converts provider to lowercase string' do
        query = described_class.new(query: 'test', provider: 'AHMIA')
        expect(query.provider).to eq('ahmia')
      end

      it 'converts format to lowercase string' do
        query = described_class.new(query: 'test', format: 'JSON')
        expect(query.format).to eq('json')
      end

      it 'handles symbol inputs for provider' do
        query = described_class.new(query: 'test', provider: :ahmia)
        expect(query.provider).to eq('ahmia')
      end

      it 'handles symbol inputs for format' do
        query = described_class.new(query: 'test', format: :csv)
        expect(query.format).to eq('csv')
      end
    end

    context 'with invalid query strings' do
      it 'raises error for nil query' do
        expect {
          described_class.new(query: nil)
        }.to raise_error(ArgumentError, /Query parameter is required and cannot be empty/)
      end

      it 'raises error for empty string query' do
        expect {
          described_class.new(query: '')
        }.to raise_error(ArgumentError, /Query parameter is required and cannot be empty/)
      end

      it 'raises error for whitespace-only query' do
        expect {
          described_class.new(query: '   ')
        }.to raise_error(ArgumentError, /Query parameter is required and cannot be empty/)
      end

      it 'raises error for tab-only query' do
        expect {
          described_class.new(query: "\t\t")
        }.to raise_error(ArgumentError, /Query parameter is required and cannot be empty/)
      end

      it 'raises error for newline-only query' do
        expect {
          described_class.new(query: "\n\n")
        }.to raise_error(ArgumentError, /Query parameter is required and cannot be empty/)
      end

      it 'raises error for mixed whitespace query' do
        expect {
          described_class.new(query: " \t\n ")
        }.to raise_error(ArgumentError, /Query parameter is required and cannot be empty/)
      end

      it 'raises error for query too long' do
        long_query = 'a' * 501
        expect {
          described_class.new(query: long_query)
        }.to raise_error(ArgumentError, /Query must be no more than 500 characters/)
      end

      it 'raises error for extremely long query' do
        very_long_query = 'bitcoin' * 100  # 700 characters
        expect {
          described_class.new(query: very_long_query)
        }.to raise_error(ArgumentError, /Query must be no more than 500 characters/)
      end
    end

    context 'with invalid limit values' do
      it 'raises error for limit of 0' do
        expect {
          described_class.new(query: 'test', limit: 0)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for negative limit' do
        expect {
          described_class.new(query: 'test', limit: -1)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for very negative limit' do
        expect {
          described_class.new(query: 'test', limit: -100)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for limit greater than 100' do
        expect {
          described_class.new(query: 'test', limit: 101)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for very high limit' do
        expect {
          described_class.new(query: 'test', limit: 1000)
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end

      it 'raises error for non-numeric string limit' do
        expect {
          described_class.new(query: 'test', limit: 'abc')
        }.to raise_error(ArgumentError, /Limit must be between 1 and 100/)
      end
    end

    context 'with invalid provider values' do
      it 'raises error for unknown provider' do
        expect {
          described_class.new(query: 'test', provider: 'unknown')
        }.to raise_error(ArgumentError, /Provider must be one of: ahmia, duckduckgo, auto/)
      end

      it 'raises error for empty provider' do
        expect {
          described_class.new(query: 'test', provider: '')
        }.to raise_error(ArgumentError, /Provider must be one of: ahmia, duckduckgo, auto/)
      end

      it 'raises error for numeric provider' do
        expect {
          described_class.new(query: 'test', provider: 123)
        }.to raise_error(ArgumentError, /Provider must be one of: ahmia, duckduckgo, auto/)
      end

      it 'raises error for similar but invalid provider names' do
        ['AHMIA_WRONG', 'duck', 'automatic', 'google'].each do |invalid_provider|
          expect {
            described_class.new(query: 'test', provider: invalid_provider)
          }.to raise_error(ArgumentError, /Provider must be one of: ahmia, duckduckgo, auto/)
        end
      end
    end

    context 'with invalid format values' do
      it 'raises error for unknown format' do
        expect {
          described_class.new(query: 'test', format: 'xml')
        }.to raise_error(ArgumentError, /Format must be one of: text, json, csv/)
      end

      it 'raises error for empty format' do
        expect {
          described_class.new(query: 'test', format: '')
        }.to raise_error(ArgumentError, /Format must be one of: text, json, csv/)
      end

      it 'raises error for numeric format' do
        expect {
          described_class.new(query: 'test', format: 456)
        }.to raise_error(ArgumentError, /Format must be one of: text, json, csv/)
      end

      it 'raises error for similar but invalid format names' do
        ['txt', 'JSON_FORMAT', 'comma_separated', 'yaml', 'html'].each do |invalid_format|
          expect {
            described_class.new(query: 'test', format: invalid_format)
          }.to raise_error(ArgumentError, /Format must be one of: text, json, csv/)
        end
      end
    end

    context 'with invalid timeout values' do
      it 'raises error for timeout of 0' do
        expect {
          described_class.new(query: 'test', timeout: 0)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end

      it 'raises error for negative timeout' do
        expect {
          described_class.new(query: 'test', timeout: -1)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end

      it 'raises error for very negative timeout' do
        expect {
          described_class.new(query: 'test', timeout: -60)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end

      it 'raises error for timeout greater than 120' do
        expect {
          described_class.new(query: 'test', timeout: 121)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end

      it 'raises error for very high timeout' do
        expect {
          described_class.new(query: 'test', timeout: 3600)
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end

      it 'raises error for non-numeric string timeout' do
        expect {
          described_class.new(query: 'test', timeout: 'long')
        }.to raise_error(ArgumentError, /Timeout must be between 1 and 120/)
      end
    end
  end

  describe '#valid?' do
    it 'returns true for valid SearchQuery' do
      query = described_class.new(query: 'valid search')
      expect(query.valid?).to be true
    end

    it 'returns true for SearchQuery with all valid custom parameters' do
      query = described_class.new(
        query: 'comprehensive search',
        limit: 75,
        provider: 'duckduckgo',
        format: 'csv',
        timeout: 90
      )
      expect(query.valid?).to be true
    end

    it 'returns false when validation fails due to stubbed validation method' do
      query = described_class.new(query: 'test')
      allow(query).to receive(:validate!).and_raise(ArgumentError, 'Stubbed error')

      expect(query.valid?).to be false
    end

    it 'does not raise error when validation fails' do
      query = described_class.new(query: 'test')
      allow(query).to receive(:validate!).and_raise(ArgumentError, 'Validation failed')

      expect { query.valid? }.not_to raise_error
    end
  end

  describe '#to_h' do
    it 'returns complete hash representation with default values' do
      query = described_class.new(query: 'search term')

      expected_hash = {
        query: 'search term',
        limit: 20,
        provider: 'auto',
        format: 'text',
        timeout: 30
      }

      expect(query.to_h).to eq(expected_hash)
    end

    it 'returns hash with all custom values' do
      query = described_class.new(
        query: 'custom search',
        limit: 50,
        provider: 'ahmia',
        format: 'json',
        timeout: 60
      )

      expected_hash = {
        query: 'custom search',
        limit: 50,
        provider: 'ahmia',
        format: 'json',
        timeout: 60
      }

      expect(query.to_h).to eq(expected_hash)
    end

    it 'returns hash with correct data types' do
      query = described_class.new(query: 'test')
      hash = query.to_h

      expect(hash[:query]).to be_a(String)
      expect(hash[:limit]).to be_a(Integer)
      expect(hash[:provider]).to be_a(String)
      expect(hash[:format]).to be_a(String)
      expect(hash[:timeout]).to be_a(Integer)
    end

    it 'includes all required keys' do
      query = described_class.new(query: 'test')
      hash = query.to_h

      expected_keys = [:query, :limit, :provider, :format, :timeout]
      expect(hash.keys).to match_array(expected_keys)
    end
  end

  describe '#sanitized_query' do
    context 'with nil and empty queries' do
      it 'returns empty string for nil query' do
        query = described_class.new(query: 'temp')
        query.instance_variable_set(:@query, nil)
        expect(query.sanitized_query).to eq('')
      end

      it 'returns empty string for empty query' do
        query = described_class.new(query: 'temp')
        query.instance_variable_set(:@query, '')
        expect(query.sanitized_query).to eq('')
      end
    end

    context 'with HTML and script injection' do
      it 'removes simple HTML tags' do
        query = described_class.new(query: 'search <b>term</b>')
        expect(query.sanitized_query).to eq('search+term')
      end

      it 'removes script tags and content' do
        query = described_class.new(query: 'test <script>alert("xss")</script> query')
        expect(query.sanitized_query).to eq('test+alert%28%22xss%22%29+query')
      end

      it 'removes multiple HTML tags' do
        query = described_class.new(query: '<div><p>nested</p><span>tags</span></div>')
        expect(query.sanitized_query).to eq('nestedtags')
      end

      it 'removes self-closing HTML tags' do
        query = described_class.new(query: 'image <img src="test.jpg"/> here')
        expect(query.sanitized_query).to eq('image++here')
      end

      it 'removes complex HTML structures' do
        query = described_class.new(query: '<html><head><title>Title</title></head><body>Content</body></html>')
        expect(query.sanitized_query).to eq('TitleContent')
      end
    end

    context 'with dangerous characters' do
      it 'removes ampersand characters' do
        query = described_class.new(query: 'tom & jerry')
        expect(query.sanitized_query).to eq('tom++jerry')
      end

      it 'removes angle brackets' do
        query = described_class.new(query: 'less < than > more')
        expect(query.sanitized_query).to eq('less++than++more')
      end

      it 'removes quotes' do
        query = described_class.new(query: 'single \' and double " quotes')
        expect(query.sanitized_query).to eq('single++and+double++quotes')
      end

      it 'removes all dangerous characters at once' do
        query = described_class.new(query: 'test&"\'<>all')
        expect(query.sanitized_query).to eq('testall')
      end
    end

    context 'with whitespace handling' do
      it 'strips leading whitespace' do
        query = described_class.new(query: '   leading spaces')
        expect(query.sanitized_query).to eq('leading+spaces')
      end

      it 'strips trailing whitespace' do
        query = described_class.new(query: 'trailing spaces   ')
        expect(query.sanitized_query).to eq('trailing+spaces')
      end

      it 'strips both leading and trailing whitespace' do
        query = described_class.new(query: '   both sides   ')
        expect(query.sanitized_query).to eq('both+sides')
      end

      it 'handles mixed whitespace types' do
        query = described_class.new(query: " \t\n mixed whitespace \r\n ")
        expect(query.sanitized_query).to eq('mixed+whitespace')
      end
    end

    context 'with URL encoding' do
      it 'URL encodes spaces as plus signs' do
        query = described_class.new(query: 'multiple word search')
        expect(query.sanitized_query).to eq('multiple+word+search')
      end

      it 'URL encodes special characters' do
        query = described_class.new(query: 'search with @#$%')
        expect(query.sanitized_query).to eq('search+with+%40%23%24%25')
      end

      it 'URL encodes parentheses and brackets' do
        query = described_class.new(query: 'func(param) [array]')
        expect(query.sanitized_query).to eq('func%28param%29+%5Barray%5D')
      end

      it 'URL encodes Unicode characters' do
        query = described_class.new(query: 'café naïve')
        expect(query.sanitized_query).to eq('caf%C3%A9+na%C3%AFve')
      end
    end

    context 'with complex sanitization scenarios' do
      it 'handles combined HTML and dangerous characters' do
        query = described_class.new(query: '<script>alert("&test")</script>')
        expect(query.sanitized_query).to eq('alert%28test%29')
      end

      it 'handles real-world malicious input' do
        malicious = '<img src=x onerror=alert("XSS")>&lt;script&gt;'
        query = described_class.new(query: malicious)
        sanitized = query.sanitized_query

        expect(sanitized).not_to include('<')
        expect(sanitized).not_to include('>')
        expect(sanitized).not_to include('&')
        expect(sanitized).not_to include('"')
        expect(sanitized).not_to include("'")
      end

      it 'preserves legitimate search terms after sanitization' do
        query = described_class.new(query: '  bitcoin marketplace search  ')
        expect(query.sanitized_query).to eq('bitcoin+marketplace+search')
      end

      it 'handles empty result after sanitization' do
        query = described_class.new(query: '<>&"\'')
        expect(query.sanitized_query).to eq('')
      end
    end
  end

  describe 'edge cases and boundary conditions' do
    context 'with boundary value testing' do
      it 'accepts query exactly at minimum length' do
        query = described_class.new(query: 'a')
        expect(query.query).to eq('a')
      end

      it 'accepts query exactly at maximum length' do
        max_query = 'a' * 500
        query = described_class.new(query: max_query)
        expect(query.query).to eq(max_query)
      end

      it 'accepts limit exactly at minimum value' do
        query = described_class.new(query: 'test', limit: 1)
        expect(query.limit).to eq(1)
      end

      it 'accepts limit exactly at maximum value' do
        query = described_class.new(query: 'test', limit: 100)
        expect(query.limit).to eq(100)
      end

      it 'accepts timeout exactly at minimum value' do
        query = described_class.new(query: 'test', timeout: 1)
        expect(query.timeout).to eq(1)
      end

      it 'accepts timeout exactly at maximum value' do
        query = described_class.new(query: 'test', timeout: 120)
        expect(query.timeout).to eq(120)
      end
    end

    context 'with extreme input scenarios' do
      it 'handles query with only numbers' do
        query = described_class.new(query: '12345678901234567890')
        expect(query.query).to eq('12345678901234567890')
      end

      it 'handles query with only symbols' do
        query = described_class.new(query: '!@#$%^*()_+-={}[]|\\:;?,./~`')
        expect(query.query).to eq('!@#$%^*()_+-={}[]|\\:;?,./~`')
      end

      it 'handles mixed case providers correctly' do
        query = described_class.new(query: 'test', provider: 'DuckDuckGo')
        expect(query.provider).to eq('duckduckgo')
      end

      it 'handles mixed case formats correctly' do
        query = described_class.new(query: 'test', format: 'CSV')
        expect(query.format).to eq('csv')
      end
    end

    context 'with validation consistency' do
      it 'maintains validation state across multiple calls' do
        query = described_class.new(query: 'consistent test')

        expect(query.valid?).to be true
        expect(query.valid?).to be true
        expect(query.valid?).to be true
      end

      it 'validates all parameters in sequence' do
        # This should pass all validation steps
        query = described_class.new(
          query: 'complete validation',
          limit: 50,
          provider: 'ahmia',
          format: 'json',
          timeout: 60
        )

        expect(query.valid?).to be true
      end
    end

    context 'with object immutability' do
      it 'does not allow direct modification of query after creation' do
        query = described_class.new(query: 'original')
        expect { query.query = 'modified' }.to raise_error(NoMethodError)
      end

      it 'does not allow direct modification of limit after creation' do
        query = described_class.new(query: 'test')
        expect { query.limit = 50 }.to raise_error(NoMethodError)
      end

      it 'does not allow direct modification of provider after creation' do
        query = described_class.new(query: 'test')
        expect { query.provider = 'ahmia' }.to raise_error(NoMethodError)
      end

      it 'does not allow direct modification of format after creation' do
        query = described_class.new(query: 'test')
        expect { query.format = 'json' }.to raise_error(NoMethodError)
      end

      it 'does not allow direct modification of timeout after creation' do
        query = described_class.new(query: 'test')
        expect { query.timeout = 60 }.to raise_error(NoMethodError)
      end
    end
  end
end