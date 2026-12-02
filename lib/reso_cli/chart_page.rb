require "cgi"
require "json"

module ResoCli
  # HTML page for `reso-plugin chart`, drawn with Apache ECharts.
  #
  # The ECharts library (vendor/echarts/echarts.min.js, Apache License 2.0) is written into each
  # page, so a chart opens offline, keeps working after the plugin updates, and can be copied or
  # emailed as one file. The chart data goes in as JSON; a small script turns it into ECharts
  # options, with number formatting, a light or dark theme to match the system, zooming on long
  # axes, and a table of the numbers below the chart.
  module ChartPage
    ECHARTS_PATH = File.join(APP_ROOT, "vendor", "echarts", "echarts.min.js")
    ECHARTS_VERSION = "6.1.0"
    # Fields whose values are money, for $ formatting
    MONEY = /(Price|Amount|Fee|Tax|Assessed|Rent|Value|Income|Expense|Cost)/i

    AGG_WORDS = { "count" => "Number of listings", "sum" => "Total", "avg" => "Average", "median" => "Median",
                  "min" => "Lowest", "max" => "Highest" }.freeze

    # The page's look, shared by listing charts and --data charts
    STYLE = <<~CSS.freeze
      :root { color-scheme: light dark; --bg: #fff; --fg: #1f2328; --muted: #656d76; --line: #d0d7de; --panel: #f6f8fa; }
      @media (prefers-color-scheme: dark) { :root { --bg: #0d1117; --fg: #e6edf3; --muted: #8d96a0; --line: #30363d; --panel: #161b22; } }
      * { box-sizing: border-box; }
      body { margin: 0; font: 15px/1.45 -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; background: var(--bg); color: var(--fg); }
      main { max-width: 1200px; margin: 0 auto; padding: 28px 24px 40px; }
      h1 { font-size: 24px; margin: 0 0 4px; }
      .sub { color: var(--muted); margin: 0 0 18px; }
      #chart { width: 100%; height: min(70vh, 620px); min-height: 360px; border: 1px solid var(--line); border-radius: 12px; }
      .notes { margin: 12px 0 0; padding-left: 18px; color: var(--muted); }
      details { margin-top: 22px; }
      summary { cursor: pointer; font-weight: 600; }
      .table-wrap { overflow-x: auto; margin-top: 10px; }
      table { border-collapse: collapse; font-size: 13px; }
      th, td { border-bottom: 1px solid var(--line); padding: 6px 12px; text-align: right; white-space: nowrap; }
      th:first-child, td:first-child { text-align: left; }
      th { background: var(--panel); position: sticky; top: 0; }
      footer { margin-top: 28px; color: var(--muted); font-size: 12px; }
      .noscript { padding: 20px; }
      .tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(160px, 1fr)); gap: 12px; margin: 0 0 16px; }
      .tile { border: 1px solid var(--line); border-radius: 10px; padding: 10px 14px; }
      .tile .label { color: var(--muted); font-size: 13px; }
      .tile .value { font-size: 24px; font-weight: 600; font-variant-numeric: tabular-nums; }
      .tile .note { color: var(--muted); font-size: 12px; }
      .footnote { margin: 10px 0 0; color: var(--muted); font-size: 13px; }
    CSS

    module_function

    # A readable title from the chart options, e.g. "Median ClosePrice by month of CloseDate"
    def default_title(spec)
      x = humanize(spec[:x])
      y = spec[:y] && humanize(spec[:y])
      case spec[:type]
      when "scatter"   then "#{y} vs #{x}"
      when "histogram" then "Listings by #{x}"
      when "box"       then "#{y} by #{spec[:by] ? "#{spec[:by]} of #{x}" : x}"
      else
        what = spec[:agg] == "count" ? AGG_WORDS["count"] : "#{AGG_WORDS[spec[:agg]]} #{y}"
        "#{what} by #{spec[:by] ? "#{spec[:by]} of #{x}" : x}"
      end + (spec[:series] ? ", by #{humanize(spec[:series])}" : "")
    end

    # "ClosePrice" -> "Close Price"
    def humanize(field)
      field.to_s.gsub(/([a-z\d])([A-Z])/, '\1 \2').gsub(/([A-Z]+)([A-Z][a-z])/, '\1 \2')
    end

    # How many values the chart draws, for the command's summary
    def point_count(data)
      case data[:kind]
      when :category  then data[:series].sum { |s| s[:values].compact.size }
      when :pie       then data[:slices].size
      when :points    then data[:series].sum { |s| s[:points].size }
      when :histogram then data[:bins].size
      when :box       then data[:boxes].size
      end
    end

    def html(data, spec, title:, mls_name:, filters:, resource: "Property", generated_at: Time.now)
      h = ->(s) { CGI.escapeHTML(s.to_s) }
      config = {
        kind: data[:kind], type: spec[:type], title: title,
        x: humanize(spec[:x]), y: spec[:y] && humanize(spec[:y]),
        yLabel: y_label(spec), series: spec[:series] && humanize(spec[:series]),
        money: { x: money?(spec[:x]) && !%w[count].include?(spec[:agg]) && %w[scatter histogram].include?(spec[:type]),
                 y: spec[:agg] != "count" && money?(spec[:y]) },
        data: data.except(:notes, :records, :used, :skipped)
      }
      # JSON inside <script>: escape "</" so a value can never close the tag
      json = JSON.generate(config).gsub("</", "<\\/")
      subtitle = [mls_name, resource, filters.to_s.empty? ? "all listings" : filters,
                  "#{DetailPage.commas(data[:used])} of #{DetailPage.commas(data[:records])} records charted"].join(" · ")

      <<~HTML
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>#{h.(title)}</title>
        <style>#{STYLE}</style>
        </head>
        <body>
        <main>
          <h1>#{h.(title)}</h1>
          <p class="sub">#{h.(subtitle)}</p>
          <div id="chart" role="img" aria-label="#{h.(title)}"><noscript><p class="noscript">This chart needs JavaScript.</p></noscript></div>
          #{data[:notes].any? ? %(<ul class="notes">#{data[:notes].map { |n| "<li>#{h.(n)}</li>" }.join}</ul>) : ''}
          <details>
            <summary>Data</summary>
            <div class="table-wrap"><table id="data"></table></div>
          </details>
          <footer>
            Source: #{h.(mls_name)} via RESO Web API · Retrieved #{h.(generated_at.utc.strftime('%b %-d, %Y, %-I:%M %p UTC'))} ·
            Information deemed reliable but not guaranteed. Generated by the MLS plugin for Claude Code, drawn with Apache ECharts #{ECHARTS_VERSION}.
          </footer>
        </main>
        <script>#{echarts_js}</script>
        <script>
        #{CHART_SCRIPT.sub('__CONFIG__', json)}
        </script>
        </body>
        </html>
      HTML
    end

    def money?(field)
      !field.nil? && MONEY.match?(field.to_s)
    end

    def y_label(spec)
      case spec[:type]
      when "histogram" then "Listings"
      when "scatter", "box" then humanize(spec[:y])
      else spec[:agg] == "count" ? AGG_WORDS["count"] : "#{AGG_WORDS[spec[:agg]]} #{humanize(spec[:y])}"
      end
    end

    def echarts_js
      File.read(ECHARTS_PATH).gsub("</script", "<\\/script")
    end

    # Turns the config into ECharts options, and fills in the data table
    CHART_SCRIPT = <<~'JS'.freeze
      (function () {
        var cfg = __CONFIG__;
        var d = cfg.data;
        var dark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
        var el = document.getElementById("chart");
        var chart = echarts.init(el, dark ? "dark" : null, { renderer: "canvas" });

        var num = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
        var money = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", maximumFractionDigits: 0 });
        var compact = new Intl.NumberFormat("en-US", { notation: "compact", maximumFractionDigits: 1 });
        var fmt = function (v, isMoney) { return v == null ? "—" : (isMoney ? money.format(v) : num.format(v)); };
        var axisFmt = function (isMoney) { return function (v) { return (isMoney ? "$" : "") + compact.format(v); }; };
        var dateFmt = function (ms) { return new Date(ms).toISOString().slice(0, 10); };

        var base = {
          backgroundColor: "transparent",
          textStyle: { fontFamily: "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif" },
          grid: { left: 24, right: 32, top: 48, bottom: 56, containLabel: true },
          toolbox: { right: 16, feature: { saveAsImage: { title: "Save as image", name: cfg.title } } },
          animationDuration: 600
        };
        var option, rows = [], head = [];

        if (d.kind === "category") {
          var many = d.labels.length > 24;
          option = Object.assign(base, {
            legend: d.series.length > 1 ? { top: 10, left: "center", type: "scroll", width: "70%" } : undefined,
            tooltip: { trigger: "axis", valueFormatter: function (v) { return fmt(v, cfg.money.y); } },
            xAxis: { type: "category", data: d.labels, name: cfg.x, nameLocation: "middle", nameGap: 34,
                     axisLabel: { hideOverlap: true } },
            yAxis: { type: "value", name: cfg.yLabel, axisLabel: { formatter: axisFmt(cfg.money.y) } },
            dataZoom: many ? [{ type: "inside" }, { type: "slider", height: 18, bottom: 8 }] : undefined,
            series: d.series.map(function (s) {
              return { name: s.name == null ? cfg.yLabel : String(s.name), type: cfg.type, data: s.values,
                       smooth: false, showSymbol: d.labels.length <= 60, connectNulls: false,
                       barMaxWidth: 48, emphasis: { focus: "series" } };
            })
          });
          if (many) option.grid.bottom = 72;
          head = [cfg.x].concat(d.series.map(function (s) { return s.name == null ? cfg.yLabel : String(s.name); }));
          rows = d.labels.map(function (l, i) {
            return [l].concat(d.series.map(function (s) { return fmt(s.values[i], cfg.money.y); }));
          });
        } else if (d.kind === "pie") {
          option = Object.assign(base, {
            tooltip: { trigger: "item", formatter: function (p) { return p.name + ": " + fmt(p.value, cfg.money.y) + " (" + p.percent + "%)"; } },
            legend: { type: "scroll", orient: "vertical", left: 16, top: 48, bottom: 16 },
            series: [{ type: "pie", radius: ["38%", "70%"], center: ["60%", "55%"], itemStyle: { borderRadius: 6, borderColor: dark ? "#0d1117" : "#fff", borderWidth: 2 },
                       label: { formatter: "{b}: {d}%" },
                       data: d.slices.map(function (s) { return { name: String(s[0]), value: s[1] }; }) }]
          });
          head = [cfg.x, cfg.yLabel];
          rows = d.slices.map(function (s) { return [s[0], fmt(s[1], cfg.money.y)]; });
        } else if (d.kind === "points") {
          var xFmt = d.x_time ? dateFmt : function (v) { return fmt(v, cfg.money.x); };
          option = Object.assign(base, {
            legend: d.series.length > 1 ? { top: 10, left: "center", type: "scroll", width: "70%" } : undefined,
            tooltip: { trigger: "item", formatter: function (p) {
              return (p.seriesName && d.series.length > 1 ? p.seriesName + "<br>" : "") +
                cfg.x + ": " + xFmt(p.value[0]) + "<br>" + cfg.y + ": " + fmt(p.value[1], cfg.money.y);
            } },
            xAxis: d.x_time ? { type: "time", name: cfg.x, nameLocation: "middle", nameGap: 34 }
                            : { type: "value", name: cfg.x, nameLocation: "middle", nameGap: 34, scale: true, axisLabel: { formatter: axisFmt(cfg.money.x) } },
            yAxis: { type: "value", name: cfg.y, scale: true, axisLabel: { formatter: axisFmt(cfg.money.y) } },
            dataZoom: [{ type: "inside", xAxisIndex: 0 }, { type: "inside", yAxisIndex: 0 }],
            series: d.series.map(function (s) {
              return { name: s.name == null ? cfg.y : String(s.name), type: "scatter", data: s.points,
                       symbolSize: s.points.length > 1000 ? 4 : 7, large: s.points.length > 2000,
                       itemStyle: { opacity: 0.7 }, emphasis: { focus: "series" } };
            })
          });
          head = [cfg.x, cfg.y].concat(d.series.length > 1 ? [cfg.series] : []);
          d.series.forEach(function (s) {
            s.points.slice(0, 2000).forEach(function (p) {
              rows.push([xFmt(p[0]), fmt(p[1], cfg.money.y)].concat(d.series.length > 1 ? [s.name] : []));
            });
          });
        } else if (d.kind === "histogram") {
          var label = function (b) { return axisFmt(cfg.money.x)(b.from) + "–" + axisFmt(cfg.money.x)(b.to); };
          option = Object.assign(base, {
            tooltip: { trigger: "axis", formatter: function (ps) {
              var b = d.bins[ps[0].dataIndex];
              return fmt(b.from, cfg.money.x) + " – " + fmt(b.to, cfg.money.x) + "<br>" + num.format(b.count) + " listings";
            } },
            xAxis: { type: "category", data: d.bins.map(label), name: cfg.x, nameLocation: "middle", nameGap: 34, axisLabel: { hideOverlap: true } },
            yAxis: { type: "value", name: "Listings" },
            series: [{ type: "bar", data: d.bins.map(function (b) { return b.count; }), barCategoryGap: "4%" }]
          });
          head = [cfg.x + " from", "to", "Listings"];
          rows = d.bins.map(function (b) { return [fmt(b.from, cfg.money.x), fmt(b.to, cfg.money.x), num.format(b.count)]; });
        } else if (d.kind === "box") {
          var names = ["Lowest", "Lower quartile", "Median", "Upper quartile", "Highest"];
          option = Object.assign(base, {
            tooltip: { trigger: "item", formatter: function (p) {
              var v = d.boxes[p.dataIndex];
              return "<b>" + d.labels[p.dataIndex] + "</b> (" + num.format(d.sizes[p.dataIndex]) + " listings)<br>" +
                names.map(function (n, i) { return n + ": " + fmt(v[i], cfg.money.y); }).join("<br>");
            } },
            xAxis: { type: "category", data: d.labels, name: cfg.x, nameLocation: "middle", nameGap: 34, axisLabel: { hideOverlap: true } },
            yAxis: { type: "value", name: cfg.y, scale: true, axisLabel: { formatter: axisFmt(cfg.money.y) } },
            series: [{ type: "boxplot", data: d.boxes, boxWidth: [12, 56], itemStyle: { color: "rgba(84, 112, 198, 0.22)", borderColor: "#5470c6", borderWidth: 1.5 } }]
          });
          head = [cfg.x, "Listings"].concat(names);
          rows = d.labels.map(function (l, i) {
            return [l, num.format(d.sizes[i])].concat(d.boxes[i].map(function (v) { return fmt(v, cfg.money.y); }));
          });
        }

        if (option.legend) option.grid.top = 72;
        // ECharts treats a key set to undefined as an option to merge, so leave unused ones out
        Object.keys(option).forEach(function (k) { if (option[k] === undefined) delete option[k]; });
        chart.setOption(option);
        window.addEventListener("resize", function () { chart.resize(); });

        var table = document.getElementById("data");
        var tr = document.createElement("tr");
        head.forEach(function (h) { var th = document.createElement("th"); th.textContent = h; tr.appendChild(th); });
        table.appendChild(tr);
        rows.forEach(function (r) {
          var row = document.createElement("tr");
          r.forEach(function (c) { var td = document.createElement("td"); td.textContent = c == null ? "—" : c; row.appendChild(td); });
          table.appendChild(row);
        });
      })();
    JS

    # -- Pages for `chart --data`: a table the caller worked out, drawn with any DataChart type --

    def data_html(built, spec, title:, subtitle:, source:, rows:, note: nil, tiles: nil, generated_at: Time.now)
      h = ->(s) { CGI.escapeHTML(s.to_s) }
      config = { title: title, type: spec[:type], option: built[:option], meta: built[:meta], table: built[:table] }
      json = JSON.generate(config).gsub("</", "<\\/")
      tile_html = Array(tiles).map do |t|
        v = t[:value]
        shown = if v.is_a?(Numeric)
                  t[:money] ? DetailPage.money(v.round) : (v == v.round ? DetailPage.commas(v.round) : v.round(2).to_s)
                else
                  v.to_s
                end
        %(<div class="tile"><div class="label">#{h.(t[:label])}</div><div class="value">#{h.(shown)}</div>) +
          (t[:note] ? %(<div class="note">#{h.(t[:note])}</div>) : "") + "</div>"
      end.join

      <<~HTML
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>#{h.(title)}</title>
        <style>#{STYLE}</style>
        </head>
        <body>
        <main>
          <h1>#{h.(title)}</h1>
          <p class="sub">#{h.(subtitle)}</p>
          #{tile_html.empty? ? '' : %(<div class="tiles">#{tile_html}</div>)}
          <div id="chart" role="img" aria-label="#{h.(title)}"><noscript><p class="noscript">This chart needs JavaScript.</p></noscript></div>
          #{note.to_s.empty? ? '' : %(<p class="footnote">#{h.(note)}</p>)}
          #{built[:notes].any? ? %(<ul class="notes">#{built[:notes].map { |n| "<li>#{h.(n)}</li>" }.join}</ul>) : ''}
          <details>
            <summary>Data</summary>
            <div class="table-wrap"><table id="data"></table></div>
          </details>
          <footer>
            Data: #{h.(source)} (#{DetailPage.commas(rows)} rows) · Made #{h.(generated_at.utc.strftime('%b %-d, %Y, %-I:%M %p UTC'))} ·
            Generated by the MLS plugin for Claude Code, drawn with Apache ECharts #{ECHARTS_VERSION}.
          </footer>
        </main>
        <script>#{echarts_js}</script>
        <script>
        #{DATA_SCRIPT.sub('__CONFIG__', json)}
        </script>
        </body>
        </html>
      HTML
    end

    # Draws a DataChart option: fills in theme colours ("@token" strings), number formatters
    # ("_fmt" hints), tooltips and the data table, and redraws when the system theme changes.
    DATA_SCRIPT = <<~'JS'.freeze
      (function () {
        var cfg = __CONFIG__;
        var meta = cfg.meta || [];
        // Light and dark are each tuned: dark steps every hue up in lightness rather than inverting
        var TOKENS = {
          light: { bg: "#ffffff", fg: "#1f2328", muted: "#656d76", grid: "#eaedf0", axis: "#c9d1d9", panel: "#f6f8fa", empty: "#f1f3f5",
                   palette: ["#2f6fde", "#e8743b", "#1a9e74", "#8f5cd0", "#d14d7a", "#1597a8", "#b8900f", "#6b7480"],
                   seq: ["#e4edfb", "#a8c5f2", "#5d92e6", "#2f6fde", "#1b448c"] },
          dark:  { bg: "#0d1117", fg: "#e6edf3", muted: "#8d96a0", grid: "#21262d", axis: "#3a424c", panel: "#161b22", empty: "#161b22",
                   palette: ["#6ea4f7", "#f5995f", "#3ccc98", "#b48cf0", "#ef7fa4", "#40c2d4", "#e2be4a", "#a3acb7"],
                   seq: ["#14253f", "#1f4479", "#3570c8", "#6ea4f7", "#c4dbfd"] }
        };
        var FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif";

        var num = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
        var num3 = new Intl.NumberFormat("en-US", { maximumFractionDigits: 3 });
        var money0 = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", maximumFractionDigits: 0 });
        var money2 = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", minimumFractionDigits: 2, maximumFractionDigits: 2 });
        var compact = new Intl.NumberFormat("en-US", { notation: "compact", maximumFractionDigits: 1 });
        var DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        function F(v, k) {
          if (k === "text") return v == null ? "—" : String(v);
          if (k === "weekday") { var d = new Date(v + "T00:00:00"); return DAYS[d.getDay()] + " " + v; }
          if (k === "date") return typeof v === "number" ? new Date(v).toISOString().slice(0, 10) : String(v);
          if (v == null || v === "-" || v === "" || isNaN(v)) return v == null || v === "-" || v === "" ? "—" : String(v);
          v = Number(v);
          if (k === "money") return (Math.abs(v) >= 100 ? money0 : money2).format(v);
          if (k === "percent") return num.format(v) + "%";
          return (v !== 0 && Math.abs(v) < 1 ? num3 : num).format(v);
        }
        // Short axis labels: 1.2M, $450K, 0.97
        function C(k) {
          return function (v) {
            var s = Math.abs(v) >= 1000 ? compact.format(v) : (v !== 0 && Math.abs(v) < 1 ? num3 : num).format(v);
            return k === "money" ? (v < 0 ? "-$" + s.slice(1) : "$" + s) : k === "percent" ? s + "%" : s;
          };
        }
        function pick(p, idx) {
          var v = p && p.value !== undefined ? p.value : p;
          if (Array.isArray(v)) return v[idx == null ? v.length - 1 : idx];
          return v;
        }

        // Theme colours and formatter hints, filled in on a copy of the option
        function prepare(node, T, key, parent) {
          if (typeof node === "string" && node.charAt(0) === "@") {
            var t = node.slice(1);
            if (t.indexOf("total:") === 0) { var b = t.split(":"); return F(Number(b[1]), b[2]); }
            if (/^c\dsoft$/.test(t)) return T.palette[+t[1]] + "38";
            if (/^c\d$/.test(t)) return T.palette[+t[1]];
            return T[t] !== undefined ? T[t] : node;
          }
          if (Array.isArray(node)) return node.map(function (n) { return prepare(n, T, null, node); });
          if (!node || typeof node !== "object") return node;
          var out = {};
          Object.keys(node).forEach(function (k) {
            if (node[k] === null) return; // left out, not an option to merge
            if (k.charAt(0) !== "_") out[k] = prepare(node[k], T, k, node);
          });
          var f = node._fmt;
          if (key === "label" || key === "endLabel") {
            if (node._name) out.formatter = function (p) { return p.seriesName; };
            else if (f) out.formatter = function (p) { return F(pick(p, node._index), f); };
          } else if (key === "detail" || key === "axisLabel") {
            if (f) out.formatter = function (v) { return C(f)(v); };
            if (node._cats) out.formatter = function (v) { return node._cats[v] == null ? "" : node._cats[v]; };
          } else if (key === "visualMap" && f) {
            out.formatter = function (v) { return C(f)(v); };
          } else if (f && (node.type === "value" || node.dim !== undefined)) {
            out.axisLabel = Object.assign({}, out.axisLabel, { formatter: C(f) });
          }
          if (node._bins) {
            var fb = C(node._fmt);
            out.data = node._bins.map(function (b) { return fb(b[0]) + "–" + fb(b[1]); });
          }
          return out;
        }

        function axisTip(ps) {
          var head = ps[0].axisValueLabel != null ? ps[0].axisValueLabel : ps[0].name;
          var lines = ps.filter(function (p) { return p.seriesName !== "_base" && p.value !== "-" && p.value != null; }).map(function (p) {
            var m = meta[p.seriesIndex] || {};
            if (m.ohlc) {
              var v = p.value.slice(-4);
              return m.ohlc.map(function (n, i) { return n + ": <b>" + F(v[i], m.fmt) + "</b>"; }).join("<br>");
            }
            if (m.river) return p.marker + p.value[2] + "  <b>" + F(p.value[1], m.fmt) + "</b>";
            return p.marker + p.seriesName + "  <b>" + F(pick(p), m.fmt) + "</b>";
          });
          if (ps[0] && meta[ps[0].seriesIndex] && meta[ps[0].seriesIndex].river) head = F(ps[0].value[0], "date");
          return "<b>" + head + "</b><br>" + lines.join("<br>");
        }

        function itemTip(p) {
          var m = meta[p.seriesIndex] || {};
          var opt = cfg.option;
          if (m.tip) {
            var named = (opt.series || []).length > 1 && p.seriesName && p.seriesName !== "Median" && !/^series/.test(p.seriesName);
            return (named ? p.marker + "<b>" + p.seriesName + "</b><br>" : "") + m.tip.map(function (t) {
              var v = p.value[t[1]], k = t[2];
              if (k === "cat:x") v = [].concat(opt.xAxis)[0].data[v], k = "text";
              if (k === "cat:y") v = [].concat(opt.yAxis)[0].data[v], k = "text";
              return t[0] + ": <b>" + F(v, k) + "</b>";
            }).join("<br>");
          }
          if (m.flow) {
            return p.dataType === "edge" ? p.data.source + " → " + p.data.target + ": <b>" + F(p.data.value, m.fmt) + "</b>"
                                         : "<b>" + p.name + "</b>: " + F(p.value, m.fmt);
          }
          if (m.box) {
            var b = p.data.slice(-5), n = ["Lowest", "Lower quartile", "Median", "Upper quartile", "Highest"];
            return "<b>" + p.name + "</b>" + (m.sizes ? " (" + num.format(m.sizes[p.dataIndex]) + " rows)" : "") + "<br>" +
              n.map(function (x, i) { return x + ": " + F(b[i], m.fmt); }).join("<br>");
          }
          if (m.radar) return "<b>" + p.name + "</b><br>" + m.radar.map(function (r, i) { return r[0] + ": " + F(p.value[i], r[1]); }).join("<br>");
          if (m.parallel) return (p.seriesName ? "<b>" + p.seriesName + "</b><br>" : "") + m.parallel.map(function (r, i) { return r[0] + ": " + F(p.value[i], r[1]); }).join("<br>");
          if (p.treePathInfo && p.treePathInfo.length > 2) {
            return p.treePathInfo.slice(1).map(function (x) { return x.name; }).join(" › ") + ": <b>" + F(p.value, m.fmt) + "</b>";
          }
          return p.marker + p.name + ": <b>" + F(pick(p), m.fmt) + "</b>" + (m.pct && p.percent != null ? " (" + p.percent + "%)" : "");
        }

        var el = document.getElementById("chart");
        var chart = null;
        function draw() {
          var dark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
          var T = dark ? TOKENS.dark : TOKENS.light;
          var axisStyle = {
            axisLine: { lineStyle: { color: T.axis } }, axisTick: { lineStyle: { color: T.axis } },
            axisLabel: { color: T.muted }, nameTextStyle: { color: T.muted }, splitLine: { lineStyle: { color: T.grid } }
          };
          echarts.registerTheme(dark ? "reso-dark" : "reso-light", {
            color: T.palette, backgroundColor: "transparent", textStyle: { fontFamily: FONT, color: T.fg },
            legend: { textStyle: { color: T.fg }, pageTextStyle: { color: T.muted } },
            tooltip: { backgroundColor: T.panel, borderColor: T.axis, textStyle: { color: T.fg } },
            categoryAxis: Object.assign({}, axisStyle, { splitLine: { show: false } }),
            valueAxis: Object.assign({}, axisStyle, { axisLine: { show: false }, axisTick: { show: false } }),
            timeAxis: Object.assign({}, axisStyle, { splitLine: { show: false } }),
            dataZoom: { textStyle: { color: T.muted }, borderColor: T.axis, fillerColor: T.grid },
            line: { symbol: "circle" }
          });
          var option = prepare(cfg.option, T, null, null);
          if (cfg.option._height) el.style.height = cfg.option._height + "px";
          var legend = option.legend && option.legend.show !== false;
          if (option.xAxis || option.yAxis) {
            option.grid = Object.assign({ left: 16, right: 32, top: legend ? 56 : 40, bottom: option.dataZoom ? 64 : 44, containLabel: true }, option.grid || {});
          }
          if (option.tooltip) {
            option.tooltip.confine = true;
            option.tooltip.formatter = option.tooltip.trigger === "axis" ? axisTip : itemTip;
          }
          option.toolbox = { right: 12, top: 4, feature: { saveAsImage: { title: "Save as image", name: cfg.title, backgroundColor: T.bg } }, iconStyle: { borderColor: T.muted } };
          option.backgroundColor = "transparent";
          option.animationDuration = 500;
          if (chart) chart.dispose();
          chart = echarts.init(el, dark ? "reso-dark" : "reso-light", { renderer: "canvas" });
          chart.setOption(option);
        }
        draw();
        window.addEventListener("resize", function () { chart.resize(); });
        if (window.matchMedia) {
          var mq = window.matchMedia("(prefers-color-scheme: dark)");
          (mq.addEventListener ? mq.addEventListener.bind(mq, "change") : mq.addListener.bind(mq))(draw);
        }

        var table = document.getElementById("data");
        var tr = document.createElement("tr");
        cfg.table.head.forEach(function (h) { var th = document.createElement("th"); th.textContent = h; tr.appendChild(th); });
        table.appendChild(tr);
        cfg.table.rows.forEach(function (r) {
          var row = document.createElement("tr");
          r.forEach(function (c, i) {
            var td = document.createElement("td");
            var k = cfg.table.kinds[i];
            td.textContent = k === "text" || typeof c !== "number" ? (c == null ? "—" : String(c)) : F(c, k);
            row.appendChild(td);
          });
          table.appendChild(row);
        });
      })();
    JS
  end
end
