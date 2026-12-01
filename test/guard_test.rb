require "test_helper"

# hooks/guard: the PreToolUse hook that keeps Claude from reading saved MLS credentials and the
# listing pages built for the user's browser. Runs the real hook script with a tool call on stdin.
class GuardTest < Minitest::Test
  include CliHelper

  def setup
    super
    @home = File.join(@tmpdir, "home")
    # The plugin's own folders, and reso_cli's (which the plugin copies from on first use)
    @config_dir = File.join(@home, ".config", "reso_plugin")
    @cache = File.join(@home, ".cache", "reso_plugin")
    @reso_cli_config = File.join(@home, ".config", "reso_cli")
    @reso_cli_cache = File.join(@home, ".cache", "mls")
    FileUtils.mkdir_p([@config_dir, @reso_cli_config, File.join(@cache, "details"), File.join(@cache, "photos"),
                       File.join(@reso_cli_cache, "details")])
    File.write(File.join(@config_dir, "mls.yml"), "secret")
    File.write(File.join(@reso_cli_config, "mls.yml"), "secret")
    @project = File.join(@tmpdir, "project")
    FileUtils.mkdir_p(@project)
  end

  def guard(tool, input, env: {})
    event = { "hook_event_name" => "PreToolUse", "tool_name" => tool, "tool_input" => input, "cwd" => @project }
    vars = { "HOME" => @home, "XDG_CONFIG_HOME" => nil, "XDG_CACHE_HOME" => nil }
    %w[RESO_CLI_CONFIG RESO_PLUGIN_CONFIG RESO_CLI_CACHE_DIR RESO_PLUGIN_CACHE_DIR RESO_PLUGIN_IMPORT_FROM].each { |k| vars[k] = nil }
    vars = vars.merge(env)
    out, err, status = Open3.capture3(vars, File.join(APP_ROOT, "hooks", "guard"), stdin_data: JSON.generate(event))
    assert status.success?, err
    out.strip.empty? ? nil : JSON.parse(out).dig("hookSpecificOutput")
  end

  def assert_denied(tool, input, kind = /credentials/, **opts)
    decision = guard(tool, input, **opts)
    refute_nil decision, "expected #{tool} #{input} to be denied"
    assert_equal "deny", decision["permissionDecision"]
    assert_equal "PreToolUse", decision["hookEventName"]
    assert_match kind, decision["permissionDecisionReason"]
  end

  def assert_allowed(tool, input, **opts)
    assert_nil guard(tool, input, **opts), "expected #{tool} #{input} to pass"
  end

  def test_denies_reading_or_changing_the_config
    assert_denied "Read", { "file_path" => File.join(@config_dir, "mls.yml") }
    assert_denied "Read", { "file_path" => "~/.config/reso_plugin/mls.yml" }
    assert_denied "Edit", { "file_path" => File.join(@config_dir, "mls.yml") }
    assert_denied "Write", { "file_path" => File.join(@config_dir, "tokens", "x.json") }
    assert_denied "Grep", { "pattern" => "token", "path" => @config_dir }
    assert_denied "Glob", { "pattern" => "~/.config/reso_cli/**" }
  end

  def test_also_guards_reso_clis_folders
    assert_denied "Read", { "file_path" => "~/.config/reso_cli/mls.yml" }
    assert_denied "Grep", { "pattern" => "secret", "path" => @reso_cli_config }
    assert_denied "Bash", { "command" => "cat ~/.config/reso_cli/mls.yml" }
    assert_denied "Read", { "file_path" => File.join(@reso_cli_cache, "details", "OC1.html") }, /browser/
    assert_denied "Bash", { "command" => "head ~/.cache/mls/details/OC1.html" }, /browser/
  end

  def test_follows_relative_paths_and_symlinks
    assert_denied "Read", { "file_path" => "../home/.config/reso_plugin/mls.yml" }
    link = File.join(@project, "sneaky")
    File.symlink(@config_dir, link)
    assert_denied "Read", { "file_path" => File.join(link, "mls.yml") }
  end

  def test_respects_a_custom_config_location
    custom = File.join(@tmpdir, "elsewhere", "my.yml")
    FileUtils.mkdir_p(File.dirname(custom))
    assert_denied "Read", { "file_path" => custom }, env: { "RESO_PLUGIN_CONFIG" => custom }
  end

  def test_denies_reading_browser_pages
    page = File.join(@cache, "details", "OC1.html")
    assert_denied "Read", { "file_path" => page }, /browser/
    assert_denied "Grep", { "pattern" => "Remarks", "path" => File.join(@cache, "photos") }, /browser/
    assert_denied "Read", { "file_path" => File.join(@cache, "mls-reports", "r.html") }, /browser/
    assert_denied "Read", { "file_path" => File.join(@cache, "charts", "chart-A-x.html") }, /browser/
    assert_denied "Bash", { "command" => "grep -o labels #{File.join(@cache, 'charts', 'chart-A-x.html')}" }, /browser/
  end

  def test_allows_the_metadata_cache_and_ordinary_files
    assert_allowed "Read", { "file_path" => File.join(@cache, "metadata-abc.xml") }
    assert_allowed "Read", { "file_path" => File.join(@project, "irvine.csv") }
    assert_allowed "Write", { "file_path" => File.join(@project, "notes.md") }
    assert_allowed "Grep", { "pattern" => "City", "path" => @project }
    assert_allowed "Grep", { "pattern" => "def run" }
  end

  def test_denies_shell_commands_that_reach_into_protected_folders
    assert_denied "Bash", { "command" => "cat ~/.config/reso_plugin/mls.yml" }
    assert_denied "Bash", { "command" => "grep token $HOME/.config/reso_plugin/tokens/x.json" }
    assert_denied "Bash", { "command" => "cd ~ && cat .config/reso_plugin/mls.yml" }
    assert_denied "Bash", { "command" => "head -50 #{File.join(@cache, 'details', 'OC1.html')}" }, /browser/
    assert_denied "Bash", { "command" => "sed -n 1,5p ~/.cache/reso_plugin/comps/x.html" }, /browser/
  end

  def test_allows_the_cli_and_opening_pages_in_the_browser
    assert_allowed "Bash", { "command" => "reso-plugin search Property --eq City=Irvine --top 5" }
    assert_allowed "Bash", { "command" => "reso-plugin details OC26210043" }
    assert_allowed "Bash", { "command" => "open ~/.cache/reso_plugin/details/OC1.html" }
    assert_allowed "Bash", { "command" => "ls ~/.cache/reso_plugin" }
    assert_denied "Bash", { "command" => "open ~/.cache/reso_plugin/details/OC1.html; cat ~/.cache/reso_plugin/details/OC1.html" }, /browser/
  end

  def test_ignores_other_tools_and_bad_input
    assert_allowed "WebFetch", { "url" => "https://example.com" }
    out, status = Open3.capture2({ "HOME" => @home }, File.join(APP_ROOT, "hooks", "guard"), stdin_data: "not json")
    assert status.success?
    assert_empty out
  end
end
