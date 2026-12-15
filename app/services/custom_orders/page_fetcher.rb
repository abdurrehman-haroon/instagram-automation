require "net/http"
require "resolv"

module CustomOrders
  # Downloads the product page behind a customer's link. The link comes from a stranger, so only public
  # web addresses are opened: never localhost or a private network, which could reach our own servers.
  # The address is checked after DNS and then connected to directly, so a second lookup can't swap it.
  class PageFetcher
    class Refused < StandardError; end

    TIMEOUT_SECONDS = 5
    MAX_BYTES = 2.megabytes
    MAX_REDIRECTS = 3
    USER_AGENT = "Mozilla/5.0 (compatible; FaradiniPriceCheck/1.0)".freeze

    def call(url)
      MAX_REDIRECTS.downto(0) do |redirects_left|
        uri = parse(url)
        response, body = get(uri)
        return html_from(response, body) unless response.is_a?(Net::HTTPRedirection)
        raise Refused, "too many redirects" if redirects_left.zero?

        url = URI.join(uri, response["location"].to_s).to_s
      end
    end

    private

    def parse(url)
      uri = URI.parse(url.to_s.strip)
      raise Refused, "not a web address" unless uri.is_a?(URI::HTTP) && uri.host.present?

      uri
    rescue URI::InvalidURIError
      raise Refused, "not a web address"
    end

    def get(uri)
      http = Net::HTTP.new(uri.hostname, uri.port)
      http.ipaddr = public_address_for(uri.hostname)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = TIMEOUT_SECONDS
      http.read_timeout = TIMEOUT_SECONDS
      request = Net::HTTP::Get.new(uri, "User-Agent" => USER_AGENT, "Accept" => "text/html", "Accept-Language" => "en-GB")

      http.start do
        http.request(request) do |response|
          return [ response, nil ] unless response.is_a?(Net::HTTPSuccess)

          body = +""
          response.read_body do |chunk|
            body << chunk
            raise Refused, "page too big" if body.bytesize > MAX_BYTES
          end
          return [ response, body ]
        end
      end
    end

    def html_from(response, body)
      raise Refused, "status #{response.code}" unless response.is_a?(Net::HTTPSuccess)
      raise Refused, "not a web page" unless response["content-type"].to_s.include?("html")

      body.force_encoding(Encoding::UTF_8).scrub
    end

    def public_address_for(host)
      addresses = Resolv.getaddresses(host)
      raise Refused, "unknown host" if addresses.empty?

      ips = addresses.map { |address| IPAddr.new(address) }
      raise Refused, "private address" unless ips.all? { |ip| public?(ip) }

      ips.first.to_s
    end

    def public?(ip)
      !(ip.private? || ip.loopback? || ip.link_local? || ip.to_s == "0.0.0.0" || ip.to_s == "::" ||
        ip.ipv4_mapped? || IPAddr.new("100.64.0.0/10").include?(ip) || IPAddr.new("224.0.0.0/3").include?(ip))
    end
  end
end
