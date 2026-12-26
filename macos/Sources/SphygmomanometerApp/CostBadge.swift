import SwiftUI
import SphygmomanometerCore

struct CostBadge: View {
    @Bindable var model: MetricsViewModel

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("GetMetricData \(model.lastCostSummary)")
                .font(InstrumentTheme.mono)
                .foregroundStyle(InstrumentTheme.amber)
            Text("Session \(model.sessionCostSummary)")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.inkMuted)
        }
        .help("List-price estimate: $0.01 per 1,000 metrics requested. GetMetricData is always billed and is not covered by the CloudWatch API free tier.")
        .accessibilityLabel("GetMetricData cost estimate \(model.lastCostSummary), session \(model.sessionCostSummary)")
    }
}
