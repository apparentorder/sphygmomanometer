import XCTest
@testable import SphygmomanometerCore

@MainActor
final class DashboardAndCostTests: XCTestCase {
    func testCatalogIncludesRequestedDashboards() {
        let ids = DashboardCatalog.all.map(\.id)
        XCTAssertEqual(ids, ["apigateway", "alb", "cloudfront", "dynamodb", "dsql", "ec2", "lambda", "rds", "s3", "overview"])
        XCTAssertEqual(DashboardCatalog.s3.panels.count, 11)
        XCTAssertEqual(DashboardCatalog.apigateway.panels.count, 13)
        XCTAssertEqual(DashboardCatalog.alb.panels.count, 7)
        XCTAssertEqual(DashboardCatalog.cloudfront.panels.count, 6)
        XCTAssertEqual(DashboardCatalog.rds.panels.count, 10)
        XCTAssertFalse(DashboardCatalog.dynamodb.panels.isEmpty)
        XCTAssertFalse(DashboardCatalog.dsql.panels.isEmpty)
        XCTAssertFalse(DashboardCatalog.ec2.panels.isEmpty)
        XCTAssertFalse(DashboardCatalog.lambda.panels.isEmpty)
    }

    func testGetMetricDataListPrice() {
        XCTAssertEqual(GetMetricDataPricing.usd(metricRequests: 1000), 0.01, accuracy: 0.0000001)
        XCTAssertEqual(GetMetricDataPricing.usd(metricRequests: 20 * 60), 0.012, accuracy: 0.0000001)
        XCTAssertEqual(GetMetricDataPricing.formatUSD(0.012), "$0.0120")
        XCTAssertEqual(GetMetricDataPricing.summary(metricRequests: 3), "3 metrics · $0.00003")
    }

    func testOpeningALBDashboardLoadsPanelsAndRecordsRequests() async throws {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        let catalog = try FixtureStore.decode([MetricDescriptor].self, named: "metrics.json")
        for panel in DashboardCatalog.alb.panels {
            XCTAssertFalse(
                DashboardCatalog.metrics(for: panel, in: catalog).isEmpty,
                "fixture catalog is missing \(panel.metricName)"
            )
        }

        await model.openDashboard("alb")
        XCTAssertEqual(model.dashboardState, .loaded)
        XCTAssertEqual(model.dashboardPanels.count, DashboardCatalog.alb.panels.count)
        XCTAssertTrue(model.dashboardPanels.allSatisfy { $0.state == .loaded && !$0.series.isEmpty })
        XCTAssertEqual(model.lastMetricRequests, 7)
        XCTAssertEqual(model.sessionMetricRequests, 7)
        XCTAssertEqual(GetMetricDataPricing.usd(metricRequests: model.lastMetricRequests), 0.00007, accuracy: 0.0000001)

        await model.refreshDashboard()
        XCTAssertEqual(model.sessionMetricRequests, 14)
    }

    func testOpeningCloudFrontDashboardLoadsDefaultMetrics() async throws {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        let catalog = try FixtureStore.decode([MetricDescriptor].self, named: "metrics.json")
        for panel in DashboardCatalog.cloudfront.panels {
            XCTAssertFalse(
                DashboardCatalog.metrics(for: panel, in: catalog).isEmpty,
                "fixture catalog is missing \(panel.metricName)"
            )
        }

        await model.openDashboard("cloudfront")
        XCTAssertEqual(model.dashboardState, .loaded)
        XCTAssertEqual(model.dashboardPanels.count, DashboardCatalog.cloudfront.panels.count)
        XCTAssertTrue(model.dashboardPanels.allSatisfy { $0.state == .loaded && !$0.series.isEmpty })
        XCTAssertEqual(model.lastMetricRequests, 12)
    }

    func testCloudWatchWidgetRegionOverridesTheSelectedRegion() async {
        let session = ClientSession()
        let inner = MockCloudWatchClient(session: session, expireSSO: false)
        let client = RegionRecordingClient(inner: inner)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        await model.selectRegion("eu-west-1")
        await model.openCloudWatchDashboard("ward-clinic")
        XCTAssertEqual(model.dashboardState, .loaded)
        XCTAssertTrue(client.queriedRegions.contains("us-east-1"))
    }

    func testCloudFrontDashboardQueriesThePrimaryRegion() async {
        let session = ClientSession()
        let inner = MockCloudWatchClient(session: session, expireSSO: false)
        let client = RegionRecordingClient(inner: inner)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        await model.selectRegion("eu-west-1")
        await model.openDashboard("cloudfront")
        XCTAssertEqual(model.selectedRegionId, "eu-west-1")
        XCTAssertEqual(model.dashboardState, .loaded)
        XCTAssertFalse(client.listedRegions.isEmpty)
        XCTAssertTrue(client.listedRegions.allSatisfy { $0 == "us-east-1" })
        XCTAssertFalse(client.queriedRegions.isEmpty)
        XCTAssertTrue(client.queriedRegions.allSatisfy { $0 == "us-east-1" })
    }

    func testOpeningServiceDashboardsLoadsFixtureSeries() async throws {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        for id in ["apigateway", "rds", "dynamodb", "dsql", "s3"] {
            let dashboard = try XCTUnwrap(DashboardCatalog.dashboard(id: id))
            await model.openDashboard(id)
            XCTAssertEqual(model.dashboardState, .loaded, id)
            XCTAssertEqual(model.dashboardPanels.count, dashboard.panels.count, id)
            XCTAssertTrue(model.dashboardPanels.allSatisfy { $0.state == .loaded && !$0.series.isEmpty }, id)
        }
    }

