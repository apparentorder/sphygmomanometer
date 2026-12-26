import Foundation

/// Used when the live Blood library cannot be loaded, so the window can show why.
public final class UnavailableCloudWatchClient: CloudWatchClient, Sendable {
    private let message: String

    public init(message: String) {
        self.message = message
    }

    public func listProfiles() async throws -> [AwsProfile] { throw failure }
    public func listRegions() async -> [AwsRegion] { RegionCatalog.all }
    public func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor] { throw failure }
    public func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse { throw failure }
    public func listMetrics(filter: MetricFilter, region: String?) async throws -> [MetricDescriptor] { throw failure }
    public func getMetricData(query: MetricDataQueryRequest, region: String?) async throws -> MetricDataResponse { throw failure }
    public func listDashboards() async throws -> [CloudWatchDashboardEntry] { throw failure }
    public func getDashboard(name: String) async throws -> CloudWatchDashboardDocument { throw failure }
    public func refreshCredentials() async throws { throw failure }

    private var failure: CloudWatchClientError { .libraryMissing(message) }
}
