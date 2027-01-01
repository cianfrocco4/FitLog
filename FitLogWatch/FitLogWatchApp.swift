import CarbideWatchSync
import SwiftUI

@main
struct FitLogWatchApp: App {
    @State private var controller = WatchSessionController()

    var body: some Scene {
        WindowGroup {
            WatchRootView(controller: controller)
                .onAppear {
                    controller.start()
                }
        }
    }
}
