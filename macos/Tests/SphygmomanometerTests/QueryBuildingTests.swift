import XCTest
@testable import SphygmomanometerCore

final class QueryBuildingTests: XCTestCase {
    let now = FixtureAnchor.date

    func testPresetBounds() {
        let hour = QueryBuilder.bounds(for: .last1h, now: now)
        XCTAssertEqual(hour.end, now)
        XCTAssertEqual(hour.start, now.addingTimeInterval(-3600))

        let day = QueryBuilder.bounds(for: .last1d, now: now)
        XCTAssertEqual(day.start, now.addingTimeInterval(-86400))

        let quarter = QueryBuilder.bounds(for: .last3mo, now: now)
        XCTAssertEqual(quarter.start, now.addingTimeInterval(-90 * 86400))
        XCTAssertEqual(TimeRange.presets.map(\.presetTitle), ["1h", "3h", "6h", "12h", "1d", "3d", "1w", "4w", "3mo", "6mo"])
    }

    func testAutoPeriodFollowsWindow() {
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last1h, now: now), 60)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last6h, now: now), 60)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last12h, now: now), 60)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last1d, now: now), 60)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last3d, now: now), 300)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last1w, now: now), 900)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last4w, now: now), 3600)
        XCTAssertEqual(
            QueryBuilder.resolvedPeriod(.auto, range: .custom(start: now.addingTimeInterval(-40 * 86400), end: now), now: now),
            3600
        )
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last6mo, now: now), 3600)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s60, range: .last4w, now: now), 300)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s60, range: .last6mo, now: now), 3600)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s300, range: .last1d, now: now), 300)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s21600, range: .last1d, now: now), 21600)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s86400, range: .last6mo, now: now), 86400)
        XCTAssertEqual(QueryBuilder.autoSelectedPeriod(range: .last1h, now: now), .s60)
        XCTAssertEqual(QueryBuilder.autoSelectedPeriod(range: .last1d, now: now), .s60)
        XCTAssertEqual(QueryBuilder.autoSelectedPeriod(range: .last3d, now: now), .s300)
        XCTAssertEqual(QueryBuilder.autoSelectedPeriod(range: .last1w, now: now), .s900)
        XCTAssertEqual(QueryBuilder.autoSelectedPeriod(range: .last4w, now: now), .s3600)
        XCTAssertEqual(QueryBuilder.autoSelectedPeriod(range: .last6mo, now: now), .s3600)
        XCTAssertEqual(Period.allCases.map(\.title), ["1 min", "5 min", "15 min", "1 hour", "6h", "1d", "Auto"])
    }

    func testMakeRequestUsesSelectionAndStatistic() {
        let metrics = [
            MetricDescriptor(
                namespace: "AWS/EC2",
                name: "CPUUtilization",
                dimensions: [MetricDimension(name: "InstanceId", value: "i-0a1b2c3d4e5f")]
            ),
            MetricDescriptor(
                namespace: "Sphygmo/Monitor",
                name: "PulseRate",
                dimensions: [MetricDimension(name: "Station", value: "triage-1")]
            ),
        ]
        let request = QueryBuilder.makeRequest(
            metrics: metrics,
            statistic: .p99,
            period: .s60,
            range: .last1h,
            now: now
        )
        XCTAssertEqual(request.queries.map(\.id), ["q0", "q1"])
        XCTAssertEqual(request.queries[0].stat, "p99")
        XCTAssertEqual(request.queries[0].period, 60)
        XCTAssertEqual(request.queries[1].metricName, "PulseRate")
        XCTAssertEqual(request.queries[1].stat, "p99")

        let mixed = QueryBuilder.makeRequest(
            metrics: metrics,
            statistics: [.sum, .maximum],
            period: .s60,
            range: .last1h,
            now: now
        )
        XCTAssertEqual(mixed.queries.map(\.stat), ["Sum", "Maximum"])

        let derived = QueryBuilder.makeRequest(
            metrics: metrics,
            statistics: [.rate, .envelope],
            period: .s60,
            range: .last1h,
            now: now
        )
        XCTAssertEqual(derived.queries.map(\.id), ["q0", "q1", "q1_min", "q1_max"])
        XCTAssertEqual(derived.queries.map(\.stat), ["Sum", "Average", "Minimum", "Maximum"])
        XCTAssertEqual(request.startTime, now.addingTimeInterval(-3600))
        XCTAssertEqual(request.endTime, now)
    }

    func testCustomRangeOrdersDates() {
        let later = now
        let earlier = now.addingTimeInterval(-120)
        let bounds = QueryBuilder.bounds(for: .custom(start: later, end: earlier), now: now)
        XCTAssertEqual(bounds.start, earlier)
        XCTAssertEqual(bounds.end, later)
    }

    func testCustomChipTitleIncludesISO8601Bounds() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(3600)
        let title = TimeRange.custom(start: end, end: start).chipTitle
        XCTAssertEqual(title, "Custom \(start.formatted(.iso8601)) – \(end.formatted(.iso8601))")
        XCTAssertEqual(TimeRange.last1h.chipTitle, "1h")
    }
}
