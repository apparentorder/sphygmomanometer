import Foundation

/// Stub for the blood-swift generated FFI.
///
/// Until the native library is linked, this client decodes JSON stubs from
/// `stubDirectory` or `Fixtures/`. If those files are missing it throws
/// `CloudWatchClientError.unimplemented`.
///
/// Blood FFI JSON (see `backend/api.blood` / `schema.binding`), UTF-8 camelCase:
///
/// `sph_list_profiles` →
/// `[{ "name": "work", "region": "eu-west-1", "sso": true, "credentialProcess": null }]`
///
/// `sph_list_regions` →
/// `[{ "id": "eusc-de-east-1", "partition": "aws-eusc", "label": "eusc-de-east-1" }]`
///
/// `sph_list_metrics` request `{ "namespace"?, "metricName"?, "query"?, "recentlyActive"? }` →
/// `{ "metrics": [{ "namespace", "metricName", "dimensions": [{ "name", "value" }] }] }`
///
/// `sph_get_metric_data` request
/// `{ "metrics": [{ "id", "namespace", "metricName", "dimensions", "label"? }],
///    "statistic": "Average"|"Sum"|"p95"|"Maximum", "period": "60"|"300"|"900"|"3600"|"21600"|"86400"|"auto",
///    "preset"?: "1h"|"3h"|"6h"|"12h"|"1d"|"3d"|"1w"|"4w"|"3mo"|"6mo", "startTime"?, "endTime"? }` →
/// `{ "series": [{ "id", "label", "timestamps": [RFC3339], "values": [f64], "statusCode"? }] }`
///
/// Session open/refresh return credential errors as status `2` with a message suitable for the
/// SSO expired banner (re-run `aws sso login`, then Refresh).
///
/// This stub still reads Swift fixtures for local previews until the XCFramework is linked.
public final class BloodCloudWatchClient: CloudWatchClient, @unchecked Sendable {
    public var profileName: String
    public var regionId: String
    private let stubDirectory: URL?

    public init(profileName: String = "default", regionId: String = "us-east-1", stubDirectory: URL? = nil) {
        self.profileName = profileName
        self.regionId = regionId
        self.stubDirectory = stubDirectory
    }

    public func listProfiles() async throws -> [AwsProfile] {
        try decodeStub([AwsProfile].self, file: "profiles.json", method: "listProfiles")
    }

    public func listRegions() -> [AwsRegion] {
        if let regions = try? decodeStub([AwsRegion].self, file: "regions.json", method: "listRegions") {
            return regions
        }
        return RegionCatalog.all
    }

    public func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor] {
        let metrics = try decodeStub([MetricDescriptor].self, file: "metrics.json", method: "listMetrics")
        return metrics.filter { metric in
            if let namespace = filter.namespace, metric.namespace != namespace { return false }
            if let search = filter.search, !search.isEmpty { return metric.matches(search) }
            return true
        }
    }

    public func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse {
        let payload = try decodeStub(BloodMetricDataPayload.self, file: "get-metric-data-response.json", method: "getMetricData")
        let series = payload.metricDataResults.map { result in
            let points = zip(result.timestamps, result.values).map { Datapoint(timestamp: $0, value: $1) }
            return MetricSeries(id: result.id, label: result.label, datapoints: points)
        }
        if query.queries.isEmpty { return MetricDataResponse(series: series) }
        let wanted = Set(query.queries.map(\.id))
        let matched = series.filter { wanted.contains($0.id) }
        return MetricDataResponse(series: matched.isEmpty ? series : matched)
    }

    public func listDashboards() async throws -> [CloudWatchDashboardEntry] {
        let payload = try decodeStub([FixtureDashboard].self, file: "dashboards.json", method: "listDashboards")
        return payload.map { CloudWatchDashboardEntry(name: $0.name) }
    }

    public func getDashboard(name: String) async throws -> CloudWatchDashboardDocument {
        let payload = try decodeStub([FixtureDashboard].self, file: "dashboards.json", method: "getDashboard")
        guard let dashboard = payload.first(where: { $0.name == name }) else {
            throw CloudWatchClientError.decoding("dashboard \(name) is missing")
        }
        return CloudWatchDashboardDocument(name: dashboard.name, body: dashboard.bodyJSON)
    }

    public func refreshCredentials() async throws {
        if stubDirectory == nil && FixtureStore.locate("profiles.json") == nil {
            throw CloudWatchClientError.unimplemented("refreshCredentials")
        }
    }

    private func decodeStub<T: Decodable>(_ type: T.Type, file: String, method: String) throws -> T {
        if let stubDirectory {
            let url = stubDirectory.appendingPathComponent(file)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw CloudWatchClientError.unimplemented(method)
            }
            do {
                return try FixtureJSON.decoder.decode(T.self, from: Data(contentsOf: url))
            } catch {
                throw CloudWatchClientError.decoding("\(file): \(error)")
            }
        }
        do {
            return try FixtureStore.decode(T.self, named: file)
        } catch CloudWatchClientError.fixtureMissing {
            throw CloudWatchClientError.unimplemented(method)
        }
    }
}

struct BloodMetricDataPayload: Codable, Sendable {
    var metricDataResults: [BloodMetricDataResult]
}

struct BloodMetricDataResult: Codable, Sendable {
    var id: String
    var label: String
    var timestamps: [Date]
    var values: [Double]
    var statusCode: String
}
