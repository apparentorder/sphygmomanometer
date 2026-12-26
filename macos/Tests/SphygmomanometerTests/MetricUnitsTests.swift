import XCTest
@testable import SphygmomanometerCore

@MainActor
final class MetricUnitsTests: XCTestCase {
    func testStorageAndLatencyUnits() {
        XCTAssertEqual(MetricUnits.unit(namespace: "AWS/AuroraDSQL", metricName: "ClusterStorageSize"), "Bytes")
        XCTAssertEqual(MetricUnits.unit(namespace: "AWS/AuroraDSQL", metricName: "CommitLatency"), "Milliseconds")
        XCTAssertEqual(MetricUnits.unit(namespace: "AWS/RDS", metricName: "ReadLatency"), "Seconds")
        XCTAssertEqual(MetricUnits.unit(namespace: "AWS/EC2", metricName: "CPUUtilization"), "Percent")
        XCTAssertEqual(MetricUnits.unit(namespace: "AWS/S3", metricName: "BucketSizeBytes"), "Bytes")
        XCTAssertEqual(MetricUnits.unit(namespace: "AWS/S3", metricName: "FirstByteLatency"), "Milliseconds")
        XCTAssertNil(MetricUnits.unit(namespace: "Sphygmo/Monitor", metricName: "CuffPressure"))
    }

    func testByteFormattingUsesOneScale() {
        let scale = MetricValueFormat.byteScale(for: [0, 40_000_000_000])
        XCTAssertEqual(scale, 1_000_000_000)
        XCTAssertEqual(MetricValueFormat.string(40_000_000_000, unit: "Bytes", byteScale: scale), "40.00 GB")
        XCTAssertEqual(MetricValueFormat.string(0, unit: "Bytes", byteScale: scale), "0.00 GB")
        XCTAssertEqual(MetricValueFormat.string(41.8, unit: "Percent"), "41.8%")
        XCTAssertEqual(MetricValueFormat.string(48, unit: "Milliseconds"), "48.0 ms")
    }

    func testDashboardSeriesCarryUnits() async {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        await model.openDashboard("dsql")
        let storage = model.dashboardPanels.first { $0.id == "dsql-storage" }
        XCTAssertEqual(storage?.series.first?.unit, "Bytes")
        let latency = model.dashboardPanels.first { $0.id == "dsql-commit" }
        XCTAssertEqual(latency?.series.first?.unit, "Milliseconds")
    }
}
