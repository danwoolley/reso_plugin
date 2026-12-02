require "json"

module ResoCli
  # The plugin's one chart look: colours, type and ECharts theme for every chart page
  # (`chart` and `chart --data`), in a light and a dark version. Dark mode is tuned on its own,
  # with each hue stepped up in lightness, rather than inverted from light.
  #
  # Change a colour here and every chart, and the page around it, follows.
  module ChartTheme
    FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif".freeze

    # palette: series colours, always used in this order. seq: the ramp for heatmaps and calendars.
    # grid: gridlines (kept faint); axis: axis lines and ticks; line: the page's borders.
    LIGHT = {
      bg: "#ffffff", fg: "#1f2328", muted: "#656d76", grid: "#eaedf0", axis: "#c9d1d9", line: "#d0d7de",
      panel: "#f6f8fa", empty: "#f1f3f5",
      palette: %w[#2f6fde #e8743b #1a9e74 #8f5cd0 #d14d7a #1597a8 #b8900f #6b7480],
      seq: %w[#e4edfb #a8c5f2 #5d92e6 #2f6fde #1b448c]
    }.freeze
    DARK = {
      bg: "#0d1117", fg: "#e6edf3", muted: "#8d96a0", grid: "#21262d", axis: "#3a424c", line: "#30363d",
      panel: "#161b22", empty: "#161b22",
      palette: %w[#6ea4f7 #f5995f #3ccc98 #b48cf0 #ef7fa4 #40c2d4 #e2be4a #a3acb7],
      seq: %w[#14253f #1f4479 #3570c8 #6ea4f7 #c4dbfd]
    }.freeze

    module_function

    # The page's CSS colour variables, matching the chart
    def css
      vars = ->(t) { %i[bg fg muted line panel].map { |k| "--#{k}: #{t[k]};" }.join(" ") }
      ":root { color-scheme: light dark; #{vars.(LIGHT)} }\n" \
        "@media (prefers-color-scheme: dark) { :root { #{vars.(DARK)} } }\n"
    end

    # Defines resoTheme(dark) in the page: registers the ECharts theme for the current mode and
    # returns [theme name, colour tokens]
    def js
      <<~JS
        var RESO_TOKENS = #{JSON.generate(light: LIGHT, dark: DARK)};
        function resoTheme(dark) {
          var T = dark ? RESO_TOKENS.dark : RESO_TOKENS.light;
          var name = dark ? "reso-dark" : "reso-light";
          var axisStyle = {
            axisLine: { lineStyle: { color: T.axis } }, axisTick: { lineStyle: { color: T.axis } },
            axisLabel: { color: T.muted }, nameTextStyle: { color: T.muted }, splitLine: { lineStyle: { color: T.grid } }
          };
          echarts.registerTheme(name, {
            color: T.palette, backgroundColor: "transparent", textStyle: { fontFamily: #{FONT.to_json}, color: T.fg },
            legend: { textStyle: { color: T.fg }, pageTextStyle: { color: T.muted } },
            tooltip: { backgroundColor: T.panel, borderColor: T.axis, textStyle: { color: T.fg } },
            categoryAxis: Object.assign({}, axisStyle, { splitLine: { show: false } }),
            valueAxis: Object.assign({}, axisStyle, { axisLine: { show: false }, axisTick: { show: false } }),
            timeAxis: Object.assign({}, axisStyle, { splitLine: { show: false } }),
            logAxis: Object.assign({}, axisStyle, { axisLine: { show: false }, axisTick: { show: false } }),
            dataZoom: { textStyle: { color: T.muted }, borderColor: T.axis, fillerColor: T.grid },
            line: { symbol: "circle", lineStyle: { width: 2 } },
            bar: { barMaxWidth: 48 }
          });
          return [name, T];
        }
      JS
    end
  end
end
