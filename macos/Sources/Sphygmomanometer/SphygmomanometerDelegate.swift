import AppKit

@MainActor
final class SphygmomanometerDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        activateMainWindow()
        Task { @MainActor in
            activateMainWindow()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    private func activateMainWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        let window = NSApp.windows.first { $0.isVisible } ?? NSApp.windows.first
        window?.makeKeyAndOrderFront(nil)
    }
}
