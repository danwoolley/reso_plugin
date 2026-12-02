---
name: search
description: Query the active MLS for real estate listings, comparable properties, recent sales and market data via the RESO Web API, show a listing's photos or a full portal-style details page (photos, facts, map, every field), find comparable sales with a value range, compare listings between two MLS feeds, and save results to CSV/JSON files. Use for questions about homes, listings, prices, sales, agents or offices. Not for adding, switching or removing MLS connections (see the setup and use skills: /reso-plugin:setup, /reso-plugin:use).
allowed-tools: Bash(reso-plugin *)
---

# MLS Query Skill

You have access to the local MLS (Multiple Listing Service) via a CLI tool that queries a RESO Web API server.

## CLI Location

The MLS plugin puts the `reso-plugin` command on your Bash tool's PATH, so run it by name from any folder:

```
reso-plugin
```

If the shell says `reso-plugin: command not found`, the plugin isn't enabled in this session: ask the user to run `/reload-plugins` or start a new session. If it reports that its Ruby or gems aren't ready, use the setup skill (`/reso-plugin:setup`), which starts with `reso-plugin doctor --offline`.

## Commands

### List available resources
```bash
reso-plugin resources
```

### List fields for a resource
```bash
reso-plugin fields Property
reso-plugin fields Property --match "Price|List"
```

### Search records with structured filters
```bash
reso-plugin search Property \
  --eq "City=Newport Beach" \
  --eq StandardStatus=Active \
  --ge ListPrice=500000 \
  --le ListPrice=1000000 \
  --ge BedroomsTotal=3 \
  --top 10 \
  --orderby "ListPrice desc"
```
Note: Quote values containing spaces (e.g., `--eq "City=Newport Beach"`).

Repeating a filter for the same field keeps every value:
- `--eq` matches **any** of them: `--eq StandardStatus=Active --eq StandardStatus=Pending` finds listings that are either. Use this to cover every status that's still for sale, e.g. Active, ComingSoon, ActiveUnderContract and Pending, in one search.
- `--ne` excludes **all** of them, and repeated `--gt`/`--ge`/`--lt`/`--le` all apply.

### Get a single listing by key
```bash
reso-plugin get Property 412212140
```

### Count matching records
```bash
reso-plugin count Property --eq "City=Newport Beach" --eq StandardStatus=Active
```

### Save results to a file
```bash
reso-plugin search Property --eq "City=Irvine" --eq StandardStatus=Active --all --output irvine-active.csv
reso-plugin search Property --eq "City=Irvine" --top 100 --output irvine.json
reso-plugin get Property 412212140 --output listing.json
```

### Show a listing's photos
```bash
reso-plugin photos OC26210043          # MLS number (ListingId) or ListingKey
```

### Show a listing's full details page
```bash
reso-plugin details OC26210043         # photos, key facts, description, map, and every field
```

## Showing listing photos and details

Two commands open a page about one listing in the user's browser. They share the rules below.

- **Photos** ("show me the photos of that listing", "pictures of 85 Sedgewick"): `reso-plugin photos <ListingId>` opens a full-screen photo slideshow.
- **Details** ("show me the details", "tell me everything about that listing", "open the listing page"): `reso-plugin details <ListingId>` opens a portal-style listing page. Above the fold it shows a photo collage (with a full-screen photo viewer), price, status, beds/baths/sq ft, a key-facts grid, the description, a **price & status history** (listed, price changes, status changes, sold), a map and listed-by attribution. History comes from the feed's `HistoryTransactional` resource. If the feed has none (e.g. CDL), it's built from the listing record's own price, status and date fields, and the page says so. Below the fold, "All listing details" lists every field in the record, grouped into sections, with search and toggles for empty fields and raw RESO field names. It respects `InternetAddressDisplayYN` (no street address or map when it's No) and flags listings not approved for internet display.

Prefer `details` when the user wants to learn about a listing. Use `photos` when they only want the pictures. Shared rules:

