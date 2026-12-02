require "test_helper"
require "socket"

# `reso-plugin chart --data FILE`: charts a table the caller worked out, asks no MLS server, and
# prints only a summary (never the table's values)
class ChartDataCommandTest < Minitest::Test
  include CliHelper

  # A server that records every request, to prove --data never makes one
  def start_server
    @server = TCPServer.new("127.0.0.1", 0)
    @paths = []
    @thread = Thread.new do
      loop do
        client = @server.accept
        @paths << client.gets.to_s
        client.write("HTTP/1.1 500 X\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        client.close
      rescue IOError, Errno::EBADF
        break
      end
    end
    "http://127.0.0.1:#{@server.addr[1]}/odata"
  end

  def teardown
    @server&.close
    @thread&.kill
    super
  end

  def write(name, text)
    path = File.join(@tmpdir, name)
    File.write(path, text)
    path
  end

  COHORTS = "Cohort,2023,2024,2025\n1-2 sales,412,398,377\n3-5 sales,210,224,198\n6-10 sales,95,101,110\n".freeze

  def test_charts_a_csv_without_asking_the_mls
    add_bearer("A", endpoint: start_server)
    data = write("cohorts.csv", COHORTS)
    out = File.join(@tmpdir, "charts", "cohorts.html")
    result = cli("chart", "--data", data, "--type", "bar", "--title", "Agents by sales per year", "--note", "Closed sides only.", "--output", out)
    assert result.success?, result.stderr

    assert_equal({ "chart" => "bar", "title" => "Agents by sales per year", "data" => data, "rows" => 3,
                   "columns" => { "x" => "Cohort", "y" => %w[2023 2024 2025] }, "points" => 9, "saved" => out, "opened" => false },
                 result.json)
    # Paths are left out of the check: a random temp folder name can contain these digits
    shown = JSON.generate(result.json.except("data", "saved"))
    %w[412 398 224 101].each { |v| refute_includes shown, v, "no table values in the summary" }
    assert_empty @paths, "no request reached the MLS server"

    html = File.read(out)
    assert_includes html, "Licensed to the Apache Software Foundation"
    assert_includes html, %("data":["1-2 sales","3-5 sales","6-10 sales"])
    assert_includes html, "Closed sides only."
  end

  def test_works_with_no_mls_set_up
    data = write("t.json", [{ "City" => "Irvine", "Median Price" => 1_250_000 }, { "City" => "Tustin", "Median Price" => 980_000 }].to_json)
    result = cli("chart", "--data", data)
    assert result.success?, result.stderr
    summary = result.json
    assert_equal "bar", summary["type_chosen"]
    assert_equal "2 categories and one number", summary["why"]
    assert summary["saved"].start_with?(File.join(@tmpdir, "cache", "charts", "chart-data-median_price_by_city-")), summary["saved"]
  end

  def test_chooses_a_calendar_for_daily_dates
    start = Date.new(2025, 1, 1)
    data = write("daily.csv", "Date,NewListings\n" + Array.new(150) { |i| "#{start + i},#{i % 9}" }.join("\n"))
    result = cli("chart", "--data", data)
    assert result.success?, result.stderr
    assert_equal "calendar", result.json["type_chosen"]
    assert_match(/first column is daily dates spanning 5 months/, result.json["why"])
    assert_equal({ "x" => "Date", "value" => "NewListings" }, result.json["columns"])
  end

  def test_sankey_grouped_bar_and_dot_plot_by_name
    flows = write("flow.csv", "source,target,value\nActive,Pending,120\nPending,Closed,100\n")
    result = cli("chart", "--data", flows, "--type", "Sankey")
    assert result.success?, result.stderr
    assert_equal "sankey", result.json["chart"]
    assert_includes File.read(result.json["saved"]), %("type":"sankey")

    long = write("weekday.csv", "Weekday,Agent,New\nMon,Ann,3\nMon,Bob,4\nTue,Ann,5\nTue,Bob,2\n")
    result = cli("chart", "--data", long, "--type", "stacked bar", "--x", "Weekday", "--y", "New", "--series", "Agent")
    assert result.success?, result.stderr
    assert_equal({ "chart" => "bar", "variant" => "stack" }, result.json.slice("chart", "variant"))
    assert_equal({ "x" => "Weekday", "series" => "Agent", "y" => ["New"] }, result.json["columns"])

    ratios = write("ratios.csv", "Agent,Ratio\nAnn,0.97\nAnn,0.99\nBob,1.01\n")
    result = cli("chart", "--data", ratios, "--type", "dot plot")
    assert result.success?, result.stderr
    assert_equal "strip", result.json["chart"]
  end

  def test_refuses_search_filters_and_listing_options
    data = write("cohorts.csv", COHORTS)
    [%w[--eq City=Irvine], %w[--max 50], %w[--filter x], %w[--agg median], %w[Property]].each do |extra|
      result = cli("chart", "--data", data, *extra)
      refute result.success?, extra.inspect
      assert_match(/#{Regexp.escape(extra.first)} doesn't apply with --data: the table is charted as it is, and no MLS is searched/, result.stderr)
    end
  end

  def test_unknown_type_and_protected_columns
    data = write("cohorts.csv", COHORTS)
    result = cli("chart", "--data", data, "--type", "donutt")
    refute result.success?
    assert_match(/unknown chart type "donutt"\. Did you mean donut\? Supported: line, bar/, result.stderr)

    result = cli("chart", "--data", write("p.csv", "City,PublicRemarks,Count\nIrvine,Lovely home,3\n"))
    refute result.success?
    assert_match(/PublicRemarks is listing content/, result.stderr)
    refute_includes result.stderr, "Lovely home"
  end

  def test_tiles
    data = write("cohorts.csv", COHORTS)
    tiles = write("tiles.json", { "Agents" => 737, "Median volume" => 2_450_000 }.to_json)
    result = cli("chart", "--data", data, "--tiles", tiles, "--subtitle", "Orange County")
    assert result.success?, result.stderr
    html = File.read(result.json["saved"])
    assert_includes html, %(<div class="label">Median volume</div><div class="value">$2,450,000</div>)
    assert_includes html, %(<p class="sub">Orange County</p>)
  end
end
