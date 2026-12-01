# frozen_string_literal: true

require 'test_helper'
require 'stringio'

class TestRequestLogger < Minitest::Test
  def test_filters_query_params_in_the_logged_url_and_path
    output = write_log(%w[pass token])

    refute_includes output, 's3cr'
    refute_includes output, 't0k'
    assert_includes output, 'MintHttp Log (https://sms.example.com/send?user=moyasar&pass=[FILTERED]&Token=[FILTERED]&type=0)'
    assert_includes output, '-> GET /send?user=moyasar&pass=[FILTERED]&Token=[FILTERED]&type=0 HTTP/1.1'
  end

  def test_filters_query_params_given_as_symbols
    assert_includes write_log(%i[pass token]), 'pass=[FILTERED]&Token=[FILTERED]'
  end

  def test_keeps_query_params_when_filtering_is_off
    assert_includes write_log(%w[pass token], filter: false), '-> GET /send?user=moyasar&pass=s3cr%26t&Token=t0k&type=0 HTTP/1.1'
  end

  def test_filters_encoded_bracketed_and_semicolon_separated_keys
    path = build_path('https://x.com/api?source%5Bcvc%5D=1&token[]=2&card[number][]=3&%FF=4&user=x;pass=5', %w[cvc token number pass])

    assert_equal '/api?source%5Bcvc%5D=[FILTERED]&token[]=[FILTERED]&card[number][]=[FILTERED]&%FF=4&user=x;pass=[FILTERED]', path
  end

  def test_filters_the_whole_value_when_it_contains_a_semicolon
    assert_equal '/a?pass=[FILTERED]&x=1', build_path('https://x.com/a?pass=abc;def&x=1', %w[pass])
  end

  def test_filters_url_credentials_and_fragments
    output = write_log(%w[pass token], url: 'https://user:s3cret@x.com/a?pass=1#token=2')

    refute_includes output, 's3cret'
    assert_includes output, 'MintHttp Log (https://[FILTERED]@x.com/a?pass=[FILTERED]#token=[FILTERED])'
    assert_includes output, '-> GET /a?pass=[FILTERED]#token=[FILTERED] HTTP/1.1'
  end

  def test_logs_backslashes_in_queries_as_sent
    output = write_log(%w[pass], url: 'https://x.com/a?msg=C:\\0&pass=hunter2&p=a\\&b')

    refute_includes output, 'hunter2'
    assert_includes output, 'MintHttp Log (https://x.com/a?msg=C:\\0&pass=[FILTERED]&p=a\\&b)'
  end

  def test_filters_form_bodies
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %i[client_secret], true)
    body = "client_id=id&client_secret=SUPERSECRET&note=\xFF".b

    assert_equal "client_id=id&client_secret=[FILTERED]&note=\uFFFD", logger.send(:masked_body, body, 'application/x-www-form-urlencoded')
  end

  def test_filters_query_params_in_url_headers
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %w[access_token authorization], true)
    headers = {
      'location' => 'https://cb.example/return?access_token=abc&x=1',
      'content-location' => '/cb?Access_Token=abc',
      'referer' => 'https://x.com/a b?access_token=abc',
      'link' => 'https://x.com/a?access_token=abc',
      'authorization' => 'Bearer abc',
    }

    assert_equal [
      '<- Location: https://cb.example/return?access_token=[FILTERED]&x=1',
      '<- Content-Location: /cb?Access_Token=[FILTERED]',
      '<- Referer: https://x.com/a b?[FILTERED]',
      '<- Link: https://x.com/a?access_token=abc',
      '<- Authorization: [FILTERED]',
    ], logger.send(:masked_headers, headers, '<- ').lines(chomp: true)
  end

  def test_filters_fragments_and_credentials_in_unparseable_url_headers
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %w[access_token], true)
    headers = {
      'location' => 'https://x.com/a b#access_token=abc',
      'content-location' => "https://x.com/café#access_token=abc",
      'referer' => 'https://user:s3cret@x.com/a b',
    }

    assert_equal [
      'Location: https://x.com/a b#[FILTERED]',
      "Content-Location: https://x.com/café#[FILTERED]",
      'Referer: https://[FILTERED]@x.com/a b',
    ], logger.send(:masked_headers, headers).lines(chomp: true)
  end

  def test_filters_credentials_containing_delimiters_in_unparseable_url_headers
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %w[access_token], true)

    {
      'https://user:s3/cret@x.com/a b' => 'Location: https://[FILTERED]@x.com/a b',
      'https://user:s3?cret@x.com/a b' => 'Location: https://[FILTERED]',
      'https://user:s3#cret@x.com/a b' => 'Location: https://[FILTERED]',
    }.each do |url, logged|
      assert_equal logged, logger.send(:masked_headers, { 'location' => url })
    end
  end

  def test_filters_query_params_after_an_at_sign_in_unparseable_url_headers
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %w[access_token], true)

    {
      'https://x.com/a b?email=a@b.com&access_token=abc' => 'Location: https://[FILTERED]',
      'https://x.com/a b#x@y&access_token=abc' => 'Location: https://[FILTERED]',
      'https://x.com/@user/a b?access_token=abc' => 'Location: https://[FILTERED]@user/a b?[FILTERED]',
    }.each do |url, logged|
      assert_equal logged, logger.send(:masked_headers, { 'location' => url })
    end
  end

  def test_keeps_url_headers_unchanged_when_nothing_is_filtered
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %w[access_token], true)

    assert_equal 'Location: HTTPS://X.com/a?x=1', logger.send(:masked_headers, { 'location' => 'HTTPS://X.com/a?x=1' })
  end

  def test_keeps_url_headers_when_filtering_is_off
    logger = MintHttp::RequestLogger.new(Logger.new(nil), %w[access_token], false)

    assert_equal 'Location: /cb?access_token=abc', logger.send(:masked_headers, { 'location' => '/cb?access_token=abc' })
  end

  def test_keeps_urls_unchanged_when_nothing_is_filtered
    url = 'http://[::1]:3000/p?q=a+b&e=a%40b.com&flag&&arr[]=1;z=2#frag'

    [true, false].each do |filter|
      output = write_log(%w[pass], url: url, filter: filter)

      assert_includes output, "MintHttp Log (#{url})"
      assert_includes output, '-> GET /p?q=a+b&e=a%40b.com&flag&&arr[]=1;z=2#frag HTTP/1.1'
    end
  end

  private

  def write_log(filter_list, filter: true, url: nil)
    output = StringIO.new
    logger = MintHttp::RequestLogger.new(Logger.new(output), filter_list, filter)
    request = url ? MintHttp::Request.new : MintHttp.query(user: 'moyasar', pass: 's3cr&t', Token: 't0k', type: 0)
    request.instance_variable_set(:@method, 'get')
    _url, net_request, = request.send(:build_request, 'get', url || 'https://sms.example.com/send')

    logger.log_request(request, net_request)
    logger.write_log
    output.string
  end

  def build_path(url, filter_list)
    MintHttp::RequestLogger.new(Logger.new(nil), filter_list, true).send(:build_path, URI(url))
  end
end
