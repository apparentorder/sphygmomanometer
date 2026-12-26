import SwiftUI
import SphygmomanometerCore

struct DashboardView: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            queryBar
            content
        }
        .padding(16)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.selectedDashboard?.title ?? "Dashboard")
                .font(InstrumentTheme.title)
                .foregroundStyle(InstrumentTheme.ink)
            Text(model.selectedDashboard?.summary ?? "")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
        }
    }

    private var queryBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(alignment: .center, spacing: 12) {
                        if model.isRefreshingDashboard {
                            ProgressView()
                                .controlSize(.small)
                        }
                        CostBadge(model: model)
                        refreshButton
                    }
                    RefreshIntervalPicker(model: model, snapshotLayout: snapshotLayout)
                }
            }
            PeriodPicker(model: model, snapshotLayout: snapshotLayout) {
                Task { await model.refreshDashboard() }
            }
            TimeRangePicker(model: model, snapshotLayout: snapshotLayout) {
                Task { await model.refreshDashboard() }
            }
        }
        .font(InstrumentTheme.body)
        .foregroundStyle(InstrumentTheme.ink)
    }

    @ViewBuilder
    private var content: some View {
        switch model.dashboardState {
        case .loading, .idle:
            if model.dashboardPanels.isEmpty {
                LoadingChartView()
            } else {
                dashboardGrid
            }
        case .failed(let message):
            if model.dashboardPanels.isEmpty {
                ChartErrorView(message: message)
            } else {
                dashboardGrid
            }
        case .empty:
            if model.dashboardPanels.isEmpty {
                ChartErrorView(message: "No matching metrics in this region.")
            } else {
                dashboardGrid
            }
        case .loaded:
            dashboardGrid
        }
    }

    @ViewBuilder
    private var dashboardGrid: some View {
        Group {
            if let panel = model.focusedDashboardPanel {
                focusedPanel(panel)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(model.dashboardPanels) { panel in
                            panelCard(panel, chartHeight: 188, opensOnClick: true)
                                .onAppear { model.setPanelVisible(panel.id, visible: true) }
                                .onDisappear { model.setPanelVisible(panel.id, visible: false) }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if model.isRefreshingDashboard {
                ProgressView()
                    .controlSize(.small)
                    .padding(8)
            }
        }
        .overlay(alignment: .bottom) {
            if let message = model.refreshMessage {
                Text(message)
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.cuff)
                    .padding(8)
            }
        }
    }

    private func focusedPanel(_ panel: DashboardPanelResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if snapshotLayout {
                Text("All panels")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.accent)
            } else {
                Button("All panels") {
                    model.clearFocusedDashboardPanel()
                }
                .buttonStyle(.plain)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.accent)
            }
            panelCard(panel, chartHeight: 460, opensOnClick: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { model.setPanelVisible(panel.id, visible: true) }
    }

    private func panelCard(_ panel: DashboardPanelResult, chartHeight: CGFloat, opensOnClick: Bool) -> some View {
        let card = VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(panel.title)
                    .font(InstrumentTheme.title)
                    .foregroundStyle(InstrumentTheme.ink)
                Spacer()
                if !panel.statisticTitle.isEmpty {
                    Text(panel.statisticTitle)
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                }
            }
            if let text = panel.bodyText {
                Text(text)
                    .font(InstrumentTheme.body)
                    .foregroundStyle(InstrumentTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: chartHeight, alignment: .topLeading)
            } else if panel.state == .empty || panel.series.isEmpty {
                Text(panel.note ?? "No matching metrics")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.inkMuted)
                    .frame(maxWidth: .infinity, minHeight: chartHeight)
            } else {
                SeriesChartView(series: panel.series, period: model.chartPeriodSeconds, plotHeight: chartHeight) { start, end in
                    guard model.zoom(from: start, to: end) else { return }
                    Task { await model.refreshDashboard() }
                }
                if let note = panel.note {
                    Text(note)
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(InstrumentTheme.slateRaised.opacity(0.65))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())

        return Group {
            if opensOnClick && !snapshotLayout {
                card
                    .onTapGesture {
                        model.focusDashboardPanel(panel.id)
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Open \(panel.title)")
            } else {
                card
            }
        }
    }

    @ViewBuilder
    private var refreshButton: some View {
        if snapshotLayout {
            Text("Refresh")
                .font(InstrumentTheme.body)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(InstrumentTheme.accent)
                .foregroundStyle(InstrumentTheme.slate)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            Button("Refresh") {
                Task { await model.refreshDashboard() }
            }
            .keyboardShortcut("r", modifiers: [.command])
            .buttonStyle(.borderedProminent)
            .tint(InstrumentTheme.accent)
        }
    }

    private func snapshotControl(_ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .foregroundStyle(InstrumentTheme.inkMuted)
            Text(value)
                .foregroundStyle(InstrumentTheme.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(InstrumentTheme.slate)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(InstrumentTheme.hairline, lineWidth: 1))
        }
    }

}
