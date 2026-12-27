import SwiftUI
import SphygmomanometerCore

struct MetricPickerView: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false
    var searchFocused: FocusState<Bool>.Binding? = nil

    @State private var sort = MetricTableSort.namespace
    @State private var ascending = true
    @State private var sortOrder: [KeyPathComparator<MetricDescriptor>] = []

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
                        .modifier(SearchFocus(binding: searchFocused))
                        .onExitCommand {
                            model.searchText = ""
                        }
                        .help("Search metrics (/)")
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
        return Table(rows, sortOrder: $sortOrder) {
            TableColumn("") { metric in
                toggleCell(metric) {
                    let selected = model.selection(for: metric.id) != nil
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 12))
                        .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.inkMuted)
                }
            }
            .width(MetricColumns.check)

            TableColumn("Namespace", value: \.namespace) { metric in
                metricText(metric, metric.namespace)
            }

            TableColumn("Metric", value: \.name) { metric in
                metricText(metric, metric.name)
            }

            TableColumn("Dimensions", value: \.dimensionLabel) { metric in
                metricText(metric, metric.dimensionLabel, mono: true)
            }

            TableColumn("Stat") { metric in
                statisticControl(metric, selection: model.selection(for: metric.id))
            }
            .width(MetricColumns.statistic)

            TableColumn("Axis") { metric in
                axisControl(metric, selection: model.selection(for: metric.id))
            }
            .width(MetricColumns.axis)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: false))
        .scrollContentBackground(.hidden)
        .background(InstrumentTheme.slateRaised)
        .onChange(of: sortOrder) { _, newValue in
            applySort(newValue)
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private func applySort(_ newValue: [KeyPathComparator<MetricDescriptor>]) {
        guard let first = newValue.first else { return }
        if first.keyPath == \MetricDescriptor.namespace {
            sort = .namespace
        } else if first.keyPath == \MetricDescriptor.name {
            sort = .name
        } else if first.keyPath == \MetricDescriptor.dimensionLabel {
            sort = .dimensions
        }
        ascending = first.order == .forward
        // Table would otherwise reorder the pinned rows with the rest.
        sortOrder = []
    }

    private func metricText(_ metric: MetricDescriptor, _ text: String, mono: Bool = false) -> some View {
        let selected = model.selection(for: metric.id) != nil
        return toggleCell(metric) {
            cell(text, selected: selected, mono: mono)
        }
        .accessibilityLabel(metric.name + (metric.dimensionSummary.isEmpty ? "" : ", \(metric.dimensionSummary)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(metric.dimensionSummary.isEmpty ? "\(metric.namespace) \(metric.name)" : "\(metric.namespace) \(metric.name) \(metric.dimensionSummary)")
    }

    private func toggleCell<Content: View>(_ metric: MetricDescriptor, @ViewBuilder content: () -> Content) -> some View {
        Button {
            model.toggleMetric(metric)
            Task { await model.refreshChart() }
        } label: {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        .frame(minWidth: MetricColumns.statistic, alignment: .leading)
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
        .frame(minWidth: MetricColumns.axis, alignment: .leading)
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

private struct SearchFocus: ViewModifier {
    var binding: FocusState<Bool>.Binding?

    func body(content: Content) -> some View {
        if let binding {
            content.focused(binding)
        } else {
            content
        }
    }
}

private enum MetricColumns {
    static let check: CGFloat = 28
    static let statistic: CGFloat = 132
    static let axis: CGFloat = 40
}
