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
        <style>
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
        </style>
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
  end
end
