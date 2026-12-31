# frozen_string_literal: true

require 'test_helper'

class TestEnvironmentProxy < Minitest::Test
  PROXY_KEYS = %w[http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY].freeze
  URL = 'https://partner.example/pay'

  def setup
    @env = ENV.to_h.slice(*PROXY_KEYS)
    PROXY_KEYS.each { |key| ENV.delete(key) }

    @reply = "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n"
    @received = []
    @proxy = TCPServer.new('127.0.0.1', 0)
    @thread = Thread.new do
      loop do
        socket = @proxy.accept
        @received << socket.gets.to_s.strip
        @reply ? socket.write(@reply) : sleep(1)
        socket.close
      end
    end

    ENV['http_proxy'] = "http://127.0.0.1:#{proxy_port}"
  end

  def teardown
    @thread.kill
    @proxy.close
    PROXY_KEYS.each { |key| ENV.delete(key) }
    ENV.update(@env)
  end

  def test_requests_go_through_the_proxy
    @reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok"

    assert_equal 'ok', MintHttp.get('http://partner.example/status').body
    assert_equal ['GET http://partner.example/status HTTP/1.1'], @received
  end

  def test_a_refusal_is_a_refused_connection
    assert_raises(MintHttp::ConnectionRefusedError) { MintHttp.post(URL, {}) }
    assert_equal ['CONNECT partner.example:443 HTTP/1.1'], @received
  end

  def test_pooled_requests_go_through_the_proxy
    assert_raises(MintHttp::ConnectionRefusedError) { MintHttp.use_pool(MintHttp::Pool.new).post(URL, {}) }
    assert_equal ['CONNECT partner.example:443 HTTP/1.1'], @received
  end

  def test_a_gateway_timeout_from_the_proxy_is_an_open_timeout
    @reply = "HTTP/1.1 504 Gateway Timeout\r\nContent-Length: 0\r\n\r\n"

    assert_raises(MintHttp::OpenTimeoutError) { MintHttp.post(URL, {}) }
  end

  def test_a_silent_proxy_is_an_open_timeout_after_the_open_timeout
    @reply = nil

    assert_raises(MintHttp::OpenTimeoutError) { MintHttp.timeout(0.2, 1, 30).post(URL, {}) }
  end

  def test_the_read_timeout_is_restored_once_connected
    client = make_client('partner.example', 80, open_timeout: 2, read_timeout: 30)
    client.start

    assert_equal 30, client.read_timeout
    assert_equal 30, client.buffered_socket.read_timeout
  ensure
    client&.finish
  end

  def test_an_explicit_proxy_wins_and_its_errors_are_unchanged
    ENV['http_proxy'] = 'http://127.0.0.1:1'

    assert_raises(Net::HTTPFatalError) { MintHttp.via_proxy('127.0.0.1', proxy_port).post(URL, {}) }
  end

  def test_hosts_in_no_proxy_are_reached_directly
    ENV['no_proxy'] = 'internal.example,partner.example:8443'

    refute_predicate make_client('internal.example', 443), :proxy?
    refute_predicate make_client('partner.example', 8443), :proxy?
    assert_predicate make_client('partner.example', 443), :proxy?
  end

  def test_there_is_no_proxy_without_the_variable
    ENV.delete('http_proxy')

    refute_predicate make_client('partner.example', 443), :proxy?
  end

  def test_other_net_http_clients_are_unchanged
    assert_raises(Net::HTTPFatalError) { Net::HTTP.get(URI(URL)) }
  end

  private

  def proxy_port
    @proxy.addr[1]
  end

  def make_client(hostname, port, options = {})
    MintHttp::NetHttpFactory.new.make_client(hostname, port, options)
  end
end
