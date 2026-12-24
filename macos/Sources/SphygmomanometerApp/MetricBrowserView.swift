import SwiftUI
import SphygmomanometerCore

struct MetricBrowserView: View {
    @Bindable var model: MetricsViewModel
    var plainCatalog: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sphygmomanometer")
                .font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(InstrumentTheme.ink)
                .padding(.horizontal, 14)
                .padding(.top, 12)

            profilePickers
            searchField
            catalog
        }
        .background(InstrumentTheme.slateRaised.opacity(0.92))
    }

    private var profilePickers: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Profile", selection: profileBinding) {
                ForEach(model.profiles) { profile in
                    Text(profile.isSSO ? "\(profile.name) · SSO" : profile.name)
                        .tag(Optional(profile.name))
                }
            }
            Picker("Region", selection: regionBinding) {
                ForEach(model.regions) { region in
                    Text(region.partition == .eusc ? "\(region.id) · eusc" : region.id)
                        .tag(Optional(region.id))
                }
            }
        }
        .pickerStyle(.menu)
        .padding(.horizontal, 14)
        .font(InstrumentTheme.body)
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(InstrumentTheme.inkMuted)
            TextField("Filter namespace, metric, dimension", text: $model.searchText)
                .textFieldStyle(.plain)
                .font(InstrumentTheme.body)
                .foregroundStyle(InstrumentTheme.ink)
        }
        .padding(8)
        .background(InstrumentTheme.slate)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(InstrumentTheme.hairline, lineWidth: 1))
        .padding(.horizontal, 14)
    }

    @ViewBuilder
    private var catalog: some View {
        switch model.catalogState {
        case .loading:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            Text(message)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.cuff)
                .padding(14)
            Spacer()
        case .empty:
            Text("No metrics in this region.")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .padding(14)
            Spacer()
        default:
            if plainCatalog {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.namespaces, id: \.self) { namespace in
                            Text(namespace)
                                .font(InstrumentTheme.caption)
                                .foregroundStyle(InstrumentTheme.tealBright)
                            ForEach(model.metrics(in: namespace)) { metric in
                                metricRow(metric)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                }
            } else {
                List {
                    ForEach(model.namespaces, id: \.self) { namespace in
                        Section(namespace) {
                            ForEach(model.metrics(in: namespace)) { metric in
                                metricRow(metric)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
            }
        }
    }

    private func metricRow(_ metric: MetricDescriptor) -> some View {
        let selected = model.selectedMetricIDs.contains(metric.id)
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                model.toggleMetric(metric)
            }
            Task { await model.refreshChart() }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(selected ? InstrumentTheme.tealBright : InstrumentTheme.inkMuted)
                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.name)
                        .font(InstrumentTheme.body)
                        .foregroundStyle(InstrumentTheme.ink)
                    Text(metric.dimensionSummary)
                        .font(InstrumentTheme.mono)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 4)
            .background(selected ? InstrumentTheme.teal.opacity(0.18) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    private var profileBinding: Binding<String?> {
        Binding(
            get: { model.selectedProfileName },
            set: { name in
                guard let name else { return }
                Task { await model.selectProfile(name) }
            }
        )
    }

    private var regionBinding: Binding<String?> {
        Binding(
            get: { model.selectedRegionId },
            set: { id in
                guard let id else { return }
                Task { await model.selectRegion(id) }
            }
        )
    }
}
