import SwiftUI
import SphygmomanometerCore

struct PeriodPicker: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false
    var onSelect: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text("Period")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
            ForEach(Period.allCases, id: \.self) { period in
                periodButton(period)
            }
        }
    }

    private var autoPeriod: Period? {
        QueryBuilder.autoSelectedPeriod(range: model.timeRange, now: model.clock.now)
    }

    private func periodButton(_ period: Period) -> some View {
        let selected = model.period == period
        let autoMarked = model.period == .auto && period == autoPeriod
        let chip = Text(period.title)
            .font(InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.slate : InstrumentTheme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(selected ? InstrumentTheme.tealBright : InstrumentTheme.slate)
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(autoMarked ? InstrumentTheme.amber : Color.clear, lineWidth: 1.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())

        return Group {
            if snapshotLayout {
                chip
            } else {
                Button {
                    guard model.period != period else { return }
                    model.period = period
                    onSelect()
                } label: {
                    chip
                }
                .buttonStyle(.plain)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(autoMarked ? "Period \(period.title), chosen by Auto" : "Period \(period.title)")
        .help(autoMarked ? "Auto chose \(period.title) for the selected range." : period.title)
    }
}
