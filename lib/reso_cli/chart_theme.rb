require "json"

module ResoCli
  # The plugin's one chart look: colours, type and ECharts theme for every chart page
  # (`chart` and `chart --data`), in a light and a dark version. Dark mode is tuned on its own,
  # with each hue stepped up in lightness, rather than inverted from light.
  #
  # Change a colour here and every chart, and the page around it, follows.
  module ChartTheme
    FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif".freeze
    # Headings and headline numbers: Figtree (SIL Open Font License), embedded in each page so it
    # looks the same on every system and works offline; see vendor/fonts/figtree
    TITLE_FONT = "Figtree, 'Avenir Next', 'Segoe UI', sans-serif".freeze
    TITLE_FONT_PATH = File.join(APP_ROOT, "vendor", "fonts", "figtree", "Figtree-SemiBold-latin.woff2")

    # "Ink & Saffron": a warm, editorial look. Cream paper and warm ink in light mode, warm
    # charcoal in dark; navy, brick, teal and saffron lead the series colours.
    #
    # palette: series colours, always used in this order, never cycled. The order was chosen with
    # a colour-blind simulation (OKLab, Machado 2009): neighbours stay apart under protanopia and
    # deuteranopia (worst adjacent ΔE 13.0 light, 9.2 dark; target 8) and for full colour vision
    # (21.4 light, 19.4 dark; floor 15). Saffron and coral sit below 3:1 on the light paper, so
    # their values are also readable in the tooltips and the data table under every chart.
    # seq: one-hue ramp (navy) for heatmaps and calendars, pale to deep; dark runs deep to bright.
    # grid: gridlines (kept faint); axis: axis lines and ticks; line: the page's borders.
    LIGHT = {
      bg: "#fbf8f3", fg: "#2a2522", muted: "#6f665d", grid: "#ebe5dc", axis: "#cfc6b8", line: "#e2dacd",
      panel: "#f4efe6", empty: "#f1ebe1",
      palette: %w[#2c4f94 #af3e30 #00929f #e19b1b #308e63 #793974 #6d6600 #e37a84],
      seq: %w[#e4efff #b5cffc #7fa4ea #4c75c3 #28467d]
    }.freeze
    DARK = {
      bg: "#1c1a17", fg: "#efe9e1", muted: "#a39a8f", grid: "#2c2925", axis: "#47413a", line: "#38332d",
      panel: "#25221e", empty: "#26231f",
      palette: %w[#547ecd #d15d4d #00a4b2 #c58501 #25855b #a45b9f #857d0b #d56e78],
      seq: %w[#1c263a #2a416d #4567a8 #6c94df #b2cbf9]
    }.freeze

    module_function

    # The page's CSS colour variables, matching the chart
    def css
      vars = ->(t) { %i[bg fg muted line panel].map { |k| "--#{k}: #{t[k]};" }.join(" ") }
      font_face +
        ":root { color-scheme: light dark; --title-font: #{TITLE_FONT}; #{vars.(LIGHT)} }\n" \
        "@media (prefers-color-scheme: dark) { :root { #{vars.(DARK)} } }\n"
    end

    # The headline font, written into the page as data (about 12 KB)
    def font_face
      data = [File.binread(TITLE_FONT_PATH)].pack("m0")
      "@font-face { font-family: Figtree; font-style: normal; font-weight: 600; font-display: swap; " \
        "src: url(data:font/woff2;base64,#{data}) format(\"woff2\"); }\n"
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
