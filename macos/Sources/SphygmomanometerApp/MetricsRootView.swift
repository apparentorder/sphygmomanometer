import SwiftUI
import SphygmomanometerCore

public struct MetricsRootView: View {
    @State private var model: MetricsViewModel
    @Environment(\.scenePhase) private var scenePhase
    private let snapshotLayout: Bool
    private let animateChart: Bool

    public init(
        client: any CloudWatchClient,
        clock: any Clock = SystemClock(),
        session: ClientSession = ClientSession(),
        snapshotLayout: Bool = false,
        animateChart: Bool = true
    ) {
        _model = State(initialValue: MetricsViewModel(client: client, clock: clock, session: session))
        self.snapshotLayout = snapshotLayout
        self.animateChart = animateChart
    }

    public init(model: MetricsViewModel, snapshotLayout: Bool = false, animateChart: Bool = true) {
        _model = State(initialValue: model)
        self.snapshotLayout = snapshotLayout
        self.animateChart = animateChart
    }

    public var body: some View {
        Group {
            if snapshotLayout {
                snapshotBody
            } else {
                splitBody
            }
        }
        .background { InstrumentBackground() }
        .preferredColorScheme(.dark)
        .task {
            if model.catalogState == .idle {
                await model.bootstrap()
            }
        }
        .task(id: snapshotLayout ? RefreshInterval.off : model.autoRefreshInterval) {
            guard !snapshotLayout, let seconds = model.autoRefreshInterval.seconds else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                await model.refreshIfWindowActive()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            let active = phase == .active
            let becameActive = active && !model.windowIsActive
            model.windowIsActive = active
            if becameActive && !snapshotLayout {
                Task { await model.refreshIfWindowActive() }
            }
        }
    }

    private var splitBody: some View {
        NavigationSplitView {
            MetricBrowserView(model: model)
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 380)
        } detail: {
            VStack(spacing: 0) {
                CredentialBanner(model: model)
                if model.selectedDashboardID != nil {
                    DashboardView(model: model)
                } else {
                    ChartPaneView(model: model, animateChart: animateChart)
                }
            }
        }
        .navigationTitle("Sphygmomanometer")
    }

    private var snapshotBody: some View {
        HStack(spacing: 0) {
            MetricBrowserView(model: model, plainCatalog: true)
                .frame(width: 320)
            VStack(spacing: 0) {
                CredentialBanner(model: model)
                if model.selectedDashboardID != nil {
                    DashboardView(model: model, snapshotLayout: true)
                } else {
                    ChartPaneView(model: model, animateChart: false, snapshotLayout: true)
                }
            }
        }
        .frame(width: 1280, height: 800)
    }
}

@MainActor
public enum AppClients {
    public static func make() -> (any CloudWatchClient, ClientSession, any Clock) {
        let session = ClientSession()
        let clock: any Clock = SystemClock()
        if ProcessInfo.processInfo.environment["SPHYGMO_CLIENT"] == "blood" {
            let stub = ProcessInfo.processInfo.environment["SPHYGMOMANOMETER_FIXTURES"].map {
                URL(fileURLWithPath: $0, isDirectory: true)
            }
            return (BloodCloudWatchClient(stubDirectory: stub), session, clock)
        }
        return (MockCloudWatchClient(session: session, expireSSO: true), session, clock)
    }

    public static func snapshotModel() async -> MetricsViewModel {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.prepareSnapshotSelection()
        return model
    }

    public static func dashboardSnapshotModel() async -> MetricsViewModel {
        let session = ClientSession()
        let client = MockCloudWatchClient(session: session, expireSSO: false)
        let model = MetricsViewModel(
            client: client,
            clock: FixedClock(now: FixtureAnchor.date),
            session: session
        )
        await model.prepareDashboardSnapshot()
        return model
    }
}
