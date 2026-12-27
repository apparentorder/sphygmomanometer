import Charts
import SwiftUI
import SphygmomanometerCore

struct SeriesChartView: View {
    let series: [MetricSeries]
    var period: Int
    var plotHeight: CGFloat? = nil
    var showsLegend: Bool = true
    var highlightedSeriesID: String? = nil
    var onZoom: ((Date, Date) -> Void)? = nil
    @State private var hoveredSeriesID: String?

    private var activeHighlight: String? {
        hoveredSeriesID ?? highlightedSeriesID
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ChartLines(series: series, period: period, highlightedID: activeHighlight)
                .equatable()
                .chartOverlay { proxy in
                    ChartHoverLayer(series: series, proxy: proxy, onZoom: onZoom)
                }
                .frame(height: plotHeight)
            if showsLegend, !series.isEmpty {
                SeriesLegendView(series: series, highlightedID: activeHighlight) { id in
                    hoveredSeriesID = id
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: plotHeight == nil ? .infinity : nil,
            alignment: .top
        )
    }

    /// Points are stored oldest first, so the nearest sample is a binary search.
    nonisolated static func nearestPoint(in series: MetricSeries, to date: Date) -> Datapoint? {
        let points = series.datapoints
        guard let first = points.first, let last = points.last else { return nil }
        if date <= first.timestamp { return first }
        if date >= last.timestamp { return last }
        var low = 0
        var high = points.count - 1
        while low + 1 < high {
            let mid = (low + high) / 2
            if points[mid].timestamp <= date { low = mid } else { high = mid }
        }
        let before = points[low]
        let after = points[high]
        let beforeGap = abs(before.timestamp.timeIntervalSince(date))
        let afterGap = abs(after.timestamp.timeIntervalSince(date))
        return beforeGap <= afterGap ? before : after
    }

    /// Timestamp of the highlighted datapoint closest to the cursor, across every series.
    nonisolated static func highlightedTimestamp(in series: [MetricSeries], near date: Date) -> Date? {
        series.compactMap { nearestPoint(in: $0, to: date) }
            .min(by: {
                abs($0.timestamp.timeIntervalSince(date)) < abs($1.timestamp.timeIntervalSince(date))
            })?
            .timestamp
    }

    nonisolated static func sharedUnit(in series: [MetricSeries]) -> String? {
        let units = Set(series.map(\.unit))
        guard units.count == 1 else { return nil }
        return units.first ?? nil
    }

    nonisolated static func byteScale(in series: [MetricSeries], unit: String?) -> Double {
        guard unit == "Bytes" || unit == "Bytes/Second" else { return 1 }
        return MetricValueFormat.byteScale(for: series.flatMap { item in
            item.datapoints.map(\.value)
                + (item.bandMinimum ?? []).map(\.value)
                + (item.bandMaximum ?? []).map(\.value)
        })
    }

    nonisolated static func lineOpacity(seriesID: String, highlightedID: String?) -> Double {
        guard let highlightedID else { return 1 }
        return seriesID == highlightedID ? 1 : 0.2
    }

    nonisolated static func lineWidth(seriesID: String, highlightedID: String?) -> CGFloat {
        guard let highlightedID else { return 2 }
        return seriesID == highlightedID ? 2.5 : 1.5
    }

    /// Highest value first, so the tooltip's capped list starts with the top series.
    nonisolated static func hoverRows(in series: [MetricSeries], at date: Date) -> [HoverRow] {
        series.enumerated().compactMap { index, item in
            guard let point = nearestPoint(in: item, to: date) else { return nil }
            return HoverRow(id: item.id, label: item.label, value: point.value, colorIndex: index, unit: item.unit)
        }
        .sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.colorIndex < rhs.colorIndex
        }
    }

}

private extension View {
    @ViewBuilder
    func chartYDomain(_ domain: ClosedRange<Double>?) -> some View {
        if let domain {
            chartYScale(domain: domain)
        } else {
            self
        }
    }
}

private struct EnvelopePoint: Identifiable {
    var timestamp: Date
    var minimum: Double
    var maximum: Double
    var id: Date { timestamp }
}

