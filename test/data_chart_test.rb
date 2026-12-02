require "test_helper"

# Charts from a table the caller supplies (`chart --data`): reading CSV and JSON, type names and
# synonyms, the chart picked from the table's shape, and the ECharts option for each type
class DataChartTest < Minitest::Test
  D = ResoCli::DataChart

  def setup
    @dir = Dir.mktmpdir("data-chart")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def file(name, text)
    path = File.join(@dir, name)
    File.write(path, text)
    path
  end

  def table(csv) = D.load(file("t.csv", csv))

  COHORTS = "Cohort,2023,2024,2025\n1-2 sales,412,398,377\n3-5 sales,210,224,198\n11+ sales,41,44,52\n".freeze

  def daily_csv(days: 200)
    start = Date.new(2025, 1, 1)
    "Date,New listings\n" + Array.new(days) { |i| "#{start + i},#{(i % 7) + 3}" }.join("\n")
  end

  def test_reads_csv_and_the_json_shapes
    assert_equal({ columns: %w[Cohort 2023 2024 2025], rows: [["1-2 sales", "412", "398", "377"], ["3-5 sales", "210", "224", "198"], ["11+ sales", "41", "44", "52"]] },
                 table(COHORTS))

    rows = [{ "City" => "Irvine", "Median" => 1_250_000 }, { "City" => "Tustin", "Median" => 980_000 }]
    expected = { columns: %w[City Median], rows: [["Irvine", 1_250_000], ["Tustin", 980_000]] }
    assert_equal expected, D.load(file("a.json", rows.to_json)), "a list of objects"
    assert_equal expected, D.load(file("b.json", { rows: rows, notes: ["x"] }.to_json)), "what stats --output writes"
    assert_equal expected, D.load(file("c.json", { columns: %w[City Median], rows: [["Irvine", 1_250_000], ["Tustin", 980_000]] }.to_json))
    assert_equal expected, D.load(file("d.json", [%w[City Median], ["Irvine", 1_250_000], ["Tustin", 980_000]].to_json))
  end

  def test_refuses_bad_files_and_protected_columns
    { file("x.txt.json", "{nope") => /isn't valid JSON/,
      file("e.csv", "A,B\n") => /no rows/,
      file("p.csv", "City,PublicRemarks\nIrvine,Lovely\n") => /PublicRemarks is listing content/,
      file("m.json", [{ "City" => "A", "Media" => "x", "VirtualTourURLUnbranded" => "y" }].to_json) => /Media, VirtualTourURLUnbranded are listing content/,
      file("x.xlsx", "") => /takes a \.csv or \.json/,
      File.join(@dir, "missing.csv") => /no such file/ }.each do |path, message|
      error = assert_raises(ArgumentError, path) { D.load(path) }
      assert_match message, error.message
    end
  end

  def test_numbers_in_cells
    assert_equal 512_000.0, D.number("$512,000")
    assert_equal 97.5, D.number("97.5%")
    assert_equal(-12.0, D.number("(12)"))
    assert_equal 0.97, D.number("0.97")
    assert_nil D.number("Irvine")
    assert_nil D.number("2024-01-05")
  end

  def test_type_names_synonyms_and_did_you_mean
    {
      "line" => ["line", {}], "Bar" => ["bar", {}], "stacked bar" => ["bar", { stack: true }],
      "Horizontal-Bar" => ["bar", { horizontal: true }], "donut" => ["pie", { donut: true }], "doughnut chart" => ["pie", { donut: true }],
      "calendar" => ["calendar", {}], "calendar heatmap" => ["calendar", {}], "network" => ["graph", {}],
      "strip" => ["strip", {}], "dot plot" => ["strip", {}], "box plot" => ["boxplot", {}], "themeRiver" => ["themeRiver", {}],
      "stacked area" => ["area", { stack: true }], "SANKEY" => ["sankey", {}], "parallel coordinates" => ["parallel", {}]
    }.each { |name, expected| assert_equal expected, D.resolve_type(name), name }

    error = assert_raises(ArgumentError) { D.resolve_type("sankee") }
    assert_match(/unknown chart type "sankee"\. Did you mean sankey\? Supported: line, bar, area, pie/, error.message)
    error = assert_raises(ArgumentError) { D.resolve_type("map") }
    assert_match(/map is in the ECharts gallery but can't be drawn.*Nearest that can: heatmap/, error.message)
  end

  def test_picks_a_chart_from_the_shape
    picks = {
      COHORTS => ["bar", /3 number columns, drawn as grouped bars/],
      "City,Median Price\nIrvine,1250000\nTustin,980000\n" => ["bar", /2 categories and one number/],
      daily_csv => ["calendar", /first column is daily dates spanning 7 months/],
      daily_csv(days: 30) => ["line", /first column is dates/],
      "Month,Sales\n2025-01,10\n2025-02,12\n" => ["line", /months/],
      "LivingArea,ClosePrice\n1200,500000\n1800,800000\n1500,610000\n" => ["scatter", /two number columns/],
      "source,target,value\nActive,Pending,10\nPending,Closed,8\n" => ["sankey", /source and target/],
      "from,to,n\nA,B,1\nB,A,2\n" => ["graph", /loop back/],
      "Agent,Ratio\nAnn,0.97\nAnn,0.99\nBob,1.01\n" => ["strip", /several rows per Agent/],
      "Weekday,Agent,New\nMon,Ann,3\nMon,Bob,4\nTue,Ann,5\nTue,Bob,1\n" => ["bar", /split by Agent/],
      "ClosePrice\n500000\n610000\n" => ["histogram", /a single number column/]
    }
    picks.each do |csv, (type, why)|
      s = D.spec(table(csv))
      assert_equal type, s[:type], csv
      assert_match why, s[:why], csv
    end
    # Two category columns with many values each make a heatmap
    rows = %w[Mon Tue Wed Thu Fri Sat Sun].product((8..18).map { |h| "#{h}:00" }).map { |d, h| "#{d},#{h},#{h.to_i}" }
    s = D.spec(table("Day,Hour,Count\n#{rows.join("\n")}\n"))
    assert_equal ["heatmap", "Day", "Hour", "Count"], s.values_at(:type, :x, :y, :value)
    assert_nil D.spec(table(COHORTS), type: "bar")[:why], "no why when the type was named"
  end

  def test_grouped_and_stacked_bars
    s = D.spec(table(COHORTS), type: "bar")
    out = D.build(table(COHORTS), s)
    assert_equal %w[2023 2024 2025], out[:option][:series].map { |x| x[:name] }
    assert_equal [412.0, 210.0, 41.0], out[:option][:series][0][:data]
    assert_equal ["1-2 sales", "3-5 sales", "11+ sales"], out[:option][:xAxis][:data]
    assert out[:option][:legend], "several series get a legend"
    refute_kind_of Array, out[:option][:yAxis], "one value axis, never two"
    assert_equal 9, out[:points]

    stacked = D.build(table(COHORTS), D.spec(table(COHORTS), type: "stacked horizontal bar"))
    assert(stacked[:option][:series].all? { |x| x[:stack] == "total" })
    assert_equal "category", stacked[:option][:yAxis][:type], "horizontal puts the categories down the side"

    single = D.build(table(COHORTS), D.spec(table(COHORTS), type: "bar", y: "2025"))
    assert single[:option][:series][0][:label][:show], "a single set of bars is labelled directly"
  end

  def test_long_format_with_series
    csv = "Weekday,Agent,New\nMon,Ann,3\nMon,Bob,4\nTue,Ann,5\n"
    out = D.build(table(csv), D.spec(table(csv), type: "bar", x: "weekday", y: "new", series: "agent"))
    assert_equal({ "Ann" => [3.0, 5.0], "Bob" => [4.0, nil] }, out[:option][:series].to_h { |x| [x[:name], x[:data]] })
  end

  def test_calendar
    t = table(daily_csv(days: 400))
    s = D.spec(t, type: "calendar")
    assert_equal %w[Date New\ listings], s.values_at(:x, :value)
    out = D.build(t, s)
    assert_equal 2, out[:option][:calendar].size, "a row of months per year"
    assert_equal ["2025-01-01", "2025-12-31"], out[:option][:calendar][0][:range]
    assert_equal ["2026-01-01", "2026-02-04"], out[:option][:calendar][1][:range], "a year shows only its own days"
    assert_equal ["2025-01-01", 3.0], out[:option][:series][0][:data][0]
    assert_equal "@seq", out[:option][:visualMap][:inRange][:color], "colours come from the page's theme"
    assert_equal 400, out[:points]
  end

  def test_sankey_and_graph
    csv = "Stage,Next,Listings\nActive,Pending,120\nPending,Closed,100\nPending,Withdrawn,20\n"
    s = D.spec(table(csv), type: "sankey", source: "Stage", target: "Next")
    assert_equal %w[Stage Next Listings], s.values_at(:source, :target, :value)
    out = D.build(table(csv), s)
    series = out[:option][:series][0]
    assert_equal %w[Active Pending Closed Withdrawn], series[:data].map { |n| n[:name] }
    assert_includes series[:links], { source: "Pending", target: "Closed", value: 100.0 }

    loop_csv = "source,target\nA,B\nB,A\n"
    error = assert_raises(ArgumentError) { D.build(table(loop_csv), D.spec(table(loop_csv), type: "sankey")) }
    assert_match(/loop back.*--type graph/, error.message)
    graph = D.build(table(loop_csv), D.spec(table(loop_csv), type: "network"))
    assert_equal "graph", graph[:option][:series][0][:type]
    assert_equal 2, graph[:option][:series][0][:links].size
  end

  def test_dot_plot_and_box_plot
    csv = "Agent,Ratio\nAnn,0.97\nAnn,0.99\nBob,1.01\nBob,1.03\nBob,0.95\n"
    out = D.build(table(csv), D.spec(table(csv), type: "dot plot"))
    assert_equal %w[Bob Ann], out[:option][:yAxis][0][:data], "categories by median, highest first"
    dots, medians = out[:option][:series]
    assert_equal 5, dots[:data].size, "one dot per row"
    assert_equal [[1.01, 0, "Bob"], [0.98, 1, "Ann"]], medians[:data]

    box = D.build(table(csv), D.spec(table(csv), type: "boxplot"))
    assert_equal [0.95, 0.98, 1.01, 1.02, 1.03], box[:option][:series][0][:data][1].map { |v| v.round(4) }
  end

  def test_other_types_build
    tree = "City,Type,Volume\nIrvine,Condo,5\nIrvine,SFR,7\nTustin,SFR,3\n"
    radar = "Agent,Speed,Volume,Sales\nAnn,3,4,5\nBob,5,2,1\n"
    { [tree, "treemap"] => "treemap", [tree, "sunburst"] => "sunburst", [tree, "pie"] => "pie", [tree, "funnel"] => "funnel",
      [radar, "radar"] => "radar", [radar, "parallel"] => "parallel", ["Metric,Rate\nIrvine,0.97\n", "gauge"] => "gauge",
      ["Month,Ann,Bob\n2025-01,3,4\n2025-02,5,6\n", "themeRiver"] => "themeRiver", ["Month,Ann,Bob\n2025-01,3,4\n2025-02,5,6\n", "area"] => "line",
      ["Step,Change\nStart,10\nSold,-4\n", "waterfall"] => "bar", ["ClosePrice\n1\n5\n9\n", "histogram"] => "bar",
      ["D,open,close,low,high\n2025-01-02,1,2,0.5,2.5\n", "candlestick"] => "candlestick" }.each do |(csv, type), series_type|
      out = D.build(table(csv), D.spec(table(csv), type: type))
      assert_equal series_type, out[:option][:series].last[:type], type
    end
    tm = D.build(table(tree), D.spec(table(tree), type: "treemap"))[:option][:series][0][:data]
    assert_equal [{ name: "Irvine", value: 12.0, children: [{ name: "SFR", value: 7.0 }, { name: "Condo", value: 5.0 }] },
                  { name: "Tustin", value: 3.0, children: [{ name: "SFR", value: 3.0 }] }], tm
  end

  def test_explains_what_doesnt_fit
    { [COHORTS, { type: "calendar" }] => /needs a column of daily dates/,
      [COHORTS, { type: "radar", y: "2023,2024" }] => /at least 3 number columns/,
      [COHORTS, { y: "Cohort" }] => /Cohort isn't a number column/,
      [COHORTS, { x: "Cohrt" }] => /no column "Cohrt"\. Did you mean Cohort\?/,
      ["A,B\nx,-1\ny,2\n", { type: "pie" }] => /can't show negative values/ }.each do |(csv, opts), message|
      error = assert_raises(ArgumentError, opts.inspect) { D.build(table(csv), D.spec(table(csv), **opts)) }
      assert_match message, error.message
    end
  end

  def test_money_and_percent_columns
    t = table("City,Median Price,Share %,Sales volume\nIrvine,\"$1,250,000\",12.5%,9000000\n")
    assert_equal %i[money percent money], ["Median Price", "Share %", "Sales volume"].map { |c| D.format_of(t, c) }
    assert_equal :number, D.format_of(table(COHORTS), "2023")
  end

  def test_page_has_echarts_the_option_and_escaped_values
    csv = "City,Median Price\n</script><script>alert(1)</script>,5\nIrvine,7\n"
    t = table(csv)
    s = D.spec(t)
    built = D.build(t, s)
    html = ResoCli::ChartPage.data_html(built, s, title: "Prices <b>", subtitle: "Sub", source: "t.csv", rows: 2, note: "A note",
                                                  tiles: [{ label: "Median", value: 1_250_000, money: true }])
    assert_includes html, "Licensed to the Apache Software Foundation", "ECharts is written into the page"
    assert_includes html, "<title>Prices &lt;b&gt;</title>"
    refute_includes html, "</script><script>alert(1)"
    assert_includes html, %(<p class="footnote">A note</p>)
    assert_includes html, "$1,250,000"
    assert_includes html, "prefers-color-scheme: dark"
    assert_includes html, "Data: t.csv (2 rows)"
  end
end
