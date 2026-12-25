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
        return count == 1 ? "1 metric" : "\(count) metrics"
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
        let rows = sortedRows
        let dimensionKeys = MetricTableColumns.dimensionKeys(for: rows)
        return VStack(spacing: 0) {
            header(dimensionKeys: dimensionKeys)
                .fixedSize(horizontal: false, vertical: true)
            if rows.isEmpty {
                Text("No metrics match.")
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.inkMuted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { metric in
                            metricRow(metric, dimensionKeys: dimensionKeys)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func header(dimensionKeys: [String]?) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 28)
            headerButton("Namespace", sort: .namespace)
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
            headerButton("Metric", sort: .name)
                .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
            if let dimensionKeys {
                ForEach(dimensionKeys, id: \.self) { key in
                    headerButton(key, sort: .dimension(key))
                        .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                }
            } else {
                headerButton("Dimensions", sort: .dimensions)
                    .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
            }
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

    private func metricRow(_ metric: MetricDescriptor, dimensionKeys: [String]?) -> some View {
        let selected = model.selectedMetricIDs.contains(metric.id)
        return Button {
            model.toggleMetric(metric)
            Task { await model.refreshChart() }
        } label: {
            HStack(spacing: 0) {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.inkMuted)
                    .frame(width: 28, alignment: .leading)
                cell(metric.namespace, selected: selected)
                    .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
                cell(metric.name, selected: selected)
                    .frame(minWidth: 140, maxWidth: .infinity, alignment: .leading)
                if let dimensionKeys {
                    ForEach(dimensionKeys, id: \.self) { key in
                        cell(metric.dimensionValue(named: key), selected: selected, mono: true)
                            .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    cell(metric.dimensionSummary.isEmpty ? "—" : metric.dimensionSummary, selected: selected, mono: true)
                        .frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(selected ? InstrumentTheme.accent.opacity(0.18) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(metric.name + (metric.dimensionSummary.isEmpty ? "" : ", \(metric.dimensionSummary)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(metric.dimensionSummary.isEmpty ? "\(metric.namespace) \(metric.name)" : "\(metric.namespace) \(metric.name) \(metric.dimensionSummary)")
    }

    private func cell(_ text: String, selected: Bool, mono: Bool = false) -> some View {
        Text(text)
            .font(mono ? InstrumentTheme.mono : InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.ink)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.trailing, 8)
    }

    private var sortedRows: [MetricDescriptor] {
        model.filteredMetrics.sorted { lhs, rhs in
            let order = compare(lhs, rhs)
            if order == .orderedSame {
                return lhs.id < rhs.id
            }
            return ascending ? order == .orderedAscending : order == .orderedDescending
        }
    }

    private func compare(_ lhs: MetricDescriptor, _ rhs: MetricDescriptor) -> ComparisonResult {
        let keys = MetricTableColumns.dimensionKeys(for: model.filteredMetrics)
        switch sort {
        case .namespace:
            return lhs.namespace.localizedStandardCompare(rhs.namespace)
        case .name:
            return lhs.name.localizedStandardCompare(rhs.name)
        case .dimensions where keys == nil:
            return lhs.dimensionSummary.localizedStandardCompare(rhs.dimensionSummary)
        case .dimension(let key) where keys?.contains(key) == true:
            return lhs.dimensionValue(named: key).localizedStandardCompare(rhs.dimensionValue(named: key))
        case .dimensions, .dimension:
            return lhs.namespace.localizedStandardCompare(rhs.namespace)
        }
    }
}

private enum MetricTableSort: Equatable {
    case namespace
    case name
    case dimensions
    case dimension(String)
}
