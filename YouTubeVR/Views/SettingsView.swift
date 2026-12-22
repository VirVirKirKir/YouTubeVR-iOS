import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var youTubeService: YouTubeService
    @EnvironmentObject private var motionService: MotionService
    @EnvironmentObject private var joyConService: JoyConService

    @State private var clientID = AppSettings.clientID
    @State private var clientSecret = AppSettings.clientSecret
    @State private var redirectURI = AppSettings.redirectURI
    @State private var apiKey = AppSettings.apiKey
    @State private var stereoMode = AppSettings.stereoMode
    @State private var showLogin = false
    @State private var savedMessage = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    accountCard
                    oauthCard
                    apiKeyCard
                    vrCard
                    controllerCard
                    aboutCard
                }
                .padding()
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showLogin) {
                LoginView()
            }
            .onAppear {
                clientID = AppSettings.clientID
                clientSecret = AppSettings.clientSecret
                redirectURI = AppSettings.redirectURI
                apiKey = AppSettings.apiKey
                stereoMode = AppSettings.stereoMode
            }
        }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Google account", systemImage: "person.circle.fill")
                .font(.headline)
            if authService.isSignedIn {
                HStack {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    VStack(alignment: .leading) {
                        Text(authService.userName ?? "Signed in")
                        if let email = authService.userEmail {
                            Text(email).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                }
                Button("Sign out", role: .destructive) { authService.signOut() }
                    .buttonStyle(.bordered)
            } else {
                Text("Sign in to access subscriptions and your YouTube library. Tokens are stored in Keychain.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Open sign-in") { showLogin = true }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            }
            if let message = authService.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var oauthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Google OAuth", systemImage: "key.fill")
                .font(.headline)
            Text("Create an iOS OAuth client in Google Cloud Console with bundle ID com.youtubevr.app. The native callback is calculated automatically from the reversed Client ID.")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("Client ID", text: $clientID)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textContentType(.none)
            SecureField("Client secret (optional for web client)", text: $clientSecret)
                .textFieldStyle(.roundedBorder)
            TextField("Redirect URI override (optional)", text: $redirectURI)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textContentType(.none)

            Text("Callback: \(authService.callbackScheme)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)

            Button("Save OAuth settings") { saveSettings() }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var apiKeyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("YouTube Data API v3", systemImage: "play.rectangle.fill")
                .font(.headline)
            Text("An API key allows browsing and search without Google sign-in. Enable YouTube Data API v3 in the same Google Cloud project.")
                .font(.caption)
                .foregroundStyle(.secondary)
            SecureField("AIza…", text: $apiKey)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                .textContentType(.none)
            Button("Save API key & reload") {
                AppSettings.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                savedMessage = "API key saved"
                Task { @MainActor in await youTubeService.loadTrending() }
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var vrCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("VR & head tracking", systemImage: "viewfinder.circle.fill")
                .font(.headline)
            Toggle("Stereo 3D menu", isOn: $stereoMode)
                .onChange(of: stereoMode) { _, newValue in
                    AppSettings.stereoMode = newValue
                }
            HStack {
                Circle()
                    .fill(motionService.isTracking ? Color.green : Color.gray)
                    .frame(width: 12, height: 12)
                Text(motionService.isMotionAvailable ? "CoreMotion is available" : "CoreMotion is unavailable on this device")
                    .font(.caption)
                Spacer()
            }
            HStack {
                Button("Start tracking") { motionService.start() }
                Button("Stop") { motionService.stop() }
                Button("Recenter") { motionService.recenter() }
            }
            .buttonStyle(.bordered)
            Text("Turn your phone: the virtual menu stays in place. Capture on the Joy-Con also recenters the view.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !savedMessage.isEmpty {
                Text(savedMessage).font(.caption).foregroundStyle(.green)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var controllerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Left Joy-Con (Bluetooth)", systemImage: "bluetooth")
                .font(.headline)
            HStack {
                Circle()
                    .fill(joyConService.isConnected ? Color.green : Color.gray)
                    .frame(width: 12, height: 12)
                Text(joyConService.isConnected ? joyConService.controllerName : "Not connected")
                    .font(.callout)
                Spacer()
            }
            Text("Pair the green left Joy-Con in iOS Settings → Bluetooth. In VR: stick/D-pad moves focus, L or stick click selects, ZL goes back, − changes section, Capture recenters.")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                Link("Open iOS Settings", destination: settingsURL)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Compatibility", systemImage: "iphone")
                .font(.headline)
            Text("Deployment target: iOS 18.0 or later. There is no artificial upper iOS version limit; future iOS versions are supported by the same APIs where Apple keeps them available.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("The green 3D Joy-Con model is generated in SceneKit and reacts to live controller input.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func saveSettings() {
        AppSettings.clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        AppSettings.clientSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        AppSettings.redirectURI = redirectURI.trimmingCharacters(in: .whitespacesAndNewlines)
        AppSettings.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        savedMessage = "Settings saved"
        authService.errorMessage = nil
        Task { @MainActor in await youTubeService.loadTrending() }
    }
}
