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
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last6h, now: now), 300)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last12h, now: now), 300)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last1d, now: now), 900)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last4w, now: now), 900)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.auto, range: .last6mo, now: now), 3600)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s60, range: .last4w, now: now), 300)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s60, range: .last6mo, now: now), 3600)
        XCTAssertEqual(QueryBuilder.resolvedPeriod(.s300, range: .last1d, now: now), 300)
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
            statistic: .p95,
            period: .s60,
            range: .last1h,
            now: now
        )
        XCTAssertEqual(request.queries.map(\.id), ["q0", "q1"])
        XCTAssertEqual(request.queries[0].stat, "p95")
        XCTAssertEqual(request.queries[0].period, 60)
        XCTAssertEqual(request.queries[1].metricName, "PulseRate")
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
}
