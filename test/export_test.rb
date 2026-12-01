require "test_helper"
require "csv"

# Saving results to files (--output) and fetching every page (--all / --max), without a server.
class ExportTest < Minitest::Test
  # Stands in for a ResoTransport query: a first page plus @odata.nextLink pages
  class FakeQuery
    attr_reader :next_link

    def initialize(first_page, first_link, later_pages)
      @first_page = first_page
      @next_link = first_link
      @pages = later_pages
    end

    def results = @first_page.dup

    def next_page
      return nil unless @next_link

      page = @pages.fetch(@next_link)
      @next_link = page["@odata.nextLink"]
      page["value"]
    end
  end

  def setup
    @dir = Dir.mktmpdir("reso_cli-export")
    @old_pwd = ENV["RESO_CLI_PWD"]
    ENV["RESO_CLI_PWD"] = @dir
  end

  def teardown
    ENV["RESO_CLI_PWD"] = @old_pwd
    FileUtils.remove_entry(@dir)
  end

  def three_page_query
    FakeQuery.new(
      [{ "Id" => 1 }, { "Id" => 2 }], "page2",
      { "page2" => { "value" => [{ "Id" => 3 }, { "Id" => 4 }], "@odata.nextLink" => "page3" },
        "page3" => { "value" => [{ "Id" => 5 }] } }
    )
  end

  def fetch(query, **opts)
    capture_io { @fetched = ResoCli.send(:fetch_results, query, **opts) }
    @fetched
  end

  def test_first_page_only_by_default
    result = fetch(three_page_query)
    assert_equal [1, 2], result[:records].map { |r| r["Id"] }
    assert_equal "page2", result[:next_link]
    refute result[:hit_max]
  end

  def test_all_follows_every_page
    result = fetch(three_page_query, all: true, max: 100)
    assert_equal [1, 2, 3, 4, 5], result[:records].map { |r| r["Id"] }
    assert_nil result[:next_link]
    refute result[:hit_max]
  end

  def test_all_stops_at_max
    result = fetch(three_page_query, all: true, max: 3)
    assert_equal [1, 2, 3], result[:records].map { |r| r["Id"] }
    assert result[:hit_max]
  end

  # A query that takes $top/$skip like a ResoTransport one. Serves `total` records, `top` per
  # page; with links: true it sends next links (as Trestle and CDL do), otherwise it reads
  # $top as a total and only pages with $skip. reject_top: answer any $top with HTTP 400.
  class PagedQuery
    attr_reader :next_link, :options, :requests

    def initialize(total, server_page: 10, links: true, reject_top: false)
      @total = total
      @server_page = server_page
      @links = links
      @reject_top = reject_top
      @options = {}
      @requests = []
    end

    def limit(n) = tap { @options[:top] = n }
    def offset(n) = tap { @options[:skip] = n }
    def select(*f) = tap { @options[:select] = f.join(",") }

    def results
      @requests << @options.slice(:top, :skip)
      if @reject_top && @options[:top]
        raise ResoTransport::RequestError.new(nil, { status: 400 })
      end

      serve(@options[:skip] || 0)
    end

    def next_page = serve(@cursor)

    private

    def serve(from)
      size = @options[:top] || @server_page
      page = (from...[from + size, @total].min).map { |i| { "Id" => i } }
      @cursor = from + page.length
      @next_link = @links && @cursor < @total ? "next" : nil
      page
    end
  end

  def test_all_asks_for_big_pages
    q = PagedQuery.new(2500).select("ListingKey")
    result = fetch(q, all: true, max: 10_000)
    assert_equal 2500, result[:records].length
    assert_equal [{ top: 1000 }], q.requests, "one query at 1,000 a page, then next links"
    assert_equal (0...2500).to_a, result[:records].map { |r| r["Id"] }

    q = PagedQuery.new(450)
    fetch(q, all: true, max: 10_000)
    assert_equal [{ top: 200 }], q.requests, "smaller pages when every field comes back"
  end

  def test_all_page_size_respects_top_and_max
    q = PagedQuery.new(100).limit(25)
    assert_equal 100, fetch(q, all: true, max: 1000)[:records].length
    assert_equal [{ top: 25 }], q.requests, "an explicit --top is the page size"

    q = PagedQuery.new(5000).select("ListingKey")
    result = fetch(q, all: true, max: 300)
    assert_equal [{ top: 300 }], q.requests, "never asks for more than --max"
    assert_equal 300, result[:records].length
    assert result[:hit_max]
  end

  def test_first_page_only_leaves_top_alone
    q = PagedQuery.new(50)
    assert_equal 10, fetch(q)[:records].length
    assert_equal [{}], q.requests
  end

  def test_all_pages_with_skip_when_server_sends_no_links
    q = PagedQuery.new(2300, links: false).select("ListingKey")
    result = fetch(q, all: true, max: 10_000)
    assert_equal (0...2300).to_a, result[:records].map { |r| r["Id"] }
    assert_equal [{ top: 1000 }, { top: 1000, skip: 1000 }, { top: 1000, skip: 2000 }], q.requests
  end

  def test_all_no_extra_skip_after_next_links
    q = PagedQuery.new(2000).select("ListingKey")
    result = fetch(q, all: true, max: 10_000)
    assert_equal 2000, result[:records].length
    assert_equal [{ top: 1000 }], q.requests, "a server that pages by key never gets a $skip"
  end

  def test_all_drops_top_the_server_rejects
    q = PagedQuery.new(25, reject_top: true)
    result = fetch(q, all: true, max: 10_000)
    assert_equal 25, result[:records].length
    assert_equal [{ top: 200 }, {}], q.requests, "asked again at the server's own page size"
  end

  # Stands in for a ResoTransport query when counting
  class CountQuery
    attr_reader :sent

    def initialize(status: 200) = @status = status
    def compile_params = { "$filter" => "City eq 'Irvine'" }
    def handle_response(r) = r

    def response(params)
      @sent = params
      raise ResoTransport::RequestError.new(nil, { status: @status }) unless @status == 200

      { "@odata.count" => 1234, "value" => [] }
    end

    def count = :fallback
  end

  def test_count_asks_for_no_records
    q = CountQuery.new
    assert_equal 1234, ResoCli.send(:count_matches, q)
    assert_equal({ "$filter" => "City eq 'Irvine'", "$top" => 0, "$count" => true }, q.sent)
  end

  def test_count_falls_back_when_top_zero_is_rejected
    assert_equal :fallback, ResoCli.send(:count_matches, CountQuery.new(status: 400))
    assert_raises(ResoTransport::RequestError) { ResoCli.send(:count_matches, CountQuery.new(status: 401)) }
  end

  def test_json_output
    path = ResoCli.send(:write_records, "out/listings.json", [{ "Id" => 1, "City" => "Irvine" }])
    assert_equal File.join(@dir, "out", "listings.json"), path, "relative to where reso_cli was run; folders created"
    assert_equal [{ "Id" => 1, "City" => "Irvine" }], JSON.parse(File.read(path))
  end

  def test_csv_output
    records = [
      { "Id" => 1, "City" => "Irvine", "Media" => [{ "MediaURL" => "https://x/1.jpg" }] },
      { "Id" => 2, "ListPrice" => 1_500_000.0, "City" => "Costa Mesa, CA" }
    ]
    path = ResoCli.send(:write_records, "listings.CSV", records)
    rows = CSV.read(path)
    assert_equal %w[Id City Media ListPrice], rows[0], "union of fields, in first-seen order"
    assert_equal ["1", "Irvine", '[{"MediaURL":"https://x/1.jpg"}]', nil], rows[1], "nested data as JSON text; missing fields blank"
    assert_equal ["2", "Costa Mesa, CA", nil, "1500000.0"], rows[2]
  end

  def test_save_summary_notes
    more = ResoCli.send(:save_summary, "a.json", { records: [{}], next_link: "x", hit_max: false, max: 10 })
    assert_equal "json", more[:format]
    assert_match(/--all/, more[:note])

    capped = ResoCli.send(:save_summary, "b.csv", { records: [{}], next_link: "x", hit_max: true, max: 10 })
    assert_equal "csv", capped[:format]
    assert_match(/--max limit of 10/, capped[:note])

    done = ResoCli.send(:save_summary, "c.json", { records: [{}], next_link: nil, hit_max: false, max: 10 })
    assert_nil done[:note]
  end

  def test_option_parsing
    options = ResoCli.send(:parse_query_options, %w[Property --all --max 500 --output x.csv --top 50])
    assert_equal true, options[:all]
    assert_equal 500, options[:max]
    assert_equal "x.csv", options[:output]
    assert_equal 50, options[:top]
  end
end
