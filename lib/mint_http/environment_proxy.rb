# frozen_string_literal: true

module MintHttp
  module EnvironmentProxy
    private

    def connect
      return super unless Timeout.timeout(open_timeout, Net::OpenTimeout) { proxy? }

      response_timeout = read_timeout

      begin
        self.read_timeout = open_timeout
        super
      rescue Net::ReadTimeout
        raise Net::OpenTimeout, "The proxy timed out connecting to #{address}"
      rescue Net::HTTPExceptions => e
        error = Net::HTTPGatewayTimeout === e.response ? Net::OpenTimeout : Errno::ECONNREFUSED
        raise error, "The proxy could not connect to #{address}: #{e.message}"
      ensure
        self.read_timeout = response_timeout
      end
    end
  end
end
