# `reso-plugin chart`: turn search results into chart data.
#
# Everything here is plain Ruby over the records the query returned (only the fields the chart
# needs, thanks to $select). The page itself is built by ChartPage; the command prints only a
# summary (how many records and points), so no listing data passes through the conversation.

require "date"
require "time"

module ResoCli
  module Chart
    TYPES   = %w[line bar scatter pie box histogram].freeze
    AGGS    = %w[count sum avg median min max].freeze
    PERIODS = %w[day week month quarter year].freeze
    # Most categories (bars, pie slices, boxes) and series a chart shows; the rest are dropped
    # (bars, boxes) or folded into "Other" (pie), and the summary says so
    DEFAULT_LIMIT = 25
    MAX_SERIES    = 8
    # Scatter plots draw at most this many points, picked evenly from the results
    MAX_POINTS    = 5_000
    DEFAULT_BINS  = 20

    DATE = /\A\d{4}-\d{2}-\d{2}/

    module_function

    # Work out the chart from the options: validates them and fills in defaults.
    # Returns a hash: type, x, y, agg, by, series, bins, limit.
    def spec(type: nil, x: nil, y: nil, agg: nil, by: nil, series: nil, bins: nil, limit: nil)
      raise ArgumentError, "--x FIELD is required" if x.to_s.empty?

      type ||= by ? "line" : "bar"
      raise ArgumentError, "--type must be one of: #{TYPES.join(', ')}" unless TYPES.include?(type)
      raise ArgumentError, "--by must be one of: #{PERIODS.join(', ')}" if by && !PERIODS.include?(by)

      case type
      when "scatter"
        raise ArgumentError, "a scatter chart plots --x against --y: give both" if y.to_s.empty?
        raise ArgumentError, "--agg and --by don't apply to a scatter chart, which plots every listing" if agg || by
      when "histogram"
        raise ArgumentError, "a histogram counts listings by --x: leave out --y, --agg and --by" if y || agg || by
      when "box"
        raise ArgumentError, "a box chart shows the spread of --y for each --x group: give --y" if y.to_s.empty?
        raise ArgumentError, "--agg doesn't apply to a box chart, which shows the whole spread" if agg
      else
        agg ||= y ? "avg" : "count"
        raise ArgumentError, "--agg must be one of: #{AGGS.join(', ')}" unless AGGS.include?(agg)
        raise ArgumentError, "--agg #{agg} needs --y FIELD (the value to #{agg})" if agg != "count" && y.to_s.empty?
      end
      raise ArgumentError, "--series doesn't apply to a #{type} chart" if series && %w[pie histogram box].include?(type)

      bins = (bins || DEFAULT_BINS).to_i
      limit = (limit || DEFAULT_LIMIT).to_i
      raise ArgumentError, "--bins and --limit must be positive" unless bins.positive? && limit.positive?

      { type: type, x: x, y: y.to_s.empty? ? nil : y, agg: agg, by: by, series: series, bins: bins, limit: limit }
    end

    # The fields to $select for a chart
    def fields(spec)
      [spec[:x], spec[:y], spec[:series]].compact.uniq
    end

    # Build the chart data from records. Returns a hash the page draws from:
    #   kind: :category (labels + series of values), :points (scatter), :box, :pie or :histogram
    # plus counts for the summary: records, used (records with the values the chart needs),
    # skipped, and notes.
    def build(records, spec)
      notes = []
      data = case spec[:type]
             when "scatter"   then points(records, spec, notes)
             when "histogram" then histogram(records, spec, notes)
             when "box"       then box(records, spec, notes)
             when "pie"       then pie(records, spec, notes)
             else categories(records, spec, notes)
             end
      data.merge(records: records.size, notes: notes)
    end

    # -- Line and bar: one value per x group (and per series) --

    def categories(records, spec, notes)
      groups = Hash.new { |h, k| h[k] = Hash.new { |hh, kk| hh[kk] = [] } } # x => series => values
      used = 0
      records.each do |r|
        key = group_key(r[spec[:x]], spec[:by])
        next if key.nil?

        value = spec[:agg] == "count" ? 1 : number(r[spec[:y]])
        next if value.nil?

        series = spec[:series] ? label(r[spec[:series]]) : nil
        groups[key][series] << value
        used += 1
      end

      keys = order_keys(groups, spec)
      if !spec[:by] && keys.size > spec[:limit]
        notes << "Showing the #{spec[:limit]} largest of #{keys.size} #{spec[:x]} groups (--limit to change)."
        keys = keys.first(spec[:limit])
      end

      series_names = if spec[:series]
                       totals = Hash.new(0)
                       groups.each_value { |by_series| by_series.each { |s, vals| totals[s] += vals.size } }
                       names = totals.sort_by { |s, n| [-n, s.to_s] }.map(&:first)
                       if names.size > MAX_SERIES
                         notes << "Showing the #{MAX_SERIES} most common #{spec[:series]} values of #{names.size}."
                         names = names.first(MAX_SERIES)
                       end
                       names
                     else
                       [nil]
                     end

      {
        kind: :category,
        labels: keys.map { |k| key_label(k, spec[:by]) },
        series: series_names.map do |name|
          { name: name, values: keys.map { |k| (vals = groups[k][name]).empty? ? nil : aggregate(vals, spec[:agg]) } }
        end,
        used: used, skipped: records.size - used
      }
    end

    # Dates and numbers in order; other groups largest first
    def order_keys(groups, spec)
      keys = groups.keys
      if spec[:by] || keys.all? { |k| k.is_a?(Numeric) }
        keys.sort
      else
        size = ->(k) { aggregate(groups[k].values.flatten, spec[:agg]) || 0 }
        keys.sort_by { |k| [-size.(k), k.to_s] }
      end
    end

    # -- Pie: slices by x, the smallest folded into "Other" --

    def pie(records, spec, notes)
      data = categories(records, spec.merge(limit: Float::INFINITY), [])
      slices = data[:labels].zip(data[:series].first[:values]).reject { |_, v| v.nil? }
      if slices.size > spec[:limit]
        unless %w[count sum].include?(spec[:agg])
          raise ArgumentError, "a pie chart with --agg #{spec[:agg]} can't fold #{slices.size} groups into \"Other\"; use a bar chart, or narrow the search"
        end

        kept = slices.first(spec[:limit] - 1)
        other = slices.drop(spec[:limit] - 1).sum { |_, v| v }
        notes << "The #{slices.size - kept.size} smallest of #{slices.size} slices are combined into \"Other\"."
        slices = kept + [["Other", other]]
      end
      { kind: :pie, slices: slices, used: data[:used], skipped: data[:skipped] }
    end

    # -- Scatter: one point per listing --

    def points(records, spec, notes)
      pts = records.filter_map do |r|
        x = axis_value(r[spec[:x]])
        y = number(r[spec[:y]])
        next if x.nil? || y.nil?

        point = [x, y]
        point << label(r[spec[:series]]) if spec[:series]
        point
      end
      used = pts.size
      if pts.size > MAX_POINTS
        step = pts.size.fdiv(MAX_POINTS)
        pts = Array.new(MAX_POINTS) { |i| pts[(i * step).floor] }
        notes << "Plotted #{MAX_POINTS} of #{used} listings, picked evenly."
      end
      series = if spec[:series]
                 names = pts.map(&:last).tally.sort_by { |s, n| [-n, s.to_s] }.map(&:first)
                 if names.size > MAX_SERIES
                   notes << "Showing the #{MAX_SERIES} most common #{spec[:series]} values of #{names.size}."
                   names = names.first(MAX_SERIES)
                 end
                 names.map { |n| { name: n, points: pts.select { |p| p.last == n }.map { |p| p.first(2) } } }
               else
                 [{ name: nil, points: pts }]
               end
      { kind: :points, x_time: date_field?(records, spec[:x]), series: series, used: used, skipped: records.size - used }
    end

    # -- Histogram: listings counted in equal-width bins of x --

    def histogram(records, spec, notes)
      values = records.filter_map { |r| number(r[spec[:x]]) }
      return { kind: :histogram, bins: [], used: 0, skipped: records.size } if values.empty?

      lo, hi = values.minmax
      count = values.uniq.size == 1 ? 1 : spec[:bins]
      width = count == 1 ? 1.0 : (hi - lo).fdiv(count)
      counts = Array.new(count, 0)
      values.each { |v| counts[[((v - lo) / width).floor, count - 1].min] += 1 }
      bins = counts.each_with_index.map { |n, i| { from: lo + (i * width), to: lo + ((i + 1) * width), count: n } }
      { kind: :histogram, bins: bins, used: values.size, skipped: records.size - values.size }
    end

    # -- Box: the spread of y for each x group --

    def box(records, spec, notes)
      groups = Hash.new { |h, k| h[k] = [] }
      records.each do |r|
        key = group_key(r[spec[:x]], spec[:by])
        y = number(r[spec[:y]])
        groups[key] << y unless key.nil? || y.nil?
      end
      keys = spec[:by] || groups.keys.all? { |k| k.is_a?(Numeric) } ? groups.keys.sort : groups.keys.sort_by { |k| [-groups[k].size, k.to_s] }
      if !spec[:by] && keys.size > spec[:limit]
        notes << "Showing the #{spec[:limit]} largest of #{keys.size} #{spec[:x]} groups (--limit to change)."
        keys = keys.first(spec[:limit])
      end
      used = groups.values.sum(&:size)
      {
        kind: :box,
        labels: keys.map { |k| key_label(k, spec[:by]) },
        boxes: keys.map { |k| five_numbers(groups[k]) },
        sizes: keys.map { |k| groups[k].size },
        used: used, skipped: records.size - used
      }
    end

    # -- Values --

    # A number from a field value (numbers, or text that is one); nil otherwise
    def number(value)
      case value
      when Numeric then value
      when /\A-?\d+(\.\d+)?\z/ then value.to_f
      end
    end

    # A date from a field value: a Date, DateTime or Time (as reso_transport parses Edm.Date and
    # Edm.DateTimeOffset fields), or text like "2024-03-15" or a timestamp; nil otherwise
    def date(value)
      case value
      when DateTime, Time then Date.new(value.year, value.month, value.day)
      when Date then value
      when String
        return nil unless value.match?(DATE)

        Date.iso8601(value[0, 10])
      end
    rescue Date::Error
      nil
    end

    # A scatter axis value: a number, or a date as milliseconds since 1970 (what charts expect)
    def axis_value(value)
      number(value) || (d = date(value)) && (d.to_time.utc.to_i * 1000)
    end

    def date_field?(records, field)
      sample = records.lazy.map { |r| r[field] }.reject(&:nil?).first
      !date(sample).nil?
    end

    # The group a record's x value falls in: a period start date with --by, else the value itself
    def group_key(value, by)
      return label(value) unless by

      d = date(value)
      return nil unless d

      case by
      when "day"     then d
      when "week"    then d - ((d.wday + 6) % 7) # weeks start on Monday
      when "month"   then Date.new(d.year, d.month, 1)
      when "quarter" then Date.new(d.year, (((d.month - 1) / 3) * 3) + 1, 1)
      when "year"    then Date.new(d.year, 1, 1)
      end
    end

    def key_label(key, by)
      return key.to_s unless key.is_a?(Date)

      case by
      when "month"   then key.strftime("%Y-%m")
      when "quarter" then "#{key.year} Q#{((key.month - 1) / 3) + 1}"
      when "year"    then key.year.to_s
      else key.iso8601
      end
    end

    # A category label; lists (e.g. multi-value enums) become "A, B"; blanks become "(none)"
    def label(value)
      return "(none)" if value.nil? || value == "" || value == []
      return value.join(", ") if value.is_a?(Array)
      return value if value.is_a?(Numeric)
      return value.iso8601 if value.is_a?(Date) && !value.is_a?(DateTime)

      value.to_s
    end

    def aggregate(values, agg)
      return nil if values.empty?

      case agg
      when "count"  then values.size
      when "sum"    then values.sum
      when "avg"    then values.sum.fdiv(values.size)
      when "median" then quantile(values.sort, 0.5)
      when "min"    then values.min
      when "max"    then values.max
      end
    end

    # [min, lower quartile, median, upper quartile, max]
    def five_numbers(values)
      sorted = values.sort
      [sorted.first, quantile(sorted, 0.25), quantile(sorted, 0.5), quantile(sorted, 0.75), sorted.last]
    end

    # Linear interpolation between closest ranks (the method spreadsheets use)
    def quantile(sorted, q)
      return sorted.first if sorted.size == 1

      pos = (sorted.size - 1) * q
      lower = sorted[pos.floor]
      upper = sorted[pos.ceil]
      lower + ((upper - lower) * (pos - pos.floor))
    end
  end
end
