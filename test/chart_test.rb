require "test_helper"

# Chart data: options, grouping by period and category, aggregation, and each chart type
class ChartTest < Minitest::Test
  C = ResoCli::Chart

  SALES = [
    { "CloseDate" => "2024-01-05", "ClosePrice" => 500_000, "City" => "Irvine", "PropertySubType" => "Condominium" },
    { "CloseDate" => "2024-01-20", "ClosePrice" => 700_000, "City" => "Irvine", "PropertySubType" => "SingleFamilyResidence" },
    { "CloseDate" => "2024-02-11", "ClosePrice" => 900_000, "City" => "Tustin", "PropertySubType" => "SingleFamilyResidence" },
    { "CloseDate" => "2024-04-02", "ClosePrice" => 600_000, "City" => "Irvine", "PropertySubType" => "Condominium" },
    { "CloseDate" => "2024-04-30T18:00:00Z", "ClosePrice" => "800000", "City" => "Tustin", "PropertySubType" => "Condominium" },
    { "CloseDate" => nil, "ClosePrice" => 1_000_000, "City" => nil, "PropertySubType" => "Condominium" }
  ].freeze

  def spec(**opts) = C.spec(**opts)

  def test_defaults
    assert_equal({ type: "line", x: "CloseDate", y: "ClosePrice", agg: "avg", by: "month", series: nil, bins: 20, limit: 25 },
                 spec(x: "CloseDate", y: "ClosePrice", by: "month"))
    assert_equal "bar", spec(x: "City")[:type]
    assert_equal "count", spec(x: "City")[:agg], "without --y, bars count listings"
    assert_equal %w[CloseDate ClosePrice City], C.fields(spec(x: "CloseDate", y: "ClosePrice", by: "month", series: "City"))
  end

  def test_rejects_options_that_dont_fit
    {
      { x: nil } => /--x FIELD is required/,
      { x: "City", type: "donut" } => /--type must be one of/,
      { x: "CloseDate", by: "decade" } => /--by must be one of/,
      { x: "City", agg: "median" } => /needs --y FIELD/,
      { x: "City", y: "ClosePrice", agg: "mode" } => /--agg must be one of/,
      { x: "LivingArea", type: "scatter" } => /give both/,
      { x: "LivingArea", y: "ClosePrice", type: "scatter", agg: "avg" } => /don't apply to a scatter/,
      { x: "ClosePrice", y: "LivingArea", type: "histogram" } => /leave out --y/,
      { x: "City", type: "box" } => /give --y/,
      { x: "City", y: "ClosePrice", type: "pie", series: "PropertySubType" } => /--series doesn't apply/,
      { x: "ClosePrice", type: "histogram", bins: 0 } => /must be positive/
    }.each do |opts, message|
      error = assert_raises(ArgumentError, opts.inspect) { spec(**opts) }
      assert_match message, error.message
    end
  end

  def test_line_by_month_with_median
    data = C.build(SALES, spec(x: "CloseDate", y: "ClosePrice", agg: "median", by: "month"))
    assert_equal :category, data[:kind]
    assert_equal %w[2024-01 2024-02 2024-04], data[:labels], "months in order; months without sales aren't invented"
    assert_equal [600_000.0, 900_000, 700_000.0], data[:series].first[:values]
    assert_equal 5, data[:used]
    assert_equal 1, data[:skipped], "the sale without a date is skipped"
    assert_equal 6, data[:records]
  end

  def test_parsed_dates_work_too
    records = [{ "D" => Date.new(2024, 3, 9) }, { "D" => DateTime.new(2024, 3, 30, 22, 0, 0) }, { "D" => Time.utc(2024, 5, 1) }]
    assert_equal %w[2024-03 2024-05], C.build(records, spec(x: "D", by: "month"))[:labels]
  end

  def test_periods
    by = ->(period) { C.build(SALES, spec(x: "CloseDate", by: period))[:labels] }
    assert_equal ["2024 Q1", "2024 Q2"], by.("quarter")
    assert_equal ["2024"], by.("year")
    assert_equal %w[2024-01-01 2024-01-15 2024-02-05 2024-04-01 2024-04-29], by.("week"), "weeks start on Monday"
    assert_equal [2, 1, 2], C.build(SALES, spec(x: "CloseDate", by: "month"))[:series].first[:values], "count by default"
  end

  def test_bars_by_category_largest_first_with_series
    data = C.build(SALES, spec(x: "City", y: "ClosePrice", agg: "sum", series: "PropertySubType"))
    assert_equal ["Irvine", "Tustin", "(none)"], data[:labels], "largest total first"
    names = data[:series].map { |s| s[:name] }
    assert_equal %w[Condominium SingleFamilyResidence], names, "most common series first"
    condo = data[:series].first[:values]
    assert_equal [1_100_000, 800_000.0, 1_000_000], condo
    assert_equal [700_000, 900_000, nil], data[:series].last[:values], "no single-family sales without a city"
  end

  def test_limit_keeps_the_largest_groups
    records = (1..30).map { |i| { "City" => "City#{i}", "N" => i } }
    data = C.build(records, spec(x: "City", y: "N", agg: "sum", limit: 5))
    assert_equal %w[City30 City29 City28 City27 City26], data[:labels]
    assert_match(/5 largest of 30 City groups/, data[:notes].first)
  end

  def test_numeric_categories_stay_in_order
    records = [{ "Beds" => 3 }, { "Beds" => 1 }, { "Beds" => 3 }, { "Beds" => 2 }]
    data = C.build(records, spec(x: "Beds"))
    assert_equal %w[1 2 3], data[:labels]
    assert_equal [1, 1, 2], data[:series].first[:values]
  end

  def test_list_values_become_one_label
    data = C.build([{ "View" => %w[Ocean Hills] }, { "View" => [] }], spec(x: "View"))
    assert_equal ["Ocean, Hills", "(none)"].sort, data[:labels].sort
  end

  def test_pie_folds_small_slices_into_other
    records = (1..12).flat_map { |i| Array.new(i) { { "City" => "C#{i}" } } }
    data = C.build(records, spec(x: "City", type: "pie", limit: 4))
    assert_equal :pie, data[:kind]
    assert_equal [["C12", 12], ["C11", 11], ["C10", 10], ["Other", 45]], data[:slices]
    assert_match(/9 smallest of 12 slices/, data[:notes].first)
    assert_raises(ArgumentError) { C.build(records.map { |r| r.merge("P" => 1) }, spec(x: "City", y: "P", agg: "avg", type: "pie", limit: 4)) }
  end

  def test_scatter_points_with_dates_and_series
    data = C.build(SALES, spec(x: "CloseDate", y: "ClosePrice", type: "scatter", series: "City"))
    assert_equal :points, data[:kind]
    assert data[:x_time], "dates go on a time axis"
    irvine = data[:series].find { |s| s[:name] == "Irvine" }
    assert_equal [Date.new(2024, 1, 5).to_time.utc.to_i * 1000, 500_000], irvine[:points].first
    assert_equal 5, data[:used]
  end

  def test_scatter_thins_out_very_large_results
    records = (1..12_000).map { |i| { "A" => i, "B" => i * 2 } }
    data = C.build(records, spec(x: "A", y: "B", type: "scatter"))
    assert_equal C::MAX_POINTS, data[:series].first[:points].size
    assert_equal 12_000, data[:used]
    assert_match(/Plotted 5000 of 12000/, data[:notes].first)
  end

  def test_histogram
    records = [100, 150, 200, 250, 300, 300, nil, "x"].map { |v| { "ListPrice" => v } }
    data = C.build(records, spec(x: "ListPrice", type: "histogram", bins: 4))
    assert_equal :histogram, data[:kind]
    assert_equal [1, 1, 1, 3], data[:bins].map { |b| b[:count] }, "the top value lands in the last bin"
    assert_in_delta 100, data[:bins].first[:from]
    assert_in_delta 300, data[:bins].last[:to]
    assert_equal 2, data[:skipped]
    one = C.build([{ "P" => 5 }, { "P" => 5 }], spec(x: "P", type: "histogram"))
    assert_equal [2], one[:bins].map { |b| b[:count] }, "a single value is one bin"
  end

  def test_box_shows_the_spread
    data = C.build(SALES, spec(x: "PropertySubType", y: "ClosePrice", type: "box"))
    assert_equal :box, data[:kind]
    assert_equal %w[Condominium SingleFamilyResidence], data[:labels]
    assert_equal [500_000, 575_000.0, 700_000.0, 850_000.0, 1_000_000], data[:boxes].first
    assert_equal [4, 2], data[:sizes]
  end

  def test_quantiles
    assert_equal 2.5, C.quantile([1, 2, 3, 4], 0.5)
    assert_equal 1.75, C.quantile([1, 2, 3, 4], 0.25)
    assert_equal 7, C.quantile([7], 0.9)
  end
end
