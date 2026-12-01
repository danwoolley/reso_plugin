require "test_helper"

# MLS connection management: add / use / remove / mls, storage, and migration.
class ConfigTest < Minitest::Test
  include CliHelper

  def test_no_config_yet
    result = cli("mls")
    assert result.success?
    assert_equal [], result.json
    assert_match(/No MLSs configured yet/, result.stderr)
    refute File.exist?(@config_path), "listing MLSs must not create a config file"
  end

  def test_commands_needing_an_mls_explain_what_to_do
    result = cli("search", "Property", "--top", "1")
    refute result.success?
    assert_match(%r{Run /reso-plugin:setup}, result.stderr)
  end

  def test_add_bearer_token
    result = add_bearer("Test MLS", endpoint: "https://api.example.com/odata/")
    out = result.json
    assert_equal "Test MLS", out["added"]
    assert_equal "https://api.example.com/odata", out["endpoint"], "trailing slash is stripped"
    assert_equal "bearer", out["auth"]
    assert out["active"]

    entry = config_data["mls"]["Test MLS"]
    assert_equal({ "access_token" => "secret-token-xyz", "token_type" => "Bearer" }, entry["authentication"])
    assert_equal "Test MLS", config_data["active"]
  end

  def test_add_oauth_defaults_to_no_scope
    result = cli("add", "OAuth MLS", "--endpoint", "https://api.example.com/odata/$metadata",
                 "--token-url", "https://auth.example.com/token", "--client-id", "id1", "--client-secret", "s3cret")
    assert result.success?, result.stderr
    assert_equal "https://api.example.com/odata", result.json["endpoint"], "$metadata suffix is stripped"

    auth = config_data["mls"]["OAuth MLS"]["authentication"]
    assert_equal "https://auth.example.com/token", auth["endpoint"]
    assert_equal "id1", auth["client_id"]
    assert_equal "s3cret", auth["client_secret"]
    assert_equal "", auth["scope"]
  end

  def test_add_oauth_with_scope
    cli("add", "Scoped", "--endpoint", "https://api.example.com/odata", "--token-url", "https://auth.example.com/token",
        "--client-id", "id1", "--client-secret", "s3cret", "--scope", "ODataApi")
    assert_equal "ODataApi", config_data["mls"]["Scoped"]["authentication"]["scope"]
  end

  def test_add_rejects_incomplete_or_invalid_input
    no_creds = cli("add", "X", "--endpoint", "https://api.example.com/odata")
    refute no_creds.success?
    assert_match(/Give credentials/, no_creds.stderr)

    partial = cli("add", "X", "--endpoint", "https://api.example.com/odata", "--token-url", "https://t", "--client-id", "a")
    refute partial.success?
    assert_match(/--client-secret/, partial.stderr)

    bad_url = cli("add", "X", "--endpoint", "api.example.com/odata", "--token", "t")
    refute bad_url.success?
    assert_match(/http/, bad_url.stderr)

    refute File.exist?(@config_path), "failed adds must not write a config"
  end

  def test_duplicate_name_needs_replace
    add_bearer("Dup")
    dup = cli("add", "dup", "--endpoint", "https://other.example.com/odata", "--token", "t2")
    refute dup.success?
    assert_match(/already exists/, dup.stderr)

    replaced = cli("add", "dup", "--endpoint", "https://other.example.com/odata", "--token", "t2", "--replace")
    assert replaced.success?, replaced.stderr
    assert replaced.json["replaced"]
    assert_equal ["dup"], config_data["mls"].keys
    assert_equal "https://other.example.com/odata", config_data["mls"]["dup"]["endpoint"]
  end

  def test_no_activate
    add_bearer("First")
    cli("add", "Second", "--endpoint", "https://api.example.com/odata", "--token", "t", "--no-activate")
    assert_equal "First", config_data["active"]
  end

  def test_mls_lists_without_secrets
    add_bearer("Bearer MLS", token: "super-secret-token")
    cli("add", "OAuth MLS", "--endpoint", "https://api.example.com/odata", "--token-url", "https://auth.example.com/token",
        "--client-id", "id1", "--client-secret", "super-secret-client")

    result = cli("mls")
    assert result.success?
    refute_match(/super-secret/, result.stdout + result.stderr)
    list = result.json
    assert_equal ["Bearer MLS", "OAuth MLS"], list.map { |m| m["name"] }
    assert_equal %w[bearer oauth2], list.map { |m| m["auth"] }
    assert_equal [false, true], list.map { |m| m["active"] }
  end

  def test_use_is_case_insensitive
    add_bearer("CRMLS")
    add_bearer("Other")
    result = cli("use", "crmls")
    assert result.success?, result.stderr
    assert_equal "CRMLS", result.json["active"]
    assert_equal "CRMLS", config_data["active"]

    missing = cli("use", "nope")
    refute missing.success?
    assert_match(/No MLS named 'nope'/, missing.stderr)
  end

  def test_remove_active_mls_picks_another
    add_bearer("A")
    add_bearer("B")
    result = cli("remove", "b")
    assert result.success?, result.stderr
    assert_equal "A", result.json["active"]
    assert_equal ["A"], config_data["mls"].keys

    cli("remove", "A")
    assert_equal({}, config_data["mls"])
    refute config_data.key?("active")
  end

  def test_config_file_is_private
    add_bearer("Private")
    assert_equal 0o600, File.stat(@config_path).mode & 0o777
    assert_equal 0o700, File.stat(File.dirname(@config_path)).mode & 0o777
    assert_match(/Contains credentials/, File.read(@config_path))
  end

  # reso_cli's config folder, as reso_cli leaves it
  def write_reso_cli_config(settings: { "debug" => true, "drive_folder" => "/drive", "feedback" => "off" })
    dir = File.join(@tmpdir, "reso_cli-config")
    FileUtils.mkdir_p(File.join(dir, "tokens"))
    File.write(File.join(dir, "mls.yml"), { "active" => "Two", "mls" => {
      "One" => { "endpoint" => "https://one.example.com/odata", "authentication" => { "access_token" => "t1", "token_type" => "Bearer" } },
      "Two" => { "endpoint" => "https://two.example.com/odata", "filters" => ["City eq 'Irvine'"],
                 "authentication" => { "endpoint" => "https://auth.example.com/token", "client_id" => "id", "client_secret" => "s3cret" } }
    } }.to_yaml)
    File.write(File.join(dir, "settings.yml"), settings.to_yaml) if settings
    File.write(File.join(dir, "tokens", "abc123.json"), '{"access_token":"cached"}')
    dir
  end

  def snapshot(dir) = Dir.glob(File.join(dir, "**", "*")).to_h { |f| [f, File.file?(f) ? File.read(f) : nil] }

  def test_first_use_copies_reso_clis_connections
    source = write_reso_cli_config
    before = snapshot(source)

    result = cli("list")
    assert result.success?, result.stderr
    assert_match(/Copied your MLS connections from reso_cli \(#{Regexp.escape(source)}\)/, result.stderr)
    assert_match(/keeps its own copy from now on/, result.stderr)
    assert_equal %w[One Two], result.json.map { |m| m["name"] }
    assert_equal "Two", config_data["active"]
    assert_equal ["City eq 'Irvine'"], config_data["mls"]["Two"]["filters"]

    dir = File.dirname(@config_path)
    assert_equal 0o700, File.stat(dir).mode & 0o777
    assert_equal 0o600, File.stat(@config_path).mode & 0o777
    token = File.join(dir, "tokens", "abc123.json")
    assert_equal '{"access_token":"cached"}', File.read(token), "saved sign-ins come along, so nobody signs in again"
    assert_equal 0o600, File.stat(token).mode & 0o777
    refute_includes result.stdout + result.stderr, "s3cret"

    settings = YAML.load_file(File.join(dir, "settings.yml"))
    assert_equal({ "debug" => true, "drive_folder" => "/drive" }, settings, "the feedback offer is the plugin's own")
    assert_equal before, snapshot(source), "reso_cli's files are left exactly as they were"
  end

  def test_copies_only_once_then_the_two_are_independent
    source = write_reso_cli_config(settings: nil)
    assert cli("list").success?
    assert cli("use", "One").success?
    assert_equal "Two", YAML.load_file(File.join(source, "mls.yml"))["active"], "reso_cli isn't changed"

    File.write(File.join(source, "mls.yml"), { "active" => "New", "mls" => { "New" => { "endpoint" => "https://new.example.com/odata" } } }.to_yaml)
    result = cli("list")
    refute_match(/Copied/, result.stderr)
    assert_equal %w[One Two], result.json.map { |m| m["name"] }
    refute File.exist?(File.join(File.dirname(@config_path), "settings.yml"))
  end

  def test_existing_config_is_never_overwritten_by_the_copy
    add_bearer("Current")
    write_reso_cli_config
    result = cli("list")
    assert_equal ["Current"], result.json.map { |m| m["name"] }
    refute_match(/Copied/, result.stderr)
  end

  def test_nothing_to_copy_without_reso_cli
    result = cli("list")
    assert result.success?
    refute_match(/Copied/, result.stderr)
    refute File.exist?(@config_path)
  end

  # The config format is the documented one, which reso_cli uses too: the example file, with
  # standing filters, works as it is
  def test_reads_a_config_in_the_documented_format
    FileUtils.mkdir_p(File.dirname(@config_path))
    data = YAML.load_file(File.join(APP_ROOT, "config", "mls.yml.example"))
    data["mls"]["Example Bearer MLS"]["filters"] = ["OriginatingSystemName eq 'CRMLS'"]
    File.write(@config_path, YAML.dump(data))

    result = cli("list")
    assert result.success?, result.stderr
    listed = result.json.to_h { |m| [m["name"], m] }
    assert_equal ["Example Bearer MLS", "Example OAuth MLS"], listed.keys.sort
    assert listed["Example OAuth MLS"]["active"]
    assert_equal ["OriginatingSystemName eq 'CRMLS'"], listed["Example Bearer MLS"]["filters"]
    refute_includes result.stdout, "YOUR_CLIENT_SECRET"
    refute_includes result.stdout, "YOUR_BEARER_TOKEN"
    assert_equal cli("mls").json, result.json, "reso-plugin list and reso-plugin mls are the same command"

    assert cli("use", "Example Bearer MLS").success?
    assert_equal "Example Bearer MLS", YAML.load_file(@config_path)["active"]
  end

  # With nothing overridden, everything goes under the plugin's own names in the home folder,
  # and reso_cli's connections are found in theirs
  def test_default_locations
    home = File.join(@tmpdir, "home")
    FileUtils.mkdir_p(File.join(home, ".config", "reso_cli"))
    File.write(File.join(home, ".config", "reso_cli", "mls.yml"),
               { "active" => "Old", "mls" => { "Old" => { "endpoint" => "https://old.example.com/odata" } } }.to_yaml)
    env = { "HOME" => home, "RESO_CLI_CONFIG" => nil, "RESO_CLI_CACHE_DIR" => nil, "RESO_PLUGIN_IMPORT_FROM" => nil,
            "XDG_CONFIG_HOME" => nil, "XDG_CACHE_HOME" => nil }

    result = cli("list", env: env)
    assert result.success?, result.stderr
    assert_includes result.stderr, "Copied your MLS connections from reso_cli (#{File.join(home, '.config', 'reso_cli')}) to #{File.join(home, '.config', 'reso_plugin')}."
    assert File.exist?(File.join(home, ".config", "reso_plugin", "mls.yml"))

    result = cli("refresh", "--all", env: env)
    assert result.success?, result.stderr
    assert_equal File.join(home, ".cache", "reso_plugin"), result.json["cache_dir"]

    custom = File.join(@tmpdir, "custom", "my.yml")
    result = cli("add", "X", "--endpoint", "https://x.example.com/odata", "--token", "t",
                 env: env.merge("RESO_PLUGIN_CONFIG" => custom, "RESO_CLI_CONFIG" => File.join(@tmpdir, "ignored.yml")))
    assert result.success?, result.stderr
    assert File.exist?(custom), "RESO_PLUGIN_CONFIG wins"
  end
end
