require "test_helper"

# How reso-plugin starts: commands that don't talk to an MLS don't load the RESO client, and
# Bootsnap's cache goes in the data folder when it can and is skipped quietly when it can't.
class StartupTest < Minitest::Test
  include CliHelper

  # Runs a command in a fresh Ruby and prints which of reso_cli's optional parts it loaded
  def loaded_after(*args)
    script = <<~RUBY
      require "reso_cli"
      begin
        ResoCli.run(ARGV)
      rescue SystemExit
        nil
      end
      features = $LOADED_FEATURES.map { |f| File.basename(f, ".rb") }
      puts "loaded: " + JSON.generate(%w[reso_transport faraday csv optparse chart_page detail_page].select { |name| features.include?(name) })
    RUBY
    env = { "RESO_CLI_CONFIG" => @config_path, "RESO_PLUGIN_IMPORT_FROM" => File.join(@tmpdir, "none"),
            "RESO_CLI_CACHE_DIR" => File.join(@tmpdir, "cache"), "RESO_CLI_NO_OPEN" => "1" }
    out, err, status = Open3.capture3(env, RbConfig.ruby, "-I", File.join(APP_ROOT, "lib"), "-e", script, "--", *args)
    assert status.success?, err
    JSON.parse(out.lines.last.delete_prefix("loaded: "))
  end

  def test_help_and_list_load_none_of_the_optional_parts
    assert_equal [], loaded_after("help")
    assert_equal [], loaded_after("list")
  end

  def test_the_reso_client_loads_when_a_command_uses_it
    script = 'require "reso_cli"; print ResoTransport::Property.ancestors.include?(ResoCli::TransportFixes::CollectionValues)'
    out, err, status = Open3.capture3(RbConfig.ruby, "-I", File.join(APP_ROOT, "lib"), "-e", script)
    assert status.success?, err
    assert_equal "true", out, "reso_cli's fixes to reso_transport should load with it"
  end

  def test_bootsnap_caches_in_the_data_folder
    skip "Bootsnap isn't installed" unless Gem::Specification.find_all_by_name("bootsnap").any?
    data = File.join(@tmpdir, "data")
    result = cli("help", env: { "RESO_PLUGIN_DATA" => data })
    assert result.success?, result.stderr
    assert Dir.exist?(File.join(data, "bootsnap", "compile-cache-iseq")), "expected Bootsnap's cache in the data folder"
    refute Dir.exist?(File.join(data, "bootsnap", "compile-cache-yaml")), "the YAML cache would copy credentials"
  end

  def test_runs_without_bootsnap_when_its_cache_cannot_be_written
    not_a_folder = File.join(@tmpdir, "data")
    File.write(not_a_folder, "")
    result = cli("help", env: { "RESO_PLUGIN_DATA" => not_a_folder })
    assert result.success?, result.stderr
    # Bundler can print its own warnings on some Rubies (4.0 with Bundler 2.6), so look only for ours
    refute_match(/bootsnap|error/i, result.stderr)
    assert_match(/Usage: reso-plugin COMMAND/, result.stdout)
  end
end
