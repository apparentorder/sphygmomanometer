import SwiftUI
import SphygmomanometerCore

struct MetricPickerView: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false

    @State private var sort = MetricTableSort.namespace
    @State private var ascending = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            searchRow
            table
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(InstrumentTheme.slateRaised.opacity(0.92))
    }

    private var searchRow: some View {
        HStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(InstrumentTheme.inkMuted)
                if snapshotLayout {
                    Text(model.searchText.isEmpty ? "Filter namespace, metric, dimension" : model.searchText)
                        .font(InstrumentTheme.body)
                        .foregroundStyle(model.searchText.isEmpty ? InstrumentTheme.inkMuted : InstrumentTheme.ink)
                } else {
                    TextField("Filter namespace, metric, dimension", text: $model.searchText)
                        .textFieldStyle(.plain)
                        .font(InstrumentTheme.body)
                        .foregroundStyle(InstrumentTheme.ink)
                        .onExitCommand {
                            model.searchText = ""
                        }
                }
            }
            .padding(8)
            .background(InstrumentTheme.slate)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(InstrumentTheme.hairline, lineWidth: 1))

            Text(countLabel)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .frame(minWidth: 72, alignment: .trailing)
        }
    }

    private var countLabel: String {
        let count = model.filteredMetrics.count
        let matches = count == 1 ? "1 metric" : "\(count) metrics"
        let selected = model.selections.count
        guard selected > 0 else { return matches }
        return "\(matches) · \(selected) on panel"
    }

    @ViewBuilder
    private var table: some View {
        switch model.catalogState {
        case .loading where model.metrics.isEmpty:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            Text(message)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.cuff)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .empty:
            Text("No metrics in this region.")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default:
            metricTable
                .overlay(alignment: .top) {
                    if model.catalogState == .loading {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.top, 8)
                    }
                }
        }
    }

    private var metricTable: some View {
        let split = MetricTableRows.pinned(selected: model.selectedMetrics, matches: model.filteredMetrics)
        let rows = split.pinned + MetricTableColumns.sorted(split.rest, by: sort, ascending: ascending)
        return VStack(spacing: 0) {
            if rows.isEmpty {
                header
                    .fixedSize(horizontal: false, vertical: true)
                Text("No metrics match.")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 8)
            } else {
                // Header and rows share the scroll view, so a scrollbar narrows both.
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(rows) { metric in
                                metricRow(metric)
                            }
                        } header: {
                            header
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var header: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: MetricColumns.check)
            headerButton("Namespace", sort: .namespace)
            headerButton("Metric", sort: .name)
            headerButton("Dimensions", sort: .dimensions)
            Text("Stat")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .frame(width: MetricColumns.statistic, alignment: .leading)
            columnDivider
            Text("Axis")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .padding(.leading, MetricColumns.axisInset)
                .frame(width: MetricColumns.axis, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(InstrumentTheme.panel)
    }

    private func headerButton(_ title: String, sort column: MetricTableSort) -> some View {
        Button {
            if sort == column {
                ascending.toggle()
            } else {
                sort = column
                ascending = true
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(sort == column ? InstrumentTheme.ink : InstrumentTheme.inkMuted)
                    .lineLimit(1)
                if sort == column {
                    Image(systemName: ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(InstrumentTheme.inkMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .disabled(snapshotLayout)
    }

    private func metricRow(_ metric: MetricDescriptor) -> some View {
        let selection = model.selection(for: metric.id)
        let selected = selection != nil
        return HStack(spacing: 0) {
            Button {
                model.toggleMetric(metric)
                Task { await model.refreshChart() }
            } label: {
                HStack(spacing: 0) {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 12))
                        .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.inkMuted)
                        .frame(width: MetricColumns.check, alignment: .leading)
                    cell(metric.namespace, selected: selected)
                    cell(metric.name, selected: selected)
                    cell(metric.dimensionLabel, selected: selected, mono: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            statisticControl(metric, selection: selection)
            columnDivider
            axisControl(metric, selection: selection)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(selected ? InstrumentTheme.accent.opacity(0.18) : Color.clear)
        .accessibilityLabel(metric.name + (metric.dimensionSummary.isEmpty ? "" : ", \(metric.dimensionSummary)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(metric.dimensionSummary.isEmpty ? "\(metric.namespace) \(metric.name)" : "\(metric.namespace) \(metric.name) \(metric.dimensionSummary)")
    }

    @ViewBuilder
    private func statisticControl(_ metric: MetricDescriptor, selection: MetricSelection?) -> some View {
        HStack(spacing: 1) {
            if let selection {
                ForEach(Statistic.allCases, id: \.self) { statistic in
                    Button {
                        guard !snapshotLayout else { return }
                        model.setStatistic(statistic, for: metric.id)
                        Task { await model.refreshChart() }
                    } label: {
                        statisticMark(statistic, selected: selection.statistic == statistic)
                    }
                    .buttonStyle(.plain)
                    .disabled(snapshotLayout)
                    .help(statistic.title)
                    .accessibilityLabel(statistic.title)
                    .accessibilityAddTraits(selection.statistic == statistic ? .isSelected : [])
                }
            }
        }
        .frame(width: MetricColumns.statistic, alignment: .leading)
    }

    private func axisControl(_ metric: MetricDescriptor, selection: MetricSelection?) -> some View {
        HStack(spacing: 1) {
            if let selection {
                ForEach(YAxisSide.allCases, id: \.self) { axis in
                    Button {
                        guard !snapshotLayout else { return }
                        model.setAxis(axis, for: metric.id)
                    } label: {
                        Image(systemName: axis.symbolName)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(selection.axis == axis ? InstrumentTheme.slate : InstrumentTheme.inkMuted)
                            .frame(width: 17, height: 16)
                            .background(selection.axis == axis ? InstrumentTheme.accent : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.plain)
                    .disabled(snapshotLayout)
                    .help("\(axis.title) axis")
                    .accessibilityLabel("\(axis.title) axis")
                    .accessibilityAddTraits(selection.axis == axis ? .isSelected : [])
                }
            }
        }
        .padding(.leading, MetricColumns.axisInset)
        .frame(width: MetricColumns.axis, alignment: .leading)
    }

    private var columnDivider: some View {
        Rectangle()
            .fill(InstrumentTheme.hairline)
            .frame(width: 1)
            .padding(.vertical, 2)
    }

    @ViewBuilder
    private func statisticMark(_ statistic: Statistic, selected: Bool) -> some View {
        Group {
            if let symbol = statistic.symbolName {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
            } else {
                Text(statistic.mark)
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
            }
        }
        .foregroundStyle(selected ? InstrumentTheme.slate : InstrumentTheme.inkMuted)
        .frame(width: 17, height: 16)
        .background(selected ? InstrumentTheme.accent : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private func cell(_ text: String, selected: Bool, mono: Bool = false) -> some View {
        Text(text)
            .font(mono ? InstrumentTheme.mono : InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.ink)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.trailing, 8)
            .frame(minWidth: 80, maxWidth: .infinity, alignment: .leading)
    }
}

private enum MetricColumns {
    static let check: CGFloat = 28
    static let statistic: CGFloat = 98
    static let axisInset: CGFloat = 8
    static let axis: CGFloat = 48
}
