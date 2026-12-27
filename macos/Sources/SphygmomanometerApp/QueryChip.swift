import SwiftUI

struct QueryChip: View {
    let title: String
    var selected: Bool
    var outlined: Bool = false
    var snapshotLayout: Bool
    var action: () -> Void

    var body: some View {
        let chip = Text(title)
            .font(InstrumentTheme.caption)
            .foregroundStyle(selected ? InstrumentTheme.slate : InstrumentTheme.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(selected ? InstrumentTheme.accent : InstrumentTheme.slate)
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(outlined ? InstrumentTheme.accent : Color.clear, lineWidth: 1.5)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())

        Group {
            if snapshotLayout {
                chip
            } else {
                Button(action: action) { chip }
                    .buttonStyle(.plain)
            }
        }
    }
}
