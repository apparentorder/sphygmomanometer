import XCTest
@testable import SphygmomanometerCore

final class CloudWatchDashboardParserTests: XCTestCase {
    func testParsesMetricTextAndExpressionPanels() throws {
        let body = """
        {"widgets":[
          {"type":"metric","x":12,"y":0,"properties":{"title":"Later","region":"eu-west-1","metrics":[["AWS/EC2","CPUUtilization","InstanceId","i-b",{"yAxis":"right"}]]}},
          {"type":"metric","x":0,"y":0,"properties":{"stat":"Sum","metrics":[
            ["AWS/EC2","CPUUtilization","InstanceId","i-a",{"stat":"Maximum"}],
            [".",".",".","i-b",{"label":"second"}],
            [".",".",".","i-hidden",{"visible":false}],
            [{"expression":"SUM(METRICS())","id":"e1"}]
          ]}},
          {"type":"text","x":0,"y":6,"properties":{"markdown":"Clinic ward overview"}},
          {"type":"alarm","x":0,"y":8,"properties":{"title":"Alarms"}}
        ]}
        """
        let dashboard = try CloudWatchDashboardParser.definition(name: "ward-clinic", body: body)
        XCTAssertEqual(dashboard.id, "cloudwatch:ward-clinic")
        XCTAssertEqual(dashboard.panels.map(\.title), ["CPUUtilization", "Later", "Text", "Alarms"])

        let cpu = dashboard.panels[0]
        XCTAssertEqual(cpu.queries.map(\.metric.dimensions.first?.value), ["i-a", "i-b"])
        XCTAssertEqual(cpu.queries.map(\.statistic), ["Maximum", "Sum"])
        XCTAssertEqual(cpu.queries[1].label, "second")
        XCTAssertEqual(cpu.statisticTitle, "Mixed")
        XCTAssertEqual(cpu.unsupportedNote, "Metric expressions on this panel are not plotted yet.")

        XCTAssertEqual(dashboard.panels[1].region, "eu-west-1")
        XCTAssertEqual(dashboard.panels[1].queries.first?.axis, .right)
        XCTAssertEqual(dashboard.panels[2].bodyText, "Clinic ward overview")
        XCTAssertEqual(dashboard.panels[3].unsupportedNote, "alarm widgets are not plotted yet.")
        XCTAssertEqual(Statistic.matching(cloudWatchName: "Sum"), .sum)
        XCTAssertEqual(Statistic.matching(cloudWatchName: "Average"), .average)
        XCTAssertNil(Statistic.matching(cloudWatchName: "rate"))
    }
}

@MainActor
final class CloudWatchDashboardViewModelTests: XCTestCase {
    func testBuiltInTabStartsSelectedAndCloudWatchDashboardLoadsPanels() async throws {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.bootstrap()
        XCTAssertEqual(model.dashboardTab, .builtIn)
        XCTAssertEqual(model.cloudWatchDashboards.map(\.name), ["ward-clinic"])

        await model.selectDashboardTab(.cloudWatch)
        XCTAssertEqual(model.dashboardTab, .cloudWatch)
        XCTAssertEqual(model.selectedDashboardID, "cloudwatch:ward-clinic")
        XCTAssertEqual(model.lastCloudWatchDashboardName, "ward-clinic")

        await model.openDashboard("alb")
        await model.selectDashboardTab(.builtIn)
        await model.selectDashboardTab(.cloudWatch)
        XCTAssertEqual(model.selectedDashboardID, "cloudwatch:ward-clinic")
        XCTAssertEqual(model.dashboardState, .loaded)
        XCTAssertEqual(model.dashboardPanels.map(\.title), ["EC2 CPU", "ALB requests", "Text", "Lambda errors", "CPU search"])
        XCTAssertEqual(model.dashboardPanels[0].series.count, 2)
        XCTAssertEqual(model.dashboardPanels[0].series[1].label, "standby CPU")
        XCTAssertEqual(model.dashboardPanels[2].bodyText, "Clinic ward overview")
        XCTAssertEqual(model.dashboardPanels[4].state, .empty)
        XCTAssertEqual(model.lastMetricRequests, 4)
    }
}
