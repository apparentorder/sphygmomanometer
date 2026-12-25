import SwiftUI
import SphygmomanometerApp

@main
struct SphygmomanometerMain: App {
    @NSApplicationDelegateAdaptor(SphygmomanometerDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("Sphygmomanometer") {
            let wired = AppClients.make()
            MetricsRootView(client: wired.0, clock: wired.2, session: wired.1)
        }
        .defaultSize(width: 1280, height: 800)
    }
}
