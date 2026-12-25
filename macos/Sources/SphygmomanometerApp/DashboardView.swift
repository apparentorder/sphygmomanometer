import Charts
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
            LoadingChartView()
        case .failed(let message):
            ChartErrorView(message: message)
        case .empty:
            ChartErrorView(message: "No matching metrics in this region.")
        case .loaded:
            if let panel = model.focusedDashboardPanel {
                focusedPanel(panel)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(model.dashboardPanels) { panel in
                            panelCard(panel, chartHeight: 150, opensOnClick: true)
                                .onAppear { model.setPanelVisible(panel.id, visible: true) }
                                .onDisappear { model.setPanelVisible(panel.id, visible: false) }
                        }
                    }
                }
            }
        }
    }

    private func focusedPanel(_ panel: DashboardPanelResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if snapshotLayout {
                Text("All panels")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.tealBright)
            } else {
                Button("All panels") {
                    model.clearFocusedDashboardPanel()
                }
                .buttonStyle(.plain)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.tealBright)
            }
            panelCard(panel, chartHeight: 420, opensOnClick: false)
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
                panelChart(panel.series)
                    .frame(height: chartHeight)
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
                Button {
                    model.focusDashboardPanel(panel.id)
                } label: {
                    card
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(panel.title)")
            } else {
                card
            }
        }
    }

    private func panelChart(_ series: [MetricSeries]) -> some View {
        Chart {
            ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                ForEach(item.datapoints) { point in
                    LineMark(
                        x: .value("Time", point.timestamp),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(by: .value("Series", item.label))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .foregroundStyle(InstrumentTheme.trace[index % InstrumentTheme.trace.count])
            }
        }
        .chartForegroundStyleScale(range: InstrumentTheme.trace)
        .chartLegend(position: .bottom, alignment: .leading)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(InstrumentTheme.hairline)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(ChartPaneView.formatY(number))
                            .font(InstrumentTheme.mono)
                            .foregroundStyle(InstrumentTheme.inkMuted)
                    }
                }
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
                .background(InstrumentTheme.teal)
                .foregroundStyle(InstrumentTheme.slate)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            Button("Refresh") {
                Task { await model.refreshDashboard() }
            }
            .keyboardShortcut("r", modifiers: [.command])
            .buttonStyle(.borderedProminent)
            .tint(InstrumentTheme.teal)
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
