import XCTest
@testable import SphygmomanometerCore

@MainActor
final class ViewModelTests: XCTestCase {
    func makeModel(expireSSO: Bool = false) -> (MetricsViewModel, MockCloudWatchClient, ClientSession) {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: expireSSO)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        return (model, client, session)
    }

    func testBootstrapLoadsCatalog() async {
        let (model, _, _) = makeModel()
        await model.bootstrap()
        XCTAssertEqual(model.selectedProfileName, "clinic-ops")
        XCTAssertEqual(model.selectedRegionId, "us-east-1")
        XCTAssertEqual(model.timeRange, .last1d)
        XCTAssertEqual(model.catalogState, .loaded)
        XCTAssertFalse(model.metrics.isEmpty)
        XCTAssertTrue(model.regions.contains { $0.id.hasPrefix("eusc-") })
    }

    func testMetricTableShowsEachDimensionSetOnOneLine() {
        let cluster = MetricDescriptor(
            namespace: "AWS/RDS",
            name: "ACUUtilization",
            dimensions: [MetricDimension(name: "DBClusterIdentifier", value: "pg-misc-cluster")]
        )
        let writer = MetricDescriptor(
            namespace: "AWS/RDS",
            name: "ACUUtilization",
            dimensions: [
                MetricDimension(name: "Role", value: "WRITER"),
                MetricDimension(name: "DBClusterIdentifier", value: "pg-misc-cluster"),
            ]
        )
        let bare = MetricDescriptor(namespace: "AWS/RDS", name: "ACUUtilization")
        XCTAssertEqual(cluster.dimensionLabel, "DBClusterIdentifier=pg-misc-cluster")
        XCTAssertEqual(writer.dimensionLabel, "DBClusterIdentifier=pg-misc-cluster, Role=WRITER")
        XCTAssertEqual(bare.dimensionLabel, "no dimensions")
    }

    func testSearchFiltersInstantly() async {
        let (model, _, _) = makeModel()
        await model.bootstrap()
        model.searchText = "cuff"
        XCTAssertTrue(model.filteredMetrics.allSatisfy { $0.matches("cuff") })
        XCTAssertFalse(model.filteredMetrics.isEmpty)
        model.searchText = "cpu 0a1b"
        XCTAssertFalse(model.filteredMetrics.isEmpty)
        XCTAssertTrue(model.filteredMetrics.allSatisfy {
            $0.name.localizedCaseInsensitiveContains("cpu")
                && $0.dimensionSummary.localizedCaseInsensitiveContains("0a1b")
        })
        model.searchText = "no-such-metric"
        XCTAssertTrue(model.filteredMetrics.isEmpty)
    }

    func testMetricTableSortsTheRowsItIsGiven() {
        let rows = [
            MetricDescriptor(namespace: "AWS/EC2", name: "NetworkIn", dimensions: [MetricDimension(name: "InstanceId", value: "i-b")]),
            MetricDescriptor(namespace: "AWS/EC2", name: "CPUUtilization", dimensions: [MetricDimension(name: "InstanceId", value: "i-a")]),
        ]
        XCTAssertEqual(
            MetricTableColumns.sorted(rows, by: .name, ascending: true).map(\.name),
            ["CPUUtilization", "NetworkIn"]
        )
        XCTAssertEqual(
            MetricTableColumns.sorted(rows, by: .dimensions, ascending: false).map(\.dimensionLabel),
            ["InstanceId=i-b", "InstanceId=i-a"]
        )
    }

    func testSearchANDsWordsAcrossNameAndDimensions() {
        let proddb = MetricDescriptor(
            namespace: "AWS/RDS",
            name: "ServerlessCapacity",
            dimensions: [MetricDimension(name: "DBClusterIdentifier", value: "proddb")]
        )
        let staging = MetricDescriptor(
            namespace: "AWS/RDS",
            name: "ServerlessCapacity",
            dimensions: [MetricDimension(name: "DBClusterIdentifier", value: "staging")]
        )
        XCTAssertTrue(proddb.matches("serverless proddb"))
        XCTAssertTrue(proddb.matches("proddb serverless"))
        XCTAssertFalse(proddb.matches("serverless staging"))
        XCTAssertFalse(staging.matches("serverless proddb"))
    }

    func testMultiSelectBuildsQueryAndLoadsSeries() async {
        let (model, _, _) = makeModel()
        await model.bootstrap()
        let cpu = model.metrics.filter { $0.name == "CPUUtilization" && $0.namespace == "AWS/EC2" }
        XCTAssertEqual(cpu.count, 2)
        model.toggleMetric(cpu[0])
        model.toggleMetric(cpu[1])
        model.setStatistic(.maximum, for: cpu[0].id)
        model.setStatistic(.average, for: cpu[1].id)
        model.setAxis(.right, for: cpu[1].id)
        model.period = .s60
        model.timeRange = .last1h

        let query = model.makeQuery()
        XCTAssertEqual(query.queries.count, 2)
        XCTAssertEqual(query.queries[0].stat, "Maximum")
        XCTAssertEqual(query.queries[1].stat, "Average")

        await model.refreshChart()
        XCTAssertEqual(model.chartState, .loaded)
        XCTAssertEqual(model.series.count, 2)
        XCTAssertFalse(model.series[0].datapoints.isEmpty)
        XCTAssertEqual(model.series[0].axis, .left)
        XCTAssertEqual(model.series[1].axis, .right)

        model.setStatistic(.envelope, for: cpu[0].id)
        model.setStatistic(.rate, for: cpu[1].id)
        await model.refreshChart()
        XCTAssertEqual(model.makeQuery().queries.map(\.id), ["q0", "q0_min", "q0_max", "q1"])
        XCTAssertEqual(model.lastMetricRequests, 4)
        XCTAssertEqual(model.series.count, 2)
        XCTAssertEqual(model.series[0].bandMinimum?.isEmpty, false)
        XCTAssertEqual(model.series[0].bandMaximum?.isEmpty, false)
    }

    func testSelectedMetricsStayPinnedAheadOfSearchMatches() {
        let selected = [
            MetricDescriptor(namespace: "AWS/EC2", name: "CPUUtilization"),
            MetricDescriptor(namespace: "AWS/S3", name: "BucketSizeBytes"),
        ]
        let matches = [
            MetricDescriptor(namespace: "AWS/EC2", name: "NetworkIn"),
            selected[0],
        ]
        let split = MetricTableRows.pinned(selected: selected, matches: matches)
        XCTAssertEqual(split.pinned.map(\.name), ["CPUUtilization", "BucketSizeBytes"])
        XCTAssertEqual(split.rest.map(\.name), ["NetworkIn"])
    }

    func testRightAxisMapsOntoTheLeftScale() {
        let left = MetricSeries(
            id: "q0",
            label: "CPU",
            datapoints: [Datapoint(timestamp: Date(timeIntervalSince1970: 0), value: 0), Datapoint(timestamp: Date(timeIntervalSince1970: 60), value: 100)],
            axis: .left
        )
        let right = MetricSeries(
            id: "q1",
            label: "Bytes",
            datapoints: [Datapoint(timestamp: Date(timeIntervalSince1970: 0), value: 0), Datapoint(timestamp: Date(timeIntervalSince1970: 60), value: 50)],
            axis: .right
        )
        let scale = ChartAxisScale.make(series: [left, right])
        XCTAssertTrue(scale.dual)
        let plotted = scale.plot(50, axis: .right)
        XCTAssertEqual(scale.rightValue(plotted: plotted), 50, accuracy: 0.0001)
        XCTAssertEqual(scale.plot(100, axis: .left), 100)
    }

    func testSSOProfileSurfacesCredentialErrorUntilRefresh() async {
        let (model, _, session) = makeModel(expireSSO: true)
        await model.bootstrap()
        await model.selectProfile("lab-sso")
        XCTAssertEqual(session.profileName, "lab-sso")
        XCTAssertNotNil(model.credentialMessage)
        if case .failed = model.catalogState {
            // expected
        } else {
            XCTFail("SSO expiry should fail catalog load")
        }

        await model.refreshCredentials()
        XCTAssertNil(model.credentialMessage)
        XCTAssertEqual(model.catalogState, .loaded)
    }

    func testZoomSetsACustomWindowAndIgnoresAShortDrag() {
        let (model, _, _) = makeModel()
        let start = FixtureAnchor.date.addingTimeInterval(-600)
        let end = FixtureAnchor.date.addingTimeInterval(-120)
        XCTAssertTrue(model.zoom(from: end, to: start))
        XCTAssertEqual(model.timeRange, .custom(start: start, end: end))
        XCTAssertEqual(model.makeQuery().startTime, start)
        XCTAssertEqual(model.makeQuery().endTime, end)

        XCTAssertFalse(model.zoom(from: start, to: start.addingTimeInterval(30)))
        XCTAssertEqual(model.timeRange, .custom(start: start, end: end))
    }

    func testMockReturnsMultiSeriesForChart() async throws {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let metrics = try await client.listMetrics(filter: MetricFilter(namespace: "Sphygmo/Monitor"))
        XCTAssertGreaterThanOrEqual(metrics.count, 3)
        let request = QueryBuilder.makeRequest(
            metrics: Array(metrics.prefix(3)),
            statistic: .average,
            period: .s60,
            range: .last1h,
            now: FixtureAnchor.date
        )
        let response = try await client.getMetricData(query: request)
        XCTAssertEqual(response.series.count, 3)
        XCTAssertGreaterThan(response.series[0].datapoints.count, 10)
    }
}
