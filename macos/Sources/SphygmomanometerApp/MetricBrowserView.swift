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
            dashboardList
            searchField
            catalog
        }
        .background(InstrumentTheme.slateRaised.opacity(0.92))
    }

    private var profilePickers: some View {
        VStack(alignment: .leading, spacing: 8) {
            if plainCatalog {
                snapshotPicker(label: "Profile", value: model.selectedProfile.map { profileLabel($0) } ?? "—")
                snapshotPicker(label: "Region", value: model.selectedRegionId ?? "—")
            } else {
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
        }
        .pickerStyle(.menu)
        .padding(.horizontal, 14)
        .font(InstrumentTheme.body)
    }

    private func snapshotPicker(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(InstrumentTheme.inkMuted)
            Spacer()
            Text(value)
                .foregroundStyle(InstrumentTheme.ink)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(InstrumentTheme.slate)
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(InstrumentTheme.hairline, lineWidth: 1))
    }

    private func profileLabel(_ profile: AwsProfile) -> String {
        profile.isSSO ? "\(profile.name) · SSO" : profile.name
    }

    private var dashboardList: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Dashboards")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.tealBright)
            dashboardButton(title: "Metrics", selected: model.selectedDashboardID == nil) {
                model.showMetrics()
            }
            dashboardTabs
            switch model.dashboardTab {
            case .builtIn:
                ForEach(DashboardCatalog.all) { dashboard in
                    dashboardButton(title: dashboard.title, selected: model.selectedDashboardID == dashboard.id) {
                        Task { await model.openDashboard(dashboard.id) }
                    }
                }
            case .cloudWatch:
                cloudWatchDashboardRows
            }
        }
        .padding(.horizontal, 14)
    }

    private var dashboardTabs: some View {
        HStack(spacing: 4) {
            ForEach(DashboardTab.allCases, id: \.self) { tab in
                let selected = model.dashboardTab == tab
                Button {
                    Task { await model.selectDashboardTab(tab) }
                } label: {
                    Text(tab.title)
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(selected ? InstrumentTheme.tealBright : InstrumentTheme.inkMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(selected ? InstrumentTheme.teal.opacity(0.18) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(plainCatalog)
            }
        }
    }

    @ViewBuilder
    private var cloudWatchDashboardRows: some View {
        switch model.cloudWatchDashboardState {
        case .loading, .idle:
            Text("Loading dashboards…")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        case .failed(let message):
            Text(message)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.cuff)
                .padding(.horizontal, 8)
        case .empty:
            Text("No CloudWatch dashboards.")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        case .loaded:
            ForEach(model.cloudWatchDashboards) { dashboard in
                let id = CloudWatchDashboardParser.dashboardID(name: dashboard.name)
                dashboardButton(title: dashboard.name, selected: model.selectedDashboardID == id) {
                    Task { await model.openCloudWatchDashboard(dashboard.name) }
                }
            }
        }
    }

    private func dashboardButton(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(InstrumentTheme.body)
                .foregroundStyle(selected ? InstrumentTheme.tealBright : InstrumentTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(selected ? InstrumentTheme.teal.opacity(0.18) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(InstrumentTheme.inkMuted)
            if plainCatalog {
                Text(model.searchText.isEmpty ? "Filter namespace, metric, dimension" : model.searchText)
                    .font(InstrumentTheme.body)
                    .foregroundStyle(model.searchText.isEmpty ? InstrumentTheme.inkMuted : InstrumentTheme.ink)
            } else {
                TextField("Filter namespace, metric, dimension", text: $model.searchText)
                    .textFieldStyle(.plain)
                    .font(InstrumentTheme.body)
                    .foregroundStyle(InstrumentTheme.ink)
            }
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
