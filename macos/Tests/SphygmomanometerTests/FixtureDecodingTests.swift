import XCTest
@testable import SphygmomanometerCore

final class FixtureDecodingTests: XCTestCase {
    func testDecodesProfiles() throws {
        let profiles = try FixtureStore.decode([AwsProfile].self, named: "profiles.json")
        XCTAssertEqual(profiles.map(\.name), ["clinic-ops", "lab-sso", "eusc-ward", "default"])
        XCTAssertEqual(profiles.first { $0.name == "lab-sso" }?.isSSO, true)
        XCTAssertNil(profiles.first { $0.name == "default" }?.region)
    }

    func testDecodesRegionsIncludingEusc() throws {
        let regions = try FixtureStore.decode([AwsRegion].self, named: "regions.json")
        XCTAssertTrue(regions.contains { $0.id == "eusc-de-east-1" && $0.partition == .eusc })
        XCTAssertTrue(RegionCatalog.all.contains { $0.partition == .eusc })
    }

    func testDecodesMultiNamespaceMetrics() throws {
        let metrics = try FixtureStore.decode([MetricDescriptor].self, named: "metrics.json")
        let namespaces = Set(metrics.map(\.namespace))
        XCTAssertTrue(namespaces.isSuperset(of: ["AWS/EC2", "AWS/RDS", "AWS/Lambda", "AWS/CloudFront", "AWS/ApiGateway", "AWS/DynamoDB", "AWS/AuroraDSQL", "AWS/S3", "Sphygmo/Monitor"]))
        XCTAssertGreaterThanOrEqual(metrics.count, 16)
        XCTAssertEqual(
            metrics.first { $0.name == "CuffPressure" && $0.dimensionSummary.contains("systolic") }?.id,
            "Sphygmo/Monitor|CuffPressure|Channel=systolic,Station=triage-1"
        )
    }

    func testDecodesMetricDataSeries() throws {
        let file = try FixtureStore.decode(FixtureMetricDataFile.self, named: "metric-data.json")
        XCTAssertEqual(file.anchor, FixtureAnchor.date)
        XCTAssertEqual(file.period, 60)
        XCTAssertGreaterThanOrEqual(file.series.count, 3)
        XCTAssertEqual(file.series[0].datapoints.count, 61)
        XCTAssertEqual(file.series[0].datapoints.first?.timestamp, FixtureAnchor.date.addingTimeInterval(-3600))
    }

    func testDecodesBloodGetMetricDataResponse() throws {
        let payload = try FixtureStore.decode(FixtureBloodMetricDataPayload.self, named: "get-metric-data-response.json")
        XCTAssertEqual(payload.metricDataResults.map(\.id), ["q0", "q1", "q2"])
        XCTAssertEqual(payload.metricDataResults[0].timestamps.count, payload.metricDataResults[0].values.count)
        XCTAssertEqual(payload.metricDataResults[0].statusCode, "Complete")
    }

    func testDecodesBloodGetMetricDataRequest() throws {
        let request = try FixtureStore.decode(MetricDataQueryRequest.self, named: "get-metric-data-request.json")
        XCTAssertEqual(request.queries.count, 2)
        XCTAssertEqual(request.queries[0].stat, "Average")
        XCTAssertEqual(request.endTime, FixtureAnchor.date)
    }
}

private struct FixtureBloodMetricDataPayload: Codable {
    var metricDataResults: [FixtureBloodMetricDataResult]
}

private struct FixtureBloodMetricDataResult: Codable {
    var id: String
    var label: String
    var timestamps: [Date]
    var values: [Double]
    var statusCode: String
}
