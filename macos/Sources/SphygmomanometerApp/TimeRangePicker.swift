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
        return QueryChip(
            title: range.presetTitle,
            selected: selected,
            snapshotLayout: snapshotLayout
        ) {
            guard model.timeRange != range else { return }
            model.timeRange = range
            onSelect()
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel("Range \(range.presetTitle)")
    }
}
