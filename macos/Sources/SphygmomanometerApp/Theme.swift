import SwiftUI

enum InstrumentTheme {
    // Blood dark tokens from pkg/ui/tokens: cool near-black surfaces, light ink, Blood red accent.
    static let slate = Color(red: 15 / 255, green: 18 / 255, blue: 22 / 255)
    static let slateRaised = Color(red: 21 / 255, green: 25 / 255, blue: 30 / 255)
    static let panel = Color(red: 29 / 255, green: 33 / 255, blue: 38 / 255)
    static let hairline = Color(red: 115 / 255, green: 120 / 255, blue: 127 / 255).opacity(0.45)
    static let accent = Color(red: 232 / 255, green: 96 / 255, blue: 91 / 255)
    static let amber = Color(red: 224 / 255, green: 174 / 255, blue: 87 / 255)
    static let cuff = Color(red: 251 / 255, green: 152 / 255, blue: 144 / 255)
    static let ink = Color(red: 222 / 255, green: 226 / 255, blue: 231 / 255)
    static let inkMuted = Color(red: 154 / 255, green: 159 / 255, blue: 166 / 255)
    static let trace: [Color] = [
        Color(red: 147 / 255, green: 186 / 255, blue: 237 / 255),
        Color(red: 124 / 255, green: 205 / 255, blue: 142 / 255),
        amber,
        Color(red: 196 / 255, green: 168 / 255, blue: 232 / 255),
    ]

    /// Distinct color per series. The first four stay on the Blood palette; later
    /// series walk the hue wheel so a long Lambda panel does not reuse blue.
    static func seriesColor(_ index: Int) -> Color {
        if index < trace.count { return trace[index] }
        let golden = 0.618033988749895
        let hue = (0.58 + Double(index) * golden).truncatingRemainder(dividingBy: 1)
        return Color(hue: hue, saturation: 0.52, brightness: 0.86)
    }

    static let brand = Font.system(size: 42, weight: .semibold, design: .serif)
    static let title = Font.system(size: 15, weight: .semibold, design: .default)
    static let body = Font.system(size: 13, weight: .regular, design: .default)
    static let caption = Font.system(size: 11, weight: .medium, design: .default)
    static let mono = Font.system(size: 11, weight: .regular, design: .monospaced)

    static var canvasGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 8 / 255, green: 11 / 255, blue: 15 / 255),
                slate,
                slateRaised,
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
                    colors: [InstrumentTheme.accent.opacity(0.10), .clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 520
                )
            }
            .ignoresSafeArea()
    }
}
