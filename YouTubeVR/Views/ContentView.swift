import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var youTubeService: YouTubeService
    @EnvironmentObject private var motionService: MotionService
    @EnvironmentObject private var joyConService: JoyConService

    @State private var selectedTab = 1

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

            VRView()
                .tabItem {
                    Label("VR", systemImage: "viewfinder.circle.fill")
                }
                .tag(1)

            ControllerView()
                .tabItem {
                    Label("Joy-Con", systemImage: "gamecontroller.fill")
                }
                .tag(2)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(3)
        }
        .tint(.red)
        .onAppear {
            youTubeService.authService = authService
            authService.restoreSession()
            joyConService.startListening()
            Task { @MainActor in await youTubeService.loadTrending() }
        }
    }
}