/// Line marks stay in their own view so pointer movement does not rebuild them.
private struct ChartLines: View, Equatable {
    let series: [MetricSeries]
    let period: Int
    var highlightedID: String? = nil

    var body: some View {
        let scale = ChartAxisScale.make(series: series)
        let leftSeries = series.filter { $0.axis == .left }
        let rightSeries = series.filter { $0.axis == .right }
        let leftUnit = SeriesChartView.sharedUnit(in: leftSeries.isEmpty ? series : leftSeries)
        let rightUnit = SeriesChartView.sharedUnit(in: rightSeries)
        let leftBytes = SeriesChartView.byteScale(in: leftSeries.isEmpty ? series : leftSeries, unit: leftUnit)
        let rightBytes = SeriesChartView.byteScale(in: rightSeries, unit: rightUnit)
        Chart {
            ForEach(orderedSeries, id: \.element.id) { index, item in
                seriesMarks(item, index: index, scale: scale)
            }
        }
        .chartLegend(.hidden)
        .chartYDomain(scale.dual ? scale.left : nil)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(InstrumentTheme.hairline)
                AxisValueLabel()
                    .foregroundStyle(InstrumentTheme.inkMuted)
            }
        }
        .chartYAxis {
            if !scale.rightOnly {
                AxisMarks(position: .leading) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(InstrumentTheme.hairline)
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(MetricValueFormat.string(number, unit: leftUnit, byteScale: leftBytes))
                                .font(InstrumentTheme.mono)
                                .foregroundStyle(InstrumentTheme.inkMuted)
                        }
                    }
                }
            }
            if scale.dual {
                AxisMarks(position: .trailing, values: scale.rightTicks().map { scale.plot($0, axis: .right) }) { value in
                    AxisValueLabel {
                        if let plotted = value.as(Double.self) {
                            Text(MetricValueFormat.string(scale.rightValue(plotted: plotted), unit: rightUnit, byteScale: rightBytes))
                                .font(InstrumentTheme.mono)
                                .foregroundStyle(InstrumentTheme.inkMuted)
                        }
                    }
                }
            } else if scale.rightOnly {
                AxisMarks(position: .trailing) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(InstrumentTheme.hairline)
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(MetricValueFormat.string(number, unit: rightUnit, byteScale: rightBytes))
                                .font(InstrumentTheme.mono)
                                .foregroundStyle(InstrumentTheme.inkMuted)
                        }
                    }
                }
            }
        }
    }

    @ChartContentBuilder
    private func seriesMarks(_ item: MetricSeries, index: Int, scale: ChartAxisScale) -> some ChartContent {
        let segments = ChartGaps.segments(item.datapoints, period: period)
        let color = InstrumentTheme.seriesColor(index)
            .opacity(SeriesChartView.lineOpacity(seriesID: item.id, highlightedID: highlightedID))
        let width = SeriesChartView.lineWidth(seriesID: item.id, highlightedID: highlightedID)
        envelopeMarks(item, segments: segments, scale: scale, color: color)
        lineMarks(item, segments: segments, scale: scale, color: color, width: width)
    }

    @ChartContentBuilder
    private func envelopeMarks(
        _ item: MetricSeries,
        segments: [[Datapoint]],
        scale: ChartAxisScale,
        color: Color
    ) -> some ChartContent {
        if item.bandMinimum != nil, item.bandMaximum != nil {
            ForEach(Array(segments.enumerated()), id: \.offset) { segmentIndex, points in
                ForEach(envelopeBands(item, in: points)) { point in
                    AreaMark(
                        x: .value("Time", point.timestamp),
                        yStart: .value("Minimum", scale.plot(point.minimum, axis: item.axis)),
                        yEnd: .value("Maximum", scale.plot(point.maximum, axis: item.axis)),
                        series: .value("Series", "\(item.id)#band#\(segmentIndex)")
                    )
                    .foregroundStyle(color.opacity(0.18))
                }
            }
        }
    }

    @ChartContentBuilder
    private func lineMarks(
        _ item: MetricSeries,
        segments: [[Datapoint]],
        scale: ChartAxisScale,
        color: Color,
        width: CGFloat
    ) -> some ChartContent {
        ForEach(Array(segments.enumerated()), id: \.offset) { segmentIndex, points in
            if points.count == 1, let point = points.first {
                PointMark(
                    x: .value("Time", point.timestamp),
                    y: .value("Value", scale.plot(point.value, axis: item.axis))
                )
                .foregroundStyle(color)
                .symbolSize(highlightedID == item.id ? 42 : 28)
            } else {
                ForEach(points) { point in
                    LineMark(
                        x: .value("Time", point.timestamp),
                        y: .value("Value", scale.plot(point.value, axis: item.axis)),
                        series: .value("Series", "\(item.id)#\(segmentIndex)")
                    )
                    .foregroundStyle(color)
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: width))
                }
            }
        }
    }

    private func envelopeBands(_ item: MetricSeries, in points: [Datapoint]) -> [EnvelopePoint] {
        let mins = Dictionary((item.bandMinimum ?? []).map { ($0.timestamp, $0.value) }, uniquingKeysWith: { first, _ in first })
        let maxes = Dictionary((item.bandMaximum ?? []).map { ($0.timestamp, $0.value) }, uniquingKeysWith: { first, _ in first })
        return points.compactMap { point in
            guard let low = mins[point.timestamp], let high = maxes[point.timestamp] else { return nil }
            return EnvelopePoint(timestamp: point.timestamp, minimum: low, maximum: high)
        }
    }

    /// Draw the hovered series last so it stays on top of the dimmed traces.
    private var orderedSeries: [(offset: Int, element: MetricSeries)] {
        let items = Array(series.enumerated())
        guard let highlightedID else { return items }
        return items.sorted { lhs, rhs in
            let leftHot = lhs.element.id == highlightedID
            let rightHot = rhs.element.id == highlightedID
            if leftHot != rightHot { return !leftHot }
            return lhs.offset < rhs.offset
        }
    }
}

