# Changelog

What's new in each version of the MLS plugin. `/mls:update` shows the sections newer than the
version you had. Each release bumps `version` in `.claude-plugin/plugin.json`, which is how
Claude Code notices an update.

## 2.3.5

* Commands start faster again. `reso-plugin` used to ask Bundler to check the plugin's gems before
  every command, then start Ruby through `bundle exec`. It now checks the gems once and skips the
  check until the plugin's gem list, your Ruby, or where the gems are kept changes (as after an
  update that adds a gem), and it starts Ruby with Bundler's setup directly. In testing,
  `reso-plugin help` and `reso-plugin list` went from about 0.45 s to 0.25 s.

## 2.3.4

* Commands start faster. Each command now loads only the parts of the plugin it uses: `help`,
  `list`, `use` and other commands that don't contact an MLS skip the RESO client, the page and
  chart code, and the CSV library. In testing, `reso-plugin help` and `reso-plugin list` went from
  about 0.6 s to 0.45 s, and loading everything a search needs before its first request went from
  about 170 ms to 80 ms.
* New gem: Bootsnap, which caches compiled Ruby code so later runs start faster. Its cache lives
  in the plugin's data folder (next to its gems), so updates don't wipe it. It caches only code,
  never your MLS config or tokens. If that folder can't be written, the plugin runs without it, and
  `RESO_PLUGIN_NO_BOOTSNAP=1` turns it off. The new gem installs by itself the first time the
  plugin runs after this update.

## 2.3.3

* `search RawMlsProperty` works on Connect Data Labs feeds. Its `RawMlsFields` field (the MLS's
  own record, field by field) failed with `undefined method 'split' for an instance of Hash`,
  because CDL's metadata calls it a list of key/value pairs but the feed sends one object. Such a
  field is now kept as sent: printed and saved to JSON as is, and written to CSV as JSON in its cell.
* Remarks and virtual tours nested inside a field like `RawMlsFields` are left out of printed
  results the same way top-level ones are, and listed as e.g. `RawMlsFields.PublicRemarks` under
  `protected_fields_omitted`. Files saved with `--output` still keep everything.

## 2.3.2

* Standing filters work on MLS Grid and other feeds that reject any query without a filter.
  `filter add` (and `add --filter`) used to start by counting every listing, which MLS Grid
  refuses (`Invalid OriginatingSystemName`), so a good `OriginatingSystemName` filter was turned
  down. Now that count is reported as unavailable and the new filter is still checked against the
  live feed. A filter the MLS rejects names the filters actually sent.
* `filter test` handles these feeds too, and `filter values` samples them with the saved filters.
  With none saved yet, it says the feed needs an `OriginatingSystemName` filter first.

## 2.3.1

* Photo captions: when the agent wrote a caption for a photo (such as "Panoramic golf views" or
  "Virtual staged"), the photo slideshow and the details page's full-screen viewer show it just
  below the photo, and it changes with the photo whether you use the arrows, the thumbnails, the
  arrow keys or a swipe. Photos without a caption show nothing extra. Some MLS feeds don't carry
  captions, so their pages look the same as before.
* You can now swipe between photos on a touch screen.

## 2.3.0

* New: charts of numbers Claude has already worked out. Agent cohorts, new listings per weekday or
  per day, each agent's sold-to-list ratio: Claude saves the small table to a file and draws it
  with the built-in Apache ECharts, instead of building a chart page by hand. Nothing is fetched
  from the MLS and the numbers don't pass back through Claude. From the shell:
  `reso-plugin chart --data FILE.csv`.
* Many more chart types: grouped, stacked and horizontal bars, area, donut, dot plots, heatmaps,
  calendar heatmaps, funnels, treemaps, sunbursts, network graphs, sankeys, radar, gauges,
  parallel coordinates, theme rivers, candlesticks and waterfalls. Claude picks one that fits and
  says why; to choose, browse the [ECharts examples gallery](https://echarts.apache.org/examples/en/index.html)
  and name the one you want.
* These charts can carry a footnote and a row of headline numbers.
* A new look for every chart: "Ink & Saffron", warm and editorial, with cream paper, Figtree
  headings (built into each page, so they look the same on Mac, Windows and Linux, offline too),
  and navy, brick, teal and saffron leading the colours. The colours are checked to stay
  distinct for colour-blind readers, and dark mode has its own warm charcoal palette rather than
  an inverted light one.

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
