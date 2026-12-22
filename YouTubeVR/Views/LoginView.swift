import SwiftUI

/// Google sign-in screen (OAuth 2.0) + API key fallback.
struct LoginView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var youTubeService: YouTubeService
    @Environment(\.dismiss) private var dismiss

    @State private var apiKey = AppSettings.apiKey
    @State private var showAPIKeyHelp = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 90))
                        .foregroundStyle(.red)
                        .padding(.top, 40)

                    Text("YouTube VR")
                        .font(.largeTitle.bold())

                    Text("Sign in to sync your subscriptions, library and watch history — or browse with an API key.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)

                    if authService.isSignedIn {
                        signedInCard
                    } else {
                        signInCard
                    }

                    if let message = authService.errorMessage {
                        Text(message)
                            .foregroundStyle(.red)
                            .font(.callout)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Divider().padding(.horizontal)

                    apiKeyCard
                }
                .padding()
            }
            .navigationTitle("Sign In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }

    // MARK: - Cards

    private var signInCard: some View {
        VStack(spacing: 14) {
            Button {
                authService.signIn()
            } label: {
                Label("Sign in with Google", systemImage: "person.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.large)

            if !authService.hasClientID {
                Text("Google OAuth Client ID is not set yet. Open Settings → Google OAuth and paste your Client ID (Google Cloud Console → Credentials → OAuth client ID for iOS). You can still browse with an API key below.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var signedInCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(.green)
            Text(authService.userName ?? "Signed in")
                .font(.headline)
            if let email = authService.userEmail {
                Text(email).foregroundStyle(.secondary)
            }
            Button("Sign out", role: .destructive) {
                authService.signOut()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var apiKeyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("YouTube Data API key", systemImage: "key.fill")
                .font(.headline)

            SecureField("AIza…", text: $apiKey)
                .textFieldStyle(.roundedBorder)
                .textContentType(.none)
                .autocorrectionDisabled()

            Button("Save API key") {
                AppSettings.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { @MainActor in await youTubeService.loadTrending() }
            }
            .buttonStyle(.borderedProminent)
            .tint(.gray)
            .disabled(apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button("Where do I get a key?") { showAPIKeyHelp = true }
                .font(.footnote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .sheet(isPresented: $showAPIKeyHelp) {
            apiKeyHelpView
        }
    }

    private var apiKeyHelpView: some View {
        NavigationStack {
            ScrollView {
                Text("""
                1. Open console.cloud.google.com and create a project.
                2. APIs & Services → Library → enable "YouTube Data API v3".
                3. APIs & Services → Credentials → Create Credentials → API key.
                4. Paste the key above.

                For full sign-in (subscriptions, library) also create an
                OAuth client ID (type: iOS) with bundle ID com.youtubevr.app
                and paste it in Settings → Google OAuth.
                """)
                .padding()
            }
            .navigationTitle("API key help")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showAPIKeyHelp = false }
                }
            }
        }
    }
}
