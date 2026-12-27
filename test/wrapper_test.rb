require "test_helper"

# bin/reso-plugin: runs `bundle check` only when something it would check has changed, and starts
# reso_cli with Ruby and Bundler's setup directly.
class WrapperTest < Minitest::Test
  include CliHelper

  def setup
    super
    gems = defined?(Bundler) && Bundler.settings[:path]
    skip "needs the gems installed in a bundle path" unless gems
    real_bundle = ENV["PATH"].split(File::PATH_SEPARATOR).map { |d| File.join(d, "bundle") }.find { |f| File.executable?(f) }
    skip "needs the bundle command" unless real_bundle

    @data = File.join(@tmpdir, "data")
    FileUtils.mkdir_p(@data)
    # The wrapper keeps gems in $DATA/bundle; point that at the gems this test run already has
    File.symlink(File.expand_path(gems, Bundler.root), File.join(@data, "bundle"))

    # A `bundle` that notes each command before running the real one
    @log = File.join(@tmpdir, "bundle.log")
    @bin = File.join(@tmpdir, "bin")
    FileUtils.mkdir_p(@bin)
    File.write(File.join(@bin, "bundle"), "#!/bin/sh\necho \"$1\" >> '#{@log}'\nexec '#{real_bundle}' \"$@\"\n")
    File.chmod(0o755, File.join(@bin, "bundle"))
  end

  def wrapper(*args)
    env = {
      "PATH" => "#{@bin}#{File::PATH_SEPARATOR}#{ENV['PATH']}",
      "RESO_PLUGIN_DATA" => @data, "CLAUDE_PLUGIN_DATA" => nil, "RESO_PLUGIN_SYSTEM_GEMS" => nil,
      "RESO_CLI_CONFIG" => @config_path, "RESO_PLUGIN_IMPORT_FROM" => File.join(@tmpdir, "none"),
      "RESO_CLI_CACHE_DIR" => File.join(@tmpdir, "cache"), "RESO_CLI_NO_OPEN" => "1"
    }
    %w[BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLER_SETUP BUNDLER_VERSION RUBYOPT BUNDLE_PATH].each { |k| env[k] = nil }
    out, err, status = Open3.capture3(env, File.join(APP_ROOT, "bin", "reso-plugin"), *args)
    assert status.success?, err
    out
  end

  def bundle_calls = File.exist?(@log) ? File.readlines(@log, chomp: true) : []

  def test_checks_the_gems_once_then_skips_the_check
    assert_match(/Usage: reso-plugin COMMAND/, wrapper("help"))
    assert_equal ["check"], bundle_calls
    assert File.exist?(File.join(@data, "gems-checked"))

    assert_match(/Usage: reso-plugin COMMAND/, wrapper("help"))
    assert_equal ["check"], bundle_calls, "the second run shouldn't run bundle check"
  end

  def test_checks_again_when_what_it_checked_has_changed
    wrapper("help")
    # As after an update whose lockfile differs, or a different Ruby
    File.write(File.join(@data, "gems-checked"), "something else\n")
    wrapper("help")
    assert_equal %w[check check], bundle_calls
  end

  def test_runs_without_bundle_exec
    wrapper("help")
    refute_includes bundle_calls, "exec"
  end
end