- **Find the listing's MLS number (`ListingId`).** Usually it's in a result you already showed. If the user means a listing from earlier in the conversation, use that one. If they only give an address, search for it first. If it's unclear which listing they mean, ask.
- **Run the command.** It builds the page and opens it in the user's default browser, and prints the saved path and the photo count (`details` also prints the number of filled-in fields).
- **If `opened` is false** (e.g. there's no desktop browser), give the user the page's path to open themselves.
- **Always let the command open the page in the user's default browser.** Don't add `--no-open` to show it in a built-in browser, preview pane or other tool you control, because you could then read or screenshot the page's remarks and photos (see **Protected listing content**). Use `--no-open` only when the user asks for it.
- **Don't publish these pages** to a hosted or shareable page. MLS listings and photos are licensed content, and the pages should stay on the user's machine. Don't download or describe the photos yourself unless the user asks.
- **Photo links on some MLSs expire** (CRMLS/Trestle links last about an hour). If the user says the photos stopped loading, run the command again.

## Protected listing content

Agents' written remarks, listing photos and virtual tours are creative work owned by agents, brokers or photographers, and MLS data licenses limit where that content may go. Keep it out of the conversation, so it isn't sent to the AI provider:

- **`search` and `get` leave it out of printed results.** Fields such as `PublicRemarks`, `PrivateRemarks`, `Media`, `MediaURL` and `VirtualTourURL*` are dropped, and the output names them under `protected_fields_omitted`. Facts such as price, dates, beds and size are unaffected.
- **Pass `--include-protected` only when the user asks** in this conversation to see that content here, e.g. "what does the description say?". Otherwise, offer `details` so they can read it in their browser.
- **Don't read protected fields from saved files.** Files saved with `--output` keep every field. Use `--select` so they contain only what's needed. When a script analyzes a saved file, print only facts (prices, dates, counts), never remarks or media or tour links. For counts, medians, percentiles and the like, use `stats` instead of a script.
- **Don't open the pages that `photos`, `details`, `comps`, `compare`, `mls-report` and `chart` build** (under `~/.cache/reso_plugin/`) with Read, Grep or shell commands. They're for the user's browser. Report the path and counts the command printed. The plugin's guard hook blocks reading those folders.
- **Don't look at, download or describe photos** unless the user asks.
- **For comparison reports,** summarize differences by field name and count. Don't quote remarks from them.

## Comparing two feeds

Use these when the user wants to check one MLS connection against another, e.g. an aggregator such as CDL against the native MLS feed. Both MLSs must already be set up (see `reso-plugin list`). The active MLS doesn't change.

- **One listing** ("compare 85 Sedgewick between CDL and CRMLS", "how does this listing differ in the two feeds?"):
  ```bash
  reso-plugin compare OC26210043 --mls CRMLS --mls CDL
  ```
  The first `--mls` is the **baseline**, so put the reference feed first (usually the MLS's own feed, e.g. CRMLS). This opens a page in the browser. Summary cards show counts of **different**, **only in A**, **only in B**, **same value, different format**, **system fields** (keys, IDs and timestamps each system assigns, so expected to differ) and **same**. Then come both photo strips, and a GitHub-style diff of every field that differs: red (−) for what the baseline has and the other feed lacks, green (+) for what the other feed adds, one chip per value in list fields, and only the changed characters or words highlighted in text. It has a Split/Unified toggle. Summarize the counts and the most notable differences for the user.
- **Many listings** ("compare all active listings in Irvine between CDL and CRMLS", "write a comparison report"):
  ```bash
  reso-plugin compare-report --mls CDL --mls CRMLS --eq City=Irvine --eq StandardStatus=Active \
    --output ~/analysis/report.md --save-data ~/analysis/report_data
  ```
  Choose the listings with the usual search filters, or with `--ids ID1,ID2` or `--ids-file FILE`. It pulls the listings from both feeds and matches them on `ListingId`. Listings missing from one feed are looked up in the other by MLS number to explain why (e.g. a status change not yet received, with how long it's been; the listing being hidden from internet display; or not being in that feed at all). Then it writes a Markdown report covering the summary, missing listings, status mismatches, the fields that differ most often, list values present in only one feed, and fields filled in by only one feed.
  - Save the report where the user keeps their analysis, if they've said where. Otherwise it goes in the current folder. `--save-data DIR` keeps the raw records from both feeds.
  - `--max N` caps listings per feed (default 2,000). For a broad query, run `count` first and confirm with the user before a very large pull.
  - Afterwards, read the report and summarize the key findings for the user, along with the report's path.
- **MLS comparison report** ("compare CRMLS and CDL-BO by finding five recently updated listings in Irvine and generating a report", "which MLS is faster for…"):
  ```bash
  reso-plugin mls-report --mls CRMLS --mls CDL-BO --eq City=Irvine --top 5 \
    --prompt "Compare CRMLS and CDL-BO by finding five recently updated listings in Irvine and generating a report"
  ```
  Runs the **same query** on both MLSs (search filters as usual; `--top` defaults to 5, at most 25; `--orderby` defaults to `ModificationTimestamp desc`, i.e. most recently updated) and times each round trip, after signing in so sign-in isn't counted. It writes an HTML report and opens it in the browser: the title, the **prompt** (pass the user's request word for word with `--prompt`), each MLS's name with its full query URL and round-trip time in ms, the time difference and which MLS was faster, then the red/green diff for each listing. Only listings **both** MLSs have are compared: the baseline's results come first, any the second MLS doesn't have are skipped (`skipped_not_in_b` in the output), and the baseline's next matches take their places. Mention skipped listings, and any `note` saying fewer were found than asked for. The command prints the report path, both URLs and times, and per-listing diff counts. Summarize those for the user; don't open the report. Put the reference feed first, as with `compare`.
  - **PDF:** with Google Chrome installed, the report is also saved as a PDF (`pdf` in the output), one listing per page, with the photos captured. Google Drive displays PDFs but shows HTML as code, so the PDF is the version to share. `--no-pdf` skips it.
- **Copying a report to Google Drive** ("copy this report to my Google Drive"):
  ```bash
  reso-plugin copy-report                # the newest mls-report's PDF
  reso-plugin copy-report /path/to/report.html
  ```
  This copies the report's **PDF** into the user's Drive folder on this computer, and Google Drive for desktop syncs it. Only the PDF is copied, since Drive shows HTML files as code; add `--with-html` only if the user asks for the HTML too. Its contents are never printed. If the report has no PDF (Chrome missing), say so instead of copying the HTML. If no folder is set yet, ask the user which folder to use: it should be inside their Google Drive for desktop folder (usually `~/Library/CloudStorage/GoogleDrive-<account>/My Drive/...`). Then set it with `reso-plugin settings drive-folder "<PATH>"` and copy. **Never upload a report through a Google Drive connector or any other tool**: that would mean reading its remarks and photo links (see **Protected listing content**).

## Summary numbers (stats)

For questions answered by a few numbers about many listings ("what's the median sold price in Irvine this year?", "average days on market by month", "how many active listings per city?", "the 25th and 75th percentile price of condos vs houses"), use `reso-plugin stats`. **Don't pull the records with `search --all` and compute in a script**: `stats` fetches every match itself, with only the fields it needs, uses tested math (the same as `chart`), and prints only the summary numbers, never the listings.

```bash
reso-plugin stats --eq City=Irvine --eq StandardStatus=Closed --ge CloseDate=2026-01-01 --value ClosePrice
reso-plugin stats --eq City=Irvine --eq StandardStatus=Closed --ge CloseDate=2025-01-01 \
  --value ClosePrice --by CloseDate:month --agg count,median,p25,p75
reso-plugin stats --eq StandardStatus=Active --by City --limit 15                    # listings per city
reso-plugin stats --eq City=Irvine --eq StandardStatus=Closed --ge CloseDate=2026-01-01 \
  --value DaysOnMarket --by PropertySubType --agg count,median,avg
```

- **Filters:** the same as `search`; the resource defaults to `Property`. Don't pass `--select`, `--all` or `--top`. It reads every match up to `--max` (10,000 by default). If a note says it stopped at the limit, say the numbers cover only part of the matches, and offer to raise `--max` (run `count` first for a very broad question).
- **`--value FIELD`:** the number to summarize (e.g. `ClosePrice`, `DaysOnMarket`, `LivingArea`). Without it, `stats` only counts listings.
- **`--agg`:** a comma-separated list of `count`, `median`, `avg`, `min`, `max`, `sum` and percentiles such as `p10`, `p25`, `p75`, `p90`. With `--value`, the default is `count,median,avg,min,max`.
- **`--by FIELD`** groups by a field's values (largest groups first, at most `--limit`, 25 by default). **`--by DATEFIELD:PERIOD`** groups a date field by `day`, `week`, `month`, `quarter` or `year`, in date order.
- **`--series FIELD`** splits each `--by` group again, e.g. `--series PropertySubType` for condos vs houses.
- **`--output FILE.csv`** (or `.json`) saves the whole table, every row, e.g. when the user wants it in a spreadsheet. It then prints only a summary (`columns`, `rows_saved` and the `saved` path), not the rows. Printed tables stop at 400 rows, so use `--output` for long tables (e.g. one row per agent).
- For a **single total** with no other numbers, `reso-plugin count` is cheaper: it downloads no records.

The output lists the `columns` and one entry per row in `rows`, plus `records` (how many matched) and `counted` (how many had the value). Present the rows as a table, mention any `notes` (left-out records, the `--max` limit, groups not shown), and say "median" rather than "average" when that's what you used. When the user wants to see the trend rather than read numbers, offer a `chart` with the same options.

## Charts

When the user asks for a chart, graph or plot of listings ("chart the monthly median sold price in Costa Mesa over three years", "show me a histogram of list prices in Irvine", "plot price against square feet"), use `reso-plugin chart`. It fetches every matching record itself, with only the chart's fields, draws the chart into a page and opens it in the user's browser. **Don't fetch the data with `search` and draw the chart yourself**, and don't use an artifact or another charting tool: with `chart`, the listing data never passes through the conversation, and big result sets cost nothing.

```bash
reso-plugin chart --eq "City=Costa Mesa" --eq StandardStatus=Closed --eq PropertySubType=SingleFamilyResidence \
  --ge CloseDate=2023-12-01 --x CloseDate --y ClosePrice --agg median --by month \
  --title "Median sold price, single-family homes, Costa Mesa"
reso-plugin chart --eq City=Irvine --eq StandardStatus=Active --type histogram --x ListPrice --bins 25
reso-plugin chart --eq City=Irvine --eq StandardStatus=Closed --ge CloseDate=2025-06-01 --type scatter --x LivingArea --y ClosePrice --series PropertySubType
reso-plugin chart --eq StandardStatus=Active --type bar --x City --limit 15            # listings per city
reso-plugin chart --eq City=Irvine --eq StandardStatus=Closed --type box --x PropertySubType --y ClosePrice
```

- **Filters:** the same as `search` (`--eq`, `--ge`, …, or `--filter`). The resource defaults to `Property`. Don't pass `--select`, `--all` or `--top`: the command picks its own fields and fetches every page, up to `--max` (10,000 by default; run `count` first for a very broad chart and confirm before raising it).
- **`--x`** (required) and **`--y`**: the fields to plot, by their RESO names (check them with `fields`). Dates on `--x` work with `--by`.
- **`--type`:** `line` (the default with `--by`), `bar` (the default otherwise), `scatter` (one point per listing; needs `--y`), `pie`, `box` (the spread of `--y` for each `--x` group: lowest, quartiles, median, highest) or `histogram` (listings counted in `--bins` equal ranges of `--x`).
- **`--agg`:** `count` (the default without `--y`), `avg` (the default with `--y`), `median`, `sum`, `min` or `max`. Prefer `median` for prices.
- **`--by`:** `day`, `week`, `month`, `quarter` or `year`, to group a date `--x` into periods.
- **`--series FIELD`:** one line or set of bars (or scatter colour) per value of FIELD, e.g. `PropertySubType` to compare condos and houses. At most 8 series are shown.
- **`--limit N`:** how many categories a bar, box or pie chart shows (25 by default; the largest are kept, and a pie folds the rest into "Other").
- **`--title`:** give a short, specific title in plain words. Without it, one is made from the field names.
- **For a sold-price trend**, filter on closed sales (`StandardStatus=Closed`, leaving out leases as described under **Important Notes**) and a `CloseDate` range, and chart `ClosePrice` by `CloseDate`. For active listings, use `ListPrice`.

The command prints only a summary: the chart type, fields, how many records matched and were charted, how many points were drawn, any `notes` (e.g. records without a value, groups left out, or the `--max` limit), and the page's path. Tell the user what the chart shows and mention the notes. You can't see the numbers, so don't describe trends or values; if they want numbers in the conversation, run `count` or a small `search` with `--select`. Like the other pages, don't open it (`opened: false` means give them the path), and don't publish it.

### Charting a table of numbers you worked out (`--data`)

When the numbers to chart are already worked out — agent transaction cohorts, new listings per weekday, daily new-listing counts, per-agent sale-to-list ratios, a `stats` table — save them to a `.csv` or `.json` file and chart that file with `chart --data`. **Never hand-build an HTML, SVG or artifact chart**, and don't use another charting library: `--data` draws with the same bundled Apache ECharts (offline, light/dark, tooltips, a data table, `$` on money columns), asks no MLS server, and prints only a summary, so the table's values never need to pass through the conversation.

```bash
reso-plugin stats --eq StandardStatus=Closed --ge CloseDate=2025-01-01 --by CloseDate:month --value ClosePrice --output monthly.csv
reso-plugin chart --data monthly.csv --x "CloseDate (month)" --y median --title "Median sold price by month"
reso-plugin chart --data cohorts.csv --type bar --x Cohort --y 2023,2024,2025 --title "Agents by closed sales per year"
reso-plugin chart --data daily-new.csv --type calendar --x Date --y NewListings --title "New listings per day"
reso-plugin chart --data agent-ratios.csv --type "dot plot" --x Agent --y SaleToOriginalList --title "Sold price ÷ original list price, by agent"
```

- **Build the file without printing the values:** `stats --output FILE.csv` (every row is saved), or a script over a file saved with `search --output` that writes a small CSV (one row per category/date, columns of numbers; or long format with a category column for `--series`). Keep remarks, photo and tour fields out: a table with a protected column (e.g. `PublicRemarks`, `Media`) is refused.
- **Columns:** `--x COL` (categories, dates, or the first number), `--y COL[,COL…]` (several columns become several series on one axis), `--series COL` (long format: one series per value of COL), `--value COL` (the colour of a heatmap or calendar, the size in a treemap, the weight of a sankey/graph link), `--source`/`--target` (flows). Column names are matched case-insensitively; leave them out and they're inferred.
- **Pick the type yourself by default:** leave `--type` off and the command chooses from the table's shape, and says so in `type_chosen` and `why` (e.g. daily dates over many months → `calendar`; dates → `line`; a few categories and one number → `bar`; several rows per category → `strip` dot plot; two number columns → `scatter`; source/target columns → `sankey`, or `graph` if the flows loop; two category columns and a number → `heatmap`). Name a type when you know better.
- **When the user names a chart type from the ECharts gallery**, map it to `--type` and try it. Accepted names (case-insensitive, spaces or dashes optional): `line`, `bar` (grouped), `stacked bar`, `horizontal bar`, `area`, `stacked area`, `pie`, `donut`, `rose`, `scatter`, `strip`/`dot plot`, `boxplot`, `histogram` (`--bins N`), `heatmap`, `calendar` (calendar heatmap), `funnel`, `treemap`, `sunburst`, `graph`/`network`, `sankey`, `radar`, `gauge`, `parallel`, `themeRiver`/`streamgraph`, `candlestick`, `waterfall`, plus common synonyms. An unknown name fails with a "did you mean" and the list. **If a type truly can't fit the data** (e.g. `map` needs map shapes that aren't bundled, a sankey can't loop back, a calendar needs daily dates), the error says why; tell the user that and suggest the nearest type it names.
- **If the user asks what styles of chart can be made,** give them the ECharts examples gallery, https://echarts.apache.org/examples/en/index.html, and tell them to just include the chart's name in their request (e.g. "as a sunburst", "make it a calendar heatmap").
- **Text:** `--title` (short and specific; without it one is made from the column names), `--subtitle` (defaults to the file name), `--note TEXT` (a footnote under the chart, e.g. how the numbers were counted), `--tiles FILE.json` (optional headline numbers above the chart: `{"Label": value, …}` or `[{"label", "value", "note"}]`).
- **Not with `--data`:** search filters, `--max`, `--agg`, `--by`, `--limit` and a resource name are refused, since nothing is fetched; filter and group when you build the table.

The summary has the chart type (and `type_chosen`/`why` when it was picked), the file, the row count, the `columns` used, any `notes` (e.g. series or slices left out, columns on very different scales), and the page's path. As with listing charts, don't open the page; describe what it shows from what you already know about the table.

## Comparable sales (comps)

When the user asks for comps ("show me comps for this listing", "what are similar homes selling for?", "what's 85 Sedgewick worth?"):

```bash
reso-plugin comps OC26210043                    # defaults: last 6 months, within 1 mile, top 10
reso-plugin comps OC26210043 --months 12 --radius 2 --max 15
```

- **The search:** closed sales of the same property type and subtype, within the radius, closed within the period, with living area within ±25% and bedrooms within ±1. Results are ranked by similarity (distance, size, bedrooms, how recent). If fewer than 3 turn up, the search automatically widens once, doubling both the radius and the period.
- **The page:** opens in the browser with the subject listing, a **value range** (median and middle-half price per sq ft × the subject's sq ft), a map with the subject and numbered comps, and a table (photo, address, sold date, sold and list price, beds/baths, sq ft, $/sq ft, distance). The command also builds a details page for the subject and each comp, and the subject's heading and each comp's address and photo link to it, so the user can open any of them from the comps page. If the user asks for details of a comp, point them to those links instead of running `details`. `--no-details` skips building them.
- **Afterwards,** summarize the range and the closest comps for the user. Always say it's a rough price-per-sq-ft estimate, **not an appraisal**. Point out when the comps are mostly larger or smaller than the subject, since price per sq ft falls as size rises, which skews the range.

## Saving and exporting results

When the user asks to save, export or download results, or wants them "in a spreadsheet", "in Excel" or "as a file":

- **Re-run the query with `--output FILE`. Never write the results file yourself**, e.g. with the Write tool or by copying results from earlier output. The CLI writes the server's exact data, which never has to pass through the conversation.
- **Pick the format from the request.** Spreadsheet, Excel or CSV means a `.csv` file (one row per listing, one column per field). Otherwise use `.json`. Choose a descriptive file name (e.g. `irvine-active-2026-11-24.csv`) unless the user gave one. Relative paths are saved in the folder Claude Code is running in.
- **Use `--all` when they want every match** ("all active listings in Irvine"). Without it, only the first page is saved. `--all` stops at 10,000 records by default. Before a very large export, run `count` first, tell the user how many records match, and raise the limit with `--max N` if they confirm.
- **Use `--select`** to limit the columns when the user only wants certain fields, which makes the spreadsheet easier to read. Leave it off when they want every field.
- **Afterwards, report** the full path of the saved file, how many records were saved, and any `note` from the output (e.g. that more matches exist).

## Query Strategy

When the user asks about real estate listings:

1. **First run**: Call `reso-plugin resources` to discover what resources the MLS exposes.
2. **Discover fields**: Call `reso-plugin fields RESOURCE --match PATTERN` to find relevant field names.
3. **Query**: Use `reso-plugin search` with structured filters (`--eq`, `--ge`, etc.) and `--top` to limit results.
4. **Always use --top**: Limit results to avoid overwhelming output. Start with 5-10 results.
5. **Always use --select**: Request only the fields the answer needs, e.g. `--select CloseDate,ClosePrice` for a price trend, or `--select ListingId,ListPrice,BedroomsTotal,City` for a short list. This matters most with `--all` and with results you analyze in a script rather than show in full, where full records can be hundreds of fields each. Fetch full records only when the user wants a listing's details or you don't yet know which fields matter. If a server rejects `$select` (HTTP 400), retry without it and say so.
6. **Iterate**: If the user needs more detail on a specific listing, use `reso-plugin get` with its key.
7. **Numbers about many listings**: use `stats` (a table of counts, medians, percentiles, grouped as needed), `count` (one total) or `chart` (a picture), not `search --all` and a script. To picture a table you've already worked out, save it and use `chart --data`. They read every match without bringing the listings into the conversation.

## Debug mode

The user can turn on debug mode with `/reso-plugin:debug on` or by asking ("turn debug on"). While it's on, every `reso-plugin` command that contacts an MLS server ends its stderr with a Markdown report that starts and ends with a `---` line, like this:

```markdown
---

**🔧 Debug · CRMLS** · 1 request · 412 ms on the network · 530 ms total

| # | Request | Status | Time | Records | Size |
|---|---|---|---|---|---|
| 1 | Query | ✅ 200 | 412 ms | 10 of 1,025 · 8 fields · more pages | 6.1 KB |

1. GET `https://api.cotality.com/trestle/odata/Property?$filter=City eq 'Irvine'&$top=10`

---
```

- **Show every report.** After your answer, paste each command's report into your reply exactly as printed, from the first `---` to the last, as plain Markdown so it renders. Never put it inside a code block. One report per command, in the order they ran. Don't summarize, reformat, shorten or merge them, and don't leave any out, including reports from commands whose output you only used to work out the answer.
- **Keep stderr visible.** Never send stderr to `/dev/null` while debug mode may be on, or the report is lost.
- **It holds no listing content.** The report has URLs, timings, counts and sizes only, so showing it never reveals protected fields. Credentials in URLs are already replaced with REDACTED.
- If no report appears, the command didn't contact the server (for example, `reso-plugin` or `use`), or debug mode is off.

## Important Notes

- **Closed leases aren't sales.** A rental that's been leased is also `StandardStatus=Closed`, and its `ClosePrice` is the monthly rent. For any question about sales (sold prices, sales volume, agent production, "sold listings"), add `--ne PropertyType=ResidentialLease --ne PropertyType=CommercialLease` (check the feed's values with `fields`/metadata if those are rejected), and say so in your answer. Only include leases when the user asks about rentals.
- **Stale metadata:** if a field or resource the user expects is missing (e.g. `Property X not found`, or `fields` doesn't list it), the cached metadata may be out of date. Run `reso-plugin refresh` to re-download it, then retry.
- **Busy servers:** `reso-plugin` retries throttled (HTTP 429) or briefly unavailable (502/503/504) requests on its own, and prints "retrying..." on stderr. You don't need to retry yourself. If it still fails after its retries, tell the user the server is busy and suggest trying again later.
- **Auth errors** (`Access denied`, 401/403): suggest `/reso-plugin:use` to check the MLSs (the token may have expired) and `/reso-plugin:setup` to replace the credentials.
- Field names use RESO Data Dictionary CamelCase (e.g., `ListPrice`, `BedroomsTotal`, not `list_price`)
- **`--filter` and structured flags are mutually exclusive**: When `--filter` is present, all `--eq`/`--ge`/etc. are ignored. Plan your queries accordingly.
- **Standing filters:** an MLS can have saved filters (shown as `filters` in `reso-plugin list`) that `reso-plugin` ANDs into every query to it, including `--filter`, `count`, `get` and the comparison commands. So results and counts are already limited, e.g. to one source MLS on a nationwide feed. Don't repeat them in your own filters. If the user asks why a listing is missing, check whether a standing filter excludes it. To change them, use `/reso-plugin:use`.
- JSON output goes to stdout; format it nicely when presenting to the user (table format preferred).

For detailed RESO field names and common query patterns, see [reference.md](reference.md).
