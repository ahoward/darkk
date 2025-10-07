require 'spec_helper'

# Integration Test: HTML Storage with Embedded Resources (T011)
#
# This test validates the complete pipeline for scraping HTML pages with embedded
# resources (images, CSS, JavaScript) and storing them with proper relationships.
#
# Key Features Tested:
# - HTML page scraping through Tor with embedded resource discovery
# - Content relationship tracking between parent HTML and embedded resources
# - Storage of both text content (HTML, CSS, JS) and binary content (images)
# - Content integrity verification using SHA-256 checksums
# - Real Tor connections as required by constitution
# - Bidirectional relationship tracking
# - Handling of duplicate resources across multiple pages
# - Error resilience for partial failures
# - Tor circuit rotation tracking during multi-resource scraping
#
# Implementation Requirements:
# - Storage methods: find_embedded_resources, find_by_id, verify_content_integrity
# - Parser methods: extract_embedded_resources for HTML parsing
# - Scraper enhancements: embedded resource discovery and circuit tracking
# - Database relationships: content_relationships table integration
#
# This test MUST FAIL initially (TDD requirement) since implementation is incomplete.

RSpec.describe 'HTML Storage with Embedded Resources', type: :integration do
  let(:storage) { Darkk::Storage.new }
  let(:scraper) { Darkk::Scraper.new }

  before(:each) do
    # Ensure clean state for each test
    storage.run_migrations
  end

  after(:each) do
    storage.close
  end

  context 'when scraping HTML with embedded resources' do
    it 'stores HTML page with images, CSS, and JS maintaining content relationships' do
      # Use a real .onion URL with embedded resources (this will fail initially)
      # Note: In real implementation, this would be replaced with a known test URL
      html_url = 'http://example.onion/page-with-resources.html'

      # Scrape the main HTML page through Tor
      result = scraper.scrape(html_url)

      # Should successfully scrape the main page
      expect(result).to be_success
      expect(result.content_type).to include('text/html')
      expect(result.url).to eq(html_url)

      # Store the main content
      expect(storage.save_content(result)).to be true
      expect(result.id).not_to be_nil
      parent_id = result.id

      # Should have discovered and stored embedded resources
      # This functionality doesn't exist yet - test will fail here
      embedded_resources = storage.find_embedded_resources(parent_id)

      expect(embedded_resources).not_to be_empty
      expect(embedded_resources.length).to be >= 3 # At least CSS, JS, and one image

      # Check that we have different types of embedded resources
      resource_types = embedded_resources.map(&:relationship_type).uniq
      expect(resource_types).to include('stylesheet')
      expect(resource_types).to include('script')
      expect(resource_types).to include('image')

      # Verify each embedded resource was properly scraped and stored
      embedded_resources.each do |relationship|
        child_content = storage.find_by_id(relationship.child_content_id)

        expect(child_content).not_to be_nil
        expect(child_content.status).to eq('success')
        expect(child_content.content_size).to be > 0

        # Verify content type matches relationship type
        case relationship.relationship_type
        when 'stylesheet'
          expect(child_content.content_type).to include('text/css')
        when 'script'
          expect(child_content.content_type).to include('javascript')
        when 'image'
          expect(child_content.content_type).to start_with('image/')
        end

        # Verify content integrity
        expect(child_content.checksum).not_to be_nil
        expect(child_content.checksum.length).to eq(64) # SHA-256 hex

        # Verify binary vs text content storage
        if child_content.content_type.start_with?('image/')
          # Binary content should use blob storage
          expect(child_content.storage_key).not_to be_nil
          expect(child_content.content_data).to be_nil
        else
          # Text content (CSS/JS) should be stored inline
          expect(child_content.content_data).not_to be_nil
          expect(child_content.storage_key).to be_nil
        end
      end

      # Verify relationship tracking includes reference context
      css_relationship = embedded_resources.find { |r| r.relationship_type == 'stylesheet' }
      expect(css_relationship.reference_context).to include('<link')
      expect(css_relationship.reference_context).to include('rel="stylesheet"')

      image_relationship = embedded_resources.find { |r| r.relationship_type == 'image' }
      expect(image_relationship.reference_context).to include('<img')
      expect(image_relationship.reference_context).to include('src=')
    end

    it 'handles binary content integrity verification' do
      # Test with a specific image URL
      image_url = 'http://example.onion/logo.png'

      result = scraper.scrape(image_url)
      expect(result).to be_success
      expect(result.content_type).to start_with('image/')

      # Store the binary content
      expect(storage.save_content(result)).to be true

      # Verify integrity verification works
      stored_content = storage.find_by_url(image_url)
      expect(stored_content.checksum).not_to be_nil

      # This method doesn't exist yet - test will fail
      expect(storage.verify_content_integrity(stored_content.id)).to be true

      # Test corruption detection (this will also fail initially)
      # Simulate corruption by modifying storage
      storage.corrupt_content_for_testing(stored_content.id)
      expect(storage.verify_content_integrity(stored_content.id)).to be false
    end

    it 'tracks content relationships bidirectionally' do
      html_url = 'http://example.onion/test-page.html'

      result = scraper.scrape(html_url)
      expect(result).to be_success

      storage.save_content(result)
      parent_id = result.id

      # Get child relationships
      child_relationships = storage.find_embedded_resources(parent_id)
      expect(child_relationships).not_to be_empty

      # Check reverse relationships - this functionality doesn't exist yet
      first_child_id = child_relationships.first.child_content_id
      parent_relationships = storage.find_parent_content(first_child_id)

      expect(parent_relationships).not_to be_empty
      expect(parent_relationships.first.parent_content_id).to eq(parent_id)
    end

    it 'handles duplicate embedded resources efficiently' do
      # Test pages that reference the same resources
      page1_url = 'http://example.onion/page1.html'
      page2_url = 'http://example.onion/page2.html'

      # Both pages reference the same CSS file
      result1 = scraper.scrape(page1_url)
      result2 = scraper.scrape(page2_url)

      expect(result1).to be_success
      expect(result2).to be_success

      storage.save_content(result1)
      storage.save_content(result2)

      # Should have relationships from both pages to same CSS
      css_url = 'http://example.onion/shared.css'
      css_content = storage.find_by_url(css_url)
      expect(css_content).not_to be_nil

      # This functionality doesn't exist yet
      referencing_pages = storage.find_content_references(css_content.id)
      expect(referencing_pages.length).to eq(2)

      page_urls = referencing_pages.map { |rel| storage.find_by_id(rel.parent_content_id).url }
      expect(page_urls).to include(page1_url)
      expect(page_urls).to include(page2_url)
    end

    it 'respects Tor circuit rotation during resource scraping' do
      html_url = 'http://example.onion/heavy-page.html'

      # Mock to track circuit usage - this doesn't exist yet
      circuit_spy = double('CircuitTracker')
      allow(scraper).to receive(:circuit_tracker).and_return(circuit_spy)

      expect(circuit_spy).to receive(:rotate_circuit).at_least(:once)
      expect(circuit_spy).to receive(:current_circuit_id).and_return('circuit_123', 'circuit_456')

      result = scraper.scrape(html_url)
      expect(result).to be_success

      storage.save_content(result)

      # Verify that different resources may have been fetched through different circuits
      embedded_resources = storage.find_embedded_resources(result.id)

      # This metadata tracking doesn't exist yet
      circuit_ids = embedded_resources.map do |rel|
        child = storage.find_by_id(rel.child_content_id)
        child.tor_circuit_id
      end.compact.uniq

      expect(circuit_ids.length).to be >= 1
    end
  end

  context 'error handling and resilience' do
    it 'continues storing available resources when some embedded resources fail' do
      # URL with some broken embedded resource links
      html_url = 'http://example.onion/partial-resources.html'

      result = scraper.scrape(html_url)
      expect(result).to be_success

      storage.save_content(result)

      # Should have some successful and some failed embedded resources
      all_relationships = storage.find_embedded_resources(result.id)
      expect(all_relationships).not_to be_empty

      successful_resources = all_relationships.select do |rel|
        child = storage.find_by_id(rel.child_content_id)
        child.status == 'success'
      end

      failed_resources = all_relationships.select do |rel|
        child = storage.find_by_id(rel.child_content_id)
        child.status == 'failed'
      end

      expect(successful_resources).not_to be_empty
      expect(failed_resources).not_to be_empty
    end

    it 'handles malformed HTML gracefully during resource extraction' do
      # This will test parser resilience - functionality doesn't exist yet
      malformed_html = '<html><head><link rel="stylesheet" href="test.css">'

      parser = Darkk::Parser.new

      # This method doesn't exist yet
      extracted_resources = parser.extract_embedded_resources(malformed_html, 'http://example.onion/')

      # Should not crash and should extract what it can
      expect(extracted_resources).to be_an(Array)
      css_resource = extracted_resources.find { |r| r[:type] == 'stylesheet' }
      expect(css_resource).not_to be_nil
      expect(css_resource[:url]).to eq('http://example.onion/test.css')
    end
  end
end