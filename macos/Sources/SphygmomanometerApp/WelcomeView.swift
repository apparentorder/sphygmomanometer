import SwiftUI

struct WelcomeView: View {
    var body: some View {
        VStack(spacing: 18) {
            CuffMark()
                .frame(width: 92, height: 92)
            Text("Sphygmomanometer")
                .font(InstrumentTheme.brand)
                .foregroundStyle(InstrumentTheme.ink)
            Text("CloudWatch traces, read like a bedside monitor.")
                .font(InstrumentTheme.body)
                .foregroundStyle(InstrumentTheme.inkMuted)
            Text("Choose a namespace, tick one or more metrics, then Refresh.")
                .font(InstrumentTheme.caption)
                .foregroundStyle(InstrumentTheme.tealBright)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

struct CuffMark: View {
    var pulsing: Bool = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(InstrumentTheme.teal.opacity(0.25), lineWidth: 10)
            Circle()
                .trim(from: 0.08, to: 0.78)
                .stroke(InstrumentTheme.tealBright, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(pulse && pulsing ? 18 : 0))
            Capsule()
                .fill(InstrumentTheme.amber.opacity(0.9))
                .frame(width: 28, height: 8)
                .offset(y: 28)
        }
        .scaleEffect(pulse && pulsing ? 1.04 : 1.0)
        .onAppear {
            guard pulsing else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct LoadingChartView: View {
    var body: some View {
        VStack(spacing: 16) {
            CuffMark(pulsing: true)
                .frame(width: 72, height: 72)
            Text("Inflating query…")
                .font(InstrumentTheme.body)
                .foregroundStyle(InstrumentTheme.inkMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ChartErrorView: View {
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Text("Trace unavailable")
                .font(InstrumentTheme.title)
                .foregroundStyle(InstrumentTheme.cuff)
            Text(message)
                .font(InstrumentTheme.body)
                .foregroundStyle(InstrumentTheme.inkMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
