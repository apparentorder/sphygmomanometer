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
            chartBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(16)
    }

    private var queryBar: some View {
        QueryBar(
            model: model,
            snapshotLayout: snapshotLayout,
            isRefreshing: model.isRefreshingChart,
            onChange: { Task { await model.refreshChart() } },
            onRefresh: { Task { await model.refreshChart() } }
        )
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
        SeriesChartView(series: model.series, period: model.chartPeriodSeconds) { start, end in
            guard model.zoom(from: start, to: end) else { return }
            Task { await model.refreshChart() }
        }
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
                VStack(spacing: 4) {
                    if model.series.contains(where: { $0.statusCode == "PartialData" }) {
                        Text("CloudWatch returned partial data for this window.")
                            .font(InstrumentTheme.caption)
                            .foregroundStyle(InstrumentTheme.cuff)
                    }
                    if let message = model.refreshMessage {
                        Text(message)
                            .font(InstrumentTheme.caption)
                            .foregroundStyle(InstrumentTheme.cuff)
                    }
                }
                .padding(8)
            }
    }

    static func formatY(_ value: Double, unit: String? = nil, byteScale: Double = 1) -> String {
        MetricValueFormat.string(value, unit: unit, byteScale: byteScale)
    }

}
