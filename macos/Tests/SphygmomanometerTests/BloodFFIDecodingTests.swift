import XCTest
@testable import SphygmomanometerCore

final class BloodFFIDecodingTests: XCTestCase {
    func testDecodesLiveProfileAndRegionJSON() throws {
        let profiles = try BloodFFIJSON.profiles(Data(#"""
        [{"name":"work","region":"eu-west-1","sso":true,"credentialProcess":null}]
        """#.utf8))
        XCTAssertEqual(profiles, [AwsProfile(name: "work", region: "eu-west-1", isSSO: true)])

        let regions = try BloodFFIJSON.regions(Data(#"""
        [{"id":"eusc-de-east-1","partition":"aws-eusc","label":"eusc-de-east-1"}]
        """#.utf8))
        XCTAssertEqual(regions.first?.partition, .eusc)
        XCTAssertEqual(regions.first?.id, "eusc-de-east-1")
    }

    func testDecodesLiveMetricAndSeriesJSON() throws {
        let metrics = try BloodFFIJSON.metrics(Data(#"""
        {"metrics":[{"namespace":"AWS/EC2","metricName":"CPUUtilization","dimensions":[{"name":"InstanceId","value":"i-abc"}]}]}
        """#.utf8))
        XCTAssertEqual(metrics.first?.name, "CPUUtilization")
        XCTAssertEqual(metrics.first?.dimensionSummary, "InstanceId=i-abc")

        let response = try BloodFFIJSON.metricData(Data(#"""
        {"series":[{"id":"q0","label":"CPUUtilization","timestamps":["2026-03-20T11:00:00Z"],"values":[1.5],"statusCode":"Complete"}]}
        """#.utf8))
        XCTAssertEqual(response.series.first?.id, "q0")
        XCTAssertEqual(response.series.first?.datapoints.first?.value, 1.5)
    }

    func testEncodesMetricDataRequestForTheBloodAPI() throws {
        let query = MetricDataQueryRequest(
            startTime: Date(timeIntervalSince1970: 1_774_000_000),
            endTime: Date(timeIntervalSince1970: 1_774_003_600),
            queries: [
                MetricQuery(
                    id: "q0",
                    namespace: "AWS/EC2",
                    metricName: "CPUUtilization",
                    dimensions: [MetricDimension(name: "InstanceId", value: "i-abc")],
                    stat: "Average",
                    period: 60
                ),
            ]
        )
        let data = try BloodFFIJSON.encodeMetricData(query)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(object?["statistic"] as? String, "Average")
        XCTAssertEqual(object?["period"] as? String, "60")
        XCTAssertNotNil(object?["startTime"] as? String)
        let metrics = object?["metrics"] as? [[String: Any]]
        XCTAssertEqual(metrics?.first?["metricName"] as? String, "CPUUtilization")
    }
}
