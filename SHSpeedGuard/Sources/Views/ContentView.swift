import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: RideController

    var body: some View {
        ZStack {
            TabView {
                RidingDashboardView()
                    .tabItem {
                        Label("Chạy xe", systemImage: "speedometer")
                    }

                RouteMapView()
                    .tabItem {
                        Label("Tuyến đường", systemImage: "map.fill")
                    }

                SettingsView()
                    .tabItem {
                        Label("Cài đặt", systemImage: "gearshape.fill")
                    }
            }
            .tint(.green)

            if controller.isPocketModeActive {
                PocketModeOverlay()
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: controller.isPocketModeActive)
    }
}
