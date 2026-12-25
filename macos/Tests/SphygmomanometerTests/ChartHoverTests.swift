import XCTest
@testable import SphygmomanometerApp
@testable import SphygmomanometerCore

final class ChartHoverTests: XCTestCase {
    func testNearestPointPicksTheClosestTimestamp() {
        let series = MetricSeries(
            id: "invocations",
            label: "Invocations",
            datapoints: [
                Datapoint(timestamp: Date(timeIntervalSince1970: 100), value: 1),
                Datapoint(timestamp: Date(timeIntervalSince1970: 200), value: 4),
                Datapoint(timestamp: Date(timeIntervalSince1970: 300), value: 2),
            ]
        )
        let point = SeriesChartView.nearestPoint(in: series, to: Date(timeIntervalSince1970: 230))
        XCTAssertEqual(point?.value, 4)
        XCTAssertEqual(point?.timestamp, Date(timeIntervalSince1970: 200))
    }

    func testHighlightedTimestampUsesTheNearestDatapoint() {
        let series = [
            MetricSeries(
                id: "cpu",
                label: "CPU",
                datapoints: [
                    Datapoint(timestamp: Date(timeIntervalSince1970: 100), value: 1),
                    Datapoint(timestamp: Date(timeIntervalSince1970: 200), value: 4),
                ]
            ),
            MetricSeries(
                id: "mem",
                label: "Mem",
                datapoints: [
                    Datapoint(timestamp: Date(timeIntervalSince1970: 180), value: 8),
                    Datapoint(timestamp: Date(timeIntervalSince1970: 260), value: 9),
                ]
            ),
        ]
        let stamp = SeriesChartView.highlightedTimestamp(in: series, near: Date(timeIntervalSince1970: 230))
        XCTAssertEqual(stamp, Date(timeIntervalSince1970: 200))
    }
}
