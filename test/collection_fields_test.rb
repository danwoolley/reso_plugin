require "csv"
require "test_helper"
require "socket"

# Fields whose metadata type is a collection of complex objects, like Connect Data Labs'
# RawMlsProperty.RawMlsFields: typed Collection(System.Collections.Generic.KeyValuePair_2OfString_String)
# but sent as one JSON object of the MLS's own fields. `search` prints and saves them as sent.
class CollectionFieldsTest < Minitest::Test
  include CliHelper

  METADATA = <<~XML.freeze
    <?xml version="1.0" encoding="utf-8"?>
    <edmx:Edmx xmlns:edmx="http://docs.oasis-open.org/odata/ns/edmx" Version="4.0">
      <edmx:DataServices>
        <Schema xmlns="http://docs.oasis-open.org/odata/ns/edm" Namespace="Example.Models">
          <EntityType Name="RawMlsProperty">
            <Key><PropertyRef Name="ListingKey"/></Key>
            <Property Name="ListingKey" Type="Edm.String"/>
            <Property Name="ModificationTimestamp" Type="Edm.DateTimeOffset"/>
            <Property Name="RawMlsFields" Type="Collection(System.Collections.Generic.KeyValuePair_2OfString_String)"/>
            <Property Name="Pairs" Type="Collection(System.Collections.Generic.KeyValuePair_2OfString_String)"/>
          </EntityType>
          <EntityContainer Name="Default">
            <EntitySet Name="RawMlsProperty" EntityType="Example.Models.RawMlsProperty"/>
          </EntityContainer>
        </Schema>
        <Schema xmlns="http://docs.oasis-open.org/odata/ns/edm" Namespace="System.Collections.Generic">
          <ComplexType Name="KeyValuePair_2OfString_String" />
        </Schema>
      </edmx:DataServices>
    </edmx:Edmx>
  XML

  RECORD = {
    "ListingKey" => "abc",
    "ModificationTimestamp" => "2026-11-30T10:20:30Z",
    # As CDL sends it: one object, not an array
    "RawMlsFields" => { "City" => "Irvine", "BedroomsTotal" => "3", "PublicRemarks" => "Lovely home",
                        "PrivateRemarks" => "Call first" },
    # As the metadata describes it: an array of key/value objects
    "Pairs" => [{ "Key" => "City", "Value" => "Irvine" }, { "Key" => "PublicRemarks", "Value" => "Lovely home" }]
  }.freeze

  def start_server
    @server = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new do
      loop do
        client = @server.accept
        line = client.gets.to_s
        nil while (h = client.gets) && h != "\r\n"
        path = URI.decode_www_form_component(line.split[1].to_s)
        type, body =
          if path.include?("$metadata") then ["application/xml", METADATA]
          else ["application/json", { value: [RECORD] }.to_json]
          end
        client.write("HTTP/1.1 200 OK\r\nContent-Type: #{type}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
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

  def test_search_prints_collection_fields_without_protected_ones
    add_bearer("A", endpoint: start_server)
    result = cli("search", "RawMlsProperty", "--top", "1")
    assert result.success?, result.stderr

    record = result.json["results"].first
    assert_equal({ "City" => "Irvine", "BedroomsTotal" => "3" }, record["RawMlsFields"])
    assert_equal [{ "Key" => "City", "Value" => "Irvine" }], record["Pairs"]
    assert_equal %w[Pairs.PublicRemarks RawMlsFields.PrivateRemarks RawMlsFields.PublicRemarks],
                 result.json["protected_fields_omitted"]
    refute_includes result.stdout, "Lovely home"
  end

  def test_search_include_protected_keeps_nested_fields
    add_bearer("A", endpoint: start_server)
    result = cli("search", "RawMlsProperty", "--top", "1", "--include-protected")
    assert result.success?, result.stderr
    record = result.json["results"].first
    assert_equal RECORD["RawMlsFields"], record["RawMlsFields"]
    assert_equal RECORD["Pairs"], record["Pairs"]
  end

  def test_output_json_keeps_collection_fields_as_sent
    add_bearer("A", endpoint: start_server)
    result = cli("search", "RawMlsProperty", "--top", "1", "--output", "raw.json")
    assert result.success?, result.stderr

    saved = JSON.parse(File.read(File.join(@tmpdir, "raw.json"))).first
    assert_equal RECORD["RawMlsFields"], saved["RawMlsFields"]
    assert_equal RECORD["Pairs"], saved["Pairs"]
  end

  def test_output_csv_writes_collection_fields_as_json_cells
    add_bearer("A", endpoint: start_server)
    result = cli("search", "RawMlsProperty", "--top", "1", "--output", "raw.csv")
    assert result.success?, result.stderr

    row = CSV.read(File.join(@tmpdir, "raw.csv"), headers: true).first
    assert_equal RECORD["RawMlsFields"], JSON.parse(row["RawMlsFields"])
    assert_equal RECORD["Pairs"], JSON.parse(row["Pairs"])
  end
end

# The parser fix on its own: a collection-typed property given one object, a list, or a string
class CollectionPropertyParseTest < Minitest::Test
  def property(type)
    ResoTransport::Property.new("F", type, {}, true)
  end

  def test_an_object_is_kept_as_sent
    value = { "City" => "Irvine", "Beds" => "3" }
    assert_equal value, property("Collection(Example.Pair)").parse(value)
  end

  def test_a_list_and_a_comma_separated_string_still_parse_as_before
    assert_equal %w[a b], property("Collection(Edm.String)").parse(%w[a b])
    assert_equal %w[a b], property("Collection(Edm.String)").parse("a, b")
  end

  def test_a_number_is_kept_as_sent
    assert_equal 3, property("Collection(Edm.Int32)").parse(3)
  end
end
