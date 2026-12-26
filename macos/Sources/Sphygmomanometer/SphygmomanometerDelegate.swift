import AppKit

@MainActor
final class SphygmomanometerDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        // Finder launches with a short PATH. A profile's credential_process may need `aws`.
        prependToolPaths()
    }

    private func prependToolPaths() {
        let extras = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            NSHomeDirectory() + "/.local/bin",
        ]
        var parts = (ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
            .split(separator: ":")
            .map(String.init)
        for dir in extras.reversed() where !parts.contains(dir) {
            parts.insert(dir, at: 0)
        }
        setenv("PATH", parts.joined(separator: ":"), 1)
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
