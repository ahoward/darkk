require 'nokogiri'
require 'uri'

module Darkk
  class Crawler
    class LinkExtractor
      def initialize(options = {})
        @options = options
      end

      def extract(html_content, base_url)
        return [] unless html_content && base_url

        begin
          doc = Nokogiri::HTML(html_content)
          base_uri = URI.parse(base_url)

          links = []

          # Extract href attributes from anchor tags
          doc.css('a[href]').each do |link|
            href = link['href']
            next if href.nil? || href.empty?

            # Skip javascript: and mailto: links
            next if href.start_with?('javascript:', 'mailto:', 'tel:', '#')

            # Resolve relative URLs
            begin
              absolute_url = resolve_url(href, base_uri)
              next unless absolute_url

              # Calculate priority based on link context
              priority = calculate_priority(link, doc)

              links << {
                url: absolute_url,
                text: link.text.strip,
                priority: priority
              }
            rescue URI::InvalidURIError
              # Skip invalid URLs
              next
            end
          end

          # Sort by priority and return just URLs
          links.sort_by { |link| -link[:priority] }.map { |link| link[:url] }.uniq

        rescue => e
          # Return empty array on parsing errors
          []
        end
      end

      private

      def resolve_url(href, base_uri)
        # Handle absolute URLs
        if href.start_with?('http://', 'https://')
          return href
        end

        # Handle protocol-relative URLs
        if href.start_with?('//')
          return "#{base_uri.scheme}:#{href}"
        end

        # Handle absolute paths
        if href.start_with?('/')
          port_str = (base_uri.port && base_uri.port != 80 && base_uri.port != 443) ? ":#{base_uri.port}" : ""
          return "#{base_uri.scheme}://#{base_uri.host}#{port_str}#{href}"
        end

        # Handle relative paths
        uri_path = base_uri.path || '/'

        # Get the directory of the current path
        if uri_path.end_with?('/')
          base_dir = uri_path
        else
          base_dir = File.dirname(uri_path)
          base_dir = base_dir == '.' ? '/' : base_dir + '/'
        end

        # Resolve the relative path
        resolved_path = URI.join("#{base_uri.scheme}://#{base_uri.host}#{base_dir}", href).path

        port_str = (base_uri.port && base_uri.port != 80 && base_uri.port != 443) ? ":#{base_uri.port}" : ""
        "#{base_uri.scheme}://#{base_uri.host}#{port_str}#{resolved_path}"
      end

      def calculate_priority(link, doc)
        priority = 1.0

        # Higher priority for links in main content areas
        parent_classes = get_parent_classes(link)
        if parent_classes.any? { |cls| cls.match?(/main|content|article|post/i) }
          priority += 0.3
        end

        # Lower priority for links in navigation, footer, sidebar
        if parent_classes.any? { |cls| cls.match?(/nav|footer|sidebar|menu/i) }
          priority -= 0.2
        end

        # Higher priority for longer link text (more descriptive)
        text_length = link.text.strip.length
        if text_length > 20
          priority += 0.2
        elsif text_length < 5
          priority -= 0.1
        end

        # Higher priority for links that look like content pages
        href = link['href']
        if href && href.match?(/\.(html|php|asp|jsp)$/i)
          priority += 0.1
        end

        # Lower priority for likely binary content
        if href && href.match?(/\.(pdf|doc|docx|zip|exe|dmg|pkg)$/i)
          priority -= 0.5
        end

        # Lower priority for media files
        if href && href.match?(/\.(jpg|jpeg|png|gif|mp4|avi|mp3|wav)$/i)
          priority -= 0.4
        end

        # Lower priority for likely admin/login pages
        if href && href.match?(/admin|login|register|dashboard|control/i)
          priority -= 0.3
        end

        [priority, 0.1].max # Minimum priority of 0.1
      end

      def get_parent_classes(element)
        classes = []
        current = element

        # Traverse up the DOM tree collecting class names
        5.times do # Limit to 5 levels up
          break unless current

          if current['class']
            classes.concat(current['class'].split)
          end

          current = current.parent
        end

        classes
      end
    end
  end
end