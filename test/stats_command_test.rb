require "csv"
require "test_helper"
require "socket"

# `reso-plugin stats` against a tiny local MLS server: the query it sends, paging, and the table
# it prints (aggregates only, never listing rows)
class StatsCommandTest < Minitest::Test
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

  def test_prints_a_table_of_aggregates
    add_bearer("A", endpoint: start_server)
    result = cli("stats", "--eq", "City=Irvine", "--value", "closeprice", "--by", "CloseDate:month", "--agg", "count,median,max")
    assert result.success?, result.stderr
    assert_equal({ "mls" => "A", "resource" => "Property", "records" => 3, "counted" => 3, "value" => "ClosePrice",
                   "columns" => ["CloseDate (month)", "count", "median", "max"],
                   "rows" => [{ "CloseDate (month)" => "2024-01", "count" => 2, "median" => 623_456, "max" => 734_567 },
                              { "CloseDate (month)" => "2024-03", "count" => 1, "median" => 912_345, "max" => 912_345 }] },
                 result.json)
    refute_includes result.stdout, "alert", "no listing rows"

    first = data_paths.first
    assert_includes first, "$select=CloseDate,ClosePrice"
    assert_includes first, "$filter=City eq 'Irvine'"
    assert_equal 2, data_paths.size, "followed the next link"
  end

  def test_count_only_asks_for_the_key_and_saves_csv
    add_bearer("A", endpoint: start_server)
    out = File.join(@tmpdir, "out", "by-city.csv")
    result = cli("stats", "--by", "City", "--output", out)
    assert result.success?, result.stderr
    assert_includes data_paths.first, "$select=City"
    assert_equal out, result.json["saved"]
    rows = CSV.read(out)
    assert_equal %w[City count], rows.first
    assert_equal 4, rows.size, "a header and three cities"

    cli("stats")
    assert(data_paths.any? { |p| p.include?("$select=ListingKey") }, "with nothing to group, only each listing's key")
  end

  def test_saved_table_prints_only_a_summary
    add_bearer("A", endpoint: start_server)
    out = File.join(@tmpdir, "by-city.json")
    result = cli("stats", "--by", "City", "--output", out)
    assert result.success?, result.stderr
    refute result.json.key?("rows"), "rows go to the file, not the conversation"
    assert_equal 3, result.json["rows_saved"]
    assert_equal %w[City count], result.json["columns"]
    assert_equal 3, JSON.parse(File.read(out))["rows"].size
  end

  def test_checks_fields_and_options
    add_bearer("A", endpoint: start_server)
    result = cli("stats", "--value", "ClosPrice")
    refute result.success?
    assert_includes result.stderr, "Property has no field named ClosPrice. Did you mean ClosePrice?"

    result = cli("stats", "--by", "City", "--value", "PublicRemarks")
    refute result.success?
    assert_match(/PublicRemarks is listing content kept out of stats/, result.stderr)

    result = cli("stats", "--agg", "median")
    refute result.success?
    assert_match(/needs --value FIELD.*Usage: reso-plugin stats/, result.stderr)

    result = cli("stats", "--select", "City")
    refute result.success?
    assert_match(/--select doesn't apply to stats/, result.stderr)
    assert_empty data_paths
  end

  def test_says_when_nothing_matches
    add_bearer("A", endpoint: start_server(empty: true))
    result = cli("stats", "--eq", "City=Nowhere")
    refute result.success?
    assert_match(/No Property records match those filters on A/, result.stderr)
  end
end