/// Cursor, highlighted points, and the detail card. Hover state stays here.
private struct ChartHoverLayer: View {
    let series: [MetricSeries]
    let proxy: ChartProxy
    var onZoom: ((Date, Date) -> Void)?
    @State private var hoverLocation: CGPoint?
    @State private var dragStart: CGPoint?
    @State private var dragCurrent: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            switch phase {
                            case .active(let location):
                                hoverLocation = location
                            case .ended:
                                hoverLocation = nil
                            }
                        }
                    }
                    .modifier(ChartZoomDrag(enabled: onZoom != nil, start: $dragStart, current: $dragCurrent) {
                        finishZoom(geometry: geometry)
                    })
                if let dragStart, let dragCurrent, let plotFrame = proxy.plotFrame {
                    zoomBand(from: dragStart, to: dragCurrent, plot: geometry[plotFrame])
                } else if let hoverLocation,
                   let hoverDate = dateAtHover(hoverLocation, geometry: geometry),
                   let pointDate = SeriesChartView.highlightedTimestamp(in: series, near: hoverDate) {
                    hoverMarks(at: pointDate, geometry: geometry)
                    hoverTooltip(at: pointDate)
                        .offset(tooltipOffset(hoverLocation, in: geometry.size))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func zoomBand(from start: CGPoint, to current: CGPoint, plot: CGRect) -> some View {
        let left = min(max(min(start.x, current.x), plot.minX), plot.maxX)
        let right = min(max(max(start.x, current.x), plot.minX), plot.maxX)
        return Rectangle()
            .fill(InstrumentTheme.accent.opacity(0.16))
            .overlay(Rectangle().stroke(InstrumentTheme.accent.opacity(0.7), lineWidth: 1))
            .frame(width: max(right - left, 1), height: plot.height)
            .position(x: (left + right) / 2, y: plot.midY)
            .allowsHitTesting(false)
    }

    private func finishZoom(geometry: GeometryProxy) {
        defer {
            dragStart = nil
            dragCurrent = nil
        }
        guard let onZoom, let start = dragStart, let current = dragCurrent else { return }
        guard abs(current.x - start.x) >= 8 else { return }
        guard let startDate = dateAtHover(start, geometry: geometry),
              let endDate = dateAtHover(current, geometry: geometry) else { return }
        onZoom(startDate, endDate)
    }

    @ViewBuilder
    private func hoverMarks(at date: Date, geometry: GeometryProxy) -> some View {
        if let plotFrame = proxy.plotFrame, let x = proxy.position(forX: date) {
            let plot = geometry[plotFrame]
            Path { path in
                path.move(to: CGPoint(x: plot.minX + x, y: plot.minY))
                path.addLine(to: CGPoint(x: plot.minX + x, y: plot.maxY))
            }
            .stroke(InstrumentTheme.accent.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .allowsHitTesting(false)
            ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                if let point = SeriesChartView.nearestPoint(in: item, to: date),
                   let px = proxy.position(forX: point.timestamp),
                   let py = proxy.position(forY: ChartAxisScale.make(series: series).plot(point.value, axis: item.axis)) {
                    Circle()
                        .fill(InstrumentTheme.seriesColor(index))
                        .frame(width: 7, height: 7)
                        .position(x: plot.minX + px, y: plot.minY + py)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func hoverTooltip(at date: Date) -> some View {
        let rows = hoverRows(at: date)
        let unit = SeriesChartView.sharedUnit(in: series)
        let byteScale = SeriesChartView.byteScale(in: series, unit: unit)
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
                            Text(MetricValueFormat.string(row.value, unit: row.unit ?? unit, byteScale: byteScale))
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

    private func tooltipOffset(_ location: CGPoint, in size: CGSize) -> CGSize {
        let width: CGFloat = 260
        let height: CGFloat = 48 + min(CGFloat(series.count) * 16, 112)
        var x = location.x + 12
        var y = location.y + 12
        if x + width > size.width { x = location.x - width - 12 }
        if y + height > size.height { y = max(4, size.height - height - 4) }
        x = min(max(4, x), max(4, size.width - width - 4))
        y = min(max(4, y), max(4, size.height - 24))
        return CGSize(width: x, height: y)
    }

    private func dateAtHover(_ location: CGPoint, geometry: GeometryProxy) -> Date? {
        guard let plotFrame = proxy.plotFrame else { return nil }
        let plot = geometry[plotFrame]
        let x = min(max(location.x, plot.minX), plot.maxX)
        return proxy.value(atX: x - plot.minX)
    }

    private func hoverRows(at date: Date) -> [HoverRow] {
        SeriesChartView.hoverRows(in: series, at: date)
    }
}

/// Horizontal drag selects a time span. A short click stays a click.
private struct ChartZoomDrag: ViewModifier {
    var enabled: Bool
    @Binding var start: CGPoint?
    @Binding var current: CGPoint?
    var onEnded: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content.highPriorityGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if start == nil { start = value.startLocation }
                        current = value.location
                    }
                    .onEnded { _ in
                        onEnded()
                    }
            )
        } else {
            content
        }
    }
}

struct HoverRow: Identifiable, Equatable {
    var id: String
    var label: String
    var value: Double
    var colorIndex: Int
    var unit: String?
}

struct SeriesLegendView: View {
    let series: [MetricSeries]
    var highlightedID: String? = nil
    var onHover: ((String?) -> Void)? = nil
    private let maxHeight: CGFloat = 52

    var body: some View {
        ScrollView(.vertical, showsIndicators: series.count > 6) {
            LegendWrap(spacing: 8, lineSpacing: 4) {
                ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
                    let emphasized = highlightedID == nil || highlightedID == item.id
                    HStack(spacing: 5) {
                        Circle()
                            .fill(InstrumentTheme.seriesColor(index).opacity(emphasized ? 1 : 0.35))
                            .frame(width: 7, height: 7)
                        Text(item.axis == .right ? "\(item.label) · Right" : item.label)
                            .font(InstrumentTheme.caption)
                            .foregroundStyle(labelColor(for: item.id))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: 180, alignment: .leading)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        guard let onHover else { return }
                        if hovering {
                            onHover(item.id)
                        } else if highlightedID == item.id {
                            onHover(nil)
                        }
                    }
                }
            }
        }
        .frame(maxHeight: maxHeight, alignment: .top)
    }

    private func labelColor(for id: String) -> Color {
        guard let highlightedID else { return InstrumentTheme.inkMuted }
        return highlightedID == id ? InstrumentTheme.ink : InstrumentTheme.inkMuted.opacity(0.4)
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
