# Changelog

What's new in each version of the MLS plugin. `/mls:update` shows the sections newer than the
version you had. Each release bumps `version` in `.claude-plugin/plugin.json`, which is how
Claude Code notices an update.

## 2.2.0

* New: summary numbers. Ask "what's the median sold price by month in Irvine this year?" and the
  plugin works out counts, medians, averages, lowest and highest, totals and percentiles over every
  matching listing, grouped by any field or by a date's month, quarter or year. Only the small
  table comes back to Claude, never the listings. From the shell: `reso-plugin stats`.
* Charts fetch in bigger pages, so large charts are faster.

## 2.1.0

* New: charts. Ask for one ("chart the monthly median sold price in Costa Mesa over the last
  three years") and it opens in your browser: line, bar, scatter, pie, box or histogram, with
  counts, totals, averages or medians, grouped by month, quarter or year, and an optional series
  such as property type. The plugin fetches only the fields the chart needs, and the listing data
  never passes through Claude. Charts are drawn with Apache ECharts, built into each page, so they
  work offline. From the shell: `reso-plugin chart`.

## 2.0.0

* Renamed so its names can't collide with other MLS plugins: the plugin is now `reso-plugin`,
  so the slash commands are `/reso-plugin:setup`, `/reso-plugin:use`, `/reso-plugin:search`,
  `/reso-plugin:debug` and `/reso-plugin:update`, and the command Claude runs is `reso-plugin`
  (for example `reso-plugin search Property --eq City=Irvine`).
* The marketplace is now `danwoolley`, so the plugin's full name is `reso-plugin@danwoolley`.
* **If you installed an earlier version**, Claude Code sees this as a different plugin. Remove
  the old one (`claude plugin uninstall mls@reso-plugin`, then
  `claude plugin marketplace remove reso-plugin`) and install this one
  (`/plugin marketplace add danwoolley/reso_plugin`, then `/plugin install reso-plugin@danwoolley`). Your MLS connections in
  `~/.config/reso_plugin` stay as they are; the Ruby gems install again on the next session.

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
