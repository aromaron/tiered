# frozen_string_literal: true

require 'test_helper'
require 'json'
require 'open3'
require 'rbconfig'

module Tiered
  class ConcurrencyTest < Minitest::Test
    SCRIPT = File.expand_path('../support/concurrent_writes.rb', __dir__)

    def test_concurrent_first_use_keeps_one_row_and_every_increment
      out, err, status = Open3.capture3(RbConfig.ruby, '-I', File.expand_path('../../lib', __dir__), SCRIPT)

      assert_predicate status, :success?, err
      rows = JSON.parse(out.lines.last)

      assert_equal 0, rows['failed_processes'], err
      assert_equal rows['expected_rows'], rows['usage_rows']
      assert_equal rows['expected_used'], rows['total_used']
      assert_equal rows['expected_rows'], rows['quota_state_rows']
    end
  end
end
