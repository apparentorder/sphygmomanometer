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

    func testHoverRowsSortByValueDescending() {
        let series = [
            MetricSeries(
                id: "low",
                label: "Low",
                datapoints: [Datapoint(timestamp: Date(timeIntervalSince1970: 100), value: 2)]
            ),
            MetricSeries(
                id: "high",
                label: "High",
                datapoints: [Datapoint(timestamp: Date(timeIntervalSince1970: 100), value: 9)]
            ),
            MetricSeries(
                id: "tie-a",
                label: "Tie A",
                datapoints: [Datapoint(timestamp: Date(timeIntervalSince1970: 100), value: 4)]
            ),
            MetricSeries(
                id: "tie-b",
                label: "Tie B",
                datapoints: [Datapoint(timestamp: Date(timeIntervalSince1970: 100), value: 4)]
            ),
        ]
        let rows = SeriesChartView.hoverRows(in: series, at: Date(timeIntervalSince1970: 100))
        XCTAssertEqual(rows.map(\.id), ["high", "tie-a", "tie-b", "low"])
        XCTAssertEqual(rows.map(\.colorIndex), [1, 2, 3, 0])
    }

    func testLegendHighlightDimsTheOtherSeries() {
        XCTAssertEqual(SeriesChartView.lineOpacity(seriesID: "cpu", highlightedID: nil), 1)
        XCTAssertEqual(SeriesChartView.lineWidth(seriesID: "cpu", highlightedID: nil), 2)
        XCTAssertEqual(SeriesChartView.lineOpacity(seriesID: "cpu", highlightedID: "cpu"), 1)
        XCTAssertEqual(SeriesChartView.lineWidth(seriesID: "cpu", highlightedID: "cpu"), 2.5)
        XCTAssertEqual(SeriesChartView.lineOpacity(seriesID: "mem", highlightedID: "cpu"), 0.2)
        XCTAssertEqual(SeriesChartView.lineWidth(seriesID: "mem", highlightedID: "cpu"), 1.5)
    }
}
