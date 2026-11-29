# frozen_string_literal: true

require 'test_helper'

class TestRequestFilterParams < Minitest::Test
  def setup
    @global_list = MintHttp.config.filter_params_list
    MintHttp.config.filter_params_list = %w[password]
  end

  def teardown
    MintHttp.config.filter_params_list = @global_list
  end

  def test_filter_param_applies_to_its_own_request_only
    request = MintHttp::Request.new.filter_param('token')

    assert_equal %w[password token], request.instance_variable_get(:@filter_params_list)
    assert_equal %w[password], MintHttp.config.filter_params_list
    assert_equal %w[password], MintHttp::Request.new.instance_variable_get(:@filter_params_list)
  end
end
