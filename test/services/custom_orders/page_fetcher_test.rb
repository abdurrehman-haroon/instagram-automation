require "test_helper"
require "socket"

module CustomOrders
  class PageFetcherTest < ActiveSupport::TestCase
    test "refuses links that are not web addresses" do
      [ "ftp://example.co.uk/item", "file:///etc/passwd", "javascript:alert(1)", "not a link", "" ].each do |url|
        assert_raises(PageFetcher::Refused, url) { PageFetcher.new.call(url) }
      end
    end

    test "refuses local and private addresses" do
      [ "http://127.0.0.1/", "http://localhost:3000/", "http://10.0.0.5/item", "http://192.168.1.1/",
        "http://169.254.169.254/latest/meta-data", "http://[::1]/", "http://0.0.0.0/" ].each do |url|
        error = assert_raises(PageFetcher::Refused, url) { PageFetcher.new.call(url) }
        assert_equal "private address", error.message, url
      end
    end

    test "reads an HTML page" do
      with_server("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<h1>Lipstick £34</h1>") do |url|
        assert_equal "<h1>Lipstick £34</h1>", fetcher.call(url)
      end
    end

    test "follows a redirect" do
      responses = [
        ->(port) { "HTTP/1.1 301 Moved\r\nLocation: http://127.0.0.1:#{port}/item\r\n\r\n" },
        ->(_) { "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\n\r\n<p>moved here</p>" }
      ]
      with_server(*responses) do |url|
        assert_equal "<p>moved here</p>", fetcher.call(url)
      end
    end

    test "gives up after too many redirects" do
      loop_response = ->(port) { "HTTP/1.1 302 Found\r\nLocation: http://127.0.0.1:#{port}/again\r\n\r\n" }
      with_server(*Array.new(PageFetcher::MAX_REDIRECTS + 1, loop_response)) do |url|
        error = assert_raises(PageFetcher::Refused) { fetcher.call(url) }
        assert_equal "too many redirects", error.message
      end
    end

    test "refuses pages that are not HTML, missing pages and pages that are too big" do
      with_server("HTTP/1.1 200 OK\r\nContent-Type: application/pdf\r\n\r\n%PDF") do |url|
        assert_equal "not a web page", assert_raises(PageFetcher::Refused) { fetcher.call(url) }.message
      end
      with_server("HTTP/1.1 404 Not Found\r\nContent-Type: text/html\r\n\r\nmissing") do |url|
        assert_equal "status 404", assert_raises(PageFetcher::Refused) { fetcher.call(url) }.message
      end
      with_server("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\n\r\n#{"a" * (PageFetcher::MAX_BYTES + 1)}") do |url|
        assert_equal "page too big", assert_raises(PageFetcher::Refused) { fetcher.call(url) }.message
      end
    end

    private

    # The local test server is on 127.0.0.1, which the fetcher refuses, so the address check is skipped here.
    def fetcher
      PageFetcher.new.tap { |page_fetcher| page_fetcher.define_singleton_method(:public_address_for) { |_host| "127.0.0.1" } }
    end

    # Answers each request with the next canned response. A response may be a lambda that gets the port.
    def with_server(*responses)
      server = TCPServer.new("127.0.0.1", 0)
      port = server.addr[1]
      thread = Thread.new do
        responses.each do |response|
          client = server.accept
          while (line = client.gets) && line != "\r\n"; end
          text = response.respond_to?(:call) ? response.call(port) : response
          client.write(text)
          client.close
        end
      rescue IOError, Errno::EPIPE, Errno::ECONNRESET
        nil
      end
      yield "http://127.0.0.1:#{port}/"
    ensure
      server&.close
      thread&.kill
    end
  end
end
