import SwiftUI

/// The window that opens from the menu bar. It has the system's own background; MOP never draws one.
struct PanelView: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Dev servers")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                MoreMenu()
                    .frame(width: Theme.buttonSize, height: Theme.buttonSize)
            }
            .frame(height: Theme.headerHeight)
            .padding(.leading, Theme.headerInset)

            NothingRunning()
        }
        .padding(Theme.panelPadding)
        .frame(width: Theme.panelWidth)
    }
}

private struct NothingRunning: View {
    var body: some View {
        VStack(spacing: Theme.emptySpacing) {
            Image(.menuBarIcon)
                .resizable()
                .frame(width: Theme.emptyGlyph, height: Theme.emptyGlyph)
                .foregroundStyle(.tertiary)
            Text("Nothing running")
                .fontWeight(.semibold)
            Text("Dev servers your agents start show up here.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: Theme.emptyHeight)
    }
}

#Preview {
    PanelView()
}
