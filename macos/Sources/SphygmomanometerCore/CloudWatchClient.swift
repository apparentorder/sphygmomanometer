import Foundation

public protocol CloudWatchClient: Sendable {
    func listProfiles() async throws -> [AwsProfile]
    func listRegions() -> [AwsRegion]
    func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor]
    func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse
    func refreshCredentials() async throws
}
