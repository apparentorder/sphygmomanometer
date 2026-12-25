import Foundation
import Observation

public enum MetricsLoadState: Equatable, Hashable, Sendable {
    case idle
    case loading
    case loaded
    case empty
    case failed(String)
}

public enum RefreshInterval: String, CaseIterable, Hashable, Sendable {
    case off
    case tenSeconds
    case thirtySeconds
    case oneMinute
    case fiveMinutes
    case fifteenMinutes

    public var title: String {
        switch self {
        case .off: "Off"
        case .tenSeconds: "10 sec"
        case .thirtySeconds: "30 sec"
        case .oneMinute: "1 min"
        case .fiveMinutes: "5 min"
        case .fifteenMinutes: "15 min"
        }
    }

    public var seconds: Int? {
        switch self {
        case .off: nil
        case .tenSeconds: 10
        case .thirtySeconds: 30
        case .oneMinute: 60
        case .fiveMinutes: 5 * 60
        case .fifteenMinutes: 15 * 60
        }
    }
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
    public var selectedDashboardID: String?
    public var focusedDashboardPanelID: String?
    public var dashboardPanels: [DashboardPanelResult] = []
    public var dashboardState: MetricsLoadState = .idle
    public var lastMetricRequests: Int = 0
    public var sessionMetricRequests: Int = 0
    public var autoRefreshInterval: RefreshInterval = .fiveMinutes
    public var windowIsActive: Bool = true
    public var visibleDashboardPanelIDs: Set<String> = []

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

    public var selectedDashboard: DashboardDefinition? {
        selectedDashboardID.flatMap(DashboardCatalog.dashboard(id:))
    }

    public var focusedDashboardPanel: DashboardPanelResult? {
        focusedDashboardPanelID.flatMap { id in dashboardPanels.first { $0.id == id } }
    }

    public var lastCostSummary: String {
        GetMetricDataPricing.summary(metricRequests: lastMetricRequests)
    }

    public var sessionCostSummary: String {
        GetMetricDataPricing.summary(metricRequests: sessionMetricRequests)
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
            await reloadMetrics()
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
        focusedDashboardPanelID = nil
        syncSession()
        await reloadMetrics()
        if selectedDashboardID != nil {
            await refreshDashboard()
        }
    }

    public func selectRegion(_ id: String) async {
        selectedRegionId = id
        selectedMetricIDs.removeAll()
        series = []
        chartState = .idle
        focusedDashboardPanelID = nil
        syncSession()
        await reloadMetrics()
        if selectedDashboardID != nil {
            await refreshDashboard()
        }
    }

    public func showMetrics() {
        selectedDashboardID = nil
        focusedDashboardPanelID = nil
        dashboardPanels = []
        dashboardState = .idle
        visibleDashboardPanelIDs = []
    }

    public func focusDashboardPanel(_ id: String) {
        guard dashboardPanels.contains(where: { $0.id == id }) else { return }
        focusedDashboardPanelID = id
        visibleDashboardPanelIDs = [id]
    }

    public func clearFocusedDashboardPanel() {
        focusedDashboardPanelID = nil
    }

    public func setPanelVisible(_ id: String, visible: Bool) {
        if visible {
            visibleDashboardPanelIDs.insert(id)
        } else {
            visibleDashboardPanelIDs.remove(id)
        }
    }

    public func refreshIfWindowActive() async {
        guard windowIsActive else { return }
        if selectedDashboardID != nil {
            await refreshDashboard(visibleOnly: true)
        } else if !selectedMetricIDs.isEmpty {
            await refreshChart()
        }
    }

    public func openDashboard(_ id: String) async {
        selectedDashboardID = id
        focusedDashboardPanelID = nil
        visibleDashboardPanelIDs = []
        await refreshDashboard()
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
            let query = makeQuery()
            recordMetricRequests(query.queries.count)
            let response = try await client.getMetricData(query: query)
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
            await reloadMetrics()
            if selectedDashboardID != nil {
                await refreshDashboard()
            } else if !selectedMetricIDs.isEmpty {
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
        period = .auto
        timeRange = .last1h
        await refreshChart()
    }

    public func refreshDashboard(visibleOnly: Bool = false) async {
        guard let dashboard = selectedDashboard else { return }
        let refreshingVisible = visibleOnly && !visibleDashboardPanelIDs.isEmpty && !dashboardPanels.isEmpty
        if !refreshingVisible {
            dashboardState = .loading
        }
        credentialMessage = nil
        lastMetricRequests = 0
        var panels: [DashboardPanelResult] = refreshingVisible ? dashboardPanels : []
        var issued = 0
        do {
            for panel in dashboard.panels {
                if refreshingVisible && !visibleDashboardPanelIDs.contains(panel.id) {
                    continue
                }
                let matched = DashboardCatalog.metrics(for: panel, in: metrics)
                guard !matched.isEmpty else {
                    store(
                        DashboardPanelResult(
                            id: panel.id,
                            title: panel.title,
                            statistic: panel.statistic,
                            state: .empty
                        ),
                        in: &panels
                    )
                    continue
                }
                var series: [MetricSeries] = []
                var panelRequests = 0
                for chunk in matched.chunked(into: 500) {
                    let query = QueryBuilder.makeRequest(
                        metrics: chunk,
                        statistic: panel.statistic,
                        period: period,
                        range: timeRange,
                        now: clock.now
                    )
                    panelRequests += query.queries.count
                    let response = try await client.getMetricData(query: query)
                    series.append(contentsOf: response.series)
                }
                issued += panelRequests
                let empty = series.allSatisfy(\.datapoints.isEmpty)
                let result = DashboardPanelResult(
                    id: panel.id,
                    title: panel.title,
                    statistic: panel.statistic,
                    series: series,
                    state: empty ? .empty : .loaded,
                    metricRequests: panelRequests
                )
                store(result, in: &panels)
            }
            if !refreshingVisible {
                // Keep the definition order when a full refresh rebuilds the panel list.
                panels = dashboard.panels.compactMap { definition in
                    panels.first { $0.id == definition.id }
                }
            }
            dashboardPanels = panels
            lastMetricRequests = issued
            sessionMetricRequests += issued
            dashboardState = panels.contains { $0.state == .loaded } ? .loaded : .empty
            chartEpoch += 1
        } catch {
            dashboardPanels = panels
            lastMetricRequests = issued
            sessionMetricRequests += issued
            handle(error, catalog: false)
            dashboardState = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    public func prepareDashboardSnapshot() async {
        await bootstrap()
        period = .auto
        timeRange = .last1h
        await openDashboard("alb")
    }

    private func store(_ result: DashboardPanelResult, in panels: inout [DashboardPanelResult]) {
        if let index = panels.firstIndex(where: { $0.id == result.id }) {
            panels[index] = result
        } else {
            panels.append(result)
        }
    }

    private func recordMetricRequests(_ count: Int) {
        lastMetricRequests = count
        sessionMetricRequests += count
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

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0, !isEmpty else { return isEmpty ? [] : [self] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