    func testChartRefreshAddsGetMetricDataRequests() async {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        let cpu = model.metrics.filter { $0.namespace == "AWS/EC2" && $0.name == "CPUUtilization" }
        model.toggleMetric(cpu[0])
        model.toggleMetric(cpu[1])
        await model.refreshChart()
        XCTAssertEqual(model.lastMetricRequests, 2)
        XCTAssertEqual(model.sessionMetricRequests, 2)
    }

    func testAutoRefreshRequestsOnlyVisibleDashboardPanels() async {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        await model.openDashboard("alb")
        XCTAssertEqual(model.lastMetricRequests, 7)

        let requestPanel = DashboardCatalog.alb.panels[0]
        let visibleCount = DashboardCatalog.metrics(for: requestPanel, in: model.metrics).count
        XCTAssertGreaterThan(visibleCount, 0)
        for panel in DashboardCatalog.alb.panels {
            model.setPanelVisible(panel.id, visible: panel.id == requestPanel.id)
        }

        await model.refreshIfWindowActive()
        XCTAssertEqual(model.lastMetricRequests, visibleCount)
        XCTAssertEqual(model.sessionMetricRequests, 7 + visibleCount)
        XCTAssertEqual(model.dashboardPanels.count, DashboardCatalog.alb.panels.count)
        XCTAssertTrue(model.dashboardPanels.allSatisfy { !$0.series.isEmpty })
    }

    func testFocusingDashboardPanelKeepsOnlyThatPanel() async {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        await model.openDashboard("alb")
        let panel = DashboardCatalog.alb.panels[1]
        model.focusDashboardPanel(panel.id)
        XCTAssertEqual(model.focusedDashboardPanelID, panel.id)
        XCTAssertEqual(model.focusedDashboardPanel?.title, panel.title)
        XCTAssertEqual(model.visibleDashboardPanelIDs, [panel.id])

        model.clearFocusedDashboardPanel()
        XCTAssertNil(model.focusedDashboardPanelID)
        XCTAssertEqual(model.visibleDashboardPanelIDs, Set(DashboardCatalog.alb.panels.map(\.id)))

        model.focusDashboardPanel(panel.id)
        model.showMetrics()
        XCTAssertNil(model.focusedDashboardPanelID)
    }

    func testRefreshIntervalsIncludeShortWindows() {
        XCTAssertEqual(RefreshInterval.tenSeconds.seconds, 10)
        XCTAssertEqual(RefreshInterval.thirtySeconds.seconds, 30)
        XCTAssertEqual(RefreshInterval.oneMinute.seconds, 60)
        XCTAssertEqual(
            RefreshInterval.allCases.map(\.title),
            ["Off", "10 sec", "30 sec", "1 min", "5 min", "15 min"]
        )
    }

    func testInactiveWindowSkipsAutoRefresh() async {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        await model.openDashboard("alb")
        let afterOpen = model.sessionMetricRequests

        model.windowIsActive = false
        await model.refreshIfWindowActive()
        XCTAssertEqual(model.sessionMetricRequests, afterOpen)

        let cpu = model.metrics.filter { $0.namespace == "AWS/EC2" && $0.name == "CPUUtilization" }
        model.showMetrics()
        model.toggleMetric(cpu[0])
        await model.refreshChart()
        let afterChart = model.sessionMetricRequests
        await model.refreshIfWindowActive()
        XCTAssertEqual(model.sessionMetricRequests, afterChart)
    }
}

private final class RegionRecordingClient: CloudWatchClient, @unchecked Sendable {
    private let inner: MockCloudWatchClient
    private let lock = NSLock()
    private var listed: [String] = []
    private var queried: [String] = []

    init(inner: MockCloudWatchClient) {
        self.inner = inner
    }

    var listedRegions: [String] {
        lock.lock(); defer { lock.unlock() }
        return listed
    }

    var queriedRegions: [String] {
        lock.lock(); defer { lock.unlock() }
        return queried
    }

    func listProfiles() async throws -> [AwsProfile] { try await inner.listProfiles() }
    func listRegions() async -> [AwsRegion] { await inner.listRegions() }
    func listMetrics(filter: MetricFilter) async throws -> [MetricDescriptor] {
        try await inner.listMetrics(filter: filter)
    }
    func getMetricData(query: MetricDataQueryRequest) async throws -> MetricDataResponse {
        try await inner.getMetricData(query: query)
    }
    func listMetrics(filter: MetricFilter, region: String?) async throws -> [MetricDescriptor] {
        if let region { recordListed(region) }
        return try await inner.listMetrics(filter: filter)
    }
    func getMetricData(query: MetricDataQueryRequest, region: String?) async throws -> MetricDataResponse {
        if let region { recordQueried(region) }
        return try await inner.getMetricData(query: query)
    }
    func listDashboards() async throws -> [CloudWatchDashboardEntry] { try await inner.listDashboards() }
    func getDashboard(name: String) async throws -> CloudWatchDashboardDocument {
        try await inner.getDashboard(name: name)
    }
    func refreshCredentials() async throws { try await inner.refreshCredentials() }

    private func recordListed(_ region: String) {
        lock.lock(); listed.append(region); lock.unlock()
    }

    private func recordQueried(_ region: String) {
        lock.lock(); queried.append(region); lock.unlock()
    }
}
