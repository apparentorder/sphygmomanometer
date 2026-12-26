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
        let rest = MetricTableColumns.sorted(split.rest, by: sort, ascending: ascending)
        return VStack(spacing: 0) {
            header
                .fixedSize(horizontal: false, vertical: true)
            if split.pinned.isEmpty && rest.isEmpty {
                Text("No metrics match.")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(split.pinned) { metric in
                            metricRow(metric)
                        }
                        ForEach(rest) { metric in
                            metricRow(metric)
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
            Color.clear.frame(width: 28)
            headerButton("Namespace", sort: .namespace)
                .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
            headerButton("Metric", sort: .name)
                .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
            headerButton("Dimensions", sort: .dimensions)
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
            Text("Statistic")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .frame(width: 92, alignment: .leading)
            Text("Y axis")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .frame(width: 64, alignment: .leading)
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
                        .frame(width: 28, alignment: .leading)
                    cell(metric.namespace, selected: selected)
                        .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                    cell(metric.name, selected: selected)
                        .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                    cell(metric.dimensionLabel, selected: selected, mono: true)
                        .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            statisticControl(metric, selection: selection)
                .frame(width: 92, alignment: .leading)
            axisControl(metric, selection: selection)
                .frame(width: 64, alignment: .leading)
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
        if let selection {
            if snapshotLayout {
                Text(selection.statistic.title)
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.ink)
            } else {
                Menu(selection.statistic.title) {
                    ForEach(Statistic.allCases, id: \.self) { statistic in
                        Button(statistic.title) {
                            model.setStatistic(statistic, for: metric.id)
                            Task { await model.refreshChart() }
                        }
                    }
                }
                .font(InstrumentTheme.caption)
                .menuStyle(.borderlessButton)
            }
        }
    }

    @ViewBuilder
    private func axisControl(_ metric: MetricDescriptor, selection: MetricSelection?) -> some View {
        if let selection {
            if snapshotLayout {
                Text(selection.axis.title)
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.ink)
            } else {
                Menu(selection.axis.title) {
                    ForEach(YAxisSide.allCases, id: \.self) { axis in
                        Button(axis.title) {
                            model.setAxis(axis, for: metric.id)
                        }
                    }
                }
                .font(InstrumentTheme.caption)
                .menuStyle(.borderlessButton)
            }
        }
    }

    private func cell(_ text: String, selected: Bool, mono: Bool = false) -> some View {
        Text(text)
            .font(mono ? InstrumentTheme.mono : InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.ink)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.trailing, 8)
    }
}
