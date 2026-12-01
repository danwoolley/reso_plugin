# `reso-plugin stats`: a small table of summary numbers (count, median, percentiles, …) for the
# records a search matches, optionally grouped by a field, by a date field's period, and by a
# series field. It answers "what's the median price by month?" without a script, and prints only
# aggregates, never listing rows. Grouping and the math are Chart's, so a chart and a stats table
# of the same query agree.

module ResoCli
  module Stats
    # Named statistics; p1-p99 are percentiles too
    NAMED = %w[count sum avg median min max].freeze
    PERCENTILE = /\Ap([1-9]\d?)\z/
    DEFAULT_WITH_VALUE = %w[count median avg min max].freeze
    DEFAULT_LIMIT = 25
    # Most rows a table prints, whatever the grouping
    MAX_ROWS = 400

    module_function

    # Validate the options and fill in defaults. by is "FIELD" or "FIELD:PERIOD".
    def spec(value: nil, by: nil, series: nil, agg: nil, limit: nil)
      group, period = by.to_s.split(":", 2)
      group = nil if group.to_s.empty?
      if period && !Chart::PERIODS.include?(period)
        raise ArgumentError, "the period in --by #{by} must be one of: #{Chart::PERIODS.join(', ')}"
      end
      raise ArgumentError, "--series needs --by: series split each --by group" if series && !group

      aggs = agg ? agg.split(",").map(&:strip).reject(&:empty?) : (value ? DEFAULT_WITH_VALUE : %w[count])
      aggs.each do |a|
        raise ArgumentError, "--agg #{a} isn't one of: #{NAMED.join(', ')}, or a percentile like p25 or p90" unless NAMED.include?(a) || a.match?(PERCENTILE)
        raise ArgumentError, "--agg #{a} needs --value FIELD (the value to #{a})" if a != "count" && value.to_s.empty?
      end
      limit = (limit || DEFAULT_LIMIT).to_i
      raise ArgumentError, "--limit must be positive" unless limit.positive?

      { value: value.to_s.empty? ? nil : value, group: group, period: period, series: series, aggs: aggs.uniq, limit: limit }
    end

    def fields(spec)
      [spec[:group], spec[:series], spec[:value]].compact.uniq
    end

    # The table: { columns:, rows:, used:, skipped:, records:, notes: }. Each row is an array in
    # column order: the group, the series, then one value per statistic.
    def build(records, spec)
      notes = []
      groups = Hash.new { |h, k| h[k] = [] } # [group key, series] => values (or 1s for count only)
      records.each do |r|
        key = spec[:group] ? Chart.group_key(r[spec[:group]], spec[:period]) : :all
        next if key.nil?

        value = spec[:value] ? Chart.number(r[spec[:value]]) : 1
        next if value.nil?

        series = spec[:series] ? Chart.label(r[spec[:series]]) : nil
        groups[[key, series]] << value
      end
      used = groups.values.sum(&:size)

      keys = groups.keys.map(&:first).uniq
      if spec[:period] || keys.all? { |k| k.is_a?(Numeric) }
        keys.sort!
      else
        size = keys.to_h { |k| [k, groups.sum { |(gk, _), v| gk == k ? v.size : 0 }] }
        keys.sort_by! { |k| [-size[k], k.to_s] }
      end
      if !spec[:period] && keys.size > spec[:limit]
        notes << "Showing the #{spec[:limit]} largest of #{keys.size} #{spec[:group]} groups (--limit to change)."
        keys = keys.first(spec[:limit])
      end

      rows = keys.flat_map do |k|
        names = groups.keys.select { |gk, _| gk == k }.map(&:last)
        names = names.sort_by { |s| [-groups[[k, s]].size, s.to_s] }
        names.map do |s|
          values = groups[[k, s]]
          label = k == :all ? nil : Chart.key_label(k, spec[:period])
          [label, s].first(columns_before(spec)) + spec[:aggs].map { |a| statistic(values, a, counting: spec[:value].nil?) }
        end
      end
      if rows.size > MAX_ROWS
        notes << "Showing the first #{MAX_ROWS} of #{rows.size} rows; narrow the search or group more coarsely."
        rows = rows.first(MAX_ROWS)
      end

      { columns: columns(spec), rows: rows, used: used, skipped: records.size - used, records: records.size, notes: notes }
    end

    def columns_before(spec)
      (spec[:group] ? 1 : 0) + (spec[:series] ? 1 : 0)
    end

    def columns(spec)
      group = spec[:group] && (spec[:period] ? "#{spec[:group]} (#{spec[:period]})" : spec[:group])
      [group, spec[:series]].compact + spec[:aggs]
    end

    def statistic(values, agg, counting: false)
      return values.size if agg == "count"
      return nil if counting

      result = if (m = agg.match(PERCENTILE))
                 Chart.quantile(values.sort, m[1].to_i / 100.0)
               else
                 Chart.aggregate(values, agg)
               end
      round(result)
    end

    # Whole numbers stay whole; others keep two decimals
    def round(n)
      return n unless n.is_a?(Float)

      n == n.round ? n.round : n.round(2)
    end

    # Rows as hashes keyed by column, for JSON
    def as_hashes(table)
      table[:rows].map { |row| table[:columns].zip(row).to_h }
    end
  end
end
