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
            metricsButton
            dashboardList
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
                        Text(profileLabel(profile))
                            .tag(Optional(profile.name))
                    }
                }
                Picker("Region", selection: regionBinding) {
                    ForEach(model.regions) { region in
                        Text(region.displayName)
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
        if profile.isSSO { return "\(profile.name) · SSO" }
        if profile.credentialProcess != nil { return "\(profile.name) · process" }
        return profile.name
    }

    private var metricsButton: some View {
        let selected = model.selectedDashboardID == nil
        return Button {
            model.showMetrics()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 12, weight: .semibold))
                Text("Metrics")
                    .font(InstrumentTheme.body)
            }
            .foregroundStyle(selected ? InstrumentTheme.accent : InstrumentTheme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(selected ? InstrumentTheme.accent.opacity(0.18) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("Custom metrics")
    }

    private var dashboardList: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Dashboards")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
            dashboardTabs
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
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
            }
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity, alignment: .top)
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
