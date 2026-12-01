require "test_helper"

# `reso_plugin update` for a copy installed as a Claude Code plugin. Claude Code keeps each installed
# version in ~/.claude/plugins/cache/<marketplace>/<plugin>/<version>/. The tests lay out two
# versions that way and use a fake `claude` command that "updates" from one to the other.
class PluginUpdateTest < Minitest::Test
  include CliHelper

  FILES = %w[bin libexec lib Gemfile Gemfile.lock .claude-plugin].freeze

  def setup
    super
    @plugins = File.join(@tmpdir, "home", ".claude", "plugins")
    @old_root = install_version("1.0.0")
    @calls = File.join(@tmpdir, "claude-calls")
    @claude = File.join(@tmpdir, "fake-claude")
    write_fake_claude(installed: "1.0.0")
  end

  def install_version(version, changelog: nil)
    root = File.join(@plugins, "cache", "danwoolley", "reso_plugin", version)
    FileUtils.mkdir_p(root)
    FILES.each { |f| FileUtils.cp_r(File.join(APP_ROOT, f), root) }
    manifest = File.join(root, ".claude-plugin", "plugin.json")
    File.write(manifest, JSON.pretty_generate(JSON.parse(File.read(manifest)).merge("version" => version)))
    File.write(File.join(root, "CHANGELOG.md"), changelog) if changelog
    root
  end

  # Logs each call. `plugin list --json` reports the given version as installed.
  def write_fake_claude(installed:, fail_update: false)
    File.write(@claude, <<~SH)
      #!/bin/sh
      echo "$*" >> "#{@calls}"
      case "$*" in
        "plugin marketplace update"*) echo "Updated marketplace" ;;
        "plugin update"*) #{fail_update ? 'echo "network unreachable" >&2; exit 1' : 'echo "updated"'} ;;
        "plugin list --json") echo '[{"id":"other@x","version":"9"},{"id":"reso_plugin@danwoolley","version":"#{installed}","scope":"user"}]' ;;
      esac
    SH
    File.chmod(0o755, @claude)
  end

  def update(claude: @claude)
    env = {
      "RESO_CLI_CONFIG" => @config_path,
      "RESO_PLUGIN_IMPORT_FROM" => File.join(@tmpdir, "reso_cli-config"),
      "RESO_CLI_CACHE_DIR" => File.join(@tmpdir, "cache"),
      "RESO_CLI_CHROME" => File.join(@tmpdir, "no-chrome"),
      "RESO_CLI_CLAUDE" => claude,
      "RESO_PLUGIN_SYSTEM_GEMS" => "1"
    }
    %w[BUNDLE_GEMFILE BUNDLE_BIN_PATH BUNDLER_SETUP BUNDLER_VERSION RUBYOPT RESO_PLUGIN_DATA CLAUDE_PLUGIN_DATA].each { |k| env[k] = nil }
    out, err, status = Open3.capture3(env, File.join(@old_root, "bin", "reso_plugin"), "update", chdir: @tmpdir)
    CliHelper::Result.new(out, err, status)
  end

  def calls = File.exist?(@calls) ? File.readlines(@calls, chomp: true) : []

  def test_updates_through_claude_code_and_shows_whats_new
    install_version("1.1.0", changelog: <<~MD)
      # Changelog

      ## 1.1.0

      * You can now ask for open houses.

      ## 1.0.0

      * First release.
    MD
    write_fake_claude(installed: "1.1.0")

    result = update
    assert result.success?, result.stdout + result.stderr
    assert_equal ["plugin marketplace update danwoolley", "plugin update reso_plugin@danwoolley", "plugin list --json"], calls
    assert_includes result.stdout, "Updated the MLS plugin from 1.0.0 to 1.1.0."
    assert_includes result.stdout, "* You can now ask for open houses."
    refute_includes result.stdout, "First release"
    assert_includes result.stdout, "/reload-plugins"
    # The doctor that runs is the new version's
    assert_match(/^reso_plugin doctor$/, result.stdout)
    assert_match(/✓ Ruby gems: installed/, result.stdout)
  end

  def test_says_when_already_up_to_date
    result = update
    assert result.success?, result.stdout + result.stderr
    assert_includes result.stdout, "The MLS plugin is already up to date (version 1.0.0)."
    refute_includes result.stdout, "/reload-plugins"
    assert_match(/^reso_plugin doctor$/, result.stdout)
  end

  def test_reports_a_failed_update
    write_fake_claude(installed: "1.0.0", fail_update: true)
    result = update
    refute result.success?
    assert_match(/Couldn't update the plugin: network unreachable/, result.stderr)
  end

  def test_explains_how_to_update_without_the_claude_command
    result = update(claude: File.join(@tmpdir, "no-such-claude"))
    refute result.success?
    assert_match(%r{type /plugin, open Marketplaces, choose danwoolley}, result.stderr)
    assert_empty calls
  end

  # The gems go in Claude Code's data folder for the plugin, which survives updates
  def test_gems_go_in_the_plugin_data_folder
    env = { "RESO_PLUGIN_DATA" => nil, "CLAUDE_PLUGIN_DATA" => nil, "BUNDLE_GEMFILE" => nil, "RESO_PLUGIN_SYSTEM_GEMS" => nil }
    out, status = Open3.capture2e(env, "bash", "-c", <<~SH, "probe", File.join(@old_root, "bin", "reso_plugin"))
      # Print what the wrapper would set up, without running anything
      sed -n '/^data_dir()/,/^export RESO_PLUGIN_DATA/p' "$1" > "#{@tmpdir}/probe.sh"
      ROOT="#{@old_root}"
      . "#{@tmpdir}/probe.sh"
      echo "$RESO_PLUGIN_DATA"
    SH
    assert status.success?, out
    assert_equal File.join(@plugins, "data", "reso_plugin-danwoolley"), out.strip
  end
end
