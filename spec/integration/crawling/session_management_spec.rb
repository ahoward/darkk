require_relative '../../spec_helper'

RSpec.describe 'Session management integration' do
  let(:test_url) { 'https://httpbin.org/html' }

  describe 'session lifecycle' do
    it 'creates and tracks session throughout lifecycle' do
      result = Darkk::Crawler.crawl(test_url, max_urls: 5, save_session: true)
      session_id = result[:data][:session_id]

      # Should appear in active sessions
      list_result = Darkk::Crawler.list_sessions(:active)
      active_ids = list_result[:data].map { |s| s[:session_id] }
      expect(active_ids).to include(session_id)

      # Wait for completion or stop manually
      Darkk::Crawler.stop_session(session_id)

      # Should appear in completed sessions
      list_result = Darkk::Crawler.list_sessions(:all)
      all_ids = list_result[:data].map { |s| s[:session_id] }
      expect(all_ids).to include(session_id)
    end

    it 'supports session resumption' do
      # Start session
      result = Darkk::Crawler.crawl(test_url, max_urls: 10, save_session: true)
      session_id = result[:data][:session_id]

      # Stop session early
      sleep(1)
      Darkk::Crawler.stop_session(session_id)

      # Resume session
      resume_result = Darkk::Crawler.resume_session(session_id)
      expect(resume_result[:status]).to eq(:success)
      expect(resume_result[:data][:session_id]).to eq(session_id)
    end
  end

  describe 'session persistence' do
    it 'maintains session data across stop/resume cycles' do
      result = Darkk::Crawler.crawl(test_url, {
        max_urls: 15,
        max_depth: 2,
        save_session: true
      })
      session_id = result[:data][:session_id]

      # Get initial progress
      sleep(1)
      initial_status = Darkk::Crawler.session_status(session_id)
      initial_crawled = initial_status[:data][:progress][:urls_crawled]

      # Stop session
      Darkk::Crawler.stop_session(session_id)

      # Resume session
      Darkk::Crawler.resume_session(session_id)
      sleep(2)

      # Progress should continue from where it left off
      final_status = Darkk::Crawler.session_status(session_id)
      expect(final_status[:data][:progress][:urls_crawled]).to be >= initial_crawled
    end
  end
end