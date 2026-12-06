import SwiftUI

@main
struct MOPApp: App {
    var body: some Scene {
        MenuBarExtra {
            PanelView()
        } label: {
            Image(.menuBarIcon)
        }
        .menuBarExtraStyle(.window)
    }
}
