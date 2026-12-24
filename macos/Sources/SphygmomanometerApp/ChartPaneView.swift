import Charts
import SwiftUI
import SphygmomanometerCore

struct ChartPaneView: View {
    @Bindable var model: MetricsViewModel
    var animateChart: Bool = true
    var snapshotLayout: Bool = false
    @State private var hoverDate: Date?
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
        HStack(spacing: 12) {
            if snapshotLayout {
                snapshotControl("Statistic", model.statistic.title)
                snapshotControl("Period", model.period.title)
                snapshotControl("Range", model.timeRange.presetTitle)
            } else {
            Picker("Statistic", selection: $model.statistic) {
                ForEach(Statistic.allCases, id: \.self) { stat in
                    Text(stat.title).tag(stat)
                }
            }
            .frame(width: 140)

            Picker("Period", selection: $model.period) {
                ForEach(Period.allCases, id: \.self) { period in
                    Text(period.title).tag(period)
                }
            }
            .frame(width: 120)

            Picker("Range", selection: rangeBinding) {
                ForEach(TimeRange.presets, id: \.self) { range in
                    Text(range.presetTitle).tag(range)
                }
                Text("Custom").tag(TimeRange.custom(start: model.customStart, end: model.customEnd))
            }
            .frame(width: 120)
            }

            if case .custom = model.timeRange {
                DatePicker("Start", selection: $model.customStart, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                DatePicker("End", selection: $model.customEnd, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                Button("Apply") {
                    model.applyCustomRange()
                    Task { await model.refreshChart() }
                }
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
                Task { await model.refreshChart() }
            }
            .keyboardShortcut("r", modifiers: [.command])
            .buttonStyle(.borderedProminent)
            .tint(InstrumentTheme.teal)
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
                    .overlay(Capsule().stroke(InstrumentTheme.teal.opacity(0.4), lineWidth: 1))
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
            LoadingChartView()
        case .failed(let message):
            ChartErrorView(message: message)
        case .loaded:
            metricChart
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
                .onChange(of: model.chartEpoch) {
                    guard animateChart else { return }
                    chartVisible = false
                    withAnimation(.easeOut(duration: 0.45)) {
                        chartVisible = true
                    }
                }
        }
    }

    private var metricChart: some View {
        Chart {
            ForEach(Array(model.series.enumerated()), id: \.element.id) { index, series in
                ForEach(series.datapoints) { point in
                    LineMark(
                        x: .value("Time", point.timestamp),
                        y: .value("Value", point.value)
                    )
                    .foregroundStyle(by: .value("Series", series.label))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .foregroundStyle(InstrumentTheme.trace[index % InstrumentTheme.trace.count])
            }

            if let hoverDate {
                RuleMark(x: .value("Hover", hoverDate))
                    .foregroundStyle(InstrumentTheme.ink.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .leading) {
                        hoverTooltip(at: hoverDate)
                    }
            }
        }
        .chartForegroundStyleScale(range: InstrumentTheme.trace)
        .chartLegend(position: .bottom, alignment: .leading)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(InstrumentTheme.hairline)
                AxisValueLabel()
                    .foregroundStyle(InstrumentTheme.inkMuted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(InstrumentTheme.hairline)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(Self.formatY(number))
                            .font(InstrumentTheme.mono)
                            .foregroundStyle(InstrumentTheme.inkMuted)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            hoverDate = dateAtHover(location, proxy: proxy, geometry: geometry)
                        case .ended:
                            hoverDate = nil
                        }
                    }
            }
        }
        .padding(12)
        .background(InstrumentTheme.slateRaised.opacity(0.65))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func hoverTooltip(at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(date.formatted(date: .omitted, time: .standard))
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.ink)
            ForEach(model.series) { series in
                if let value = nearestValue(in: series, to: date) {
                    Text("\(series.label): \(Self.formatY(value))")
                        .font(InstrumentTheme.mono)
                        .foregroundStyle(InstrumentTheme.tealBright)
                }
            }
        }
        .padding(8)
        .background(InstrumentTheme.slate.opacity(0.92))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(InstrumentTheme.hairline, lineWidth: 1))
    }

    private func dateAtHover(_ location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Date? {
        guard let plotFrame = proxy.plotFrame else { return nil }
        let origin = geometry[plotFrame].origin
        let x = location.x - origin.x
        return proxy.value(atX: x)
    }

    private func nearestValue(in series: MetricSeries, to date: Date) -> Double? {
        series.datapoints.min(by: {
            abs($0.timestamp.timeIntervalSince(date)) < abs($1.timestamp.timeIntervalSince(date))
        })?.value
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
                Task { await model.refreshChart() }
            }
        )
    }
}
