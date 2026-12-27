import XCTest
@testable import SphygmomanometerCore

final class SeriesPresentationTests: XCTestCase {
    func testRateDividesSumByPeriod() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let metric = MetricDescriptor(namespace: "AWS/S3", name: "BytesDownloaded")
        let query = MetricQuery(
            id: "q0",
            namespace: metric.namespace,
            metricName: metric.name,
            dimensions: [],
            stat: "Sum",
            period: 60
        )
        let series = [
            MetricSeries(
                id: "q0",
                label: "BytesDownloaded",
                datapoints: [Datapoint(timestamp: start, value: 120)],
                unit: "Bytes"
            ),
        ]
        let presented = SeriesPresentation.present(
            series,
            queries: [query],
            selections: [MetricSelection(metric: metric, statistic: .rate)]
        )
        XCTAssertEqual(presented[0].datapoints[0].value, 2)
        XCTAssertEqual(presented[0].unit, "Bytes/Second")
    }

    func testEnvelopeKeepsAverageAndStoresBand() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let metric = MetricDescriptor(namespace: "AWS/EC2", name: "CPUUtilization")
        let series = [
            MetricSeries(id: "q0", label: "CPU", datapoints: [Datapoint(timestamp: start, value: 10)]),
            MetricSeries(id: "q0_min", label: "CPU", datapoints: [Datapoint(timestamp: start, value: 4)], statusCode: "PartialData"),
            MetricSeries(id: "q0_max", label: "CPU", datapoints: [Datapoint(timestamp: start, value: 16)]),
        ]
        let presented = SeriesPresentation.present(
            series,
            queries: [],
            selections: [MetricSelection(metric: metric, statistic: .envelope, axis: .right)]
        )
        XCTAssertEqual(presented.count, 1)
        XCTAssertEqual(presented[0].datapoints[0].value, 10)
        XCTAssertEqual(presented[0].bandMinimum?[0].value, 4)
        XCTAssertEqual(presented[0].bandMaximum?[0].value, 16)
        XCTAssertEqual(presented[0].axis, .right)
        XCTAssertEqual(presented[0].statusCode, "PartialData")
    }
}
