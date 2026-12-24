import Foundation

public enum QueryBuilder {
    public static func bounds(for range: TimeRange, now: Date) -> (start: Date, end: Date) {
        switch range {
        case .last15m: (now.addingTimeInterval(-15 * 60), now)
        case .last1h: (now.addingTimeInterval(-60 * 60), now)
        case .last6h: (now.addingTimeInterval(-6 * 60 * 60), now)
        case .last24h: (now.addingTimeInterval(-24 * 60 * 60), now)
        case .custom(let start, let end): (min(start, end), max(start, end))
        }
    }

    public static func resolvedPeriod(_ period: Period, range: TimeRange, now: Date) -> Int {
        if let seconds = period.seconds { return seconds }
        let window = bounds(for: range, now: now)
        let duration = window.end.timeIntervalSince(window.start)
        switch duration {
        case ..<(20 * 60): return 60
        case ..<(3 * 60 * 60): return 60
        case ..<(12 * 60 * 60): return 300
        default: return 900
        }
    }

    public static func makeRequest(
        metrics: [MetricDescriptor],
        statistic: Statistic,
        period: Period,
        range: TimeRange,
        now: Date
    ) -> MetricDataQueryRequest {
        let window = bounds(for: range, now: now)
        let step = resolvedPeriod(period, range: range, now: now)
        let queries = metrics.enumerated().map { index, metric in
            MetricQuery(
                id: "q\(index)",
                namespace: metric.namespace,
                metricName: metric.name,
                dimensions: metric.dimensions,
                stat: statistic.cloudWatchName,
                period: step
            )
        }
        return MetricDataQueryRequest(startTime: window.start, endTime: window.end, queries: queries)
    }
}
