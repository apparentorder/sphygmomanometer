import Foundation

public enum QueryBuilder {
    public static func bounds(for range: TimeRange, now: Date) -> (start: Date, end: Date) {
        if let duration = range.duration {
            return (now.addingTimeInterval(-duration), now)
        }
        if case .custom(let start, let end) = range {
            return (min(start, end), max(start, end))
        }
        return (now.addingTimeInterval(-60 * 60), now)
    }

    public static func resolvedPeriod(_ period: Period, range: TimeRange, now: Date) -> Int {
        let window = bounds(for: range, now: now)
        let duration = window.end.timeIntervalSince(window.start)
        let requested = period.seconds ?? autoPeriod(for: duration)
        return max(requested, minimumPeriod(for: duration))
    }

    /// Period Auto resolves to for this range. The app chooses it; CloudWatch has no Auto period.
    public static func autoSelectedPeriod(range: TimeRange, now: Date) -> Period? {
        Period.matching(seconds: resolvedPeriod(.auto, range: range, now: now))
    }

    /// CloudWatch keeps 1-minute points for 15 days and 5-minute points for 63 days.
    public static func minimumPeriod(for duration: TimeInterval) -> Int {
        if duration > 63 * 24 * 60 * 60 { return 3600 }
        if duration > 15 * 24 * 60 * 60 { return 300 }
        return 60
    }

    private static func autoPeriod(for duration: TimeInterval) -> Int {
        switch duration {
        case ...(24 * 60 * 60): return 60
        case ...(3 * 24 * 60 * 60): return 300
        case ...(7 * 24 * 60 * 60): return 900
        default: return 3600
        }
    }

    public static func makeRequest(
        metrics: [MetricDescriptor],
        statistic: Statistic,
        period: Period,
        range: TimeRange,
        now: Date
    ) -> MetricDataQueryRequest {
        makeRequest(
            metrics: metrics,
            statistics: Array(repeating: statistic, count: metrics.count),
            period: period,
            range: range,
            now: now
        )
    }

    public static func makeRequest(
        metrics: [MetricDescriptor],
        statistics: [Statistic],
        period: Period,
        range: TimeRange,
        now: Date
    ) -> MetricDataQueryRequest {
        let window = bounds(for: range, now: now)
        let step = resolvedPeriod(period, range: range, now: now)
        var queries: [MetricQuery] = []
        for (index, metric) in metrics.enumerated() {
            let stat = index < statistics.count ? statistics[index] : .average
            queries.append(MetricQuery(
                id: "q\(index)",
                namespace: metric.namespace,
                metricName: metric.name,
                dimensions: metric.dimensions,
                stat: stat.cloudWatchName,
                period: step
            ))
            if stat == .envelope {
                queries.append(MetricQuery(
                    id: "q\(index)_min",
                    namespace: metric.namespace,
                    metricName: metric.name,
                    dimensions: metric.dimensions,
                    stat: "Minimum",
                    period: step
                ))
                queries.append(MetricQuery(
                    id: "q\(index)_max",
                    namespace: metric.namespace,
                    metricName: metric.name,
                    dimensions: metric.dimensions,
                    stat: "Maximum",
                    period: step
                ))
            }
        }
        let preset: String? = {
            if case .custom = range { return nil }
            return range.presetTitle
        }()
        return MetricDataQueryRequest(
            startTime: window.start,
            endTime: window.end,
            queries: queries,
            period: period,
            preset: preset
        )
    }
}
