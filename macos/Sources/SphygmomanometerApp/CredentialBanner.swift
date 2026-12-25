import SwiftUI
import SphygmomanometerCore

struct CredentialBanner: View {
    @Bindable var model: MetricsViewModel

    var body: some View {
        if let message = model.credentialMessage {
            HStack(spacing: 12) {
                Image(systemName: "lock.trianglebadge.exclamationmark")
                    .foregroundStyle(InstrumentTheme.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("SSO session needed")
                        .font(InstrumentTheme.title)
                        .foregroundStyle(InstrumentTheme.ink)
                    Text(message)
                        .font(InstrumentTheme.caption)
                        .foregroundStyle(InstrumentTheme.inkMuted)
                }
                Spacer()
                Button("Refresh") {
                    Task { await model.refreshCredentials() }
                }
                .buttonStyle(.borderedProminent)
                .tint(InstrumentTheme.accent)
            }
            .padding(12)
            .background(InstrumentTheme.panel)
            .overlay(Rectangle().stroke(InstrumentTheme.amber.opacity(0.45), lineWidth: 1))
        }
    }
}
