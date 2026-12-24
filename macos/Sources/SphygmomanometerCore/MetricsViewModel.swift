import Foundation
import Observation

public enum MetricsLoadState: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case empty
    case failed(String)
}

@MainActor
@Observable
public final class MetricsViewModel {
    public var profiles: [AwsProfile] = []
    public var regions: [AwsRegion] = []
    public var selectedProfileName: String?
    public var selectedRegionId: String?
    public var metrics: [MetricDescriptor] = []
    public var searchText: String = ""
    public var selectedMetricIDs: Set<String> = []
    public var statistic: Statistic = .average
    public var period: Period = .auto
    public var timeRange: TimeRange = .last1h
    public var customStart: Date
    public var customEnd: Date
    public var series: [MetricSeries] = []
    public var catalogState: MetricsLoadState = .idle
    public var chartState: MetricsLoadState = .idle
    public var credentialMessage: String?
    public var chartEpoch: Int = 0

    public let client: any CloudWatchClient
    public let clock: any Clock
    public let session: ClientSession

    public init(
        client: any CloudWatchClient,
        clock: any Clock = SystemClock(),
        session: ClientSession = ClientSession()
    ) {
        self.client = client
        self.clock = clock
        self.session = session
        self.customEnd = clock.now
        self.customStart = clock.now.addingTimeInterval(-60 * 60)
    }

    public var selectedProfile: AwsProfile? {
        profiles.first { $0.name == selectedProfileName }
    }

    public var selectedRegion: AwsRegion? {
        regions.first { $0.id == selectedRegionId }
    }

    public var selectedMetrics: [MetricDescriptor] {
        metrics.filter { selectedMetricIDs.contains($0.id) }
            .sorted { $0.id < $1.id }
    }

    public var namespaces: [String] {
        Array(Set(filteredMetrics.map(\.namespace))).sorted()
    }

    public var filteredMetrics: [MetricDescriptor] {
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return metrics }
        return metrics.filter { $0.matches(needle) }
    }

    public func metrics(in namespace: String) -> [MetricDescriptor] {
        filteredMetrics.filter { $0.namespace == namespace }
    }

    public func bootstrap() async {
        catalogState = .loading
        do {
            profiles = try await client.listProfiles()
            regions = client.listRegions()
            if selectedProfileName == nil {
                selectedProfileName = profiles.first?.name
            }
            if selectedRegionId == nil {
                selectedRegionId = selectedProfile?.region ?? regions.first?.id
            }
            syncSession()
            try await reloadMetrics()
        } catch {
            handle(error, catalog: true)
        }
    }

    public func selectProfile(_ name: String) async {
        selectedProfileName = name
        if let region = profiles.first(where: { $0.name == name })?.region {
            selectedRegionId = region
        }
        selectedMetricIDs.removeAll()
        series = []
        chartState = .idle
        syncSession()
        await reloadMetrics()
    }

    public func selectRegion(_ id: String) async {
        selectedRegionId = id
        selectedMetricIDs.removeAll()
        series = []
        chartState = .idle
        syncSession()
        await reloadMetrics()
    }

    private func syncSession() {
        if let selectedProfileName { session.profileName = selectedProfileName }
        if let selectedRegionId { session.regionId = selectedRegionId }
    }

    public func reloadMetrics() async {
        catalogState = .loading
        credentialMessage = nil
        do {
            metrics = try await client.listMetrics(filter: MetricFilter())
            catalogState = metrics.isEmpty ? .empty : .loaded
        } catch {
            handle(error, catalog: true)
        }
    }

    public func toggleMetric(_ metric: MetricDescriptor) {
        if selectedMetricIDs.contains(metric.id) {
            selectedMetricIDs.remove(metric.id)
        } else {
            selectedMetricIDs.insert(metric.id)
        }
    }

    public func removeMetric(_ metric: MetricDescriptor) {
        selectedMetricIDs.remove(metric.id)
    }

    public func applyCustomRange() {
        timeRange = .custom(start: customStart, end: customEnd)
    }

    public func makeQuery() -> MetricDataQueryRequest {
        QueryBuilder.makeRequest(
            metrics: selectedMetrics,
            statistic: statistic,
            period: period,
            range: timeRange,
            now: clock.now
        )
    }

    public func refreshChart() async {
        guard !selectedMetrics.isEmpty else {
            series = []
            chartState = .empty
            return
        }
        chartState = .loading
        credentialMessage = nil
        do {
            let response = try await client.getMetricData(query: makeQuery())
            series = response.series
            chartState = series.allSatisfy(\.datapoints.isEmpty) ? .empty : .loaded
            chartEpoch += 1
        } catch {
            handle(error, catalog: false)
        }
    }

    public func refreshCredentials() async {
        catalogState = .loading
        do {
            try await client.refreshCredentials()
            credentialMessage = nil
            try await reloadMetrics()
            if !selectedMetricIDs.isEmpty {
                await refreshChart()
            }
        } catch {
            handle(error, catalog: true)
        }
    }

    public func prepareSnapshotSelection() async {
        await bootstrap()
        let preferred = [
            "AWS/EC2|CPUUtilization|InstanceId=i-0a1b2c3d4e5f",
            "AWS/EC2|CPUUtilization|InstanceId=i-0f9e8d7c6b5a",
            "Sphygmo/Monitor|CuffPressure|Channel=systolic,Station=triage-1",
        ]
        selectedMetricIDs = Set(preferred.filter { id in metrics.contains { $0.id == id } })
        statistic = .average
        period = .s60
        timeRange = .last1h
        await refreshChart()
    }

    private func handle(_ error: Error, catalog: Bool) {
        if let clientError = error as? CloudWatchClientError, case .credentialsExpired = clientError {
            credentialMessage = clientError.localizedDescription
        }
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        if catalog {
            catalogState = .failed(message)
        } else {
            chartState = .failed(message)
        }
    }
}
