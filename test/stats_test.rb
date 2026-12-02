require "test_helper"

# Stats tables: options, grouping by field, period and series, percentiles, and limits
class StatsTest < Minitest::Test
  S = ResoCli::Stats

  SALES = [
    { "CloseDate" => "2026-01-05", "ClosePrice" => 500_000, "City" => "Irvine", "PropertySubType" => "Condominium" },
    { "CloseDate" => "2026-01-20", "ClosePrice" => 700_000, "City" => "Irvine", "PropertySubType" => "SingleFamilyResidence" },
    { "CloseDate" => "2026-02-11", "ClosePrice" => 900_000, "City" => "Tustin", "PropertySubType" => "SingleFamilyResidence" },
    { "CloseDate" => "2026-04-02", "ClosePrice" => 600_000, "City" => "Irvine", "PropertySubType" => "Condominium" },
    { "CloseDate" => "2026-04-30", "ClosePrice" => 801_000, "City" => "Tustin", "PropertySubType" => "Condominium" },
    { "CloseDate" => nil, "ClosePrice" => nil, "City" => "Irvine", "PropertySubType" => "Condominium" }
  ].freeze

  def table(**opts) = S.build(SALES, S.spec(**opts))

  def test_defaults
    assert_equal({ value: nil, group: nil, period: nil, series: nil, aggs: %w[count], limit: 25 }, S.spec)
    assert_equal %w[count median avg min max], S.spec(value: "ClosePrice")[:aggs]
    assert_equal({ value: "ClosePrice", group: "CloseDate", period: "month", series: "City", aggs: %w[median p90], limit: 25 },
                 S.spec(value: "ClosePrice", by: "CloseDate:month", series: "City", agg: "median, p90"))
    assert_equal %w[CloseDate City ClosePrice], S.fields(S.spec(value: "ClosePrice", by: "CloseDate:month", series: "City"))
  end

  def test_rejects_options_that_dont_fit
    {
      { by: "CloseDate:decade" } => /must be one of: day, week/,
      { series: "City" } => /--series needs --by/,
      { agg: "median" } => /needs --value FIELD/,
      { value: "ClosePrice", agg: "mode" } => /isn't one of/,
      { value: "ClosePrice", agg: "p100" } => /isn't one of/,
      { limit: "0" } => /must be positive/
    }.each do |opts, message|
      error = assert_raises(ArgumentError, opts.inspect) { S.spec(**opts) }
      assert_match message, error.message
    end
  end

  def test_overall_numbers
    t = table(value: "ClosePrice", agg: "count,median,avg,min,max,sum,p25")
    assert_equal %w[count median avg min max sum p25], t[:columns]
    assert_equal [[5, 700_000, 700_200, 500_000, 900_000, 3_501_000, 600_000]], t[:rows]
    assert_equal 1, t[:skipped], "the sale without a price is left out"
    assert_equal 6, t[:records]
  end

  def test_count_only_counts_every_record
    t = table(by: "City")
    assert_equal [["Irvine", 4], ["Tustin", 2]], t[:rows]
    assert_equal 6, t[:used]
  end

  def test_by_month_in_order
    t = table(value: "ClosePrice", by: "CloseDate:month", agg: "count,median")
    assert_equal ["CloseDate (month)", "count", "median"], t[:columns]
    assert_equal [["2026-01", 2, 600_000], ["2026-02", 1, 900_000], ["2026-04", 2, 700_500]], t[:rows]
  end

  def test_by_quarter_with_series
    t = table(value: "ClosePrice", by: "CloseDate:quarter", series: "PropertySubType", agg: "count,median")
    assert_equal ["CloseDate (quarter)", "PropertySubType", "count", "median"], t[:columns]
    assert_equal [["2026 Q1", "SingleFamilyResidence", 2, 800_000],
                  ["2026 Q1", "Condominium", 1, 500_000],
                  ["2026 Q2", "Condominium", 2, 700_500]], t[:rows]
    assert_equal [{ "CloseDate (quarter)" => "2026 Q1", "PropertySubType" => "SingleFamilyResidence", "count" => 2, "median" => 800_000 }],
                 S.as_hashes(t).first(1)
  end

  def test_limit_keeps_the_largest_groups
    records = (1..30).flat_map { |i| Array.new(i) { { "City" => "C#{i}" } } }
    t = S.build(records, S.spec(by: "City", limit: 3))
    assert_equal [["C30", 30], ["C29", 29], ["C28", 28]], t[:rows]
    assert_match(/3 largest of 30 City groups/, t[:notes].first)
  end

  def test_build_keeps_every_row_past_the_print_cap
    records = (1..(S::MAX_ROWS + 50)).map { |i| { "ListAgentFullName" => "Agent #{i}" } }
    t = S.build(records, S.spec(by: "ListAgentFullName", limit: 10_000))
    assert_equal S::MAX_ROWS + 50, t[:rows].size, "the command caps printed rows, not build"
    assert_empty t[:notes]
  end

  def test_rounding
    assert_equal 2, S.round(2.0)
    assert_equal 2.33, S.round(7 / 3.0)
    assert_equal 5, S.round(5)
  end
end
