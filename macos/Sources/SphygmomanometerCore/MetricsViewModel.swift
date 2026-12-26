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
    public var metrics: [MetricDescriptor] = [] {
        didSet { rebuildSearchIndex() }
    }
    public var searchText: String = ""
    public var selections: [MetricSelection] = []
    public var period: Period = .auto
    public var timeRange: TimeRange = .last1d
    public var customStart: Date
    public var customEnd: Date
    public var series: [MetricSeries] = []
    public var catalogState: MetricsLoadState = .idle
    public var chartState: MetricsLoadState = .idle
    public var isRefreshingChart = false
    public var isRefreshingDashboard = false
    public var credentialMessage: String?
    public var refreshMessage: String?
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
    private var searchHaystacks: [String] = []

    public init(
        client: any CloudWatchClient,
        clock: any Clock = SystemClock(),
        session: ClientSession = ClientSession()
    ) {
        self.client = client
        self.clock = clock
        self.session = session
        self.customEnd = clock.now
        self.customStart = clock.now.addingTimeInterval(-24 * 60 * 60)
    }

    private func rebuildSearchIndex() {
        searchHaystacks = metrics.map(\.searchHaystack)
    }

    public var selectedProfile: AwsProfile? {
        profiles.first { $0.name == selectedProfileName }
    }

    public var selectedRegion: AwsRegion? {
        regions.first { $0.id == selectedRegionId }
    }

    public var chartPeriodSeconds: Int {
        QueryBuilder.resolvedPeriod(period, range: timeRange, now: clock.now)
    }

    public var selectedMetricIDs: Set<String> {
        Set(selections.map(\.id))
    }

    public var selectedMetrics: [MetricDescriptor] {
        selections.map(\.metric)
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
        let terms = MetricDescriptor.searchTerms(searchText)
        guard !terms.isEmpty else { return metrics }
        return zip(metrics, searchHaystacks).compactMap { metric, haystack in
            terms.allSatisfy { haystack.contains($0) } ? metric : nil
        }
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
            regions = await client.listRegions()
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
        selections.removeAll()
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
        selections.removeAll()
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
        dashboardPanels = []
        dashboardState = .idle
        await refreshDashboard()
    }

    public func openCloudWatchDashboard(_ name: String) async {
        lastCloudWatchDashboardName = name
        selectedDashboardID = CloudWatchDashboardParser.dashboardID(name: name)
        focusedDashboardPanelID = nil
        visibleDashboardPanelIDs = []
        dashboardPanels = []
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
        if let index = selections.firstIndex(where: { $0.id == metric.id }) {
            selections.remove(at: index)
        } else {
            selections.append(MetricSelection(metric: metric))
        }
    }

    public func removeMetric(_ metric: MetricDescriptor) {
        selections.removeAll { $0.id == metric.id }
    }

    public func setStatistic(_ statistic: Statistic, for id: String) {
        guard let index = selections.firstIndex(where: { $0.id == id }) else { return }
        selections[index].statistic = statistic
    }

    public func setAxis(_ axis: YAxisSide, for id: String) {
        guard let index = selections.firstIndex(where: { $0.id == id }) else { return }
        selections[index].axis = axis
        let seriesID = "q\(index)"
        if let seriesIndex = series.firstIndex(where: { $0.id == seriesID }) {
            series[seriesIndex].axis = axis
        }
    }

    public func selection(for id: String) -> MetricSelection? {
        selections.first { $0.id == id }
    }

    public func applyCustomRange() {
        timeRange = .custom(start: customStart, end: customEnd)
    }

    /// Sets an absolute window from a chart drag. Spans shorter than one minute are ignored.
    @discardableResult
    public func zoom(from start: Date, to end: Date) -> Bool {
        let lo = min(start, end)
        let hi = max(start, end)
        guard hi.timeIntervalSince(lo) >= 60 else { return false }
        customStart = lo
        customEnd = hi
        timeRange = .custom(start: lo, end: hi)
        return true
    }

    public func makeQuery() -> MetricDataQueryRequest {
        QueryBuilder.makeRequest(
            metrics: selectedMetrics,
            statistics: selections.map(\.statistic),
            period: period,
            range: timeRange,
            now: clock.now
        )
    }

    public func refreshChart() async {
        guard !selectedMetrics.isEmpty else {
            series = []
            chartState = .empty
            isRefreshingChart = false
            return
        }
        let keepShowing = !series.isEmpty && (chartState == .loaded || chartState == .empty)
        if keepShowing {
            isRefreshingChart = true
        } else {
            chartState = .loading
        }
        credentialMessage = nil
        refreshMessage = nil
        do {
            let query = makeQuery()
            recordMetricRequests(query.queries.count)
            let response = try await client.getMetricData(query: query)
            series = MetricUnits.applying(response.series, queries: query.queries).map { item in
                var copy = item
                if let index = query.queries.firstIndex(where: { $0.id == item.id }), index < selections.count {
                    copy.axis = selections[index].axis
                }
                return copy
            }
            chartState = series.allSatisfy(\.datapoints.isEmpty) ? .empty : .loaded
            chartEpoch += 1
            isRefreshingChart = false
        } catch {
            isRefreshingChart = false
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
        selections = preferred.compactMap { id in
            metrics.first { $0.id == id }.map { MetricSelection(metric: $0) }
        }
        if let last = selections.indices.last {
            selections[last].axis = .right
        }
        period = .auto
        timeRange = .last1d
        await refreshChart()
    }

    public func refreshDashboard(visibleOnly: Bool = false) async {
        guard let dashboard = selectedDashboard else { return }
        let refreshingVisible = visibleOnly && !visibleDashboardPanelIDs.isEmpty && !dashboardPanels.isEmpty
        let keepShowing = !dashboardPanels.isEmpty && (dashboardState == .loaded || dashboardState == .empty)
        if keepShowing {
            isRefreshingDashboard = true
        } else if !refreshingVisible {
            dashboardState = .loading
        }
        credentialMessage = nil
        refreshMessage = nil
        lastMetricRequests = 0
        var panels: [DashboardPanelResult] = refreshingVisible ? dashboardPanels : []
        var issued = 0
        do {
            var pending: [(panel: DashboardPanel, planned: [DashboardPanelQuery])] = []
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
                let planned = try await plannedQueries(for: panel)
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
                pending.append((panel, planned))
            }

            var flat: [(panelID: String, query: DashboardPanelQuery, region: String?)] = []
            for item in pending {
                let region = metricsRegion(for: item.panel)
                for query in item.planned {
                    flat.append((item.panel.id, query, region))
                }
            }
            var seriesByPanel: [String: [MetricSeries]] = [:]
            var requestsByPanel: [String: Int] = [:]
            let regions = Array(Set(flat.map { $0.region ?? "" })).sorted()
            for region in regions {
                let group = flat.filter { ($0.region ?? "") == region }
                for chunk in group.chunked(into: 500) {
                    let planned = chunk.map(\.query)
                    let query = metricRequest(for: planned)
                    issued += query.queries.count
                    let response = try await client.getMetricData(
                        query: query,
                        region: region.isEmpty ? nil : region
                    )
                    let labeledSeries = MetricUnits.applying(
                        labeled(response.series, queries: query.queries, planned: planned),
                        queries: query.queries
                    )
                    for (index, item) in chunk.enumerated() {
                        requestsByPanel[item.panelID, default: 0] += 1
                        let queryID = query.queries[index].id
                        if let series = labeledSeries.first(where: { $0.id == queryID }) {
                            seriesByPanel[item.panelID, default: []].append(series)
                        }
                    }
                }
            }
            for item in pending {
                let series = seriesByPanel[item.panel.id] ?? []
                let empty = series.allSatisfy(\.datapoints.isEmpty)
                store(
                    DashboardPanelResult(
                        id: item.panel.id,
                        title: item.panel.title,
                        statistic: item.panel.statistic,
                        statisticTitle: item.panel.statisticTitle,
                        series: series,
                        state: empty ? .empty : .loaded,
                        metricRequests: requestsByPanel[item.panel.id] ?? 0,
                        note: item.panel.unsupportedNote
                    ),
                    in: &panels
                )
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
            isRefreshingDashboard = false
        } catch {
            isRefreshingDashboard = false
            dashboardPanels = panels
            lastMetricRequests = issued
            sessionMetricRequests += issued
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if keepShowing {
                refreshMessage = message
                if let clientError = error as? CloudWatchClientError, case .credentialsExpired = clientError {
                    credentialMessage = clientError.localizedDescription
                }
            } else {
                handle(error, catalog: false)
                dashboardState = .failed(message)
            }
        }
    }

    public func prepareDashboardSnapshot() async {
        await bootstrap()
        period = .auto
        timeRange = .last1d
        await openDashboard("alb")
    }

    private func plannedQueries(for panel: DashboardPanel) async throws -> [DashboardPanelQuery] {
        if !panel.queries.isEmpty { return panel.queries }
        let catalog: [MetricDescriptor]
        if let region = metricsRegion(for: panel) {
            catalog = try await client.listMetrics(
                filter: MetricFilter(namespace: panel.namespace),
                region: region
            )
        } else {
            catalog = metrics
        }
        return DashboardCatalog.metrics(for: panel, in: catalog).map {
            DashboardPanelQuery(metric: $0, statistic: panel.statistic.cloudWatchName)
        }
    }

    /// CloudFront metrics are stored in the partition's primary region.
    private func metricsRegion(for panel: DashboardPanel) -> String? {
        guard panel.namespace == "AWS/CloudFront" else { return nil }
        return RegionCatalog.cloudFrontRegion(for: selectedRegion?.partition ?? .commercial)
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
        let preset: String? = {
            if case .custom = timeRange { return nil }
            return timeRange.presetTitle
        }()
        return MetricDataQueryRequest(
            startTime: window.start,
            endTime: window.end,
            queries: built,
            period: period,
            preset: preset
        )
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
        } else if !series.isEmpty && (chartState == .loaded || chartState == .empty) {
            refreshMessage = message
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
