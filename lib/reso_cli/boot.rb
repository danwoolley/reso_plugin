# Bootsnap: caches each Ruby file's compiled code and where every required file lives, so later
# runs of reso-plugin start faster. libexec/reso_cli loads this before anything else.
#
# The cache goes in the plugin's data folder ($RESO_PLUGIN_DATA, set by bin/reso-plugin), which
# survives plugin updates; the plugin folder itself is replaced on every update. Without a data
# folder we can write to, or if Bootsnap can't be loaded or set up, reso-plugin just starts
# without it. RESO_PLUGIN_NO_BOOTSNAP=1 turns it off.
#
# Only Ruby code is cached, never YAML or JSON: the MLS config and token files hold credentials,
# and Bootsnap's YAML cache would keep a copy of them.
module ResoCli
  def self.start_bootsnap
    data = ENV["RESO_PLUGIN_DATA"].to_s
    return false if data.empty? || !ENV["RESO_PLUGIN_NO_BOOTSNAP"].to_s.empty?

    require "fileutils"
    FileUtils.mkdir_p(data)
    return false unless File.writable?(data)

    require "bootsnap"
    Bootsnap.setup(
      cache_dir: data, # Bootsnap adds /bootsnap
      app_root: File.expand_path("../..", __dir__),
      load_path_cache: true,
      compile_cache_iseq: true,
      compile_cache_yaml: false
    )
    true
  rescue LoadError, StandardError
    false
  end
end

ResoCli.start_bootsnap
