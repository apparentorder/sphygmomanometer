import SwiftUI
import SphygmomanometerCore

struct MetricBrowserView: View {
    @Bindable var model: MetricsViewModel
    var plainCatalog: Bool = false
    @State private var expandedNamespaces: Set<String> = []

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
            buildStamp
        }
        .background(InstrumentTheme.slateRaised.opacity(0.92))
    }

    private var buildStamp: some View {
        Text(BuildStamp.label)
            .font(.system(size: 10, weight: .regular, design: .monospaced))
            .foregroundStyle(InstrumentTheme.inkMuted.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.top, 2)
            .padding(.bottom, 10)
            .help("Sphygmomanometer \(BuildStamp.version) \(BuildStamp.commit), built \(BuildStamp.builtAt)")
            .accessibilityLabel("Version \(BuildStamp.version), commit \(BuildStamp.commit), built \(BuildStamp.builtAt)")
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
                .foregroundStyle(InstrumentTheme.inkMuted)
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
                        .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.inkMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(selected ? InstrumentTheme.accent.opacity(0.18) : Color.clear)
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
                .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(selected ? InstrumentTheme.accent.opacity(0.18) : Color.clear)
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
                    .onExitCommand {
                        model.searchText = ""
                    }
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
        case .loading where !model.metrics.isEmpty:
            catalogList
                .overlay(alignment: .top) {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.top, 8)
                }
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
            catalogList
        }
    }

    private var catalogList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(model.namespaces, id: \.self) { namespace in
                    namespaceBlock(namespace)
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
    }

    private var filterActive: Bool {
        !model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func namespaceIsExpanded(_ namespace: String) -> Bool {
        plainCatalog || filterActive || expandedNamespaces.contains(namespace)
    }

    private func namespaceBlock(_ namespace: String) -> some View {
        let expanded = namespaceIsExpanded(namespace)
        let groups = model.metricGroups(in: namespace)
        let count = groups.reduce(0) { $0 + $1.metrics.count }
        return VStack(alignment: .leading, spacing: 1) {
            Button {
                guard !plainCatalog, !filterActive else { return }
                if expandedNamespaces.contains(namespace) {
                    expandedNamespaces.remove(namespace)
                } else {
                    expandedNamespaces.insert(namespace)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(InstrumentTheme.inkMuted)
                        .frame(width: 10)
                    Text(namespace)
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(count)")
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(plainCatalog)

            if expanded {
                ForEach(groups) { group in
                    metricGroup(group)
                }
            }
        }
    }

    @ViewBuilder
    private func metricGroup(_ group: MetricCatalogGroup) -> some View {
        if group.hasDimensions {
            Text(group.metricName)
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.ink)
                .lineLimit(1)
                .padding(.leading, 18)
                .padding(.vertical, 1)
            ForEach(group.metrics) { metric in
                metricRow(metric, label: group.rowLabel(for: metric), indented: true)
            }
        } else {
            ForEach(group.metrics) { metric in
                metricRow(metric, label: group.metricName, indented: false)
            }
        }
    }

    private func metricRow(_ metric: MetricDescriptor, label: String, indented: Bool) -> some View {
        let selected = model.selectedMetricIDs.contains(metric.id)
        return Button {
            model.toggleMetric(metric)
            Task { await model.refreshChart() }
        } label: {
            Text(label)
                .font(InstrumentTheme.mono)
                .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.ink)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, indented ? 18 : 4)
                .padding(.trailing, 4)
                .padding(.vertical, 1)
                .background(selected ? InstrumentTheme.accent.opacity(0.18) : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(metric.name + (metric.dimensionSummary.isEmpty ? "" : ", \(metric.dimensionSummary)"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(metric.dimensionSummary.isEmpty ? metric.name : "\(metric.name) \(metric.dimensionSummary)")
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
