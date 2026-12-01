# PreToolUse hook: keep Claude away from two kinds of files reso_cli keeps on this computer.
#
# 1. The MLS config folders, which hold credentials and saved access tokens: the plugin's own
#    (~/.config/reso_plugin) and reso_cli's (~/.config/reso_cli), which the plugin copies on first
#    use. Claude must only manage connections through the CLI, which never prints secrets.
# 2. The pages built for the user's browser (details, photos, comps, compare and mls-reports
#    under ~/.cache/reso_plugin, and under reso_cli's ~/.cache/mls). They hold listing remarks
#    and photo links, which MLS licenses keep out of the AI conversation.
#
# reso_cli's project settings denied these with permission rules; a plugin can't ship those, so
# this hook does the same job. It reads the tool call as JSON on stdin and prints a "deny"
# decision for a call that would read them. Anything else passes through untouched.
#
# Written for any Ruby (including the 2.6 that macOS ships), with only the standard library,
# because it runs before reso_cli's own Ruby and gems may be in place.

require "json"

module ResoGuard
  PAGE_DIRS = %w[details photos comps compare mls-reports charts].freeze

  module_function

  def env_value(*names)
    names.map { |n| ENV[n].to_s }.find { |v| !v.empty? }
  end

  # The plugin's config folder, and reso_cli's
  def config_dirs
    base = env_value("XDG_CONFIG_HOME") || "~/.config"
    override = env_value("RESO_PLUGIN_CONFIG", "RESO_CLI_CONFIG")
    plugin = override ? File.dirname(File.expand_path(override)) : File.expand_path(File.join(base, "reso_plugin"))
    reso_cli = File.expand_path(env_value("RESO_PLUGIN_IMPORT_FROM") || File.join(base, "reso_cli"))
    [plugin, reso_cli].uniq
  end

  # The plugin's cache folder, and reso_cli's
  def cache_dirs
    base = env_value("XDG_CACHE_HOME") || "~/.cache"
    plugin = File.expand_path(env_value("RESO_PLUGIN_CACHE_DIR", "RESO_CLI_CACHE_DIR") || File.join(base, "reso_plugin"))
    [plugin, File.expand_path(File.join(base, "mls"))].uniq
  end

  # [folder, why] for each protected folder
  def protected_dirs
    config_dirs.map { |d| [d, :config] } +
      cache_dirs.flat_map { |c| PAGE_DIRS.map { |d| [File.join(c, d), :pages] } }
  end

  # The ways a shell command might spell a folder
  def spellings(dir)
    home = File.expand_path("~")
    [dir, dir.sub(home, "~"), dir.sub(home, "$HOME"), dir.sub(home, "${HOME}")].uniq
  end

  # The real absolute path, following symlinks as far as the path exists
  def resolve(path, cwd)
    full = File.expand_path(path, cwd)
    existing = full
    rest = []
    until File.exist?(existing) || File.dirname(existing) == existing
      rest.unshift(File.basename(existing))
      existing = File.dirname(existing)
    end
    base = begin
      File.realpath(existing)
    rescue SystemCallError
      existing
    end
    rest.empty? ? base : File.join(base, *rest)
  end

  def real_dir(dir)
    resolve(dir, "/")
  end

  def inside?(path, dir)
    [dir, real_dir(dir)].uniq.any? { |d| path == d || path.start_with?(d.end_with?("/") ? d : "#{d}/") }
  end

  def reason(kind)
    if kind == :config
      "This file holds the user's saved MLS credentials. Don't read or change it: manage MLS " \
        "connections only with the reso-plugin CLI commands (reso-plugin list, reso-plugin add, reso-plugin use, reso-plugin remove), " \
        "which never print secrets."
    else
      "This page was built for the user's browser and holds listing content (remarks, photo links) or listing data " \
        "that stays out of the AI conversation. Don't read it: report the path and counts the command printed, " \
        "and let the user open it."
    end
  end

  # The protected folder kind a file-tool call touches, or nil
  def check_paths(tool, input, cwd)
    paths = case tool
            when "Read", "Edit", "MultiEdit", "Write" then [input["file_path"]]
            when "NotebookEdit" then [input["notebook_path"]]
            when "Grep" then [input["path"] || cwd]
            when "Glob" then [input["path"] || cwd, pattern_root(input["pattern"])]
            else []
            end
    # Writing a page isn't a leak, and reso_cli writes them itself; only reading matters there
    reading = %w[Read Grep Glob].include?(tool)
    paths.compact.each do |p|
      full = resolve(p.to_s, cwd)
      protected_dirs.each do |dir, kind|
        next if kind == :pages && !reading
        # A search rooted above a protected folder would reach into it too
        return kind if inside?(full, dir) || (%w[Grep Glob].include?(tool) && inside?(dir, full) && recursive_reach?(input))
      end
    end
    nil
  end

  # Glob patterns like "~/.cache/mls/details/*.html" carry their own folder
  def pattern_root(pattern)
    return nil if pattern.to_s.empty?

    fixed = pattern.to_s.split("/").take_while { |seg| seg !~ /[*?\[{]/ }.join("/")
    fixed.empty? ? nil : fixed
  end

  # A search from a parent folder reaches the protected one only if it names it (Claude's Grep
  # and Glob skip hidden folders such as ~/.config and ~/.cache unless asked)
  def recursive_reach?(input)
    text = [input["pattern"], input["glob"]].compact.join(" ")
    text.include?("reso_cli") || text.include?("reso_plugin") || text.include?(".config") || text.include?(".cache") ||
      PAGE_DIRS.any? { |d| text.include?(d) }
  end

  # The protected folder kind a shell command names, or nil
  def check_command(command)
    cmd = command.to_s
    # Opening a page in the user's own browser shares nothing with Claude
    return nil if cmd =~ /\A\s*(open|xdg-open)\s/ && cmd !~ /[;&|`$<>]/

    config_patterns = config_dirs.flat_map { |d| spellings(d) } +
                      %w[.config/reso_cli .config/reso_plugin reso_cli/mls.yml reso_plugin/mls.yml]
    return :config if config_patterns.any? { |p| cmd.include?(p) }

    page_patterns = cache_dirs.product(PAGE_DIRS).flat_map { |c, d| spellings(File.join(c, d)) } +
                    PAGE_DIRS.flat_map { |d| [".cache/mls/#{d}", ".cache/reso_plugin/#{d}"] }
    return :pages if page_patterns.any? { |p| cmd.include?(p) }

    nil
  end

  def decide(event)
    tool = event["tool_name"].to_s
    input = event["tool_input"] || {}
    cwd = event["cwd"].to_s.empty? ? Dir.pwd : event["cwd"].to_s
    kind = tool == "Bash" ? check_command(input["command"]) : check_paths(tool, input, cwd)
    return nil unless kind

    {
      "hookSpecificOutput" => {
        "hookEventName" => "PreToolUse",
        "permissionDecision" => "deny",
        "permissionDecisionReason" => reason(kind)
      }
    }
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    event = JSON.parse($stdin.read)
    decision = ResoGuard.decide(event)
    puts JSON.generate(decision) if decision
  rescue JSON::ParserError
    nil # not a tool call we understand; let the normal permission flow decide
  end
  exit 0
end
