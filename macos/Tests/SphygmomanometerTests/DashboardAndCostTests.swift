import XCTest
@testable import SphygmomanometerCore

@MainActor
final class DashboardAndCostTests: XCTestCase {
    func testCatalogIncludesRequestedDashboards() {
        let ids = DashboardCatalog.all.map(\.id)
        XCTAssertEqual(ids, ["alb", "cloudfront", "ec2", "lambda", "rds", "overview"])
        XCTAssertEqual(DashboardCatalog.alb.panels.count, 7)
        XCTAssertEqual(DashboardCatalog.cloudfront.panels.count, 6)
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
