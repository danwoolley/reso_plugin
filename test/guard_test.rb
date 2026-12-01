require "test_helper"

# hooks/guard: the PreToolUse hook that keeps Claude from reading saved MLS credentials and the
# listing pages built for the user's browser. Runs the real hook script with a tool call on stdin.
class GuardTest < Minitest::Test
  include CliHelper

  def setup
    super
    @home = File.join(@tmpdir, "home")
    @config_dir = File.join(@home, ".config", "reso_cli")
    @cache = File.join(@home, ".cache", "mls")
    FileUtils.mkdir_p([@config_dir, File.join(@cache, "details"), File.join(@cache, "photos")])
    File.write(File.join(@config_dir, "mls.yml"), "secret")
    @project = File.join(@tmpdir, "project")
    FileUtils.mkdir_p(@project)
  end

  def guard(tool, input, env: {})
    event = { "hook_event_name" => "PreToolUse", "tool_name" => tool, "tool_input" => input, "cwd" => @project }
    vars = { "HOME" => @home, "RESO_CLI_CONFIG" => nil, "XDG_CONFIG_HOME" => nil, "RESO_CLI_CACHE_DIR" => nil }.merge(env)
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
    assert_denied "Read", { "file_path" => "~/.config/reso_cli/mls.yml" }
    assert_denied "Edit", { "file_path" => File.join(@config_dir, "mls.yml") }
    assert_denied "Write", { "file_path" => File.join(@config_dir, "tokens", "x.json") }
    assert_denied "Grep", { "pattern" => "token", "path" => @config_dir }
    assert_denied "Glob", { "pattern" => "~/.config/reso_cli/**" }
  end

  def test_follows_relative_paths_and_symlinks
    assert_denied "Read", { "file_path" => "../home/.config/reso_cli/mls.yml" }
    link = File.join(@project, "sneaky")
    File.symlink(@config_dir, link)
    assert_denied "Read", { "file_path" => File.join(link, "mls.yml") }
  end

  def test_respects_a_custom_config_location
    custom = File.join(@tmpdir, "elsewhere", "my.yml")
    FileUtils.mkdir_p(File.dirname(custom))
    assert_denied "Read", { "file_path" => custom }, env: { "RESO_CLI_CONFIG" => custom }
  end

  def test_denies_reading_browser_pages
    page = File.join(@cache, "details", "OC1.html")
    assert_denied "Read", { "file_path" => page }, /browser/
    assert_denied "Grep", { "pattern" => "Remarks", "path" => File.join(@cache, "photos") }, /browser/
    assert_denied "Read", { "file_path" => File.join(@cache, "mls-reports", "r.html") }, /browser/
  end

  def test_allows_the_metadata_cache_and_ordinary_files
    assert_allowed "Read", { "file_path" => File.join(@cache, "metadata-abc.xml") }
    assert_allowed "Read", { "file_path" => File.join(@project, "irvine.csv") }
    assert_allowed "Write", { "file_path" => File.join(@project, "notes.md") }
    assert_allowed "Grep", { "pattern" => "City", "path" => @project }
    assert_allowed "Grep", { "pattern" => "def run" }
  end

  def test_denies_shell_commands_that_reach_into_protected_folders
    assert_denied "Bash", { "command" => "cat ~/.config/reso_cli/mls.yml" }
    assert_denied "Bash", { "command" => "grep token $HOME/.config/reso_cli/mls.yml" }
    assert_denied "Bash", { "command" => "cd ~ && cat .config/reso_cli/mls.yml" }
    assert_denied "Bash", { "command" => "head -50 #{File.join(@cache, 'details', 'OC1.html')}" }, /browser/
    assert_denied "Bash", { "command" => "sed -n 1,5p ~/.cache/mls/comps/x.html" }, /browser/
  end

  def test_allows_the_cli_and_opening_pages_in_the_browser
    assert_allowed "Bash", { "command" => "mls search Property --eq City=Irvine --top 5" }
    assert_allowed "Bash", { "command" => "mls details OC26210043" }
    assert_allowed "Bash", { "command" => "open ~/.cache/mls/details/OC1.html" }
    assert_allowed "Bash", { "command" => "ls ~/.cache/mls" }
    assert_denied "Bash", { "command" => "open ~/.cache/mls/details/OC1.html; cat ~/.cache/mls/details/OC1.html" }, /browser/
  end

  def test_ignores_other_tools_and_bad_input
    assert_allowed "WebFetch", { "url" => "https://example.com" }
    out, status = Open3.capture2({ "HOME" => @home }, File.join(APP_ROOT, "hooks", "guard"), stdin_data: "not json")
    assert status.success?
    assert_empty out
  end
end
