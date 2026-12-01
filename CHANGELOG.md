# Changelog

What's new in each version of the MLS plugin. `/mls:update` shows the sections newer than the
version you had. Each release bumps `version` in `.claude-plugin/plugin.json`, which is how
Claude Code notices an update.

## 1.1.0

* The plugin now keeps its own MLS connections in `~/.config/reso_plugin`, and its own cache in
  `~/.cache/reso_plugin`, instead of sharing reso_cli's. reso_cli is being phased out.
* If you used reso_cli, the first `mls` command copies your connections over: every MLS, its
  standing filters, saved sign-ins, and settings such as debug mode and your Drive folder. After
  that the two are separate, and reso_cli's files are never changed.
* `RESO_PLUGIN_CONFIG` and `RESO_PLUGIN_CACHE_DIR` choose other locations.

## 1.0.0

* First release: everything reso_cli does, as a Claude Code plugin that works in any folder.
  Ask about listings in plain English; open photo slideshows and portal-style details pages;
  get comps with a value range; compare two feeds listing by listing or as a report; save
  results to CSV or JSON; standing filters, debug mode and Google Drive report copies.
* Slash commands: `/mls:setup`, `/mls:use`, `/mls:search`, `/mls:debug` and `/mls:update`.
* The command Claude runs is `mls` (`mls list` lists your MLSs).
* Shared MLS connections and the cache with reso_cli (changed in 1.1.0).
* Ruby gems install themselves the first time a session starts, into a folder that survives
  plugin updates.
* A guard hook keeps Claude from reading saved credentials and the listing pages built for your
  browser, with file tools or shell commands.
* Updates come through Claude Code's plugin marketplace (`/mls:update`, or turn on auto-update).
