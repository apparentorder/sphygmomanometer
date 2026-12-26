import Foundation

public protocol CloudWatchClient: Sendable {
    func listProfiles() async throws -> [AwsProfile]
    func listRegions() -> [AwsRegion]
    func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor]
    func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse
    /// `region` overrides the session region. `nil` uses the selected region.
    func listMetrics(filter: MetricFilter, region: String?) async throws -> [MetricDescriptor]
    func getMetricData(query: MetricDataQueryRequest, region: String?) async throws -> MetricDataResponse
    func listDashboards() async throws -> [CloudWatchDashboardEntry]
    func getDashboard(name: String) async throws -> CloudWatchDashboardDocument
    func refreshCredentials() async throws
}

public extension CloudWatchClient {
    func listMetrics(filter: MetricFilter, region: String?) async throws -> [MetricDescriptor] {
        try await listMetrics(filter: filter)
    }

    func getMetricData(query: MetricDataQueryRequest, region: String?) async throws -> MetricDataResponse {
        try await getMetricData(query: query)
    }
}

public struct CloudWatchDashboardEntry: Hashable, Sendable, Identifiable, Codable {
    public var name: String
    public var id: String { name }

    public init(name: String) {
        self.name = name
    }
}

public struct CloudWatchDashboardDocument: Hashable, Sendable, Codable {
    public var name: String
    public var body: String

    public init(name: String, body: String) {
        self.name = name
        self.body = body
    }
}
