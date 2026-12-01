# Where the plugin keeps things on this computer, and the tools it looks for.
# Uses only Ruby's standard library, so `reso-plugin doctor` can load it before reso_cli's gems
# are installed.

# reso_cli's files, MLS data and output are UTF-8. Ruby otherwise takes the encoding for
# files it reads and output it captures from the shell's locale, which is plain ASCII under
# LANG=C / POSIX (common in containers, cron and CI), and then fails on the first non-ASCII
# character (✓, an accented name, a curly quote in a listing's remarks).
Encoding.default_external = Encoding::UTF_8

require "fileutils"
require "yaml"

module ResoCli
  APP_ROOT  = File.expand_path("../..", __dir__)

  # The first set value among these environment variables, or nil
  def self.env_value(*names)
    names.map { |n| ENV[n].to_s }.find { |v| !v.empty? }
  end

  def self.config_base
    env_value("XDG_CONFIG_HOME") || "~/.config"
  end

  # reso_cli, the command-line version this plugin grew out of, keeps its MLS connections here.
  # On first use the plugin copies them (see copy_reso_cli_config). RESO_PLUGIN_IMPORT_FROM
  # overrides it; the test suite uses that to stay isolated.
  RESO_CLI_CONFIG_DIR = File.expand_path(env_value("RESO_PLUGIN_IMPORT_FROM") || File.join(config_base, "reso_cli"))

  # Metadata cache, and the pages built for the browser:
  #   $RESO_PLUGIN_CACHE_DIR, or $XDG_CACHE_HOME/reso_plugin, or ~/.cache/reso_plugin
  # (RESO_CLI_CACHE_DIR is honored too; the test suite uses it)
  CACHE_DIR = File.expand_path(env_value("RESO_PLUGIN_CACHE_DIR", "RESO_CLI_CACHE_DIR") ||
                               File.join(env_value("XDG_CACHE_HOME") || "~/.cache", "reso_plugin"))

  # Resolve a path the user typed relative to the folder they ran reso-plugin from
  # (set by the bin/reso-plugin wrapper).
  def self.user_path(path)
    File.expand_path(path, ENV["RESO_CLI_PWD"].to_s.empty? ? Dir.pwd : ENV["RESO_CLI_PWD"])
  end

  # The MLS config file:
  #   $RESO_PLUGIN_CONFIG, or $XDG_CONFIG_HOME/reso_plugin/mls.yml, or ~/.config/reso_plugin/mls.yml
  # (RESO_CLI_CONFIG is honored too; the test suite uses it)
  def self.resolve_config_path
    override = env_value("RESO_PLUGIN_CONFIG", "RESO_CLI_CONFIG")
    return user_path(override) if override

    File.expand_path(File.join(config_base, "reso_plugin", "mls.yml"))
  end

  # reso_cli's config file, if it has one to import
  def self.reso_cli_config
    path = File.join(RESO_CLI_CONFIG_DIR, "mls.yml")
    File.file?(path) ? path : nil
  end

  # On first use (no config yet), copy reso_cli's MLS connections, its saved sign-ins (tokens/)
  # and its settings, keeping them private to this user. After that the two are independent.
  # Returns the folder copied from, or nil if there was nothing to do.
  def self.copy_reso_cli_config(config_path)
    source = reso_cli_config
    return nil if source.nil? || File.exist?(config_path)

    dir = File.dirname(config_path)
    FileUtils.mkdir_p(dir, mode: 0o700)
    copy_private(source, config_path)

    settings = File.join(RESO_CLI_CONFIG_DIR, "settings.yml")
    if File.file?(settings)
      data = (YAML.safe_load(File.read(settings)) rescue nil)
      if data.is_a?(Hash)
        # Debug mode and the Drive folder carry over. The feedback offer doesn't: it's for this
        # plugin's own repo, so it should be offered once here too.
        data.delete("feedback")
        File.write(File.join(dir, "settings.yml"), YAML.dump(data)) unless data.empty?
      end
    end

    tokens = File.join(RESO_CLI_CONFIG_DIR, "tokens")
    if File.directory?(tokens)
      FileUtils.mkdir_p(File.join(dir, "tokens"), mode: 0o700)
      Dir.glob(File.join(tokens, "*")).select { |f| File.file?(f) }.each do |f|
        copy_private(f, File.join(dir, "tokens", File.basename(f)))
      end
    end
    RESO_CLI_CONFIG_DIR
  end

  # Copy a file that holds credentials, readable only by this user
  def self.copy_private(from, to)
    File.open(to, File::WRONLY | File::CREAT | File::TRUNC, 0o600) { |f| f.write(File.binread(from)) }
    File.chmod(0o600, to)
  end

  # A Chrome-family browser that can print to PDF headlessly ($RESO_CLI_CHROME overrides)
  def self.chrome_path
    override = ENV["RESO_CLI_CHROME"].to_s
    return(File.executable?(override) ? override : nil) unless override.empty?

    mac = ["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
           "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
           "/Applications/Chromium.app/Contents/MacOS/Chromium"]
    found = mac.find { |p| File.executable?(p) }
    return found if found

    %w[google-chrome google-chrome-stable chromium chromium-browser microsoft-edge].each do |cmd|
      path = which(cmd)
      return path if path
    end
    nil
  end

  # Full path of a command on $PATH, or nil
  def self.which(cmd)
    ENV["PATH"].to_s.split(File::PATH_SEPARATOR).each do |dir|
      path = File.join(dir, cmd)
      return path if File.file?(path) && File.executable?(path)
    end
    nil
  end
end
