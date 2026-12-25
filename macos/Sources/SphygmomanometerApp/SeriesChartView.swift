import Charts
import SwiftUI
import SphygmomanometerCore

struct SeriesChartView: View {
    let series: [MetricSeries]
    var plotHeight: CGFloat? = nil
    var showsLegend: Bool = true
    @State private var hoverDate: Date?
    @State private var hoverLocation: CGPoint = .zero

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            chart
            if showsLegend, !series.isEmpty {
                SeriesLegendView(series: series)
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: plotHeight == nil ? .infinity : nil,
            alignment: .top
        )
    }

    private var chart: some View {
        Chart {
            ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                ForEach(item.datapoints) { point in
                    LineMark(
                        x: .value("Time", point.timestamp),
                        y: .value("Value", point.value),
                        series: .value("Series", item.id)
                    )
                    .foregroundStyle(InstrumentTheme.seriesColor(index))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }

            if let hoverDate, let pointDate = highlightedTimestamp(near: hoverDate) {
                RuleMark(x: .value("Hover", pointDate))
                    .foregroundStyle(InstrumentTheme.accent.opacity(0.85))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                    if let point = nearestPoint(in: item, to: pointDate) {
                        PointMark(
                            x: .value("Time", point.timestamp),
                            y: .value("Value", point.value)
                        )
                        .foregroundStyle(InstrumentTheme.seriesColor(index))
                        .symbolSize(36)
                    }
                }
            }
        }
        .chartLegend(.hidden)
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
                        Text(ChartPaneView.formatY(number))
                            .font(InstrumentTheme.mono)
                            .foregroundStyle(InstrumentTheme.inkMuted)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onContinuousHover { phase in
                            switch phase {
                            case .active(let location):
                                hoverLocation = location
                                hoverDate = dateAtHover(location, proxy: proxy, geometry: geometry)
                            case .ended:
                                hoverDate = nil
                            }
                        }
                    if let hoverDate, let pointDate = highlightedTimestamp(near: hoverDate) {
                        hoverTooltip(at: pointDate)
                            .offset(tooltipOffset(in: geometry.size))
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .frame(height: plotHeight)
    }

    private func hoverTooltip(at date: Date) -> some View {
        let rows = hoverRows(at: date)
        return VStack(alignment: .leading, spacing: 4) {
            Text(date.formatted(date: .abbreviated, time: .standard))
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.ink)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(rows) { row in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(InstrumentTheme.seriesColor(row.colorIndex))
                                .frame(width: 7, height: 7)
                            Text(row.label)
                                .font(InstrumentTheme.caption)
                                .foregroundStyle(InstrumentTheme.inkMuted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text(ChartPaneView.formatY(row.value))
                                .font(InstrumentTheme.mono)
                                .foregroundStyle(InstrumentTheme.ink)
                        }
                    }
                }
            }
            .frame(maxHeight: min(CGFloat(rows.count) * 16, 112))
        }
        .padding(8)
        .frame(width: 260, alignment: .leading)
        .background(InstrumentTheme.slate.opacity(0.94))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func tooltipOffset(in size: CGSize) -> CGSize {
        let width: CGFloat = 260
        let height: CGFloat = 48 + min(CGFloat(series.count) * 16, 112)
        var x = hoverLocation.x + 12
        var y = hoverLocation.y + 12
        if x + width > size.width { x = hoverLocation.x - width - 12 }
        if y + height > size.height { y = max(4, size.height - height - 4) }
        x = min(max(4, x), max(4, size.width - width - 4))
        y = min(max(4, y), max(4, size.height - 24))
        return CGSize(width: x, height: y)
    }

    private func dateAtHover(_ location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Date? {
        guard let plotFrame = proxy.plotFrame else { return nil }
        let origin = geometry[plotFrame].origin
        let x = location.x - origin.x
        return proxy.value(atX: x)
    }

    private func hoverRows(at date: Date) -> [HoverRow] {
        series.enumerated().compactMap { index, item in
            guard let point = nearestPoint(in: item, to: date) else { return nil }
            return HoverRow(id: item.id, label: item.label, value: point.value, colorIndex: index)
        }
    }

    nonisolated static func nearestPoint(in series: MetricSeries, to date: Date) -> Datapoint? {
        series.datapoints.min(by: {
            abs($0.timestamp.timeIntervalSince(date)) < abs($1.timestamp.timeIntervalSince(date))
        })
    }

    /// Timestamp of the highlighted datapoint closest to the cursor, across every series.
    nonisolated static func highlightedTimestamp(in series: [MetricSeries], near date: Date) -> Date? {
        series.compactMap { nearestPoint(in: $0, to: date) }
            .min(by: {
                abs($0.timestamp.timeIntervalSince(date)) < abs($1.timestamp.timeIntervalSince(date))
            })?
            .timestamp
    }

    private func highlightedTimestamp(near date: Date) -> Date? {
        Self.highlightedTimestamp(in: series, near: date)
    }

    private func nearestPoint(in series: MetricSeries, to date: Date) -> Datapoint? {
        Self.nearestPoint(in: series, to: date)
    }
}

private struct HoverRow: Identifiable {
    var id: String
    var label: String
    var value: Double
    var colorIndex: Int
}

struct SeriesLegendView: View {
    let series: [MetricSeries]
    private let maxHeight: CGFloat = 52

    var body: some View {
        ScrollView(.vertical, showsIndicators: series.count > 6) {
            LegendWrap(spacing: 8, lineSpacing: 4) {
                ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(InstrumentTheme.seriesColor(index))
                            .frame(width: 7, height: 7)
                        Text(item.label)
                            .font(InstrumentTheme.caption)
                            .foregroundStyle(InstrumentTheme.inkMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: 180, alignment: .leading)
                }
            }
        }
        .frame(maxHeight: maxHeight, alignment: .top)
    }
}

/// Wraps legend chips so a long series list stays inside a capped height.
private struct LegendWrap: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 0
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                y += rowHeight + lineSpacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: maxWidth > 0 ? maxWidth : width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += rowHeight + lineSpacing
                x = bounds.minX
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
