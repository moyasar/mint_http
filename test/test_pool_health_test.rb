# frozen_string_literal: true

require 'test_helper'
require 'socket'

class TestPoolHealthTest < Minitest::Test
  class RaisingClient
    def underlying_tcp_socket
      raise Errno::ECONNRESET
    end
  end

  def test_acquired_entry_is_not_probed_for_cleaning
    pool = MintHttp::Pool.new
    entry = MintHttp::PoolEntry.new(pool, RaisingClient.new, 'ns')
    entry.acquire!

    refute(entry.to_clean?)
  end

  def test_socket_error_marks_entry_unhealthy
    entry = MintHttp::PoolEntry.new(MintHttp::Pool.new, RaisingClient.new, 'ns')

    refute(entry.healthy?)
    assert(entry.to_clean?)
  end

  def test_reset_idle_connection_does_not_fail_another_request
    port = start_server
    pool = MintHttp::Pool.new
    url = "http://127.0.0.1:#{port}"

    slow = Thread.new { MintHttp.use_pool(pool).get("#{url}/slow").status_code }
    sleep(0.3)

    assert_equal(200, MintHttp.use_pool(pool).get("#{url}/reset").status_code)
    assert_equal(200, slow.value)
  end

  private

  def start_server
    server = TCPServer.new('127.0.0.1', 0)

    Thread.new do
      loop do
        Thread.new(server.accept) { |client| serve(client) }
      end
    end

    server.addr[1]
  end

  def serve(client)
    loop do
      request = client.gets
      nil until client.gets == "\r\n"
      path = request.split[1]

      sleep(1.5) if path == '/slow'
      client.write("HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: keep-alive\r\n\r\nok")
      next unless path == '/reset'

      sleep(0.2)
      client.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, [1, 0].pack('ii'))
      client.close
      break
    end
  rescue StandardError
    nil
  end
end
