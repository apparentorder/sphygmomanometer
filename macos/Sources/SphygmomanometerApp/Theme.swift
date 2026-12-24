import SwiftUI

enum InstrumentTheme {
    static let slate = Color(red: 0.10, green: 0.13, blue: 0.15)
    static let slateRaised = Color(red: 0.14, green: 0.18, blue: 0.20)
    static let panel = Color(red: 0.16, green: 0.21, blue: 0.23)
    static let hairline = Color(red: 0.32, green: 0.40, blue: 0.41).opacity(0.55)
    static let teal = Color(red: 0.33, green: 0.62, blue: 0.60)
    static let tealBright = Color(red: 0.48, green: 0.76, blue: 0.72)
    static let amber = Color(red: 0.82, green: 0.64, blue: 0.38)
    static let cuff = Color(red: 0.78, green: 0.42, blue: 0.38)
    static let ink = Color(red: 0.90, green: 0.89, blue: 0.84)
    static let inkMuted = Color(red: 0.68, green: 0.72, blue: 0.70)
    static let trace: [Color] = [tealBright, amber, cuff, Color(red: 0.55, green: 0.70, blue: 0.78)]

    static let brand = Font.system(size: 42, weight: .semibold, design: .serif)
    static let title = Font.system(size: 15, weight: .semibold, design: .default)
    static let body = Font.system(size: 13, weight: .regular, design: .default)
    static let caption = Font.system(size: 11, weight: .medium, design: .default)
    static let mono = Font.system(size: 11, weight: .regular, design: .monospaced)

    static var canvasGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.09, green: 0.12, blue: 0.14),
                Color(red: 0.12, green: 0.17, blue: 0.18),
                Color(red: 0.10, green: 0.14, blue: 0.16),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct InstrumentBackground: View {
    var body: some View {
        InstrumentTheme.canvasGradient
            .overlay {
                RadialGradient(
                    colors: [InstrumentTheme.teal.opacity(0.12), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 520
                )
            }
            .ignoresSafeArea()
    }
}
