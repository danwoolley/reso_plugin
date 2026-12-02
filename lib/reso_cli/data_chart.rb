# `reso-plugin chart --data FILE`: chart a small table of numbers that has already been worked out
# (the CSV `stats --output` writes, or one built from saved files), without asking an MLS server.
#
# The table is read here, the chart type is resolved (or chosen from the table's shape), and an
# Apache ECharts option is built for ChartPage.data_html to draw. Only a summary is printed, so the
# table's values never pass through the conversation.

require "csv"
require "date"
require "json"

module ResoCli
  module DataChart
    # Biggest table we'll read, and most rows the page's data table lists
    MAX_BYTES = 20 * 1024 * 1024
    MAX_ROWS = 100_000
    TABLE_ROWS = 2_000
    MAX_SERIES = 12
    MAX_SLICES = 12
    MAX_POINTS = 20_000

    # Canonical types (names from the ECharts examples gallery), in the order help lists them
    TYPES = %w[line bar area pie scatter strip boxplot histogram heatmap calendar funnel treemap sunburst
               graph sankey radar gauge parallel themeRiver candlestick waterfall].freeze

    # Names people use, squashed (lower case, no spaces, dashes or underscores) => [type, variant]
    ALIASES = {
      "line" => ["line"], "lines" => ["line"], "linechart" => ["line"], "trend" => ["line"], "timeseries" => ["line"],
      "smoothline" => ["line", { smooth: true }], "step" => ["line", { step: true }], "stepline" => ["line", { step: true }],
      "bar" => ["bar"], "bars" => ["bar"], "barchart" => ["bar"], "column" => ["bar"], "columns" => ["bar"],
      "columnchart" => ["bar"], "groupedbar" => ["bar"], "clusteredbar" => ["bar"], "groupedcolumn" => ["bar"],
      "verticalbar" => ["bar"], "polarbar" => ["bar"], "pictorialbar" => ["bar"],
      "stackedbar" => ["bar", { stack: true }], "stackbar" => ["bar", { stack: true }], "stackedcolumn" => ["bar", { stack: true }],
      "horizontalbar" => ["bar", { horizontal: true }], "hbar" => ["bar", { horizontal: true }], "barh" => ["bar", { horizontal: true }],
      "rowchart" => ["bar", { horizontal: true }], "ranking" => ["bar", { horizontal: true }],
      "stackedhorizontalbar" => ["bar", { stack: true, horizontal: true }], "horizontalstackedbar" => ["bar", { stack: true, horizontal: true }],
      "area" => ["area"], "areachart" => ["area"], "filledline" => ["area"],
      "stackedarea" => ["area", { stack: true }], "stackarea" => ["area", { stack: true }],
      "pie" => ["pie"], "piechart" => ["pie"],
      "donut" => ["pie", { donut: true }], "doughnut" => ["pie", { donut: true }], "ring" => ["pie", { donut: true }],
      "donutchart" => ["pie", { donut: true }], "rose" => ["pie", { rose: true }], "nightingale" => ["pie", { rose: true }],
      "scatter" => ["scatter"], "scatterplot" => ["scatter"], "xy" => ["scatter"], "bubble" => ["scatter"],
      "effectscatter" => ["scatter"], "points" => ["scatter"],
      "strip" => ["strip"], "stripplot" => ["strip"], "dot" => ["strip"], "dotplot" => ["strip"], "dots" => ["strip"],
      "jitter" => ["strip"], "beeswarm" => ["strip"], "swarm" => ["strip"], "categoryscatter" => ["strip"],
      "boxplot" => ["boxplot"], "box" => ["boxplot"], "boxandwhisker" => ["boxplot"], "whisker" => ["boxplot"],
      "histogram" => ["histogram"], "hist" => ["histogram"], "distribution" => ["histogram"],
      "heatmap" => ["heatmap"], "heat" => ["heatmap"], "matrix" => ["heatmap"], "heatmapgrid" => ["heatmap"],
      "calendar" => ["calendar"], "calendarheatmap" => ["calendar"], "calendarchart" => ["calendar"], "daily" => ["calendar"],
      "funnel" => ["funnel"], "pyramid" => ["funnel"],
      "treemap" => ["treemap"], "sunburst" => ["sunburst"],
      "graph" => ["graph"], "network" => ["graph"], "force" => ["graph"], "forcegraph" => ["graph"], "nodelink" => ["graph"],
      "sankey" => ["sankey"], "alluvial" => ["sankey"], "flow" => ["sankey"],
      "radar" => ["radar"], "spider" => ["radar"], "spiderweb" => ["radar"], "star" => ["radar"],
      "gauge" => ["gauge"], "dial" => ["gauge"], "meter" => ["gauge"], "speedometer" => ["gauge"],
      "parallel" => ["parallel"], "parallelcoordinates" => ["parallel"],
      "themeriver" => ["themeRiver"], "streamgraph" => ["themeRiver"], "stream" => ["themeRiver"], "river" => ["themeRiver"],
      "candlestick" => ["candlestick"], "kline" => ["candlestick"], "ohlc" => ["candlestick"],
      "waterfall" => ["waterfall"], "bridge" => ["waterfall"]
    }.freeze

    # Gallery types that can't be drawn from a plain table here, with why and the nearest that can
    UNFIT = {
      "map" => ["needs map shapes, which aren't bundled", "heatmap or bar (by city or ZIP)"],
      "geo" => ["needs map shapes, which aren't bundled", "heatmap or bar (by city or ZIP)"],
      "choropleth" => ["needs map shapes, which aren't bundled", "bar (by city or ZIP)"],
      "lines" => ["draws routes on a map, which needs map shapes", "graph or sankey"],
      "tree" => ["needs a parent-child tree, not a table", "treemap or sunburst"],
      "chord" => ["isn't in ECharts 6's built-in series", "sankey or graph"],
      "globe" => ["needs the ECharts GL add-on", "scatter"], "bar3d" => ["needs the ECharts GL add-on", "heatmap"],
      "scatter3d" => ["needs the ECharts GL add-on", "scatter"], "surface" => ["needs the ECharts GL add-on", "heatmap"],
      "wordcloud" => ["needs an add-on that isn't bundled", "treemap"], "custom" => ["needs hand-written drawing code", "bar or scatter"]
    }.freeze

    module_function

    # Turn a --type name into [type, variant]; raises ArgumentError with help for unknown names
    def resolve_type(name)
      key = name.to_s.downcase.gsub(/[\s_\-]+|chart\z|plot\z/, "")
      key = name.to_s.downcase.gsub(/[\s_\-]+/, "") if key.empty?
      found = ALIASES[key] || ALIASES[name.to_s.downcase.gsub(/[\s_\-]+/, "")]
      return [found[0], found[1] || {}] if found

      if (unfit = UNFIT[key])
        raise ArgumentError, "#{name} is in the ECharts gallery but can't be drawn from a table here: it #{unfit[0]}. " \
                             "Nearest that can: #{unfit[1]}"
      end
      names = TYPES + %w[donut stacked-bar horizontal-bar stacked-area dot-plot network]
      hint = DidYouMean::SpellChecker.new(dictionary: names.map(&:downcase) + ALIASES.keys).correct(key).first
      hint &&= TYPES.find { |t| t.casecmp?(hint) } || names.find { |t| t.downcase == hint } || hint
      raise ArgumentError, "unknown chart type #{name.inspect}.#{hint ? " Did you mean #{hint}?" : ''} " \
                           "Supported: #{TYPES.join(', ')} (also donut, rose, stacked-bar, horizontal-bar, stacked-area, dot-plot, network, …)"
    end

    # -- Reading the table --

    # { columns: [names], rows: [[values]] } from a .csv or .json file
    def load(path)
      raise ArgumentError, "no such file: #{path}" unless File.file?(path)
      raise ArgumentError, "#{File.basename(path)} is over #{MAX_BYTES / 1024 / 1024} MB; chart a summary table instead" if File.size(path) > MAX_BYTES

      table = case File.extname(path).downcase
              when ".csv", ".tsv", ".txt" then load_csv(path)
              when ".json" then load_json(path)
              else raise ArgumentError, "--data takes a .csv or .json file"
              end
      table[:columns] = table[:columns].map { |c| c.to_s.strip }
      raise ArgumentError, "#{File.basename(path)} has no rows to chart" if table[:rows].empty? || table[:columns].empty?
      raise ArgumentError, "#{File.basename(path)} has #{table[:rows].size} rows; chart a summary of at most #{MAX_ROWS}" if table[:rows].size > MAX_ROWS

      protected_cols = table[:columns].select { |c| ResoCli.protected_field?(c) }
      if protected_cols.any?
        raise ArgumentError, "#{protected_cols.join(', ')} #{protected_cols.size == 1 ? 'is' : 'are'} listing content " \
                             "(remarks, photos, tours), which is kept out of charts; remove #{protected_cols.size == 1 ? 'that column' : 'those columns'}"
      end
      table
    end

    def load_csv(path)
      text = File.read(path, encoding: "bom|utf-8")
      sep = File.extname(path).casecmp?(".tsv") || (text.lines.first.to_s.count("\t") > text.lines.first.to_s.count(",")) ? "\t" : ","
      rows = CSV.parse(text, col_sep: sep).reject { |r| r.compact.all? { |v| v.strip.empty? } }
      header = rows.shift || []
      { columns: header.map { |h| h.to_s }, rows: rows.map { |r| Array.new(header.size) { |i| r[i] } } }
    end

    def load_json(path)
      doc = JSON.parse(File.read(path))
      doc = doc["rows"] || doc["data"] || doc["values"] || doc if doc.is_a?(Hash) && !doc.key?("columns")
      if doc.is_a?(Hash) && doc["columns"] && doc["rows"]
        cols = doc["columns"]
        rows = doc["rows"].map { |r| r.is_a?(Hash) ? cols.map { |c| r[c] } : r }
        return { columns: cols, rows: rows.map { |r| r.map { |v| flat(v) } } }
      end
      raise ArgumentError, "the JSON should be a list of rows (objects), or {\"columns\": [...], \"rows\": [...]}" unless doc.is_a?(Array)

      if doc.first.is_a?(Array)
        header, *rows = doc
        return { columns: header, rows: rows.map { |r| r.map { |v| flat(v) } } }
      end
      if doc.first.is_a?(Hash) && doc.all?(Hash)
        cols = doc.flat_map(&:keys).uniq
        return { columns: cols, rows: doc.map { |r| cols.map { |c| flat(r[c]) } } }
      end
      # { "label": number, ... } flattened, or a bare list of numbers
      raise ArgumentError, "the JSON should be a list of rows (objects), or {\"columns\": [...], \"rows\": [...]}" unless doc.all?(Numeric)

      { columns: ["value"], rows: doc.map { |v| [v] } }
    rescue JSON::ParserError => e
      raise ArgumentError, "#{File.basename(path)} isn't valid JSON (#{e.message.lines.first.strip})"
    end

    def flat(value)
      case value
      when Array then value.join(", ")
      when Hash then value.to_json
      else value
      end
    end

    # -- Values and columns --

    # A number from a cell: numbers, or text like "1,234", "$512,000", "97.5%", "(12)"; nil otherwise
    def number(value)
      return value if value.is_a?(Numeric)
      return nil unless value.is_a?(String)

      s = value.strip.delete(",").delete("$").sub(/%\z/, "")
      s = "-#{s[1..-2]}" if s.match?(/\A\(.*\)\z/)
      s.match?(/\A[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?\z/) ? Float(s) : nil
    end

    def date(value)
      return nil unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}/)

      Date.iso8601(value[0, 10])
    rescue Date::Error
      nil
    end

    # What a column holds: :date (yyyy-mm-dd), :month (yyyy-mm), :number or :text
    def kind(table, col)
      i = table[:columns].index(col)
      values = table[:rows].map { |r| r[i] }.reject { |v| v.nil? || v.to_s.strip.empty? }
      return :text if values.empty?
      return :date if values.all? { |v| date(v) }
      return :month if values.all? { |v| v.is_a?(String) && v.match?(/\A\d{4}-(0[1-9]|1[0-2])\z/) }
      return :number if values.all? { |v| number(v) }

      :text
    end

    # How a column's numbers read: :money, :percent or :number
    def format_of(table, col)
      return :money if money_name?(col)

      i = table[:columns].index(col)
      cells = table[:rows].first(50).map { |r| r[i] }.select { |v| v.is_a?(String) }
      return :money if cells.any? { |v| v.include?("$") }
      return :percent if col.to_s.match?(/%|percent|pct/i) || cells.any? { |v| v.strip.end_with?("%") }

      :number
    end

    def money_name?(name) = ChartPage.money?(name) || name.to_s.match?(/\$|dollar|volume|sales total/i)

    def column(table, name)
      return nil if name.nil?

      found = table[:columns].find { |c| c == name } || table[:columns].find { |c| c.casecmp?(name) }
      return found if found

      hint = DidYouMean::SpellChecker.new(dictionary: table[:columns]).correct(name).first(3)
      raise ArgumentError, "the table has no column #{name.inspect}.#{hint.any? ? " Did you mean #{hint.join(', ')}?" : ''} " \
                           "Its columns: #{table[:columns].join(', ')}"
    end

    def values(table, col)
      i = table[:columns].index(col)
      table[:rows].map { |r| r[i] }
    end

    def label(v)
      v.nil? || v.to_s.strip.empty? ? "(none)" : v.is_a?(Float) && v == v.round ? v.round.to_s : v.to_s
    end

    # -- Choosing the chart --

    # Work out the chart: the type (named or chosen), the columns, and why. Returns a hash.
    def spec(table, type: nil, x: nil, y: nil, series: nil, value: nil, source: nil, target: nil, bins: nil)
      cols = table[:columns]
      kinds = cols.to_h { |c| [c, kind(table, c)] }
      x = column(table, x)
      ys = y.to_s.split(",").map(&:strip).reject(&:empty?).map { |c| column(table, c) }
      series = column(table, series)
      value = column(table, value)
      source = column(table, source)
      target = column(table, target)
      bins = bins ? bins.to_i : 20
      raise ArgumentError, "--bins must be positive" unless bins.positive?

      chosen = nil
      if type
        type, variant = resolve_type(type)
      else
        type, variant, chosen, picked = choose(table, kinds, x: x, ys: ys, series: series)
        x ||= picked&.dig(:x)
        series ||= picked&.dig(:series)
      end

      numeric = cols.select { |c| kinds[c] == :number }
      text = cols.select { |c| %i[text month].include?(kinds[c]) }
      s = { type: type, variant: variant, why: chosen, kinds: kinds, bins: bins }

      case type
      when "sankey", "graph"
        s[:source] = source || x || named(cols, /\A(source|from|src|origin)\z/i) || (text - [target])[0]
        s[:target] = target || ys.find { |c| kinds[c] != :number } || named(cols, /\A(target|to|dest|destination)\z/i) || (text - [s[:source]])[0]
        s[:value] = value || ys.find { |c| kinds[c] == :number } || named(cols, /\A(value|weight|count|n|amount)\z/i) || numeric[0]
        need(s[:source] && s[:target], "a #{type} chart needs source and target columns (--source, --target) and, optionally, a --value column")
      when "heatmap"
        s[:x] = x || text[0] || cols[0]
        second = ys.find { |c| kinds[c] != :number } || series || (text - [s[:x]])[0]
        if second
          s[:y] = second
          s[:value] = value || ys.find { |c| kinds[c] == :number } || (numeric - [s[:x], second])[0]
          need(s[:value], "a heatmap needs a number column for the colour (--value)")
        else
          s[:ys] = ys.any? ? ys : numeric - [s[:x]]
          need(s[:ys].any?, "a heatmap needs two category columns and a number, or one category and several number columns")
        end
      when "calendar"
        s[:x] = x || cols.find { |c| kinds[c] == :date }
        need(s[:x] && kinds[s[:x]] == :date, "a calendar heatmap needs a column of daily dates (yyyy-mm-dd) as --x")
        s[:value] = value || ys.first || (numeric - [s[:x]])[0]
        need(s[:value], "a calendar heatmap needs a number column for each day (--y)")
      when "treemap", "sunburst"
        s[:levels] = x ? x.split(",").map { |c| column(table, c.strip) } : text
        s[:levels] = [s[:levels]].flatten.compact
        s[:levels] = [cols[0]] if s[:levels].empty?
        s[:value] = value || ys.first || (numeric - s[:levels])[0]
        need(s[:value], "a #{type} needs a number column for each box's size (--value)")
      when "histogram"
        s[:x] = x || ys.first || numeric[0]
        need(s[:x] && kinds[s[:x]] == :number, "a histogram counts the values of one number column: give it as --x")
      when "gauge"
        s[:value] = value || ys.first || numeric[0]
        s[:x] = x || text[0]
        need(s[:value], "a gauge needs a number column")
      when "radar", "parallel"
        s[:x] = x || (type == "radar" ? text[0] : nil)
        s[:ys] = ys.any? ? ys : numeric - [s[:x]]
        s[:series] = series
        need(s[:ys].size >= (type == "radar" ? 3 : 2), "a #{type} chart needs #{type == 'radar' ? 'at least 3' : 'at least 2'} number columns (one per #{type == 'radar' ? 'spoke' : 'axis'})")
      when "themeRiver"
        s[:x] = x || cols.find { |c| %i[date month].include?(kinds[c]) } || cols[0]
        s[:series] = series || (text - [s[:x]])[0]
        s[:ys] = ys.any? ? ys : numeric - [s[:x]]
        s[:ys] = s[:ys].first(1) if s[:series]
        need(s[:ys].any?, "a theme river needs dates, and a number column per stream (or --series and one --y)")
      when "candlestick"
        s[:x] = x || cols[0]
        s[:ys] = ys.any? ? ys : %w[open close low high].map { |n| named(cols, /\A#{n}\z/i) }
        s[:ys] = (numeric - [s[:x]]).first(4) if s[:ys].compact.size < 4
        need(s[:ys].compact.size == 4, "a candlestick needs four number columns: open, close, low, high (--y open,close,low,high)")
      when "scatter"
        s[:x] = x || numeric[0] || cols[0]
        s[:ys] = ys.any? ? ys : (numeric - [s[:x]]).first(1)
        s[:series] = series
        need(s[:ys].any?, "a scatter plot needs two number columns: --x and --y")
        if !%i[number date].include?(kinds[s[:x]])
          s[:type] = type = "strip"
          s[:note] = "#{s[:x]} holds categories, so this is drawn as a dot plot (one dot per row in each category)."
        end
      when "strip", "boxplot"
        s[:x] = x || text[0] || cols[0]
        s[:ys] = ys.any? ? ys : (numeric - [s[:x]]).first(type == "boxplot" && numeric.size >= 5 ? 5 : 1)
        s[:series] = series
        need(s[:ys].any?, "a #{type == 'strip' ? 'dot plot' : 'box plot'} needs a category column (--x) and a number column (--y)")
      else # line bar area pie funnel waterfall
        s[:x] = x || cols[0]
        s[:series] = series
        s[:ys] = ys.any? ? ys : numeric - [s[:x], series].compact
        s[:ys] = s[:ys].first(1) if series || %w[pie funnel waterfall].include?(type)
        if s[:ys].empty? && %w[pie funnel bar].include?(type)
          s[:count] = true # no number column: count rows per x
        else
          need(s[:ys].any?, "a #{type} chart needs a number column (--y)")
        end
      end
      s[:ys]&.each { |c| need(kinds[c] == :number, "#{c} isn't a number column, so it can't be a --y value") }
      [s[:value]].compact.each { |c| need(kinds[c] == :number, "#{c} isn't a number column, so it can't be the --value") }
      s
    end

    def need(ok, message)
      raise ArgumentError, message unless ok
    end

    def named(cols, pattern) = cols.find { |c| c.match?(pattern) }

    # Pick a chart from the table's shape: [type, variant, why]
    def choose(table, kinds, x:, ys:, series:)
      cols = table[:columns]
      numeric = cols.select { |c| kinds[c] == :number }
      text = cols.select { |c| kinds[c] == :text }
      src = named(cols, /\A(source|from|src|origin)\z/i)
      dst = named(cols, /\A(target|to|dest|destination)\z/i)
      if src && dst
        return ["sankey", {}, "has #{src} and #{dst} columns (a flow)"] unless cyclic?(table, src, dst)

        return ["graph", {}, "has #{src} and #{dst} columns that loop back, so a network rather than a sankey"]
      end

      x ||= cols[0]
      n = table[:rows].size
      xs = values(table, x)
      ys = ys.any? ? ys : numeric - [x, series].compact
      return ["gauge", {}, "a single number"] if n == 1 && ys.size == 1 && kinds[x] == :number

      case kinds[x]
      when :date
        days = xs.filter_map { |v| date(v) }
        span = days.empty? ? 0 : (days.max - days.min).to_i
        daily = days.uniq.size == days.size && days.size > 1 && days.uniq.size >= (span + 1) * 0.3
        if daily && span >= 90 && ys.size == 1 && !series
          return ["calendar", {}, "first column is daily dates spanning #{(span / 30.4).round} months"]
        end

        ["line", {}, "first column is dates"]
      when :month
        ["line", {}, "first column is months"]
      when :number
        if ys.any? && !series && xs.uniq.size == xs.size && ordinal?(x)
          ["bar", {}, "first column is a short run of numbers like years"]
        elsif ys.any?
          ["scatter", {}, "two number columns"]
        else
          ["histogram", {}, "a single number column"]
        end
      else
        repeated = xs.uniq.size < n
        other = (text - [x]).first
        if series || (repeated && other && ys.size == 1)
          by = series || other
          if values(table, by).uniq.size <= 8
            ["bar", {}, "categories split by #{by} (long format), drawn as grouped bars", { x: x, series: by }]
          else
            ["heatmap", {}, "two category columns (#{x} × #{by}) and a number", { x: x }]
          end
        elsif repeated && ys.size >= 1
          ["strip", {}, "several rows per #{x}, so one dot per row"]
        elsif ys.empty?
          ["bar", {}, "categories with no number column, so rows are counted"]
        elsif ys.size == 1
          long = xs.map(&:to_s).map(&:size).max.to_i > 14 || xs.uniq.size > 12
          ["bar", long ? { horizontal: true } : {}, "#{xs.uniq.size} categories and one number"]
        else
          ["bar", {}, "#{xs.uniq.size} categories and #{ys.size} number columns, drawn as grouped bars"]
        end
      end
    end

    def ordinal?(col) = col.to_s.match?(/year|yr|quarter|month|week|day|hour|bedroom|bath|beds|rank/i)

    def cyclic?(table, src, dst)
      edges = Hash.new { |h, k| h[k] = [] }
      values(table, src).zip(values(table, dst)).each { |a, b| edges[label(a)] << label(b) }
      state = {}
      visit = lambda do |n|
        return true if state[n] == :open
        return false if state[n] == :done

        state[n] = :open
        found = edges[n].any? { |m| visit.(m) }
        state[n] = :done
        found
      end
      edges.keys.any? { |n| visit.(n) }
    end

    # The columns the chart draws from, in order
    def used_columns(s)
      [s[:source], s[:target], s[:x], *s[:levels], s[:y], s[:series], *s[:ys], s[:value]].compact.uniq
    end

    # -- Building the ECharts option --

    # { option:, meta: (formats per series for tooltips), table: { head:, kinds:, rows: }, notes:, points: }
    def build(table, s)
      notes = []
      notes << s[:note] if s[:note]
      fmt = ->(c) { c && format_of(table, c) }
      out = send("build_#{s[:type].downcase}", table, s, notes, fmt)
      cols = used_columns(s)
      out[:table] ||= { head: cols, kinds: cols.map { |c| s[:kinds][c] == :number ? fmt.(c) : "text" },
                        rows: table[:rows].first(TABLE_ROWS).map { |r| cols.map { |c| r[table[:columns].index(c)] }.map { |v| number(v) || v } } }
      notes << "The data table lists the first #{TABLE_ROWS} of #{table[:rows].size} rows." if table[:rows].size > TABLE_ROWS && !out[:table_note]
      out.merge(notes: notes)
    end

    # Category order: dates and months in order, else as they first appear
    def categories(table, col, s)
      cats = values(table, col).map { |v| label(v) }.uniq
      %i[date month].include?(s[:kinds][col]) || s[:kinds][col] == :number ? cats.sort_by { |c| number(c) || c } : cats
    end

    def axis_name(c) = ChartPage.humanize(c)

    def build_line(table, s, notes, fmt) = category_chart(table, s, notes, fmt, "line")
    def build_area(table, s, notes, fmt) = category_chart(table, s, notes, fmt, "area")
    def build_bar(table, s, notes, fmt) = category_chart(table, s, notes, fmt, "bar")

    # Line, bar and area: one category axis, one series per --y column (or per --series value)
    def category_chart(table, s, notes, fmt, kind)
      cats = categories(table, s[:x], s)
      v = s[:variant]
      xi = table[:columns].index(s[:x])
      series_data =
        if s[:count]
          counts = values(table, s[:x]).map { |x| label(x) }.tally
          cats = cats.sort_by { |c| -counts[c] } unless %i[date month number].include?(s[:kinds][s[:x]])
          [["Rows", cats.map { |c| counts[c] }, :number]]
        elsif s[:series]
          si = table[:columns].index(s[:series])
          yi = table[:columns].index(s[:ys][0])
          names = table[:rows].map { |r| label(r[si]) }.uniq
          if names.size > MAX_SERIES
            notes << "Showing the first #{MAX_SERIES} of #{names.size} #{s[:series]} values."
            names = names.first(MAX_SERIES)
          end
          cells = {}
          table[:rows].each { |r| cells[[label(r[xi]), label(r[si])]] = number(r[yi]) }
          names.map { |n| [n, cats.map { |c| cells[[c, n]] }, fmt.(s[:ys][0])] }
        else
          cells = table[:rows].to_h { |r| [label(r[xi]), r] }
          if s[:ys].size > MAX_SERIES
            notes << "Showing the first #{MAX_SERIES} of #{s[:ys].size} number columns."
            s[:ys] = s[:ys].first(MAX_SERIES)
          end
          s[:ys].map { |c| [c, cats.map { |k| number(cells[k][table[:columns].index(c)]) }, fmt.(c)] }
        end
      scale_note(series_data, notes)

      horizontal = v[:horizontal]
      single = series_data.size == 1
      vfmt = series_data.map(&:last).uniq.size == 1 ? series_data[0][2] : :number
      many = cats.size > 40
      cat_axis = { type: "category", data: cats, name: axis_name(s[:x]), nameLocation: "middle", nameGap: horizontal ? 0 : 34,
                   axisLabel: { hideOverlap: true }, axisTick: { show: false }, boundaryGap: kind == "bar" }
      cat_axis.merge!(name: "", inverse: true) if horizontal
      val_name = single ? (s[:count] ? "Rows" : axis_name(series_data[0][0])) : (s[:series] ? axis_name(s[:ys][0]) : "")
      val_axis = { type: "value", name: val_name, _fmt: vfmt, splitLine: { lineStyle: { color: "@grid" } } }
      val_axis.merge!(nameLocation: "middle", nameGap: 28) if horizontal
      series = series_data.each_with_index.map do |(name, data, f), i|
        ser = { name: s[:count] ? "Rows" : (s[:series] ? name : axis_name(name)), type: kind == "area" ? "line" : kind, data: data,
                emphasis: { focus: "series" } }
        if kind == "bar"
          ser.merge!(barMaxWidth: 40, barGap: "15%")
          ser[:stack] = "total" if v[:stack]
          if single && cats.size <= 24
            ser[:label] = { show: true, position: horizontal ? "right" : "top", color: "@muted", fontSize: 11, _fmt: f }
          end
        else
          ser.merge!(showSymbol: cats.size <= 24, symbolSize: 5, lineStyle: { width: 2 }, connectNulls: false)
          ser[:smooth] = true if v[:smooth]
          ser[:step] = "middle" if v[:step]
          ser[:areaStyle] = { opacity: v[:stack] ? 0.55 : 0.18 } if kind == "area"
          ser[:stack] = "total" if v[:stack]
          # A direct label at the end of each line, instead of a hunt through the legend
          ser[:endLabel] = { show: true, color: "@muted", fontSize: 11, _fmt: single ? f : nil, _name: !single } if series_data.size <= 6
          ser[:markPoint] = { symbol: "circle", symbolSize: 8, data: [{ type: "max", name: "Highest" }], label: { show: false } } if single && cats.size > 3
        end
        ser
      end
      option = {
        tooltip: { trigger: "axis", axisPointer: { type: kind == "bar" ? "shadow" : "line" } },
        legend: single ? nil : { top: 4, type: "scroll" },
        xAxis: horizontal ? val_axis : cat_axis,
        yAxis: horizontal ? cat_axis : val_axis,
        series: series,
        dataZoom: many ? [{ type: "inside", "#{horizontal ? 'y' : 'x'}AxisIndex": 0 }, { type: "slider", height: 16, bottom: 6, "#{horizontal ? 'y' : 'x'}AxisIndex": 0 }] : nil
      }
      option[:grid] = { right: series_data.size <= 6 && kind != "bar" ? 120 : 32 }
      option[:_height] = [360, cats.size * 26 + 120].max if horizontal
      { option: option, meta: series_data.map { |_, _, f| { fmt: f } },
        points: series_data.sum { |_, d, _| d.compact.size }, series: series_data.size }
    end

    # No dual axes: say so when columns on one axis differ wildly in size
    def scale_note(series_data, notes)
      maxes = series_data.map { |_, d, _| d.compact.map(&:abs).max.to_f }.reject(&:zero?)
      return if maxes.size < 2 || maxes.max / maxes.min < 50

      notes << "The columns differ a lot in size, so the smaller ones sit flat along one axis; chart them separately to compare their shapes."
    end

    def build_waterfall(table, s, notes, fmt)
      cats = values(table, s[:x]).map { |v| label(v) }
      deltas = values(table, s[:ys][0]).map { |v| number(v) || 0 }
      f = fmt.(s[:ys][0])
      base = []
      run = 0
      ups = []
      downs = []
      deltas.each do |d|
        base << (d >= 0 ? run : run + d)
        ups << (d >= 0 ? d : "-")
        downs << (d.negative? ? -d : "-")
        run += d
      end
      cats += ["Total"]
      base << 0
      ups << run
      downs << "-"
      option = {
        tooltip: { trigger: "axis", axisPointer: { type: "shadow" } },
        xAxis: { type: "category", data: cats, axisLabel: { hideOverlap: true }, axisTick: { show: false }, name: axis_name(s[:x]), nameLocation: "middle", nameGap: 34 },
        yAxis: { type: "value", _fmt: f, name: axis_name(s[:ys][0]), splitLine: { lineStyle: { color: "@grid" } } },
        series: [
          { type: "bar", stack: "w", data: base, itemStyle: { color: "transparent" }, emphasis: { disabled: true }, tooltip: { show: false }, silent: true, name: "_base" },
          { type: "bar", stack: "w", name: "Increase", data: ups, itemStyle: { color: "@c0" }, barMaxWidth: 40,
            label: { show: cats.size <= 20, position: "top", color: "@muted", fontSize: 11, _fmt: f } },
          { type: "bar", stack: "w", name: "Decrease", data: downs, itemStyle: { color: "@c1" }, barMaxWidth: 40,
            label: { show: cats.size <= 20, position: "bottom", color: "@muted", fontSize: 11, _fmt: f } }
        ],
        legend: { top: 4, data: %w[Increase Decrease] }
      }
      { option: option, meta: [{ fmt: f }, { fmt: f }, { fmt: f }], points: deltas.size, series: 1 }
    end

    # Pie, donut and rose: slices by x, the smallest folded into "Other"
    def build_pie(table, s, notes, fmt)
      slices, f = slices(table, s, notes)
      v = s[:variant]
      ser = { type: "pie", radius: v[:donut] ? %w[45% 70%] : (v[:rose] ? %w[15% 72%] : [0, "70%"]), center: %w[50% 54%],
              roseType: v[:rose] ? "radius" : nil, avoidLabelOverlap: true,
              itemStyle: { borderColor: "@bg", borderWidth: 2, borderRadius: v[:donut] ? 4 : 0 },
              label: { color: "@fg", formatter: "{b}  {d}%" }, labelLine: { lineStyle: { color: "@grid" } },
              data: slices.map { |n, val| { name: n, value: val } } }
      option = { tooltip: { trigger: "item" }, series: [ser] }
      if v[:donut]
        total = slices.sum { |_, val| val }
        option[:graphic] = [{ type: "text", left: "center", top: "51%", style: { text: "@total:#{total}:#{f}", fill: "@fg", fontSize: 22, fontWeight: 600, textAlign: "center" } }]
      end
      { option: option, meta: [{ fmt: f, pct: true }], points: slices.size, series: 1 }
    end

    def slices(table, s, notes)
      f = s[:count] ? :number : fmt_for(table, s[:ys][0])
      pairs = if s[:count]
                values(table, s[:x]).map { |v| label(v) }.tally.to_a
              else
                totals = Hash.new(0.0)
                xi = table[:columns].index(s[:x])
                yi = table[:columns].index(s[:ys][0])
                table[:rows].each { |r| (n = number(r[yi])) && totals[label(r[xi])] += n }
                totals.to_a
              end
      raise ArgumentError, "a #{s[:type]} chart can't show negative values; use a bar chart" if pairs.any? { |_, v| v.negative? }

      pairs = pairs.sort_by { |_, v| -v }
      if pairs.size > MAX_SLICES
        kept = pairs.first(MAX_SLICES - 1)
        notes << "The #{pairs.size - kept.size} smallest of #{pairs.size} slices are combined into \"Other\"."
        pairs = kept + [["Other", pairs.drop(MAX_SLICES - 1).sum { |_, v| v }]]
      end
      [pairs, f]
    end

    def fmt_for(table, col) = format_of(table, col)

    def build_funnel(table, s, notes, fmt)
      pairs, f = slices(table, s, notes)
      option = { tooltip: { trigger: "item" },
                 series: [{ type: "funnel", left: "12%", width: "76%", top: 40, bottom: 20, sort: "descending", gap: 2,
                            label: { show: true, position: "inside", color: "#fff", formatter: "{b}" },
                            itemStyle: { borderColor: "@bg", borderWidth: 1 },
                            data: pairs.map { |n, v| { name: n, value: v } } }] }
      { option: option, meta: [{ fmt: f, pct: false }], points: pairs.size, series: 1 }
    end

    # Scatter: one point per row, coloured by --series
    def build_scatter(table, s, notes, fmt)
      xi = table[:columns].index(s[:x])
      time = s[:kinds][s[:x]] == :date
      xval = ->(v) { time ? (d = date(v)) && d.strftime("%Y-%m-%d") : number(v) }
      groups = Hash.new { |h, k| h[k] = [] }
      s[:ys].each do |yc|
        yi = table[:columns].index(yc)
        si = s[:series] && table[:columns].index(s[:series])
        table[:rows].each do |r|
          xv = xval.(r[xi])
          yv = number(r[yi])
          next if xv.nil? || yv.nil?

          groups[si ? label(r[si]) : axis_name(yc)] << [xv, yv]
        end
      end
      names = groups.keys
      if names.size > MAX_SERIES
        notes << "Showing the #{MAX_SERIES} largest of #{names.size} #{s[:series]} groups."
        names = names.sort_by { |n| -groups[n].size }.first(MAX_SERIES)
      end
      total = names.sum { |n| groups[n].size }
      notes << "#{table[:rows].size * s[:ys].size - total} rows without both values were left out." if table[:rows].size * s[:ys].size > total && !s[:series]
      fx = fmt.(s[:x])
      fy = fmt.(s[:ys][0])
      option = {
        tooltip: { trigger: "item" },
        legend: names.size > 1 ? { top: 4, type: "scroll" } : nil,
        xAxis: { type: time ? "time" : "value", name: axis_name(s[:x]), nameLocation: "middle", nameGap: 34, scale: true, _fmt: time ? nil : fx,
                 splitLine: { lineStyle: { color: "@grid" } } },
        yAxis: { type: "value", name: s[:ys].size == 1 ? axis_name(s[:ys][0]) : "", scale: true, _fmt: fy, splitLine: { lineStyle: { color: "@grid" } } },
        dataZoom: [{ type: "inside", xAxisIndex: 0 }, { type: "inside", yAxisIndex: 0 }],
        series: names.map do |n|
          { name: n, type: "scatter", data: groups[n], symbolSize: total > 2000 ? 4 : 7, large: total > 5000,
            itemStyle: { opacity: 0.75 }, emphasis: { focus: "series" } }
        end
      }
      tip = [[axis_name(s[:x]), 0, time ? "date" : fx], [s[:ys].size == 1 ? axis_name(s[:ys][0]) : "Value", 1, fy]]
      { option: option, meta: names.map { { tip: tip } }, points: total, series: names.size }
    end

    # Dot (strip) plot: one dot per row along a number axis, a row of dots per category, with a
    # tick at each category's median. Categories run down the side so long names read easily.
    def build_strip(table, s, notes, fmt)
      xi = table[:columns].index(s[:x])
      yi = table[:columns].index(s[:ys][0])
      si = s[:series] && table[:columns].index(s[:series])
      groups = Hash.new { |h, k| h[k] = [] }
      table[:rows].each do |r|
        v = number(r[yi])
        groups[label(r[xi])] << [v, si ? label(r[si]) : nil] if v
      end
      cats = groups.keys.sort_by { |c| -Chart.quantile(groups[c].map(&:first).sort, 0.5) }
      if cats.size > 60
        notes << "Showing the 60 categories with the most rows, of #{cats.size}."
        cats = cats.sort_by { |c| -groups[c].size }.first(60).sort_by { |c| -Chart.quantile(groups[c].map(&:first).sort, 0.5) }
      end
      f = fmt.(s[:ys][0])
      names = si ? cats.flat_map { |c| groups[c].map(&:last) }.uniq.first(MAX_SERIES) : [axis_name(s[:ys][0])]
      jitter = ->(i) { ((i * 0.61803) % 1 - 0.5) * 0.5 } # spread repeated dots a little, the same way each time
      series = names.map do |n|
        data = []
        cats.each_with_index do |c, ci|
          groups[c].each_with_index { |(v, sn), i| data << [v, ci + jitter.(i), c] if !si || sn == n }
        end
        { name: n, type: "scatter", yAxisIndex: 1, data: data, symbolSize: 7, itemStyle: { opacity: 0.7 }, emphasis: { focus: "series" } }
      end
      medians = cats.each_with_index.map { |c, ci| [Chart.quantile(groups[c].map(&:first).sort, 0.5), ci, c] }
      series << { name: "Median", type: "scatter", data: medians, yAxisIndex: 1, symbol: "rect", symbolSize: [3, 18], itemStyle: { color: "@fg" }, z: 3 }
      option = {
        tooltip: { trigger: "item" },
        legend: { top: 4, type: "scroll" },
        xAxis: { type: "value", name: axis_name(s[:ys][0]), nameLocation: "middle", nameGap: 30, scale: true, _fmt: f,
                 splitLine: { lineStyle: { color: "@grid" } } },
        # Names on a category axis; the dots on a hidden value axis lined up with it, so a row's
        # dots can spread a little around its centre
        yAxis: [{ type: "category", data: cats, inverse: true, axisTick: { show: false }, axisLine: { show: false } },
                { type: "value", min: -0.5, max: cats.size - 0.5, inverse: true, show: false }],
        _height: [360, cats.size * 24 + 120].max
      }
      tip = [[axis_name(s[:x]), 2, "text"], [axis_name(s[:ys][0]), 0, f]]
      { option: option.merge(series: series), meta: series.map { { tip: tip } },
        points: groups.values_at(*cats).sum(&:size), series: names.size }
    end

    # Box plot: five numbers per category, worked out from raw rows, or read from five columns
    def build_boxplot(table, s, notes, fmt)
      xi = table[:columns].index(s[:x])
      f = fmt.(s[:ys][0])
      if s[:ys].size == 5
        cats = values(table, s[:x]).map { |v| label(v) }
        boxes = table[:rows].map { |r| s[:ys].map { |c| number(r[table[:columns].index(c)]) } }
        sizes = nil
      else
        yi = table[:columns].index(s[:ys][0])
        groups = Hash.new { |h, k| h[k] = [] }
        table[:rows].each { |r| (v = number(r[yi])) && groups[label(r[xi])] << v }
        cats = groups.keys
        cats = cats.sort_by { |c| number(c) || c } if %i[number month date].include?(s[:kinds][s[:x]])
        boxes = cats.map { |c| Chart.five_numbers(groups[c]) }
        sizes = cats.map { |c| groups[c].size }
      end
      option = {
        tooltip: { trigger: "item" },
        xAxis: { type: "category", data: cats, name: axis_name(s[:x]), nameLocation: "middle", nameGap: 34, axisLabel: { hideOverlap: true }, axisTick: { show: false } },
        yAxis: { type: "value", name: axis_name(s[:ys][0]), scale: true, _fmt: f, splitLine: { lineStyle: { color: "@grid" } } },
        series: [{ type: "boxplot", name: axis_name(s[:ys][0]), data: boxes, boxWidth: [10, 48],
                   itemStyle: { color: "@c0soft", borderColor: "@c0", borderWidth: 1.5 } }]
      }
      head = [s[:x]] + (sizes ? ["Rows"] : []) + ["Lowest", "Lower quartile", "Median", "Upper quartile", "Highest"]
      rows = cats.each_with_index.map { |c, i| [c] + (sizes ? [sizes[i]] : []) + boxes[i] }
      { option: option, meta: [{ fmt: f, box: true, sizes: sizes }], points: cats.size, series: 1,
        table: { head: head, kinds: ["text"] + (sizes ? ["number"] : []) + [f.to_s] * 5, rows: rows }, table_note: true }
    end

    def build_histogram(table, s, notes, fmt)
      vals = values(table, s[:x]).filter_map { |v| number(v) }
      f = fmt.(s[:x])
      lo, hi = vals.minmax
      count = vals.uniq.size == 1 ? 1 : s[:bins]
      width = count == 1 ? 1.0 : (hi - lo).fdiv(count)
      counts = Array.new(count, 0)
      vals.each { |v| counts[[((v - lo) / width).floor, count - 1].min] += 1 }
      bins = counts.each_with_index.map { |n, i| [lo + (i * width), lo + ((i + 1) * width), n] }
      option = {
        tooltip: { trigger: "axis", axisPointer: { type: "shadow" } },
        xAxis: { type: "category", data: bins.map { |a, b, _| "#{a.round(2)}–#{b.round(2)}" }, _bins: bins.map { |a, b, _| [a, b] }, _fmt: f,
                 name: axis_name(s[:x]), nameLocation: "middle", nameGap: 34, axisLabel: { hideOverlap: true }, axisTick: { show: false } },
        yAxis: { type: "value", name: "Rows", splitLine: { lineStyle: { color: "@grid" } } },
        series: [{ type: "bar", name: "Rows", data: bins.map(&:last), barCategoryGap: "6%" }]
      }
      { option: option, meta: [{ fmt: :number }], points: count, series: 1,
        table: { head: ["#{s[:x]} from", "to", "Rows"], kinds: [f.to_s, f.to_s, "number"], rows: bins }, table_note: true }
    end

    # Heatmap: category × category, coloured by a number (long format, or one category column
    # and several number columns)
    def build_heatmap(table, s, notes, fmt)
      xi = table[:columns].index(s[:x])
      xs = categories(table, s[:x], s)
      if s[:y]
        yi = table[:columns].index(s[:y])
        vi = table[:columns].index(s[:value])
        ycats = categories(table, s[:y], s)
        cells = {}
        table[:rows].each { |r| (v = number(r[vi])) && cells[[label(r[xi]), label(r[yi])]] = (cells[[label(r[xi]), label(r[yi])]] || 0) + v }
        data = cells.map { |(a, b), v| [xs.index(a), ycats.index(b), v] }
        f = fmt.(s[:value])
        yname = s[:y]
        vname = s[:value]
      else
        ycats = s[:ys].map { |c| axis_name(c) }
        data = []
        table[:rows].each { |r| s[:ys].each_with_index { |c, j| (v = number(r[table[:columns].index(c)])) && data << [xs.index(label(r[xi])), j, v] } }
        f = fmt.(s[:ys][0])
        yname = ""
        vname = "Value"
      end
      lo, hi = data.map(&:last).minmax
      option = {
        tooltip: { trigger: "item" },
        grid: { right: 32, bottom: 90 },
        xAxis: { type: "category", data: xs, name: axis_name(s[:x]), nameLocation: "middle", nameGap: 30, splitArea: { show: false }, axisTick: { show: false }, axisLabel: { hideOverlap: true } },
        yAxis: { type: "category", data: ycats, name: axis_name(yname), axisTick: { show: false } },
        visualMap: { min: lo, max: hi, calculable: true, orient: "horizontal", left: "center", bottom: 8, itemHeight: 220,
                     inRange: { color: "@seq" }, textStyle: { color: "@muted" }, _fmt: f },
        series: [{ type: "heatmap", name: axis_name(vname), data: data, itemStyle: { borderColor: "@bg", borderWidth: 1 },
                   label: { show: xs.size * ycats.size <= 100, fontSize: 10, _fmt: f, _index: 2 },
                   emphasis: { itemStyle: { borderColor: "@fg", borderWidth: 1 } } }]
      }
      tip = [[axis_name(s[:x]), 0, "cat:x"], [axis_name(yname.to_s.empty? ? "Column" : yname), 1, "cat:y"], [axis_name(vname), 2, f]]
      { option: option.merge(_height: [420, ycats.size * 28 + 160].max), meta: [{ tip: tip }], points: data.size, series: 1 }
    end

    # Calendar heatmap: one coloured square per day, a row of months per year
    def build_calendar(table, s, notes, fmt)
      xi = table[:columns].index(s[:x])
      vi = table[:columns].index(s[:value])
      days = Hash.new(0.0)
      table[:rows].each { |r| (d = date(r[xi])) && (v = number(r[vi])) && days[d] += v }
      years = days.keys.map(&:year).uniq.sort
      if years.size > 5
        notes << "Showing the last 5 of #{years.size} years."
        years = years.last(5)
        days.select! { |d, _| years.include?(d.year) }
      end
      f = fmt.(s[:value])
      lo, hi = days.values.minmax
      # The same square size for every year, each year only from its first to its last day
      cell = 17
      calendars = years.each_with_index.map do |y, i|
        first, last = days.keys.select { |d| d.year == y }.minmax
        { top: 90 + (i * ((cell * 7) + 50)), left: 60, cellSize: [cell, cell], range: [first.strftime("%Y-%m-%d"), last.strftime("%Y-%m-%d")],
          orient: "horizontal", yearLabel: { show: true, color: "@muted", fontSize: 14 },
          dayLabel: { firstDay: 1, nameMap: "en", color: "@muted", fontSize: 10 }, monthLabel: { color: "@muted", nameMap: "en" },
          itemStyle: { color: "@empty", borderColor: "@bg", borderWidth: 2 }, splitLine: { lineStyle: { color: "@grid", width: 1 } } }
      end
      option = {
        tooltip: { trigger: "item" },
        visualMap: { min: lo, max: hi, calculable: true, orient: "horizontal", left: "center", top: 8, itemHeight: 220,
                     inRange: { color: "@seq" }, textStyle: { color: "@muted" }, _fmt: f },
        calendar: calendars,
        series: years.each_with_index.map do |y, i|
          { type: "heatmap", coordinateSystem: "calendar", calendarIndex: i, name: axis_name(s[:value]),
            data: days.select { |d, _| d.year == y }.sort.map { |d, v| [d.strftime("%Y-%m-%d"), v] } }
        end,
        _height: 110 + (years.size * ((cell * 7) + 50))
      }
      tip = [["Date", 0, "weekday"], [axis_name(s[:value]), 1, f]]
      { option: option, meta: years.map { { tip: tip } }, points: days.size, series: years.size }
    end

    # Treemap and sunburst: nested boxes or rings from level columns, sized by a number
    def build_treemap(table, s, notes, fmt) = hierarchy(table, s, notes, fmt, "treemap")
    def build_sunburst(table, s, notes, fmt) = hierarchy(table, s, notes, fmt, "sunburst")

    def hierarchy(table, s, _notes, fmt, kind)
      li = s[:levels].map { |c| table[:columns].index(c) }
      vi = table[:columns].index(s[:value])
      root = { children: {} }
      table[:rows].each do |r|
        v = number(r[vi])
        next unless v&.positive?

        node = root
        li.each do |i|
          node = (node[:children][label(r[i])] ||= { children: {}, value: 0 })
          node[:value] += v
        end
      end
      to_list = lambda do |children|
        children.sort_by { |_, n| -n[:value] }.map do |name, n|
          kids = to_list.(n[:children])
          kids.empty? ? { name: name, value: n[:value] } : { name: name, value: n[:value], children: kids }
        end
      end
      data = to_list.(root[:children])
      f = fmt.(s[:value])
      ser = if kind == "treemap"
              { type: "treemap", name: s[:levels].map { |c| axis_name(c) }.join(" › "), data: data, roam: false, nodeClick: "zoomToNode",
                breadcrumb: { show: s[:levels].size > 1, itemStyle: { color: "@panel", textStyle: { color: "@fg" } } },
                label: { show: true, formatter: "{b}" }, upperLabel: { show: s[:levels].size > 1, height: 22, color: "#fff" },
                itemStyle: { borderColor: "@bg", borderWidth: 2, gapWidth: 2 },
                levels: [{ itemStyle: { borderColor: "@bg", borderWidth: 3, gapWidth: 3 } }, { colorSaturation: [0.35, 0.6], itemStyle: { gapWidth: 1, borderColorSaturation: 0.6 } }] }
            else
              { type: "sunburst", data: data, radius: [0, "92%"], center: %w[50% 54%], sort: nil,
                itemStyle: { borderColor: "@bg", borderWidth: 2 }, label: { rotate: "radial", color: "#fff", minAngle: 8 },
                emphasis: { focus: "ancestor" } }
            end
      { option: { tooltip: { trigger: "item" }, series: [ser] }, meta: [{ fmt: f }], points: table[:rows].size, series: 1 }
    end

    def edges(table, s)
      si = table[:columns].index(s[:source])
      ti = table[:columns].index(s[:target])
      vi = s[:value] && table[:columns].index(s[:value])
      out = Hash.new(0.0)
      table[:rows].each do |r|
        a = label(r[si])
        b = label(r[ti])
        out[[a, b]] += vi ? number(r[vi]).to_f : 1
      end
      out
    end

    def build_sankey(table, s, notes, fmt)
      if cyclic?(table, s[:source], s[:target])
        raise ArgumentError, "a sankey can't draw flows that loop back (#{s[:source]} → #{s[:target]} → … → the start); use --type graph"
      end

      e = edges(table, s)
      nodes = e.keys.flatten.uniq
      f = s[:value] ? fmt.(s[:value]) : :number
      option = {
        tooltip: { trigger: "item" },
        series: [{ type: "sankey", left: 16, right: 140, top: 30, bottom: 20, nodeGap: 12, emphasis: { focus: "adjacency" },
                   data: nodes.map { |n| { name: n } }, links: e.map { |(a, b), v| { source: a, target: b, value: v } },
                   lineStyle: { color: "gradient", curveness: 0.5, opacity: 0.35 }, label: { color: "@fg" },
                   itemStyle: { borderWidth: 0 } }]
      }
      { option: option.merge(_height: [420, nodes.size * 22].max.clamp(420, 1200)), meta: [{ fmt: f, flow: true }], points: e.size, series: 1 }
    end

    def build_graph(table, s, notes, fmt)
      e = edges(table, s)
      weight = Hash.new(0.0)
      e.each { |(a, b), v| weight[a] += v; weight[b] += v }
      if weight.size > 400
        notes << "Showing the 400 most connected of #{weight.size} nodes."
        keep = weight.sort_by { |_, v| -v }.first(400).map(&:first)
        e.select! { |(a, b), _| keep.include?(a) && keep.include?(b) }
        weight.select! { |k, _| keep.include?(k) }
      end
      top = weight.values.max.to_f
      top = 1 if top.zero?
      f = s[:value] ? fmt.(s[:value]) : :number
      emax = e.values.max.to_f
      option = {
        tooltip: { trigger: "item" },
        series: [{ type: "graph", layout: "force", roam: true, draggable: true,
                   force: { repulsion: 180, edgeLength: [40, 140], gravity: 0.08 },
                   label: { show: weight.size <= 60, position: "right", color: "@fg", fontSize: 11 },
                   lineStyle: { color: "@muted", opacity: 0.45, curveness: 0.1 }, emphasis: { focus: "adjacency", lineStyle: { width: 3 } },
                   edgeSymbol: %w[none arrow], edgeSymbolSize: 6,
                   data: weight.map { |n, w| { name: n, value: w, symbolSize: 8 + (Math.sqrt(w / top) * 30) } },
                   links: e.map { |(a, b), v| { source: a, target: b, value: v, lineStyle: { width: 0.6 + (emax.zero? ? 0 : v / emax * 4) } } } }]
      }
      { option: option.merge(_height: 620), meta: [{ fmt: f, flow: true }], points: e.size, series: 1 }
    end

    # Radar: one polygon per row (or per --series), a spoke per number column
    def build_radar(table, s, notes, fmt)
      rows = table[:rows]
      if rows.size > 8
        notes << "Showing the first 8 of #{rows.size} rows; a radar gets hard to read with more."
        rows = rows.first(8)
      end
      xi = s[:x] && table[:columns].index(s[:x])
      idx = s[:ys].map { |c| table[:columns].index(c) }
      maxes = idx.map { |i| table[:rows].filter_map { |r| number(r[i]) }.max.to_f }
      option = {
        tooltip: { trigger: "item" },
        legend: { top: 4, type: "scroll" },
        radar: { indicator: s[:ys].each_with_index.map { |c, j| { name: axis_name(c), max: nice_max(maxes[j]) } }, radius: "64%", center: %w[50% 56%],
                 axisName: { color: "@muted" }, splitLine: { lineStyle: { color: "@grid" } }, splitArea: { show: false }, axisLine: { lineStyle: { color: "@grid" } } },
        series: [{ type: "radar", symbolSize: 4, lineStyle: { width: 1.5 }, areaStyle: { opacity: 0.08 },
                   data: rows.each_with_index.map { |r, i| { name: xi ? label(r[xi]) : "Row #{i + 1}", value: idx.map { |j| number(r[j]) } } } }]
      }
      { option: option, meta: [{ fmt: :number, radar: s[:ys].map { |c| [axis_name(c), fmt.(c)] } }], points: rows.size * idx.size, series: rows.size }
    end

    def nice_max(v)
      return 1 if v <= 0

      mag = 10**Math.log10(v).floor
      [1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10].map { |m| m * mag }.find { |m| m >= v }
    end

    def build_gauge(table, s, notes, fmt)
      vi = table[:columns].index(s[:value])
      xi = s[:x] && table[:columns].index(s[:x])
      rows = table[:rows].select { |r| number(r[vi]) }
      notes << "Showing the first 4 of #{rows.size} rows as gauges." if rows.size > 4
      rows = rows.first(4)
      f = fmt.(s[:value])
      vals = rows.map { |r| number(r[vi]) }
      max = if f == :percent || s[:value].match?(/rate|ratio|pct|percent|share/i)
              vals.all? { |v| v <= 1.5 } ? (vals.max > 1 ? 1.5 : 1) : [100, nice_max(vals.max)].max
            else
              nice_max(vals.max)
            end
      n = rows.size
      option = {
        series: rows.each_with_index.map do |r, i|
          { type: "gauge", min: 0, max: max, center: ["#{((i + 0.5) / n * 100).round}%", "58%"], radius: n == 1 ? "80%" : "#{(90 / n).clamp(22, 45)}%",
            progress: { show: true, width: 12 }, axisLine: { lineStyle: { width: 12, color: [[1, "@grid"]] } },
            axisTick: { show: false }, splitLine: { length: 8, lineStyle: { color: "@muted", width: 1 } }, axisLabel: { color: "@muted", distance: 18, fontSize: 10, _fmt: f },
            pointer: { width: 4, itemStyle: { color: "@c0" } }, anchor: { show: true, size: 10, itemStyle: { color: "@c0" } },
            title: { offsetCenter: [0, "72%"], color: "@muted" }, detail: { offsetCenter: [0, "40%"], fontSize: n == 1 ? 28 : 18, color: "@fg", _fmt: f },
            itemStyle: { color: "@c0" },
            data: [{ value: number(r[vi]), name: xi ? label(r[xi]) : axis_name(s[:value]) }] }
        end
      }
      { option: option, meta: rows.map { { fmt: f } }, points: n, series: n }
    end

    # Parallel coordinates: an axis per column, a line per row, coloured by --series
    def build_parallel(table, s, notes, fmt)
      dims = s[:ys]
      idx = dims.map { |c| table[:columns].index(c) }
      si = s[:series] && table[:columns].index(s[:series])
      groups = Hash.new { |h, k| h[k] = [] }
      table[:rows].each { |r| groups[si ? label(r[si]) : "Rows"] << idx.map { |i| number(r[i]) } }
      option = {
        tooltip: { trigger: "item" },
        legend: si ? { top: 4, type: "scroll" } : nil,
        parallel: { left: 60, right: 80, top: si ? 70 : 50, bottom: 40 },
        parallelAxis: dims.each_with_index.map { |c, i| { dim: i, name: axis_name(c), scale: true, _fmt: fmt.(c),
                                                          nameTextStyle: { color: "@fg" }, axisLine: { lineStyle: { color: "@muted" } },
                                                          axisLabel: { color: "@muted" } } },
        series: groups.map { |n, rows| { type: "parallel", name: n, data: rows, lineStyle: { width: 1, opacity: rows.size > 200 ? 0.25 : 0.55 }, smooth: false } }
      }
      { option: option, meta: groups.map { { parallel: dims.map { |c| [axis_name(c), fmt.(c)] } } }, points: table[:rows].size, series: groups.size }
    end

    # Theme river (streamgraph): stacked flows over dates, one per --series value or number column
    def build_themeriver(table, s, notes, fmt)
      xi = table[:columns].index(s[:x])
      day = ->(v) { (d = date(v)) ? d.strftime("%Y-%m-%d") : (v.to_s.match?(/\A\d{4}-\d{2}\z/) ? "#{v}-01" : label(v)) }
      data = if s[:series]
               si = table[:columns].index(s[:series])
               yi = table[:columns].index(s[:ys][0])
               table[:rows].filter_map { |r| (v = number(r[yi])) && [day.(r[xi]), v, label(r[si])] }
             else
               table[:rows].flat_map { |r| s[:ys].filter_map { |c| (v = number(r[table[:columns].index(c)])) && [day.(r[xi]), v, axis_name(c)] } }
             end
      names = data.map(&:last).uniq
      f = fmt.(s[:ys][0])
      option = {
        tooltip: { trigger: "axis", axisPointer: { type: "line", lineStyle: { color: "@muted", width: 1 } } },
        legend: { top: 4, type: "scroll", data: names },
        singleAxis: { type: "time", top: 50, bottom: 40, axisLabel: { color: "@muted" }, axisLine: { lineStyle: { color: "@grid" } },
                      splitLine: { show: true, lineStyle: { color: "@grid", opacity: 0.5 } } },
        series: [{ type: "themeRiver", data: data, label: { show: false }, emphasis: { itemStyle: { shadowBlur: 0 } } }]
      }
      { option: option, meta: [{ fmt: f, river: true }], points: data.size, series: names.size }
    end

    def build_candlestick(table, s, notes, fmt)
      cats = values(table, s[:x]).map { |v| label(v) }
      idx = s[:ys].map { |c| table[:columns].index(c) }
      f = fmt.(s[:ys][0])
      option = {
        tooltip: { trigger: "axis", axisPointer: { type: "cross" } },
        xAxis: { type: "category", data: cats, axisLabel: { hideOverlap: true }, axisTick: { show: false } },
        yAxis: { type: "value", scale: true, _fmt: f, splitLine: { lineStyle: { color: "@grid" } } },
        dataZoom: cats.size > 60 ? [{ type: "inside" }, { type: "slider", height: 16, bottom: 6 }] : nil,
        series: [{ type: "candlestick", name: s[:ys].map { |c| axis_name(c) }.join(" / "),
                   data: table[:rows].map { |r| idx.map { |i| number(r[i]) } },
                   itemStyle: { color: "@c2", color0: "@c4", borderColor: "@c2", borderColor0: "@c4" } }]
      }
      { option: option, meta: [{ fmt: f, ohlc: s[:ys].map { |c| axis_name(c) } }], points: cats.size, series: 1 }
    end

    # -- The title, when none is given --

    def default_title(s)
      h = ->(c) { ChartPage.humanize(c) }
      what = case s[:type]
             when "sankey", "graph" then "#{h.(s[:source])} to #{h.(s[:target])}"
             when "calendar" then "#{h.(s[:value])} by day"
             when "heatmap" then s[:y] ? "#{h.(s[:value])} by #{h.(s[:x])} and #{h.(s[:y])}" : "#{s[:ys].map(&h).join(', ')} by #{h.(s[:x])}"
             when "treemap", "sunburst" then "#{h.(s[:value])} by #{s[:levels].map(&h).join(' and ')}"
             when "histogram" then "Distribution of #{h.(s[:x])}"
             when "gauge" then h.(s[:value])
             when "scatter" then "#{s[:ys].map(&h).join(', ')} vs #{h.(s[:x])}"
             when "parallel" then s[:ys].map(&h).join(", ")
             else
               ys = s[:count] ? "Rows" : s[:ys].to_a.map(&h).join(", ")
               "#{ys} by #{h.(s[:x])}"
             end
      title = what + (s[:series] && !%w[strip].include?(s[:type]) ? ", by #{h.(s[:series])}" : "")
      title[0].upcase + title[1..]
    end

    # Headline tiles from a small JSON file: [{"label":..,"value":..,"note":..}] or {"label": value}
    def tiles(path)
      raise ArgumentError, "no such file: #{path}" unless File.file?(path)

      doc = JSON.parse(File.read(path))
      list = doc.is_a?(Hash) ? doc.map { |k, v| { "label" => k, "value" => v } } : doc
      raise ArgumentError, "--tiles takes a JSON list of {\"label\", \"value\", \"note\"} or an object of label: value" unless list.is_a?(Array) && list.all?(Hash)
      raise ArgumentError, "--tiles has a protected field (remarks, photos, tours)" if list.any? { |t| ResoCli.protected_field?(t["label"]) }

      list.first(6).map { |t| { label: t["label"].to_s, value: t["value"], note: t["note"]&.to_s, money: money_name?(t["label"]) } }
    rescue JSON::ParserError
      raise ArgumentError, "--tiles file isn't valid JSON"
    end
  end
end
