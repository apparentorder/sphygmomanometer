import SwiftUI
import SphygmomanometerCore

struct ChartPaneView: View {
    @Bindable var model: MetricsViewModel
    var animateChart: Bool = true
    var snapshotLayout: Bool = false
    @State private var chartVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            queryBar
            selectedTray
            chartBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
    }

    private var queryBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                if snapshotLayout {
                    snapshotControl("Statistic", model.statistic.title)
                } else {
                    Picker("Statistic", selection: $model.statistic) {
                        ForEach(Statistic.allCases, id: \.self) { stat in
                            Text(stat.title).tag(stat)
                        }
                    }
                    .frame(width: 140)
                }

                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(alignment: .center, spacing: 12) {
                        if model.isRefreshingChart {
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
                Task { await model.refreshChart() }
            }
            TimeRangePicker(model: model, snapshotLayout: snapshotLayout) {
                Task { await model.refreshChart() }
            }
        }
        .font(InstrumentTheme.body)
        .foregroundStyle(InstrumentTheme.ink)
    }

    private var selectedTray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if model.selectedMetrics.isEmpty {
                    Text("No metrics selected")
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                }
                ForEach(model.selectedMetrics) { metric in
                    HStack(spacing: 6) {
                        Text(metric.name)
                            .font(InstrumentTheme.caption)
                        Text(metric.dimensionSummary)
                            .font(InstrumentTheme.mono)
                            .foregroundStyle(InstrumentTheme.inkMuted)
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                model.removeMetric(metric)
                            }
                            Task { await model.refreshChart() }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(InstrumentTheme.panel)
                    .overlay(Capsule().stroke(InstrumentTheme.accent.opacity(0.4), lineWidth: 1))
                    .clipShape(Capsule())
                    .foregroundStyle(InstrumentTheme.ink)
                }
            }
        }
        .frame(minHeight: 28)
    }

    @ViewBuilder
    private var chartBody: some View {
        switch model.chartState {
        case .idle, .empty:
            if model.selectedMetrics.isEmpty {
                WelcomeView()
            } else {
                ChartErrorView(message: "The selected window has no datapoints.")
            }
        case .loading:
            if model.series.isEmpty {
                LoadingChartView()
            } else {
                chartSurface
            }
        case .failed(let message):
            ChartErrorView(message: message)
        case .loaded:
            chartSurface
                .opacity(chartVisible || !animateChart ? 1 : 0)
                .scaleEffect(chartVisible || !animateChart ? 1 : 0.985)
                .onAppear {
                    guard animateChart else {
                        chartVisible = true
                        return
                    }
                    withAnimation(.easeOut(duration: 0.45)) {
                        chartVisible = true
                    }
                }
        }
    }

    private var chartSurface: some View {
        SeriesChartView(series: model.series)
            .padding(12)
            .background(InstrumentTheme.slateRaised.opacity(0.65))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(InstrumentTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if model.isRefreshingChart {
                    ProgressView()
                        .controlSize(.small)
                        .padding(10)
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

    static func formatY(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 1_000_000_000 { return String(format: "%.2fG", value / 1_000_000_000) }
        if magnitude >= 1_000_000 { return String(format: "%.2fM", value / 1_000_000) }
        if magnitude >= 1_000 { return String(format: "%.1fk", value / 1_000) }
        if magnitude >= 10 { return String(format: "%.1f", value) }
        if magnitude >= 1 { return String(format: "%.2f", value) }
        return String(format: "%.3f", value)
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
                Task { await model.refreshChart() }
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
