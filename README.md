# Claude Code plugin for RESO MLS access! :lobster:

Ask Claude about MLS listings in plain English, through your own RESO Web API connections. Connect to as many MLS servers as you like and switch between them. You can open a listing's photos or a full portal-style details page, see comparable sales, compare feeds, and save results to a spreadsheet (CSV) or JSON file.

It's a [Claude Code](https://claude.com/claude-code) plugin: install it once, and it works in every Claude Code session, in any folder. It's the plugin version of [reso_cli](https://github.com/danwoolley/reso_cli), with the same features. If you use reso_cli, the plugin copies your MLS connections from it the first time it runs. reso_cli is being phased out in favor of this plugin.

Everything runs on your own computer. Listing data comes straight from your MLS to you, with no server in between. Your MLS credentials and the listings' copyrighted remarks, photos and virtual tours are never sent to Claude. Claude works only with the facts it needs, such as prices, dates and sizes, and full listing pages open in your own browser.


## Examples

Once an MLS is connected, just ask Claude in plain English. Here are some things to try:

**Find listings**
- "What's the most expensive single family home for sale in Irvine? Show me the details."
- "Is anything for sale right now on Flower St in Costa Mesa?"
- "Show me the photos for that listing."

**Market stats and charts**
- "What's the average price of single family homes for sale in Costa Mesa?"
- "What was the median sold price by month in Irvine this year, with the 25th and 75th percentiles?"
- "Chart the monthly median sold price for single family homes in Costa Mesa over the last three years." Opens an interactive chart in your browser.
- "Show me a histogram of list prices for active listings in Irvine."
- "Which agent has sold the most homes in Huntington Beach in the last 90 days? Show me their most recent sale."

**Pricing a home**
- "Show me comps for that listing." Opens a map and table of similar recent sales with a rough value range, and each comp links to its own details page.

**Saving results**
- "Save all active listings in Irvine to a spreadsheet."

**Comparing two feeds** (e.g. a data aggregator vs. the MLS's own feed)
- "Compare listing OC26210043 between MLS-A and MLS-B." Opens a GitHub-style red/green diff of every field.
- "Compare all active listings in Irvine between MLS-A and MLS-B and write a report."
- "Compare MLS-A and MLS-B by finding five recently updated listings in Irvine and generating a report." Times both queries and shows which MLS was faster, plus a diff of each listing.
- "Copy this report to my Google Drive." Copies the report as a PDF, which Drive can display.
- "Are there any listings with a status like Delete that should be removed?"

**Managing connections**
- "Here are my MLS API credentials: …" Paste the email from your MLS or data vendor, and Claude sets up the connection.
- "List my MLSs." Shows each connection and when its token expires.
- "Switch to MLS-B."

> [!IMPORTANT]
> **To be useful, this plugin requires:**
>
> - Your own access URLs and credentials to a RESO Web API server.
> - [Claude Code](https://claude.com/claude-code), in a terminal, the desktop app's Code tab, or an IDE. The plugin runs commands on your computer, so it doesn't work in Claude on the web or in Cowork.
> - **Ruby 3.3 or newer** (see [Prerequisites](#prerequisites)). Claude helps you install it if it's missing.
>
> New here? Jump to the [Quick start](#quick-start).


## Quick start

You'll need [Claude Code](https://claude.com/claude-code) (on macOS or Linux), and your MLS's RESO Web API address and credentials.

**1. Paste this into Claude Code**, in any folder:

```text
Set up the reso-plugin Claude Code plugin: run `curl -fsSL https://raw.githubusercontent.com/danwoolley/reso_plugin/main/SETUP_WITH_CLAUDE.md` and follow the steps in it.
```

Claude installs the plugin, checks for Ruby 3.3 or newer and the plugin's gems, and helps you install anything missing, asking you first. [SETUP_WITH_CLAUDE.md](SETUP_WITH_CLAUDE.md) shows exactly what it does. If Ruby or Homebrew needs installing, their installers ask for your computer password, so Claude asks you to run those commands yourself.

**2. Load it.** When Claude says it's done, type `/reload-plugins`, or start a new session.

**3. Connect your MLS.** Type `/reso-plugin:setup` and paste the connection details your MLS or data vendor sent you, for example the whole email. Claude saves the connection and tests it.

**4. Ask away.** For example: "What's the most expensive home for sale in Irvine? Show me the details."

**Recommended: get updates automatically.** Type `/plugin`, open **Marketplaces**, choose **danwoolley**, and turn on auto-update. Otherwise, type `/reso-plugin:update` now and then.

### Installing by hand

Instead of step 1, type these two lines into Claude Code, one at a time:

```text
/plugin marketplace add danwoolley/reso_plugin
```
```text
/plugin install reso-plugin@danwoolley
```

Then carry on with step 2. If Ruby is missing, `/reso-plugin:setup` helps you install it.

### Sharing it with a friend

Send them this:

> I've been using a Claude Code plugin that lets Claude search my MLS through the RESO Web API: listings, market stats, comps, photos and full listing pages, and CSV exports. It runs on your own computer with your own MLS credentials. To try it, paste this into Claude Code:
>
> `Set up the reso-plugin Claude Code plugin: run `curl -fsSL https://raw.githubusercontent.com/danwoolley/reso_plugin/main/SETUP_WITH_CLAUDE.md` and follow the steps in it.`
>
> Details: https://github.com/danwoolley/reso_plugin

### Other ways to install

**From a terminal**, the same two steps are:

```bash
claude plugin marketplace add danwoolley/reso_plugin
```
```bash
claude plugin install reso-plugin@danwoolley
```

`danwoolley` is the marketplace's name, so `reso-plugin@danwoolley` means "the reso-plugin plugin from Dan Woolley's marketplace". This repository is the marketplace: Claude Code downloads the plugin straight from it, so there's nothing else to sign up for.

**From a folder on your computer** (a clone you've downloaded, or your own fork), give its path instead of `danwoolley/reso_plugin`:

```bash
claude plugin marketplace add ~/path/to/reso_plugin
```
```bash
claude plugin install reso-plugin@danwoolley
```

Claude Code copies the plugin from that folder when you install. After you pull new changes into the folder, run `claude plugin marketplace update danwoolley` and `claude plugin update reso-plugin@danwoolley` to pick them up.

### Adding an MLS

`/reso-plugin:setup` asks a few simple questions: what to call the MLS, its API address, and your credentials. You can:

- **Paste the connection details**, for example straight from the email your MLS sent. Claude picks out the API URL, then either an access token or a client ID and secret (OAuth2). This is the usual way.
- **Or point it at a Postman collection** (a `.json` file) if your MLS or data vendor sent one. Claude reads the settings straight from the file, so your secrets never appear in the chat.

Claude then tests the connection and tells you whether it worked. Run `/reso-plugin:setup` again for each MLS you want to add. The newest one becomes active.

## Prerequisites

- **macOS or Linux.** On Windows, use [WSL](https://learn.microsoft.com/windows/wsl/install) (Windows Subsystem for Linux), and run Claude Code inside it.
- **Claude Code**: [claude.com/claude-code](https://claude.com/claude-code), installed and signed in.
- **Ruby 3.3 or newer.** You don't need to set this up in advance: `/reso-plugin:setup` checks for it and helps you install it. To check yourself, run `ruby -v` in a terminal: it should say 3.3 or higher. (On a Mac, `/usr/bin/ruby` is 2.6 and too old, but a Homebrew Ruby is found automatically.) To install it yourself:
  - **macOS:** the built-in Ruby is too old. Install [Homebrew](https://brew.sh), then run `brew install ruby`. You don't need to change your PATH; the plugin finds Homebrew's Ruby automatically.
  - **Debian 13 or Ubuntu 24.10 and later:** `sudo apt install ruby-full`. Older releases, such as Ubuntu 24.04, package an older Ruby, so use a version manager instead.
  - **Other systems:** [ruby-lang.org/en/documentation/installation](https://www.ruby-lang.org/en/documentation/installation/)
  - Version managers (rbenv, rvm, asdf, mise) work too, with any Ruby 3.3 or newer.
- **Your password, maybe.** If Ruby or Homebrew needs installing, their installers ask for your computer password, so Claude asks you to run those commands yourself.


## Using it

Just ask. The plugin's skills tell Claude when and how to use the `reso-plugin` command that the plugin puts on Claude's PATH, so plain requests work in any session. The slash commands are there when you want them:

```text
/reso-plugin:setup                # add an MLS, or replace its credentials
/reso-plugin:use                  # pick the active MLS from a list
/reso-plugin:use MLS-A            # or choose by name
/reso-plugin:use list             # see your MLSs, which one is active, and when tokens expire
/reso-plugin:use check            # check that every MLS is working
/reso-plugin:use remove MLS-C    # remove one (Claude asks you to confirm first)
/reso-plugin:debug on             # show every request sent to the MLS (see Debug mode)
/reso-plugin:update               # update the plugin
/reso-plugin:search …             # ask a question about listings (plain requests do this too)
```

Plain requests like "switch to MLS-A", "which MLS am I using?", "are all my MLSs working?", "add another MLS" or "remove MLS-C" work too.

Claude Code asks your permission the first time Claude runs an `reso-plugin` command in a session, unless a skill already allowed it. To stop being asked, add `"Bash(reso-plugin *)"` to `permissions.allow` in `~/.claude/settings.json`.

### Standing filters

An MLS can carry **standing filters** that are added to every query sent to it. They're handy for a nationwide feed when you only want one MLS's listings:

```text
On MLS-B, only show listings from MLS-A
```

Claude turns that into `OriginatingSystemName eq 'MLS-A'` and runs `reso-plugin filter add`. Before the filter is saved, it's checked against the MLS's metadata (field names, and enum values) and the live feed (the MLS must accept it, and it must match some listings), and you see how many listings it leaves. You can add several; they're ANDed together. Feeds that reject any query without a filter, such as MLS Grid (which needs `OriginatingSystemName` on every request), work too: the unfiltered total is reported as unavailable and the new filter is still checked.


## Updating

Type `/reso-plugin:update`, or ask "update my MLS app". Claude asks Claude Code to install the newest version of the plugin, installs anything new it needs, checks your setup, and tells you in plain words what's new, based on the [CHANGELOG](CHANGELOG.md). Then type `/reload-plugins` to start using it.

To get new versions automatically instead: type `/plugin`, open **Marketplaces**, choose **danwoolley**, and turn on auto-update.

From a terminal: `claude plugin marketplace update danwoolley`, then `claude plugin update reso-plugin@danwoolley`.

Your MLS connections are stored outside the plugin, so updating never touches them.


## Coming from reso_cli

The plugin replaces [reso_cli](https://github.com/danwoolley/reso_cli), which will be deprecated: new features land here.

**Your MLS connections come with you.** The first time the plugin runs and finds no connections of its own, it copies reso_cli's from `~/.config/reso_cli` into its own folder, `~/.config/reso_plugin`: every MLS, its standing filters, saved sign-ins, and settings such as debug mode and your Google Drive folder. The files stay private to your user account, and reso_cli's are left untouched. From then on the two are independent: an MLS you add, change or remove in one doesn't affect the other. The plugin keeps its own cache, too (`~/.cache/reso_plugin`), and downloads each MLS's metadata again the first time it's used.

What's different:

- **No clone to keep.** The plugin works in every Claude Code session, in any folder. Updates come through Claude Code instead of `git pull`.
- **Slash commands have a prefix:** `/mls-setup` is now `/reso-plugin:setup`, and the same goes for `/reso-plugin:use`, `/reso-plugin:debug` and `/reso-plugin:update`. The query skill is `/reso-plugin:search`.
- **The command is `reso-plugin`, not `./reso_cli`:** for example `reso-plugin search Property --eq City=Irvine`. `reso-plugin list` lists your MLSs (`reso-plugin mls` works too).
- **Feedback** stars and comments go to this repo.

You can keep both installed while you switch over. To avoid having two sets of MLS skills in sessions started in your reso_cli folder, turn the plugin off there by adding this to `~/reso_cli/.claude/settings.local.json`:

```json
{ "enabledPlugins": { "reso-plugin@danwoolley": false } }
```


## Letting the author know it works

The plugin runs only on your computer, so its author can't see who uses it. After your first MLS connects, Claude offers, once, to **star the plugin on GitHub** or to **add your MLS** to [the list of MLSs where it works](https://github.com/danwoolley/reso_plugin/discussions/1). Both are optional, and "No thanks" means you're not asked again.

Both go through your own GitHub account, and nothing is sent unless you choose it. If the [GitHub CLI](https://cli.github.com) (`gh`) is installed and signed in, Claude stars or posts for you. Otherwise it opens the page in your browser and, for a comment, copies the text so you can paste it. A comment is public, and Claude shows you the exact text before posting. It never includes your endpoint or credentials.

From a terminal: `reso-plugin feedback star`, `reso-plugin feedback comment "Working with MLS-A"`, or `reso-plugin feedback off` to stop the offer.


## Where your credentials are stored

MLS connections are saved in **`~/.config/reso_plugin/mls.yml`** (or under `$XDG_CONFIG_HOME` if you've set it). That's in your home folder, outside the plugin, so they stay put when the plugin updates or is reinstalled. The file can only be read by your user account. To keep it somewhere else, set `RESO_PLUGIN_CONFIG=/path/to/mls.yml`.

You don't need to edit this file. If you want to see its format, look at [`config/mls.yml.example`](config/mls.yml.example).

For MLSs that sign in with a client ID and secret, the plugin also saves the temporary access token the server hands back, in a `tokens` folder next to that file (also readable only by your user account). Later commands reuse it until it expires instead of signing in every time, which makes each command noticeably faster. If the server stops accepting a saved token, the plugin signs in again on its own. `reso-plugin test` always signs in afresh, and removing an MLS or replacing its credentials deletes its saved token.

A few things to know:

- **Pasted credentials become part of your Claude conversation.** That's normally fine for MLS API keys. If you'd rather keep a secret out of the chat, use a Postman collection, or run `reso-plugin add` yourself in a terminal (see below).
- Claude never prints saved secrets, and the plugin's guard hook stops Claude from reading the config folder (or reso_cli's), with its file tools or with shell commands.
- **Bearer tokens often expire** (sometimes daily). When a token contains its expiry date, as most do, `/reso-plugin:use list` (or `reso-plugin list`) shows when it expires. To replace an expired token, run `/reso-plugin:setup` again with a fresh one and choose to replace the existing entry. OAuth2 client credentials renew automatically.
- **Check all your MLSs at once** by asking Claude "are all my MLSs working?" (or running `reso-plugin test --all`). You get one line per MLS, showing whether it works and, if not, why: credentials rejected, token expired, or can't connect.

### Without Claude

The `reso-plugin` command is on Claude's PATH, not your shell's. To use it from a terminal, run it by its full path. Ask Claude "where is the reso-plugin command?", or find it under `~/.claude/plugins/cache/danwoolley/reso-plugin/<version>/bin/reso-plugin`. A handy alias:

```bash
alias reso-plugin="$(ls -d ~/.claude/plugins/cache/danwoolley/reso-plugin/*/bin/reso-plugin | sort -V | tail -1)"
```

Then:

```bash
reso-plugin doctor         # check that everything is in place, and how to fix what isn't
reso-plugin setup          # install the plugin's Ruby gems (the plugin normally does this itself)

# Bearer token
reso-plugin add "My MLS" --endpoint https://api.my-mls.com/odata --token YOUR_TOKEN

# OAuth2 client credentials (add --scope SCOPE only if your MLS requires one)
reso-plugin add "My MLS" --endpoint https://api.my-mls.com/odata \
  --token-url https://auth.my-mls.com/oauth2/token --client-id YOUR_ID --client-secret YOUR_SECRET

# From a Postman collection
reso-plugin postman ~/Downloads/MyMLS.postman_collection.json           # see which auth setups it contains
reso-plugin add "My MLS" --from-postman ~/Downloads/MyMLS.postman_collection.json --postman-auth "AUTH NAME"

reso-plugin test           # check that the active MLS accepts your credentials
reso-plugin test --all     # check every MLS
reso-plugin list           # list your MLSs
reso-plugin use "My MLS"   # switch
reso-plugin remove "My MLS"

reso-plugin filter add "OriginatingSystemName eq 'MLS-A'" --mls MLS-B
reso-plugin filter values OriginatingSystemName   # see the values in use
reso-plugin filter list                           # numbered, for 'filter remove N'
reso-plugin filter test                           # re-check them all against the live feed
```


## Uninstalling

Type `/plugin`, open **Installed**, choose **reso_plugin** and uninstall it (or run `claude plugin uninstall reso-plugin@danwoolley`). That removes the plugin and its installed gems. Your MLS connections in `~/.config/reso_plugin` and the cache in `~/.cache/reso_plugin` are kept, in case you reinstall. Delete those folders yourself if you no longer want them.


## How it's built

| Part | What it does |
|---|---|
| `bin/reso-plugin` | The command Claude runs. Claude Code puts the plugin's `bin/` folder on the PATH of Claude's Bash tool. It finds a suitable Ruby (including Homebrew's on macOS) and runs reso_cli's code with the plugin's gems. |
| `skills/` | `search` (when and how to query, query strategy, and the RESO field reference), `setup`, `use`, `debug` and `update`. |
| `hooks/session-start` | When a session starts, installs the Ruby gems if they're missing (into the plugin's data folder, which survives updates) and points `reso-plugin` at them. |
| `hooks/guard` | Before each file or shell tool call, blocks reading the MLS config folders (the plugin's and reso_cli's) and the pages built for your browser. reso_cli used project permission rules for this; a plugin can't ship those, so a hook does the job. |
| `vendor/echarts/` | [Apache ECharts](https://echarts.apache.org) 6.1.0 (Apache License 2.0), which draws the charts. It's written into each chart page, so charts open offline. |
| `vendor/fonts/figtree/` | [Figtree](https://github.com/erikdkennedy/figtree) (SIL Open Font License 1.1), the charts' headline font. It's written into each chart page too, so charts look the same on every system and never load a font from the internet. |
| `lib/`, `libexec/` | reso_cli's code. RESO Web API access comes from the [reso_transport](https://github.com/danwoolley/reso_transport) gem, which reso_cli uses too. |


## Features in detail

In any Claude Code session, ask things like:

```text
show me 3-bedroom homes under $500k in [your city]
```
```text
what is the highest recorded sales price in [city] in the past 18 months?
```

### Viewing a listing's photos

Ask Claude for a listing's photos in plain words:

```text
show me the photos of that listing
```
```text
show me pictures of 85 Sedgewick in Irvine
```

Claude opens a slideshow of every photo, in order, in your browser. The page has the address, price, beds/baths and MLS number at the top, previous/next arrows (the arrow keys and swiping work too) and a strip of thumbnails. When the agent wrote a caption for a photo, it's shown just below it; not every MLS feed carries captions. The page is saved on your computer (under `~/.cache/reso_plugin/photos/`) and isn't published anywhere.

Some MLSs issue photo links that expire after about an hour. If the photos stop loading, ask again and Claude rebuilds the page with fresh links.

From the shell:

```bash
reso-plugin photos OC26210043                        # MLS number or ListingKey; opens your browser
reso-plugin photos OC26210043 --output ~/Desktop/85-sedgewick.html --no-open
```

### Viewing a listing's full details

Ask Claude to show you everything about a listing:

```text
show me the details of that listing
```
```text
open the listing page for 85 Sedgewick
```

Claude opens a listing page in your browser, laid out like the big real estate portals:

- **At the top:** a photo collage (click any photo, or "Show all photos", for a full-screen viewer), the price and status, beds/baths/sq ft and the address. Below those: key facts (type, year built, lot, price per sq ft, HOA, parking, cooling, days on market…), the description, a **price & status history** (listed, price changes with the % change, status changes, sold), a map and who the listing is with. The history comes from the MLS's change-history records when the feed provides them. Otherwise it's pieced together from the listing's own dates and previous price and status, and the page notes that it may be incomplete.
- **Below that, "All listing details":** every field in the MLS record, grouped into sections such as Interior, Exterior & lot, Community & HOA, Location, Schools, Financial & tax, Price & listing history and Agents & offices, with readable labels and formatted values. A search box filters the fields. You can also show the empty fields, or the original RESO field names (handy when comparing feeds or checking data quality).

If the seller asked that the address not be shown online, the street address and map are left out. Listings not approved for internet display are flagged at the top. The map uses OpenStreetMap and needs an internet connection. Like the photo slideshow, the page is saved on your computer (under `~/.cache/reso_plugin/details/`) and isn't published anywhere.

From the shell:

```bash
reso-plugin details OC26210043                       # MLS number or ListingKey; opens your browser
reso-plugin details OC26210043 --output ~/Desktop/85-sedgewick.html --no-open
```

### Summary numbers

Ask Claude for numbers about many listings in plain words:

```text
what's the median sold price by month in Irvine this year, with the 25th and 75th percentiles?
```
```text
how many active listings are there in each city?
```

The plugin reads every matching listing itself, asking the MLS for only the fields it needs, and works out the counts, medians, averages, lowest and highest values, totals and percentiles. Only that small table comes back to Claude, never the listings. Group the numbers by any field (city, property type), by a date field's day, week, month, quarter or year, or both, and save the table as a spreadsheet if you like.

From the shell:

```bash
reso-plugin stats --eq City=Irvine --eq StandardStatus=Closed --ge CloseDate=2026-01-01 \
  --value ClosePrice --by CloseDate:month --agg count,median,p25,p75
reso-plugin stats --eq StandardStatus=Active --by City --limit 15 --output by-city.csv
```

### Charts

Ask Claude for a chart in plain words:

```text
chart the monthly median sold price for single family homes in Costa Mesa over the last three years
```
```text
show me a histogram of list prices for active listings in Irvine
```
```text
plot sold price against square feet for Irvine sales this year, colored by property type
```

Claude opens an interactive chart in your browser: hover for values, zoom into long date ranges, switch series on and off, and save it as an image. A **Data** table under the chart has the numbers, and the page follows your system's light or dark mode.

The plugin fetches every matching listing itself, asking the MLS for only the fields the chart needs, so even charts of thousands of sales are quick. **The listing data never passes through Claude:** it only sees how many listings were charted and where the page was saved. The page is saved on your computer (under `~/.cache/reso_plugin/charts/`) and works offline, since the charting library ([Apache ECharts](https://echarts.apache.org)) is built into it.

Chart types: **line** (values over time), **bar** (by category, e.g. listings per city), **scatter** (one point per listing, e.g. price against size), **pie**, **box** (the spread of prices for each group: lowest, quartiles, median, highest) and **histogram** (how many listings fall in each price range). Values can be counted, totalled, averaged, or the median, lowest or highest; dates can be grouped by day, week, month, quarter or year; and a **series** field draws one line or set of bars per value, e.g. condos against houses.

From the shell:

```bash
reso-plugin chart --eq "City=Costa Mesa" --eq StandardStatus=Closed --ge CloseDate=2023-12-01 \
  --x CloseDate --y ClosePrice --agg median --by month --series PropertySubType
reso-plugin chart --eq City=Irvine --eq StandardStatus=Active --type histogram --x ListPrice --bins 25
reso-plugin chart --eq StandardStatus=Active --type bar --x City --limit 15 --output ~/Desktop/by-city.html
```

#### Charts of numbers already worked out

When Claude has already worked out a small table of numbers (agents grouped by how many sales they closed each year, new listings per weekday or per day, each agent's sold price as a share of the original list price), it saves the table to a CSV or JSON file and charts that with `chart --data`, using the same built-in ECharts. Nothing is fetched from the MLS, and the table's values don't need to pass through Claude.

Claude picks the chart that fits the table and says which and why (for example, a **calendar heatmap** for a year of daily counts). To choose the style yourself, browse the [ECharts examples gallery](https://echarts.apache.org/examples/en/index.html) and just name the one you want ("make it a sunburst"). Supported: line, bar (grouped, stacked, horizontal), area, pie, donut, rose, scatter, dot (strip) plot, box plot, histogram, heatmap, calendar heatmap, funnel, treemap, sunburst, network graph, sankey, radar, gauge, parallel coordinates, theme river, candlestick and waterfall. Money columns get `$`, the chart follows light or dark mode, and an optional footnote and headline numbers can go with it.

```bash
reso-plugin chart --data cohorts.csv --x Cohort --y 2023,2024,2025 --title "Agents by closed sales per year"
reso-plugin chart --data daily-new.csv --type calendar --x Date --y NewListings
reso-plugin chart --data agent-ratios.csv --type "dot plot" --x Agent --y SaleToOriginalList --note "Closed sales, 2025"
```

### Comparable sales (comps)

Ask Claude what similar homes have sold for:

```text
show me comps for 85 Sedgewick
```
```text
what are similar homes near that listing selling for?
```

Claude opens a page in your browser with:
- **The listing** you asked about.
- **A value range** based on what comparable homes sold for per square foot. This is a rough guide, not an appraisal.
- **A map** with the listing (★) and each comp numbered.
- **A table of the comps:** photo, address, sold date, sold and list price, beds/baths, sq ft, $/sq ft and distance.
- **Links to each listing's details page:** click a comp's address or photo, or the subject's heading, to open its full details page in a new tab. They're built along with the comps page; add `--no-details` to skip them.

Comps are recent closed sales of the same type of home (e.g. single-family vs condo) nearby, with similar size and bedrooms. They're ranked by how similar they are. By default the search covers the last 6 months within 1 mile, and widens automatically if it finds fewer than 3.

From the shell:

```bash
reso-plugin comps OC26210043
reso-plugin comps OC26210043 --months 12 --radius 2 --max 15
```

### Comparing two feeds

If you have two connections that should carry the same listings, for example a data aggregator and the MLS's own feed, the plugin can compare them.

**One listing, side by side:**

```text
compare listing OC26210043 between MLS-B and MLS-A
```

This opens a page that lines the two records up field by field. It counts the fields that are **different**, **only in one feed**, the **same value in a different format** (e.g. `949-572-5372` vs `9495725372`), **system fields** (each system's own keys, IDs and timestamps, which are expected to differ) and the **same**. Both feeds' photos are shown as well.

Differences are coloured like a GitHub diff. The first feed you name is the **baseline**, so name the reference feed first (e.g. the MLS's own feed):
- **Red (−):** something the baseline has that the other feed lacks. **Green (+):** something the other feed adds.
- **List fields** such as room types show one chip per value, so you can see exactly which values each feed is missing.
- **Text and numbers** highlight only the characters or words that changed, e.g. `33.7032[4]6` vs `33.7032[5]6`.
- **Split or Unified:** show the feeds side by side, or stacked in one column.

**Many listings, as a report:**

```text
compare all active listings in Irvine between MLS-B and MLS-A and save a report to ~/analysis
```

The plugin pulls the matching listings from both feeds, matches them by MLS number and writes a Markdown report. It covers:
- **missing listings and why:** e.g. a status change that hasn't reached one feed yet (and for how long), a listing hidden from internet display, or a listing absent from that feed altogether
- **status mismatches** between the feeds
- **the fields that differ most often**, with examples
- **list values one feed leaves out**
- **fields only one feed fills in**

From the shell:

```bash
reso-plugin compare OC26210043 --mls MLS-A --mls MLS-B
reso-plugin compare-report --mls MLS-B --mls MLS-A --eq City=Irvine --eq StandardStatus=Active \
  --output irvine-report.md --save-data irvine-data
reso-plugin compare-report --mls MLS-B --mls MLS-A --ids OC26210043,OC26219911    # or --ids-file ids.txt
```

**Speed and listing quality, in one HTML report:**

```text
compare MLS-A and MLS-B by finding five recently updated listings in Irvine and generating a report
```

This runs the same query on both MLSs and opens an HTML report with:
- **the title and your prompt**
- **each MLS's full query URL** and its **round-trip time** in milliseconds, measured after signing in
- **the time difference** and which MLS was faster
- **a red/green diff of each listing**, the same view as the single-listing comparison

The first MLS you name is the baseline. Only listings both MLSs have are compared: if one of the baseline's listings isn't in the second MLS, it's skipped and the next matching listing takes its place, and the report says which were skipped. The query takes the usual search filters; `--top` sets how many listings (default 5, up to 25), and `--orderby` defaults to the most recently updated.

**A PDF for sharing:** if Google Chrome is installed, each report is also saved as a PDF, one listing per page. Unlike the HTML file, a PDF opens in Google Drive's viewer, and its photos are captured when it's made (MLS photo links in the HTML expire after about an hour). The PDF leaves out the interactive filters and the Split/Unified switch.

**Copying a report to Google Drive:** install [Google Drive for desktop](https://www.google.com/drive/download/), then ask Claude to "copy this report to my Google Drive". The first time, Claude asks which folder to use, for example `~/Library/CloudStorage/GoogleDrive-you@example.com/My Drive/MLS Reports`. The plugin copies the report's PDF there, and Drive syncs it, ready to share. The report never passes through Claude.

From the shell:

```bash
reso-plugin mls-report --mls MLS-A --mls MLS-B --eq City=Irvine --top 5 --prompt "five recently updated Irvine listings"
reso-plugin settings drive-folder "$HOME/Library/CloudStorage/GoogleDrive-you@example.com/My Drive/MLS Reports"
reso-plugin copy-report                 # the newest report's PDF; or give a file path (--with-html adds the HTML)
```

### Saving results to a file

Ask Claude to save any search to a file, in plain words:

```text
save all active listings in Irvine to a spreadsheet
```
```text
export the last 6 months of sales in [city] as JSON
```
```text
save those results to comps.csv
```

- **Spreadsheet or CSV** gives a `.csv` file that opens in Excel, Numbers or Google Sheets: one row per listing, one column per field. Otherwise you get a `.json` file.
- **"All" means every match.** Claude follows every page of results, up to 10,000 records by default. For bigger exports, Claude tells you how many records match and asks before raising the limit.
- **Busy servers are handled.** If the MLS throttles requests (HTTP 429) or is briefly unavailable (502/503/504), the plugin waits and retries, up to 4 attempts, honoring the server's `Retry-After` header, so a long export doesn't fail halfway through.
- **Files are saved in the folder you started Claude Code in**, unless you name another location. Claude tells you the full path and how many records were saved.
- The file has exactly what the MLS returned. Claude has the `reso-plugin` command write it directly instead of copying results through the chat.

From the shell, add `--output FILE` to `search` or `get` (and `--all` for every page):

```bash
reso-plugin search Property --eq City=Irvine --eq StandardStatus=Active --all --output irvine-active.csv
reso-plugin search Property --eq City=Irvine --top 100 --output irvine.json
reso-plugin get Property 412212140 --output listing.json
```

### Debug mode

Type `/reso-plugin:debug on`, or ask Claude to "turn debug on", to see exactly what is sent to the MLS. After each answer Claude then shows a report for every command it ran:

---

**🔧 Debug · MLS-A** · 2 requests · 610 ms on the network · 635 ms total

| # | Request | Status | Time | Records | Size |
|---|---|---|---|---|---|
| 1 | Sign-in | ✅ 200 | 284 ms |  | 946 B |
| 2 | Count | ✅ 200 | 326 ms | 1 of 1,025 · 168 fields · more pages | 9.2 KB |

1. POST `https://auth.example.com/oauth2/token`
2. GET `https://api.example.com/odata/Property?$count=true&$filter=City eq 'Irvine' and StandardStatus eq 'Active'&$top=1`

---

Each request shows what it was (sign-in, metadata, query, count, photos, next page), its HTTP status (✅ success, ⚠️ busy and retried, ❌ error), the round trip in milliseconds, the records returned and the total matching when the server reports it, fields per record, whether more pages are available, and the response size. Below the table is each URL sent, with its percent-encoding undone so the filters are readable. Rate-limit headers, when the MLS sends them, appear under their URL. Response bodies are never shown, and credentials in URLs are replaced with REDACTED. Debug mode is off by default and stays on until you turn it off with `/reso-plugin:debug off`.

### Keeping listing content out of the AI conversation

Agents' written remarks, listing photos and virtual tours are creative work owned by agents, brokers or photographers, and MLS data licenses limit where they may go. The plugin keeps them out of what Claude reads:

- **Printed results leave them out.** `search` and `get` drop fields such as `PublicRemarks`, `PrivateRemarks`, `Media`, `MediaURL` and `VirtualTourURL*` from what they print, and name what they dropped under `protected_fields_omitted`. Prices, dates, sizes and other facts are unaffected. Add `--include-protected` to print them anyway.
- **Saved files keep every field.** Files written with `--output` are for you, so they have everything the MLS returned.
- **The search skill tells Claude not to read that content** from saved files or from the photo, details, comps, compare and MLS comparison report pages, and to show remarks only when you ask.
- **Claude can't open the cached pages.** The plugin's guard hook blocks reading `~/.cache/reso_plugin/details`, `photos`, `comps`, `compare`, `mls-reports` and `charts` (and the same folders reso_cli used, under `~/.cache/mls`).
- **Reports go to Google Drive without passing through Claude.** `copy-report` copies the PDF into your Drive for desktop folder on this computer, and Drive uploads it.

These measures cover how Claude uses the plugin. Whether your MLS license permits AI tools at all, and how your AI account handles data retention and training, are separate questions to check.


## Metadata cache

Every RESO server publishes a metadata document describing its resources (Property, Member, Office, …), fields and data types. The plugin downloads it the first time you use an MLS and caches it, so later commands start quickly. Some servers' metadata is several megabytes, so that first command can take a few seconds.

- **Location:** `~/.cache/reso_plugin/` (or `$RESO_PLUGIN_CACHE_DIR`), one file per connection, named `metadata-<id>.xml`. The `<id>` is the first 12 characters of a SHA-256 hash of the endpoint URL and the sign-in identity (the OAuth token URL, client ID and scope, or the bearer token; never the client secret). So two MLSs on the same server with different credentials, such as a VOW feed and a back-office feed, each keep the metadata their own credentials see, while connections with identical settings share one file. Removing a connection, or replacing its credentials, deletes its file once nothing else uses it.
- **No credentials:** the files hold only the server's schema description, so they're safe to delete at any time.
- **Never expires on its own:** if an MLS adds or changes fields or resources, ask Claude to "refresh the MLS metadata", or run:

  ```bash
  reso-plugin refresh          # re-download the active MLS's metadata now
  reso-plugin refresh --all    # clear every MLS's cache; each is downloaded again when next used
  ```

The cache never holds credentials, and `reso-plugin resources` and `fields` can be answered from it without contacting the server. So to check that an MLS still accepts your credentials, use `reso-plugin test`, which always makes a live, authenticated request.


## CLI commands

  - `reso-plugin resources` -- discover what the MLS exposes
  - `reso-plugin fields RESOURCE [--match PATTERN]` -- list/search field names
  - `reso-plugin search RESOURCE [filters]` -- query with structured or raw OData filters; add `--output FILE` to save results (`.csv` or JSON), `--all` for every page, `--max N` to cap `--all` (default 10,000)
  - `reso-plugin get RESOURCE KEY` -- fetch a single record (`--output FILE` to save it)
  - `search` and `get` leave remarks, photo links and virtual tours out of printed results; add `--include-protected` to print them
  - `reso-plugin count RESOURCE [filters]` -- count matching records
  - `reso-plugin list` -- list configured MLSs (credentials are never printed)
  - `reso-plugin use NAME` -- switch the active MLS
  - `reso-plugin add NAME [options]` -- add an MLS connection (`reso-plugin add --help` for options)
  - `reso-plugin remove NAME` -- remove an MLS connection, with its standing filters, cached metadata and saved access token (unless another connection uses the same file) and cached comps pages
  - `reso-plugin rename OLD NEW` -- rename an MLS connection (endpoint and credentials unchanged)
  - `reso-plugin filter [list|add|remove|clear|test|values] [--mls NAME]` -- manage an MLS's standing filters, ANDed into every query to it (see [Standing filters](#standing-filters))
  - `reso-plugin test [--all]` -- make a live, authenticated request to the active MLS (or every MLS, one result each)
  - `reso-plugin refresh [--all]` -- re-download the active MLS's metadata (or clear every cached copy)
  - `reso-plugin photos LISTING_ID` -- open a photo slideshow for a listing (`--output FILE.html`, `--no-open`)
  - `reso-plugin details LISTING_ID` -- open a full listing details page: photos, key facts, map and every field (`--output FILE.html`, `--no-open`)
  - `reso-plugin stats [RESOURCE] [filters] [--value FIELD] [--by FIELD[:PERIOD]]` -- summary numbers for every matching record (count, median, avg, min, max, sum, percentiles), grouped by a field or a date period (`--series`, `--agg`, `--limit`, `--max`, `--output FILE.csv`)
  - `reso-plugin chart [RESOURCE] [filters] --x FIELD [--y FIELD]` -- chart every matching record in a page for the browser, fetching only the chart's fields (`--type line|bar|scatter|pie|box|histogram`, `--agg`, `--by`, `--series`, `--bins`, `--limit`, `--title`, `--max`, `--output`, `--no-open`)
  - `reso-plugin chart --data FILE.csv|.json` -- chart a table of numbers already worked out, without asking the MLS (`--type` any of the supported ECharts gallery names, or picked from the table's shape; `--x`, `--y COL,COL`, `--series`, `--value`, `--source`, `--target`, `--bins`, `--title`, `--subtitle`, `--note`, `--tiles FILE.json`, `--output`, `--no-open`)
  - `reso-plugin comps LISTING_ID` -- comparable recent sales with a value range, map and table, linked to each listing's details page (`--months`, `--radius`, `--max`, `--output`, `--no-open`, `--no-details`)
  - `reso-plugin compare LISTING_ID --mls A --mls B` -- compare one listing between two MLS connections, field by field
  - `reso-plugin compare-report --mls A --mls B (filters | --ids … | --ids-file FILE)` -- compare many listings and write a Markdown report (`--output`, `--max`, `--save-data`)
  - `reso-plugin mls-report --mls A --mls B (filters)` -- run the same query on both, time each round trip, and write an HTML report with the query URLs, which was faster, and a diff per listing (`--top`, `--orderby`, `--prompt`, `--output`, `--no-open`)
  - `reso-plugin copy-report [FILE | latest]` -- copy a report's PDF to your Drive folder (`--to FOLDER`, `--with-html`); `reso-plugin settings drive-folder PATH` sets the folder
  - `reso-plugin debug [on|off]` -- show or switch debug mode, which prints a Markdown report on stderr after each command with every request's URL, status, round trip, records returned and size (`RESO_CLI_DEBUG=1` or `0` overrides it for one command)
  - `reso-plugin postman FILE` -- show the auth setups in a Postman collection (secrets are never printed)
  - `reso-plugin setup` -- install the plugin's Ruby gems (the SessionStart hook normally does this)
  - `reso-plugin feedback [status|star|comment TEXT|off|on]` -- star the plugin on GitHub, or comment on the discussion of MLSs where it works, through your GitHub account (`gh` if it's signed in, otherwise your browser)
  - `reso-plugin update` -- update the plugin through Claude Code, show what's new from the CHANGELOG, install any new gems, then run `doctor --offline` (in a git checkout, `git pull` instead)
  - `reso-plugin doctor` -- check Ruby, gems, MLS config, cache folder and Chrome, and test each MLS connection, with how to fix anything missing (`--offline` skips the connection tests)

File paths can be relative to the folder you run `reso-plugin` from, e.g. `reso-plugin postman MyMLS.json`.


## Development

Anyone can work on the plugin. The usual flow, with Claude Code doing most of the typing:

1. **Get the code.** Fork the repository on GitHub (or, with write access, skip the fork), then clone it and start Claude Code in the clone:

   ```bash
   git clone https://github.com/<you>/reso_plugin.git
   ```
   ```bash
   cd reso_plugin && bundle install && claude
   ```

   Don't edit the installed copy under `~/.claude/plugins/cache/`: Claude Code replaces it on every update. Work in your clone.

2. **Make a branch** for each feature or fix:

   ```bash
   git checkout -b my-feature
   ```

3. **Ask Claude for the change** in plain words, e.g. "add a `--year-built` option to comps" or "the details page shows the wrong lot size; fix it and add a test". Where things live:
   - `lib/` holds the command's Ruby code, and `libexec/` holds the scripts behind `reso-plugin` and `reso-plugin update`;
   - `skills/` tells Claude when and how to use the command, so update the matching `SKILL.md` when a command or option changes;
   - `hooks/` holds the SessionStart and guard hooks;
   - `test/` holds the tests. Add or update a test with every change.

4. **Run the tests** (see [Running tests](#running-tests)) and check the manifests:

   ```bash
   bundle exec rake test
   ```
   ```bash
   claude plugin validate .
   ```

5. **Try it for real.** Start a session that loads your clone instead of the installed plugin, and ask it something that uses your change:

   ```bash
   claude --plugin-dir /path/to/your/clone
   ```

   After editing skills or hooks, type `/reload-plugins` in that session to pick up the changes. To use your clone as your everyday install instead, add it as a local marketplace (see [Other ways to install](#other-ways-to-install), "From a folder on your computer"). Code changes under `lib/` take effect on the next `reso-plugin` command.

6. **Commit and open a pull request.** Commit in small steps with messages that say what changed and why, push the branch, and open a pull request against `main`:

   ```bash
   git push -u origin my-feature
   ```
   ```bash
   gh pr create --fill
   ```

   (Or ask Claude to "commit this and open a PR".) GitHub Actions runs the tests on the pull request. Describe what users will notice, and how you tested it.

7. **Ship a release** (maintainers). Once the pull request is merged:
   - bump `version` in `.claude-plugin/plugin.json` (e.g. `1.0.0` → `1.1.0`);
   - add a section for that version at the top of [CHANGELOG.md](CHANGELOG.md), in plain words for users;
   - commit and push both to `main`.

   Claude Code only sees a new version when `version` changes, so a release without the bump reaches no one. Users then get it through `/reso-plugin:update`, `claude plugin update reso-plugin@danwoolley`, or auto-update, and `/reso-plugin:update` shows them your CHANGELOG section.


## Running tests

```bash
bundle install
bundle exec rake test
```

The tests run offline in under a minute. They use a throwaway config file and fake fixtures in `test/fixtures`, so they never touch your MLS connections or contact a server. Besides everything reso_cli's tests cover (managing connections, Postman import, OData queries, exports, health checks, doctor, feedback, the photo, details, comps and comparison pages), they cover the plugin's own parts:

- the guard hook: which file and shell tool calls it blocks, through symlinks and relative paths, and what it lets through
- the SessionStart hook: passing the data folder to Claude's Bash tool, and never failing a session
- `reso-plugin update`, both through Claude Code's plugin manager (with a fake `claude` command) and in a git checkout
- copying reso_cli's connections on first use, exactly once, with private permissions, and never changing reso_cli's files

To try a checkout in Claude Code without installing it: `claude --plugin-dir /path/to/reso_plugin`. `claude plugin validate .` checks the manifests.

GitHub Actions runs the tests on every push and pull request, with Ruby 3.3, 3.4 and 4.0.


## License

The MLS plugin is available as open source under the terms of the [MIT License](LICENSE).
