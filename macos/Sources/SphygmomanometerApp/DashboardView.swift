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
        HStack(spacing: 12) {
            if snapshotLayout {
                snapshotControl("Period", model.period.title)
                snapshotControl("Range", model.timeRange.presetTitle)
            } else {
                Picker("Period", selection: $model.period) {
                    ForEach(Period.allCases, id: \.self) { period in
                        Text(period.title).tag(period)
                    }
                }
                .frame(width: 120)
                .onChange(of: model.period) {
                    Task { await model.refreshDashboard() }
                }

                Picker("Range", selection: rangeBinding) {
                    ForEach(TimeRange.presets, id: \.self) { range in
                        Text(range.presetTitle).tag(range)
                    }
                    Text("Custom").tag(TimeRange.custom(start: model.customStart, end: model.customEnd))
                }
                .frame(width: 120)
            }

            Spacer()
            CostBadge(model: model)
            RefreshIntervalPicker(model: model, snapshotLayout: snapshotLayout)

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
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(model.dashboardPanels) { panel in
                        panelCard(panel)
                            .onAppear { model.setPanelVisible(panel.id, visible: true) }
                            .onDisappear { model.setPanelVisible(panel.id, visible: false) }
                    }
                }
            }
        }
    }

    private func panelCard(_ panel: DashboardPanelResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(panel.title)
                    .font(InstrumentTheme.title)
                    .foregroundStyle(InstrumentTheme.ink)
                Spacer()
                Text(panel.statistic.title)
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.inkMuted)
            }
            if panel.state == .empty || panel.series.isEmpty {
                Text("No matching metrics")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.inkMuted)
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                panelChart(panel.series)
                    .frame(height: 150)
            }
        }
        .padding(12)
        .background(InstrumentTheme.slateRaised.opacity(0.65))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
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

    private var rangeBinding: Binding<TimeRange> {
        Binding(
            get: {
                if case .custom = model.timeRange {
                    return .custom(start: model.customStart, end: model.customEnd)
                }
                return model.timeRange
            },
            set: { newValue in
                if case .custom = newValue {
                    model.applyCustomRange()
                } else {
                    model.timeRange = newValue
                }
                Task { await model.refreshDashboard() }
            }
        )
    }
}
