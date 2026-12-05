require "test_helper"
require "socket"

# `filter add`, `filter test` and `filter values` against a tiny local MLS server. With
# require_osn: true it acts like MLS Grid, which rejects any query whose $filter doesn't name
# OriginatingSystemName.
class FilterCheckTest < Minitest::Test
  include CliHelper

  METADATA = <<~XML.freeze
    <?xml version="1.0" encoding="utf-8"?>
    <edmx:Edmx xmlns:edmx="http://docs.oasis-open.org/odata/ns/edmx" Version="4.0">
      <edmx:DataServices>
        <Schema xmlns="http://docs.oasis-open.org/odata/ns/edm" Namespace="Example.Models">
          <EntityType Name="Property">
            <Key><PropertyRef Name="ListingKey"/></Key>
            <Property Name="ListingKey" Type="Edm.String"/>
            <Property Name="OriginatingSystemName" Type="Edm.String"/>
            <Property Name="StandardStatus" Type="Edm.String"/>
          </EntityType>
          <EntityContainer Name="Default">
            <EntitySet Name="Property" EntityType="Example.Models.Property"/>
          </EntityContainer>
        </Schema>
      </edmx:DataServices>
    </edmx:Edmx>
  XML

  RECORDS = [
    { "ListingKey" => "1", "OriginatingSystemName" => "realtrac", "StandardStatus" => "Active" },
    { "ListingKey" => "2", "OriginatingSystemName" => "realtrac", "StandardStatus" => "Closed" }
  ].freeze

  def start_server(require_osn: false)
    @server = TCPServer.new("127.0.0.1", 0)
    @paths = []
    @thread = Thread.new do
      loop do
        client = @server.accept
        line = client.gets.to_s
        nil while (h = client.gets) && h != "\r\n"
        path = URI.decode_www_form_component(line.split[1].to_s)
        @paths << path
        status, type, body =
          if path.include?("$metadata") then [200, "application/xml", METADATA]
          elsif require_osn && !path.match?(/\$filter=[^&]*OriginatingSystemName/)
            [400, "application/json", { error: { message: "Invalid OriginatingSystemName" } }.to_json]
          else
            [200, "application/json", { "@odata.count" => 1_222_827, value: path.include?("$top=0") ? [] : RECORDS }.to_json]
          end
        client.write("HTTP/1.1 #{status} X\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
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

  OSN = "OriginatingSystemName eq 'realtrac'".freeze

  def test_add_works_on_a_feed_that_accepts_unfiltered_queries
    add_bearer("A", endpoint: start_server)
    result = cli("filter", "add", OSN)
    assert result.success?, result.stderr
    assert_equal 1_222_827, result.json.dig("listings", "all")
    refute result.json["listings"].key?("all_unavailable")
    assert_equal [OSN], config_data["mls"]["A"]["filters"]
  end

  def test_add_on_a_feed_that_requires_a_filter
    add_bearer("A", endpoint: start_server(require_osn: true))
    result = cli("filter", "add", OSN)
    assert result.success?, result.stderr
    listings = result.json["listings"]
    assert_nil listings["all"]
    assert_includes listings["all_unavailable"], "Invalid OriginatingSystemName"
    assert_equal 1_222_827, listings["with_new_filter"]
    assert_equal [OSN], config_data["mls"]["A"]["filters"]

    # A second filter is checked together with the first
    result = cli("filter", "add", "StandardStatus eq 'Active'")
    assert result.success?, result.stderr
    assert_equal [OSN, "StandardStatus eq 'Active'"], config_data["mls"]["A"]["filters"]
  end

  def test_add_without_the_required_filter_explains_it
    add_bearer("A", endpoint: start_server(require_osn: true))
    result = cli("filter", "add", "StandardStatus eq 'Active'")
    refute result.success?
    assert_includes result.stderr, "Filters sent: StandardStatus eq 'Active'"
    assert_includes result.stderr, "requires an OriginatingSystemName filter"
    assert_nil config_data["mls"]["A"]["filters"]
  end

  def test_filter_test_on_a_feed_that_requires_a_filter
    add_bearer("A", endpoint: start_server(require_osn: true))
    result = cli("filter", "test")
    assert result.success?, result.stderr # no filters saved: nothing to test

    cli("filter", "add", OSN, "--no-check")
    cli("filter", "add", "StandardStatus eq 'Active'", "--no-check")
    result = cli("filter", "test")
    assert result.success?, result.stdout + result.stderr
    report = result.json
    assert report["ok"]
    assert_nil report["all_listings"]
    assert_includes report["all_listings_unavailable"], "Invalid OriginatingSystemName"
    assert_equal 1_222_827, report["with_all_filters"]
    status = report["filters"].find { |f| f["filter"] == "StandardStatus eq 'Active'" }
    assert status["ok"]
    assert_includes status["note"], "Not counted on its own"
  end

  def test_values_without_a_saved_filter_says_which_filter_the_feed_needs
    add_bearer("A", endpoint: start_server(require_osn: true))
    result = cli("filter", "values", "OriginatingSystemName")
    refute result.success?
    assert_includes result.stderr, "requires an OriginatingSystemName filter"
  end

  def test_values_falls_back_to_the_standing_filters
    add_bearer("A", endpoint: start_server(require_osn: true))
    cli("filter", "add", OSN, "--no-check")
    result = cli("filter", "values", "StandardStatus")
    assert result.success?, result.stderr
    assert_equal [OSN], result.json["sampled_with_filters"]
    assert_equal({ "Active" => 1, "Closed" => 1 }, result.json["values_in_sample"])
  end
end
