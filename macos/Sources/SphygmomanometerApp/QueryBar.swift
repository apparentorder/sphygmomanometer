import SwiftUI
import SphygmomanometerCore

struct QueryBar: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false
    var isRefreshing: Bool
    var onChange: () -> Void
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 16) {
                PeriodPicker(model: model, snapshotLayout: snapshotLayout, onSelect: onChange)
                Spacer(minLength: 12)
                HStack(alignment: .center, spacing: 12) {
                    if isRefreshing {
                        ProgressView()
                            .controlSize(.small)
                    }
                    CostBadge(model: model)
                    refreshButton
                }
            }
            HStack(alignment: .center, spacing: 16) {
                TimeRangePicker(model: model, snapshotLayout: snapshotLayout, onSelect: onChange)
                Spacer(minLength: 12)
                RefreshIntervalPicker(model: model, snapshotLayout: snapshotLayout)
            }
        }
        .font(InstrumentTheme.body)
        .foregroundStyle(InstrumentTheme.ink)
    }

    @ViewBuilder
    private var refreshButton: some View {
        if snapshotLayout {
            Text("Refresh")
                .font(InstrumentTheme.body)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(InstrumentTheme.accent)
                .foregroundStyle(InstrumentTheme.slate)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        } else {
            Button("Refresh", action: onRefresh)
                .keyboardShortcut("r", modifiers: [.command])
                .buttonStyle(.borderedProminent)
                .tint(InstrumentTheme.accent)
        }
    }
}
