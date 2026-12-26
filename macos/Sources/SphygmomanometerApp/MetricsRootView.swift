import AppKit
import SwiftUI
import SphygmomanometerCore

public struct MetricsRootView: View {
    @State private var model: MetricsViewModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("sphygmo.metricTableHeight") private var metricTableHeight = 240.0
    @State private var tableDragStart: Double?
    @FocusState private var searchFocused: Bool
    @State private var slashSearch = SlashSearchHotkey()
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
        .onAppear {
            guard !snapshotLayout else { return }
            slashSearch.onSlash = { focusMetricSearch() }
            slashSearch.install()
            focusMetricSearch()
        }
        .onDisappear {
            slashSearch.remove()
        }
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
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            VStack(spacing: 0) {
                CredentialBanner(model: model)
                if model.selectedDashboardID != nil {
                    DashboardView(model: model)
                } else {
                    ChartPaneView(model: model, animateChart: animateChart)
                    tableResizeHandle
                    MetricPickerView(model: model, searchFocused: $searchFocused)
                        .frame(height: Self.clampedTableHeight(metricTableHeight))
                }
            }
        }
        .navigationTitle("Sphygmomanometer")
    }

    private func focusMetricSearch() {
        if model.selectedDashboardID != nil {
            model.showMetrics()
        }
        searchFocused = true
        // The split view can take focus again after the first layout.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            searchFocused = true
        }
    }

    private var tableResizeHandle: some View {
        Rectangle()
            .fill(InstrumentTheme.hairline)
            .frame(height: 5)
            .overlay {
                Capsule()
                    .fill(InstrumentTheme.inkMuted.opacity(0.7))
                    .frame(width: 36, height: 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if tableDragStart == nil { tableDragStart = Self.clampedTableHeight(metricTableHeight) }
                        let next = (tableDragStart ?? metricTableHeight) - value.translation.height
                        metricTableHeight = Self.clampedTableHeight(next)
                    }
                    .onEnded { _ in
                        tableDragStart = nil
                    }
            )
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeUpDown.push()
                } else {
                    NSCursor.pop()
                }
            }
            .help("Drag to resize the metric table")
    }

    private static func clampedTableHeight(_ height: Double) -> Double {
        min(max(height, 160), 520)
    }

    private var snapshotBody: some View {
        HStack(spacing: 0) {
            MetricBrowserView(model: model, plainCatalog: true)
                .frame(width: 240)
            VStack(spacing: 0) {
                CredentialBanner(model: model)
                if model.selectedDashboardID != nil {
                    DashboardView(model: model, snapshotLayout: true)
                } else {
                    ChartPaneView(model: model, animateChart: false, snapshotLayout: true)
                    MetricPickerView(model: model, snapshotLayout: true)
                        .frame(height: 250)
                }
            }
        }
        .frame(width: 1280, height: 800)
    }
}

/// `/` focuses metric search unless a text field is already editing.
@MainActor
final class SlashSearchHotkey {
    var onSlash: () -> Void = {}
    private var token: Any?

    func install() {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return event }
            guard event.charactersIgnoringModifiers == "/" else { return event }
            if Self.textIsEditing { return event }
            self.onSlash()
            return nil
        }
    }

    func remove() {
        if let token {
            NSEvent.removeMonitor(token)
            self.token = nil
        }
    }

    private static var textIsEditing: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }
}

@MainActor
public enum AppClients {
    public static func make() -> (any CloudWatchClient, ClientSession, any Clock) {
        let session = ClientSession()
        let clock: any Clock = SystemClock()
        if ProcessInfo.processInfo.environment["SPHYGMO_CLIENT"] == "mock" {
            return (MockCloudWatchClient(session: session, expireSSO: true), session, clock)
        }
        do {
            return (try BloodCloudWatchClient(session: session), session, clock)
        } catch {
            return (UnavailableCloudWatchClient(message: error.localizedDescription), session, clock)
        }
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
