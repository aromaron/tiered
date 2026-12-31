# frozen_string_literal: true

require 'test_helper'
require 'json'
require 'open3'
require 'rbconfig'

module Tiered
  class EngineTest < Minitest::Test
    BOOT_SCRIPT = File.expand_path('../support/booted_app.rb', __dir__)

    def booted
      @booted ||= begin
        out, err, status = Open3.capture3(RbConfig.ruby, '-I', File.expand_path('../../lib', __dir__), BOOT_SCRIPT)

        assert_predicate status, :success?, err
        JSON.parse(out.lines.last)
      end
    end

    def test_engine_is_defined_in_a_booted_app
      assert booted['engine_defined']
    end

    def test_view_helpers_reach_host_views
      assert booted['helpers_in_views']
    end

    def test_gem_partials_render_in_the_host_app
      assert_includes booted['partial_html'], 'tiered-quota-alert--blocked'
      assert_includes booted['partial_html'], 'Limit reached'
    end

    def test_gem_locales_load_in_the_host_app
      assert_equal %w[en.yml es-MX.yml], booted['tiered_locale_files']
    end
  end
end
