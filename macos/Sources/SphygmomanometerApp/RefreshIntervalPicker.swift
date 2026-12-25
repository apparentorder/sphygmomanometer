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
        let chip = Text(interval.title)
            .font(InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.slate : InstrumentTheme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(selected ? InstrumentTheme.tealBright : InstrumentTheme.slate)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())

        return Group {
            if snapshotLayout {
                chip
            } else {
                Button {
                    model.autoRefreshInterval = interval
                } label: {
                    chip
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("Auto refresh \(interval.title)")
    }
}
