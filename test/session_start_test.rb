require "test_helper"

# hooks/session-start: passes the plugin's data folder on to Claude's Bash tool and installs the
# gems when needed, without ever failing the session.
class SessionStartTest < Minitest::Test
  include CliHelper

  def run_hook(env = {})
    env_file = File.join(@tmpdir, "claude-env")
    vars = {
      "CLAUDE_PLUGIN_ROOT" => APP_ROOT,
      "CLAUDE_PLUGIN_DATA" => File.join(@tmpdir, "data"),
      "CLAUDE_ENV_FILE" => env_file,
      "RESO_PLUGIN_SYSTEM_GEMS" => "1",
      "RESO_PLUGIN_DATA" => nil
    }
    %w[BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLER_SETUP BUNDLER_VERSION RUBYOPT].each { |k| vars[k] = nil }
    if defined?(Bundler) && Bundler.settings[:path]
      vars["BUNDLE_PATH"] = File.expand_path(Bundler.settings[:path], Bundler.root)
    end
    out, err, status = Open3.capture3(vars.merge(env), File.join(APP_ROOT, "hooks", "session-start"))
    [out, err, status, File.exist?(env_file) ? File.read(env_file) : ""]
  end

  def test_exports_the_data_folder_and_stays_quiet_when_ready
    out, err, status, env_file = run_hook
    assert status.success?, err
    assert_empty out
    assert_equal "export RESO_PLUGIN_DATA=#{File.join(@tmpdir, 'data')}\n", env_file
  end

  def test_tells_claude_how_to_help_when_setup_fails
    # A plugin copy whose Gemfile can't be satisfied, offline
    broken = File.join(@tmpdir, "broken")
    FileUtils.mkdir_p(broken)
    FileUtils.cp_r(%w[bin libexec hooks lib].map { |d| File.join(APP_ROOT, d) }, broken)
    File.write(File.join(broken, "Gemfile"), %(source "https://rubygems.org"\ngem "no_such_gem", path: "#{@tmpdir}/missing"\n))
    out, _err, status, = run_hook("CLAUDE_PLUGIN_ROOT" => broken)
    assert status.success?, "the hook must never fail the session"
    assert_match(/isn't ready on this computer yet/, out)
    assert_match(/reso_plugin:setup skill/, out)
  end
end
