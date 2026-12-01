require "test_helper"
require "socket"

# `reso-plugin chart` against a tiny local MLS server: the query it sends, paging, the page it
# writes, and the summary it prints (which never includes listing data)
class ChartCommandTest < Minitest::Test
  include CliHelper

  METADATA = <<~XML.freeze
    <?xml version="1.0" encoding="utf-8"?>
    <edmx:Edmx xmlns:edmx="http://docs.oasis-open.org/odata/ns/edmx" Version="4.0">
      <edmx:DataServices>
        <Schema xmlns="http://docs.oasis-open.org/odata/ns/edm" Namespace="Example.Models">
          <EntityType Name="Property">
            <Key><PropertyRef Name="ListingKey"/></Key>
            <Property Name="ListingKey" Type="Edm.String"/>
            <Property Name="City" Type="Edm.String"/>
            <Property Name="StandardStatus" Type="Edm.String"/>
            <Property Name="PropertySubType" Type="Edm.String"/>
            <Property Name="ClosePrice" Type="Edm.Decimal"/>
            <Property Name="CloseDate" Type="Edm.Date"/>
            <Property Name="PublicRemarks" Type="Edm.String"/>
          </EntityType>
          <EntityContainer Name="Default">
            <EntitySet Name="Property" EntityType="Example.Models.Property"/>
          </EntityContainer>
        </Schema>
      </edmx:DataServices>
    </edmx:Edmx>
  XML

  PAGE1 = [
    { "CloseDate" => "2024-01-05", "ClosePrice" => 512_345, "City" => "Irvine" },
    { "CloseDate" => "2024-01-28", "ClosePrice" => 734_567, "City" => "</script><script>alert(1)</script>" }
  ].freeze
  PAGE2 = [{ "CloseDate" => "2024-03-02", "ClosePrice" => 912_345, "City" => "Tustin" }].freeze

  # Property queries get PAGE1 with a next link, and the next link gets PAGE2. With empty: true,
  # every query finds nothing. Every request path is kept in @paths, decoded.
  def start_server(empty: false)
    @server = TCPServer.new("127.0.0.1", 0)
    @paths = []
    base = "http://127.0.0.1:#{@server.addr[1]}/odata"
    @thread = Thread.new do
      loop do
        client = @server.accept
        line = client.gets.to_s
        nil while (h = client.gets) && h != "\r\n"
        path = URI.decode_www_form_component(line.split[1].to_s)
        @paths << path
        status, type, body =
          if path.include?("$metadata") then [200, "application/xml", METADATA]
          elsif empty then [200, "application/json", { value: [] }.to_json]
          elsif path.include?("page=2") then [200, "application/json", { value: PAGE2 }.to_json]
          else [200, "application/json", { value: PAGE1, "@odata.nextLink" => "#{base}/Property?page=2" }.to_json]
          end
        client.write("HTTP/1.1 #{status} X\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        client.close
      rescue IOError, Errno::EBADF
        break
      end
    end
    base
  end

  def teardown
    @server&.close
    @thread&.kill
    super
  end

  def data_paths = @paths.reject { |p| p.include?("$metadata") }

  def test_draws_a_page_and_prints_only_a_summary
    add_bearer("A", endpoint: start_server)
    out = File.join(@tmpdir, "charts", "sales.html")
    result = cli("chart", "--eq", "City=Irvine", "--ge", "CloseDate=2024-01-01", "--x", "closedate", "--y", "ClosePrice",
                 "--agg", "median", "--by", "month", "--output", out)
    assert result.success?, result.stderr

    summary = result.json
    assert_equal({ "chart" => "line", "title" => "Median Close Price by month of Close Date", "x" => "CloseDate", "y" => "ClosePrice",
                   "agg" => "median", "by" => "month", "records" => 3, "charted" => 3, "points" => 2,
                   "saved" => out, "opened" => false }, summary)
    %w[512345 734567 912345 Tustin alert].each { |v| refute_includes result.stdout, v, "no listing data in the summary" }

    first = data_paths.first
    assert_includes first, "$select=CloseDate,ClosePrice", "only the chart's fields"
    assert_includes first, "$filter=City eq 'Irvine' and CloseDate ge 2024-01-01"
    assert_includes first, "$top=1000", "big pages, since $select keeps records small"
    assert_equal 2, data_paths.size, "followed the next link"

    html = File.read(out)
    assert_includes html, "<title>Median Close Price by month of Close Date</title>"
    assert_includes html, "Licensed to the Apache Software Foundation", "ECharts is written into the page"
    assert_includes html, %("labels":["2024-01","2024-03"])
    assert_includes html, "A · Property · City eq Irvine, CloseDate ge 2024-01-01 · 3 of 3 records charted"
  end

  def test_saves_to_the_cache_by_default_and_escapes_values
    add_bearer("A", endpoint: start_server)
    result = cli("chart", "Property", "--x", "City", "--type", "pie", "--title", "Sales by city")
    assert result.success?, result.stderr
    path = result.json["saved"]
    assert path.start_with?(File.join(@tmpdir, "cache", "charts", "chart-A-sales_by_city-")), path
    html = File.read(path)
    refute_includes html, "</script><script>alert(1)", "a value can't break out of the script"
    assert_includes html, "<\\/script><script>alert(1)<\\/script>"
    assert_equal 3, result.json["points"], "three slices"
  end

  def test_checks_fields_against_the_metadata
    add_bearer("A", endpoint: start_server)
    result = cli("chart", "--x", "ClosPrice", "--type", "histogram")
    refute result.success?
    assert_includes result.stderr, "Property has no field named ClosPrice. Did you mean ClosePrice?"

    result = cli("chart", "--x", "City", "--y", "PublicRemarks", "--type", "box")
    refute result.success?
    assert_match(/PublicRemarks is listing content kept out of charts/, result.stderr)
    assert_empty data_paths, "nothing was fetched"
  end

  def test_explains_bad_options
    add_bearer("A", endpoint: start_server)
    result = cli("chart", "--x", "City", "--agg", "median")
    refute result.success?
    assert_match(/--agg median needs --y FIELD.*Usage: reso-plugin chart/, result.stderr)

    result = cli("chart", "--x", "City", "--select", "City")
    refute result.success?
    assert_match(/--select doesn't apply to chart/, result.stderr)
  end

  def test_says_when_nothing_matches
    add_bearer("A", endpoint: start_server(empty: true))
    result = cli("chart", "--x", "City", "--eq", "City=Nowhere")
    refute result.success?
    assert_match(/No Property records match those filters on A/, result.stderr)
  end
end
