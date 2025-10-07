require 'nokogiri'
require 'digest/sha2'

module Darkk
  class Parser
    def parse(html_content)
      return nil if html_content.nil? || html_content.empty?
      
      doc = Nokogiri::HTML(html_content)
      
      {
        title: extract_title(doc),
        meta_description: extract_meta_description(doc),
        content_hash: Digest::SHA256.hexdigest(html_content),
        language: detect_language(doc),
        content_size: html_content.bytesize
      }
    rescue => e
      {
        title: nil,
        meta_description: nil,
        content_hash: Digest::SHA256.hexdigest(html_content || ''),
        language: 'unknown',
        content_size: html_content&.bytesize || 0,
        parse_error: e.message
      }
    end
    
    private
    
    def extract_title(doc)
      title_element = doc.at('title')
      title_element&.text&.strip
    end
    
    def extract_meta_description(doc)
      meta = doc.at('meta[name="description"]')
      meta&.[]('content')&.strip
    end
    
    def detect_language(doc)
      html_lang = doc.at('html')&.[]('lang')
      return html_lang if html_lang && !html_lang.empty?
      
      meta_lang = doc.at('meta[http-equiv="Content-Language"]')
      return meta_lang['content'] if meta_lang
      
      'unknown'
    end
  end
end