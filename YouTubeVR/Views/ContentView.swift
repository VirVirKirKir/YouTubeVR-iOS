import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var youTubeService: YouTubeService
    @EnvironmentObject private var motionService: MotionService
    @EnvironmentObject private var joyConService: JoyConService

    @State private var selectedTab = 0
    @State private var isVRMode = true

    var body: some View {
        Group {
            if isVRMode {
                // VR is a full-screen experience, not a tab with a card grid
                // and a tab bar underneath it.
                VRView()
                    .overlay(alignment: .topLeading) {
                        Button(action: { isVRMode = false }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 22, weight: .medium))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        .padding(16)
                    }
                    .overlay(alignment: .topTrailing) {
                        Menu {
                            Button("Recenter") { motionService.recenter() }
                            Button("Exit VR") { isVRMode = false }
                        } label: {
                            Image(systemName: "ellipsis.vertical")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(16)
                    }
            } else {
                TabView(selection: $selectedTab) {
                    HomeView()
                        .tabItem {
                            Label("Home", systemImage: "house.fill")
                        }
                        .tag(0)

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
                .overlay(alignment: .bottomTrailing) {
                    Button("Enter VR") { isVRMode = true }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .padding(.trailing, 16)
                        .padding(.bottom, 58)
                }
            }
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
