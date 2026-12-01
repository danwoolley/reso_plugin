# `reso-plugin doctor`: check that everything reso_cli needs is in place, and say how to fix
# whatever isn't.
#
# Uses only Ruby's standard library, so it runs before reso_cli's gems are installed (the
# bin/reso-plugin wrapper runs this file with plain `ruby`). The wrapper itself reports a missing or
# too-old Ruby, since this file can't run then.
#
# It reads the MLS config only to count connections and check the file's permissions. It never
# prints anything from the file except MLS names.

require "json"
require "open3"
require "rbconfig"
require "yaml"
require_relative "environment"

module ResoCli
  module Doctor
    MIN_RUBY = "3.3"
    SETUP_HINT = "Run /reso-plugin:setup in Claude Code (or reso-plugin add) to add one."

    # status is :ok, :warn (works, but worth knowing) or :fail (reso_cli won't work until fixed)
    Check = Struct.new(:status, :title, :detail, :fix) do
      def fail? = status == :fail
    end

    module_function

    # Print every check and return the exit status: 1 if anything failed, else 0
    def run(args, out: $stdout)
      offline = args.include?("--offline")
      out.puts "reso-plugin doctor", ""
      results = checks(offline: offline) { |check| print_check(check, out) }

      failures = results.count(&:fail?)
      warnings = results.count { |c| c.status == :warn }
      out.puts
      if failures.zero?
        out.puts warnings.zero? ? "Everything looks good." : "The MLS plugin is ready. #{plural(warnings, 'note')} above."
      else
        out.puts "#{plural(failures, 'problem')} to fix (marked ✗). Fix them, then run reso-plugin doctor again."
      end
      out.puts "Skipped the MLS connection tests (--offline)." if offline
      failures.zero? ? 0 : 1
    end

    # Run every check in order, yielding each as it finishes (connection tests can be slow)
    def checks(offline: false)
      results = []
      add = lambda do |check|
        results << check
        yield check if block_given?
      end

      add.(ruby_check)
      bundle = ResoCli.which("bundle")
      add.(bundler_check(bundle))
      gems = gems_check(bundle)
      add.(gems)
      config, names = config_check
      add.(config)
      permissions_check&.then { |c| add.(c) }
      add.(cache_check)
      add.(chrome_check)

      if !offline && names&.any? && !gems.fail?
        connection_checks(bundle).each { |c| add.(c) }
      end
      results
    end

    def ruby_check
      version = RUBY_VERSION
      if Gem::Version.new(version) >= Gem::Version.new(MIN_RUBY)
        Check.new(:ok, "Ruby #{version}", RbConfig.ruby)
      else
        Check.new(:fail, "Ruby #{version}", "the MLS plugin needs Ruby #{MIN_RUBY} or newer",
                  ["macOS: brew install ruby   (Homebrew: https://brew.sh)",
                   "Debian 13+ or Ubuntu 24.10+: sudo apt install ruby-full",
                   "Older Linux releases: a version manager such as rbenv or mise"])
      end
    end

    def bundler_check(bundle)
      return Check.new(:fail, "Bundler", "not installed", ["gem install bundler"]) unless bundle

      version, = Open3.capture2e(bundle, "--version")
      Check.new(:ok, "Bundler", version.strip.sub(/\ABundler version /i, ""))
    rescue SystemCallError
      Check.new(:fail, "Bundler", "found at #{bundle} but it won't run", ["gem install bundler"])
    end

    def gems_check(bundle)
      return Check.new(:fail, "Ruby gems", "can't check without Bundler", ["Install Bundler first (see above)"]) unless bundle

      _, status = Open3.capture2e(bundle, "check", chdir: APP_ROOT)
      if status.success?
        Check.new(:ok, "Ruby gems", "installed")
      else
        Check.new(:fail, "Ruby gems", "not installed (or out of date)", ["reso-plugin setup"])
      end
    rescue SystemCallError
      Check.new(:fail, "Ruby gems", "couldn't run Bundler", ["gem install bundler", "reso-plugin setup"])
    end

    # Returns [check, MLS names (nil if the file can't be read)]
    def config_check
      path = ResoCli.resolve_config_path
      unless File.exist?(path)
        if (from = ResoCli.reso_cli_config)
          return [Check.new(:warn, "MLS connections", "none yet, but reso_cli has some at #{from}",
                            ["reso-plugin list   (copies them to #{File.dirname(path)})"]), nil]
        end
        return [Check.new(:warn, "MLS connections", "none yet", [SETUP_HINT]), []]
      end

      data = begin
        YAML.load_file(path) || {}
      rescue Psych::SyntaxError => e
        # Only the line number: the message could otherwise quote the file, which holds credentials
        return [Check.new(:fail, "MLS connections", "#{path} isn't valid YAML (line #{e.line})",
                          ["If you edited it by hand, undo that edit. Otherwise delete it and re-add your MLSs with /reso-plugin:setup."]), nil]
      rescue SystemCallError => e
        return [Check.new(:fail, "MLS connections", "can't read #{path} (#{e.class.name.split('::').last})",
                          ["Make sure your user account owns it: ls -l #{path}"]), nil]
      end

      entries = data.is_a?(Hash) ? (data["mls"] || {}) : nil
      unless entries.is_a?(Hash)
        return [Check.new(:fail, "MLS connections", "#{path} isn't in the format the MLS plugin expects",
                          ["Delete it and re-add your MLSs with /reso-plugin:setup."]), nil]
      end

      names = entries.keys.map(&:to_s)
      return [Check.new(:warn, "MLS connections", "none yet", [SETUP_HINT]), names] if names.empty?

      active = data["active"].to_s
      summary = "#{plural(names.size, 'MLS', 'MLSs')}: #{names.join(', ')}"
      unless names.include?(active)
        what = active.empty? ? "none is active" : "the active one, '#{active}', isn't defined"
        return [Check.new(:fail, "MLS connections", "#{summary} (#{what})", ["reso-plugin use \"#{names.first}\""]), names]
      end
      [Check.new(:ok, "MLS connections", "#{summary} (active: #{active})"), names]
    end

    # The config file and its folder should be private to this user; nil if there's no file
    def permissions_check
      path = ResoCli.resolve_config_path
      return nil unless File.exist?(path)

      dir = File.dirname(path)
      fixes = []
      fixes << "chmod 600 #{path}" if (File.stat(path).mode & 0o077).nonzero?
      fixes << "chmod 700 #{dir}" if (File.stat(dir).mode & 0o077).nonzero?
      if fixes.empty?
        Check.new(:ok, "Config file", "#{path} (private to you)")
      else
        Check.new(:warn, "Config file", "#{path} holds credentials but other users on this computer can read it", fixes)
      end
    rescue SystemCallError
      nil
    end

    # Photos, details pages and reports are saved under the cache folder
    def cache_check
      dir = CACHE_DIR
      existing = dir
      existing = File.dirname(existing) until File.exist?(existing) || File.dirname(existing) == existing
      if File.directory?(existing) && File.writable?(existing)
        Check.new(:ok, "Cache folder", dir)
      else
        Check.new(:fail, "Cache folder", "can't write to #{existing}",
                  ["Make sure your user account owns #{existing}, or set RESO_PLUGIN_CACHE_DIR to another folder"])
      end
    end

    def chrome_check
      chrome = ResoCli.chrome_path
      return Check.new(:ok, "Google Chrome", "#{chrome} (for PDF copies of reports)") if chrome

      Check.new(:warn, "Google Chrome", "not found; only needed for PDF copies of reports",
                ["Install it from https://www.google.com/chrome/ (or set RESO_CLI_CHROME to a Chrome-family browser)"])
    end

    # One live, authenticated request per MLS, using `reso-plugin test --all`
    def connection_checks(bundle)
      cmd = [bundle, "exec", RbConfig.ruby, File.join(APP_ROOT, "libexec", "reso_cli"), "test", "--all"]
      out, err, = Open3.capture3({ "RESO_CLI_DEBUG" => "off" }, *cmd, chdir: APP_ROOT)
      results = JSON.parse(out)
      raise JSON::ParserError, "not a list" unless results.is_a?(Array)

      results.map do |r|
        title = "Connection: #{r['name']}"
        if r["ok"]
          expiry = r["token_expires_in"] ? " (token expires in #{r['token_expires_in']})" : ""
          Check.new(:ok, title, "connected#{expiry}")
        else
          Check.new(:fail, title, r["error"].to_s,
                    ["If the token expired or the credentials were rejected, replace them with /reso-plugin:setup",
                     "To check again: reso-plugin test --all"])
        end
      end
    rescue JSON::ParserError, SystemCallError
      last = err.to_s.lines.map(&:strip).reject(&:empty?).last
      [Check.new(:fail, "MLS connection tests", "couldn't run#{last ? ": #{last}" : ''}", ["reso-plugin test --all"])]
    end

    def print_check(check, out)
      mark = { ok: "✓", warn: "!", fail: "✗" }.fetch(check.status)
      out.puts "  #{mark} #{check.title}#{check.detail.to_s.empty? ? '' : ": #{check.detail}"}"
      Array(check.fix).each { |line| out.puts "      → #{line}" }
    end

    def plural(n, word, plural_word = "#{word}s")
      "#{n} #{n == 1 ? word : plural_word}"
    end
  end
end

exit ResoCli::Doctor.run(ARGV) if $PROGRAM_NAME == __FILE__
