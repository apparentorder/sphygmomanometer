import SwiftUI
import SphygmomanometerCore

struct RefreshIntervalPicker: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Text("Auto")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
            ForEach(RefreshInterval.allCases, id: \.self) { interval in
                intervalButton(interval)
            }
        }
    }

    private func intervalButton(_ interval: RefreshInterval) -> some View {
        let selected = model.autoRefreshInterval == interval
        return QueryChip(
            title: interval.title,
            selected: selected,
            snapshotLayout: snapshotLayout
        ) {
            model.autoRefreshInterval = interval
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("Auto refresh \(interval.title)")
    }
}
