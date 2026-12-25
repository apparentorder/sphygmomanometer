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
    public var dashboardTab: DashboardTab = .builtIn
    public var lastCloudWatchDashboardName: String?
    public var cloudWatchDashboards: [CloudWatchDashboardEntry] = []
    public var cloudWatchDashboardState: MetricsLoadState = .idle
    public var openedCloudWatchDashboard: DashboardDefinition?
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
        guard let selectedDashboardID else { return nil }
        if CloudWatchDashboardParser.dashboardName(from: selectedDashboardID) != nil {
            return openedCloudWatchDashboard
        }
        return DashboardCatalog.dashboard(id: selectedDashboardID)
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

    public func metricGroups(in namespace: String) -> [MetricCatalogGroup] {
        let grouped = Dictionary(grouping: metrics(in: namespace), by: \.name)
        return grouped.keys.sorted().map { name in
            let series = (grouped[name] ?? []).sorted { $0.dimensionSummary < $1.dimensionSummary }
            return MetricCatalogGroup(namespace: namespace, metricName: name, metrics: series)
        }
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
            await reloadCloudWatchDashboards()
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
        await reloadCloudWatchDashboards()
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
        await reloadCloudWatchDashboards()
        if selectedDashboardID != nil {
            await refreshDashboard()
        }
    }

    public func showMetrics() {
        selectedDashboardID = nil
        openedCloudWatchDashboard = nil
        focusedDashboardPanelID = nil
        dashboardPanels = []
        dashboardState = .idle
        visibleDashboardPanelIDs = []
    }

    public func selectDashboardTab(_ tab: DashboardTab) async {
        dashboardTab = tab
        guard tab == .cloudWatch else { return }
        if cloudWatchDashboards.isEmpty {
            await reloadCloudWatchDashboards()
        }
        let remembered = lastCloudWatchDashboardName.flatMap { name in
            cloudWatchDashboards.contains(where: { $0.name == name }) ? name : nil
        }
        if let name = remembered ?? cloudWatchDashboards.first?.name {
            await openCloudWatchDashboard(name)
        }
    }

    public func reloadCloudWatchDashboards() async {
        cloudWatchDashboardState = .loading
        do {
            cloudWatchDashboards = try await client.listDashboards()
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            cloudWatchDashboardState = cloudWatchDashboards.isEmpty ? .empty : .loaded
        } catch {
            cloudWatchDashboards = []
            cloudWatchDashboardState = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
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
        openedCloudWatchDashboard = nil
        focusedDashboardPanelID = nil
        visibleDashboardPanelIDs = []
        await refreshDashboard()
    }

    public func openCloudWatchDashboard(_ name: String) async {
        lastCloudWatchDashboardName = name
        selectedDashboardID = CloudWatchDashboardParser.dashboardID(name: name)
        focusedDashboardPanelID = nil
        visibleDashboardPanelIDs = []
        dashboardState = .loading
        do {
            let document = try await client.getDashboard(name: name)
            openedCloudWatchDashboard = try CloudWatchDashboardParser.definition(name: document.name, body: document.body)
            await refreshDashboard()
        } catch {
            openedCloudWatchDashboard = nil
            dashboardPanels = []
            dashboardState = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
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
                if let text = panel.bodyText {
                    store(
                        DashboardPanelResult(
                            id: panel.id,
                            title: panel.title,
                            statistic: panel.statistic,
                            statisticTitle: panel.statisticTitle,
                            state: .loaded,
                            bodyText: text
                        ),
                        in: &panels
                    )
                    continue
                }
                let planned = plannedQueries(for: panel)
                guard !planned.isEmpty else {
                    store(
                        DashboardPanelResult(
                            id: panel.id,
                            title: panel.title,
                            statistic: panel.statistic,
                            statisticTitle: panel.statisticTitle,
                            state: .empty,
                            note: panel.unsupportedNote
                        ),
                        in: &panels
                    )
                    continue
                }
                var series: [MetricSeries] = []
                var panelRequests = 0
                for chunk in planned.chunked(into: 500) {
                    let query = metricRequest(for: chunk)
                    panelRequests += query.queries.count
                    let response = try await client.getMetricData(query: query)
                    series.append(contentsOf: labeled(response.series, queries: query.queries, planned: chunk))
                }
                issued += panelRequests
                let empty = series.allSatisfy(\.datapoints.isEmpty)
                let result = DashboardPanelResult(
                    id: panel.id,
                    title: panel.title,
                    statistic: panel.statistic,
                    statisticTitle: panel.statisticTitle,
                    series: series,
                    state: empty ? .empty : .loaded,
                    metricRequests: panelRequests,
                    note: panel.unsupportedNote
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

    private func plannedQueries(for panel: DashboardPanel) -> [DashboardPanelQuery] {
        if !panel.queries.isEmpty { return panel.queries }
        return DashboardCatalog.metrics(for: panel, in: metrics).map {
            DashboardPanelQuery(metric: $0, statistic: panel.statistic.cloudWatchName)
        }
    }

    private func metricRequest(for queries: [DashboardPanelQuery]) -> MetricDataQueryRequest {
        let window = QueryBuilder.bounds(for: timeRange, now: clock.now)
        let step = QueryBuilder.resolvedPeriod(period, range: timeRange, now: clock.now)
        let built = queries.enumerated().map { index, item in
            MetricQuery(
                id: "q\(index)",
                namespace: item.metric.namespace,
                metricName: item.metric.name,
                dimensions: item.metric.dimensions,
                stat: item.statistic,
                period: step
            )
        }
        return MetricDataQueryRequest(startTime: window.start, endTime: window.end, queries: built)
    }

    private func labeled(
        _ series: [MetricSeries],
        queries: [MetricQuery],
        planned: [DashboardPanelQuery]
    ) -> [MetricSeries] {
        series.map { item in
            guard let index = queries.firstIndex(where: { $0.id == item.id }),
                  index < planned.count,
                  let label = planned[index].label,
                  !label.isEmpty
            else { return item }
            var copy = item
            copy.label = label
            return copy
        }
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
