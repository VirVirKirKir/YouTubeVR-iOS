import SwiftUI

/// YouTube VR for iOS — a VR-first YouTube client.
/// Features: Google OAuth authorization, head-tracked VR menu (YouTube VR style),
/// left Joy-Con Bluetooth control with a 3D green Joy-Con model.
@main
struct YouTubeVRApp: App {
    @StateObject private var authService = AuthService()
    @StateObject private var youTubeService = YouTubeService()
    @StateObject private var motionService = MotionService()
    @StateObject private var joyConService = JoyConService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authService)
                .environmentObject(youTubeService)
                .environmentObject(motionService)
                .environmentObject(joyConService)
                .preferredColorScheme(.dark)
        }
    }
}
