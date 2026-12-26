import SwiftUI
import SphygmomanometerCore

struct TimeRangePicker: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false
    var onSelect: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text("Range")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
            ForEach(TimeRange.presets, id: \.self) { range in
                rangeButton(range)
            }
            if case .custom = model.timeRange {
                Text(model.timeRange.chipTitle)
                    .font(InstrumentTheme.caption)
                    .foregroundStyle(InstrumentTheme.slate)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(InstrumentTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .accessibilityAddTraits(.isSelected)
                    .accessibilityLabel("Range \(model.timeRange.chipTitle)")
            }
        }
    }

    private func rangeButton(_ range: TimeRange) -> some View {
        let selected = model.timeRange == range
        let chip = Text(range.presetTitle)
            .font(InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.slate : InstrumentTheme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(selected ? InstrumentTheme.accent : InstrumentTheme.slate)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())

        return Group {
            if snapshotLayout {
                chip
            } else {
                Button {
                    guard model.timeRange != range else { return }
                    model.timeRange = range
                    onSelect()
                } label: {
                    chip
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("Range \(range.presetTitle)")
    }
}
