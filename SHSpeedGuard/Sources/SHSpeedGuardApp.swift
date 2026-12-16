import SwiftUI

@main
struct SHSpeedGuardApp: App {
    @StateObject private var controller = RideController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(controller)
                .environmentObject(controller.routeDatabase)
                .preferredColorScheme(.dark)
        }
    }
}
