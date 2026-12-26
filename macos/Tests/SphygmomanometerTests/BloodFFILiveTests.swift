import XCTest
@testable import SphygmomanometerCore

/// Live FFI contract tests against `libsphygmo` (set `SPHYGMO_LIB` in macos-build / CI).
final class BloodFFILiveTests: XCTestCase {
    private var libraryPath: String {
        ProcessInfo.processInfo.environment["SPHYGMO_LIB"] ?? ""
    }

    private func requireLibrary() throws -> SphygmoLibrary {
        try XCTSkipIf(libraryPath.isEmpty, "SPHYGMO_LIB is unset; skipping live FFI tests")
        return try SphygmoLibrary(path: libraryPath)
    }

    func testListRegionsThroughRealDylib() throws {
        let library = try requireLibrary()
        let data = try library.listRegions()
        let regions = try BloodFFIJSON.regions(data)
        XCTAssertFalse(regions.isEmpty)
        XCTAssertTrue(regions.contains { $0.id == "eu-west-1" && $0.partition == .commercial })
        XCTAssertTrue(regions.contains { $0.id == "eusc-de-east-1" && $0.partition == .eusc })
    }

    func testListProfilesAgainstTempAwsConfig() throws {
        let library = try requireLibrary()
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sphygmo-ffi-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let config = dir.appendingPathComponent("config")
        let credentials = dir.appendingPathComponent("credentials")
        try """
        [default]
        region = eu-west-1

        [profile work]
        region = us-east-1
        sso_start_url = https://example.awsapps.com/start
        sso_region = eu-west-1
        sso_account_id = 123456789012
        sso_role_name = Admin
        """.write(to: config, atomically: true, encoding: .utf8)
        try """
        [ci-bot]
        aws_access_key_id = AKIACI
        aws_secret_access_key = secret
        """.write(to: credentials, atomically: true, encoding: .utf8)

        setenv("AWS_CONFIG_FILE", config.path, 1)
        setenv("AWS_SHARED_CREDENTIALS_FILE", credentials.path, 1)
        defer {
            unsetenv("AWS_CONFIG_FILE")
            unsetenv("AWS_SHARED_CREDENTIALS_FILE")
        }

        let data = try library.listProfiles()
        let profiles = try BloodFFIJSON.profiles(data)
        let names = Set(profiles.map(\.name))
        XCTAssertTrue(names.contains("default"))
        XCTAssertTrue(names.contains("work"))
        XCTAssertTrue(names.contains("ci-bot"))
        XCTAssertEqual(profiles.first { $0.name == "work" }?.isSSO, true)
    }

    func testSessionOpenUsesStaticKeysWithoutStartingLogin() throws {
        let library = try requireLibrary()
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sphygmo-session-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let config = dir.appendingPathComponent("config")
        let credentials = dir.appendingPathComponent("credentials")
        try """
        [profile keys]
        region = eu-west-1
        """.write(to: config, atomically: true, encoding: .utf8)
        try """
        [keys]
        aws_access_key_id = AKIACI
        aws_secret_access_key = secret
        """.write(to: credentials, atomically: true, encoding: .utf8)

        setenv("AWS_CONFIG_FILE", config.path, 1)
        setenv("AWS_SHARED_CREDENTIALS_FILE", credentials.path, 1)
        setenv("AWS_EC2_METADATA_DISABLED", "true", 1)
        defer {
            unsetenv("AWS_CONFIG_FILE")
            unsetenv("AWS_SHARED_CREDENTIALS_FILE")
            unsetenv("AWS_EC2_METADATA_DISABLED")
        }

        let handle = try library.sessionOpen(profile: "keys", region: "eu-west-1")
        library.sessionClose(handle)
    }

    func testBufferGrowsWhenWrittenExceedsCapacity() throws {
        let library = try requireLibrary()
        // Start with a tiny buffer so the first write truncates; SphygmoLibrary must retry.
        let data = try library.listRegions(initialCapacity: 8)
        let regions = try BloodFFIJSON.regions(data)
        XCTAssertFalse(regions.isEmpty)
        XCTAssertGreaterThan(data.count, 8)
    }

    func testMetricDataJSONRoundTripMatchesBloodContract() throws {
        let library = try requireLibrary()
        _ = library
        let query = MetricDataQueryRequest(
            startTime: Date(timeIntervalSince1970: 1_704_067_200),
            endTime: Date(timeIntervalSince1970: 1_704_070_800),
            queries: [
                MetricQuery(
                    id: "q0",
                    namespace: "AWS/EC2",
                    metricName: "CPUUtilization",
                    dimensions: [MetricDimension(name: "InstanceId", value: "i-abc")],
                    stat: "Average",
                    period: 300
                ),
            ],
            period: .auto,
            preset: "1h"
        )
        let encoded = try BloodFFIJSON.encodeMetricData(query)
        let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        XCTAssertEqual(object?["statistic"] as? String, "Average")
        XCTAssertEqual(object?["period"] as? String, "auto")
        XCTAssertEqual(object?["preset"] as? String, "1h")
        XCTAssertNil(object?["startTime"])
        XCTAssertNil(object?["endTime"])
        XCTAssertNotNil(object?["metrics"] as? [[String: Any]])

        let decoded = try BloodFFIJSON.metricData(Data(#"""
        {"series":[{"id":"q0","label":"CPUUtilization","timestamps":["2024-01-01T00:00:00Z"],"values":[1.5],"statusCode":"PartialData"}]}
        """#.utf8))
        XCTAssertEqual(decoded.series.first?.id, "q0")
        XCTAssertEqual(decoded.series.first?.datapoints.first?.value, 1.5)
        XCTAssertEqual(decoded.series.first?.statusCode, "PartialData")
    }

    func testGetMetricDataIntentAgainstHeldSession() throws {
        let library = try requireLibrary()
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("sphygmo-gmd-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let config = dir.appendingPathComponent("config")
        let credentials = dir.appendingPathComponent("credentials")
        try """
        [profile keys]
        region = eu-west-1
        """.write(to: config, atomically: true, encoding: .utf8)
        try """
        [keys]
        aws_access_key_id = AKIACI
        aws_secret_access_key = secret
        """.write(to: credentials, atomically: true, encoding: .utf8)

        setenv("AWS_CONFIG_FILE", config.path, 1)
        setenv("AWS_SHARED_CREDENTIALS_FILE", credentials.path, 1)
        setenv("AWS_EC2_METADATA_DISABLED", "true", 1)
        defer {
            unsetenv("AWS_CONFIG_FILE")
            unsetenv("AWS_SHARED_CREDENTIALS_FILE")
            unsetenv("AWS_EC2_METADATA_DISABLED")
        }

        let handle = try library.sessionOpen(profile: "keys", region: "eu-west-1")
        defer { library.sessionClose(handle) }
        let query = MetricDataQueryRequest(
            startTime: Date(timeIntervalSince1970: 1_704_067_200),
            endTime: Date(timeIntervalSince1970: 1_704_070_800),
            queries: [
                MetricQuery(
                    id: "q0",
                    namespace: "AWS/EC2",
                    metricName: "CPUUtilization",
                    dimensions: [MetricDimension(name: "InstanceId", value: "i-abc")],
                    stat: "Average",
                    period: 300
                ),
            ],
            period: .auto,
            preset: "1h"
        )
        XCTAssertThrowsError(
            try library.getMetricData(
                session: handle,
                request: try BloodFFIJSON.encodeMetricData(query),
                profile: "keys"
            )
        ) { error in
            let client = error as? CloudWatchClientError
            XCTAssertNotNil(client)
        }
    }
}
