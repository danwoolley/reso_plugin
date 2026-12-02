require "test_helper"

# One chart look for the whole plugin: listing charts and --data charts load the same theme
class ChartThemeTest < Minitest::Test
  T = ResoCli::ChartTheme

  def test_light_and_dark_have_the_same_tokens
    assert_equal T::LIGHT.keys, T::DARK.keys
    assert_equal 8, T::LIGHT[:palette].size
    assert_equal T::LIGHT[:palette].size, T::DARK[:palette].size, "a series keeps its slot in both modes"
    refute_equal T::LIGHT[:palette], T::DARK[:palette], "dark mode has its own, lighter colours"
  end

  def test_both_chart_pages_use_it
    listing_spec = ResoCli::Chart.spec(x: "City")
    listing = ResoCli::ChartPage.html(ResoCli::Chart.build([{ "City" => "Irvine" }], listing_spec), listing_spec,
                                      title: "T", mls_name: "A", filters: "")
    table = { columns: %w[City n], rows: [["Irvine", 3]] }
    data_spec = ResoCli::DataChart.spec(table)
    data = ResoCli::ChartPage.data_html(ResoCli::DataChart.build(table, data_spec), data_spec,
                                        title: "T", subtitle: "S", source: "t.csv", rows: 1)
    [listing, data].each do |html|
      assert_includes html, "function resoTheme(dark)"
      assert_includes html, T::LIGHT[:palette].first
      assert_includes html, T::DARK[:palette].first
      assert_includes html, "--line: #{T::LIGHT[:line]};", "the page's CSS matches the chart"
      assert_match(/@font-face \{ font-family: Figtree; [^}]*src: url\(data:font\/woff2;base64,[A-Za-z0-9+\/=]{1000,}\)/, html,
                   "the headline font is written into the page")
      refute_match(/fonts\.(googleapis|gstatic)\.com/, html, "no font is loaded from the internet")
    end
    refute_includes listing, 'echarts.init(el, dark ? "dark"', "not ECharts' built-in dark theme"
  end
end
