import SwiftUI
import SphygmomanometerCore

struct RefreshIntervalPicker: View {
    @Bindable var model: MetricsViewModel
    var snapshotLayout: Bool = false

    var body: some View {
        if snapshotLayout {
            HStack(spacing: 6) {
                Text("Auto")
                    .foregroundStyle(InstrumentTheme.inkMuted)
                Text(model.autoRefreshInterval.title)
                    .foregroundStyle(InstrumentTheme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(InstrumentTheme.slate)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(InstrumentTheme.hairline, lineWidth: 1))
            }
            .font(InstrumentTheme.body)
        } else {
            Picker("Auto", selection: $model.autoRefreshInterval) {
                ForEach(RefreshInterval.allCases, id: \.self) { interval in
                    Text(interval.title).tag(interval)
                }
            }
            .frame(width: 120)
        }
    }
}
