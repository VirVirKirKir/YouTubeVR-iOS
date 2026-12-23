import Foundation
import UIKit
import AuthenticationServices
import Combine
import CryptoKit

enum AuthError: LocalizedError {
    case missingClientID
    case cancelled
    case network(Error)
    case tokenExchangeFailed(String)
    case userInfoFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingClientID:
            return "Google OAuth Client ID is not configured. Add it in Settings (Google Cloud Console → Credentials → OAuth client ID for iOS)."
        case .cancelled:
            return "Sign-in was cancelled."
        case .network(let error):
            return "Network error: \(error.localizedDescription)"
        case .tokenExchangeFailed(let message):
            return "Token exchange failed: \(message)"
        case .userInfoFailed(let message):
            return "Could not load account info: \(message)"
        }
    }
}

/// Google OAuth 2.0 authorization for YouTube Data API v3.
/// Uses the native iOS reversed-client-ID callback and PKCE, with tokens in Keychain.
@MainActor
final class AuthService: NSObject, ObservableObject {
    @Published private(set) var isSignedIn = false
    @Published private(set) var userEmail: String?
    @Published private(set) var userName: String?
    @Published var errorMessage: String?

    private var authSession: ASWebAuthenticationSession?
    private let keychain = KeychainHelper(service: "com.youtubevr.auth")
    private let accessTokenKey = "google_access_token"
    private let refreshTokenKey = "google_refresh_token"
    private let expiryKey = "google_token_expiry"

    // MARK: - Configuration

    /// Client ID from Info.plist or overridden in Settings.
    var clientID: String {
        let fromSettings = AppSettings.clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fromSettings.isEmpty { return fromSettings }
        return (Bundle.main.object(forInfoDictionaryKey: "GoogleOAuthClientID") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Optional for a confidential/web client. Native iOS clients normally leave this empty.
    var clientSecret: String {
        let fromSettings = AppSettings.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fromSettings.isEmpty { return fromSettings }
        return (Bundle.main.object(forInfoDictionaryKey: "GoogleOAuthClientSecret") as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Native iOS uses <reversed client ID>:/oauth2redirect. A custom URI can be
    /// supplied in Settings when using a web OAuth client instead.
    var redirectURI: String {
        let configured = AppSettings.redirectURI.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty { return configured }
        if let plistURI = Bundle.main.object(forInfoDictionaryKey: "GoogleOAuthRedirectURI") as? String,
           !plistURI.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return plistURI
        }
        guard !clientID.isEmpty else { return "com.youtubevr.app:/oauth2redirect" }
        let reversed = clientID.split(separator: ".").reversed().joined(separator: ".")
        return "\(reversed):/oauth2redirect"
    }

    var callbackScheme: String {
        guard let colon = redirectURI.firstIndex(of: ":") else { return "com.youtubevr.app" }
        return String(redirectURI[..<colon])
    }

    var hasClientID: Bool { !clientID.isEmpty }

    var accessToken: String? {
        keychain.string(forKey: accessTokenKey)
    }

    // MARK: - Session lifecycle

    func restoreSession() {
        guard let token = accessToken, !token.isEmpty else {
            isSignedIn = false
            return
        }
        Task { @MainActor in
            let validToken = await validAccessToken()
            guard validToken != nil else {
                isSignedIn = false
                return
            }
            isSignedIn = true
            await fetchUserInfo()
        }
    }

    func signIn() {
        guard hasClientID else {
            errorMessage = AuthError.missingClientID.errorDescription
            return
        }
        errorMessage = nil

        let verifier = Self.makeCodeVerifier()
        let state = Self.randomToken()
        let scopes = [
            "https://www.googleapis.com/auth/youtube.readonly",
            "openid",
            "email",
            "profile"
        ].joined(separator: " ")

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "include_granted_scopes", value: "true"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: Self.codeChallenge(verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let authURL = components.url else {
            errorMessage = "Could not build authorization URL."
            return
        }

        let session = ASWebAuthenticationSession(url: authURL, callbackURLScheme: callbackScheme) { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                self.authSession = nil
                if let error = error as NSError? {
                    if error.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        self.errorMessage = AuthError.cancelled.errorDescription
                    } else {
                        self.errorMessage = error.localizedDescription
                    }
                    return
                }
                guard let callbackURL,
                      let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let items = components.queryItems else {
                    self.errorMessage = "Authorization did not return a callback."
                    return
                }
                if let oauthError = items.first(where: { $0.name == "error" })?.value {
                    self.errorMessage = "Google authorization failed: \(oauthError)"
                    return
                }
                guard items.first(where: { $0.name == "state" })?.value == state else {
                    self.errorMessage = "Authorization state did not match. Please try again."
                    return
                }
                guard let code = items.first(where: { $0.name == "code" })?.value else {
                    self.errorMessage = "Authorization did not return a code."
                    return
                }
                await self.exchangeCodeForTokens(code, verifier: verifier)
            }
        }
        session.prefersEphemeralWebBrowserSession = false
        session.presentationContextProvider = self
        authSession = session
        session.start()
    }

    func signOut() {
        authSession?.cancel()
        authSession = nil
        keychain.deleteAll()
        isSignedIn = false
        userEmail = nil
        userName = nil
        errorMessage = nil
    }

    // MARK: - Token handling

    private func exchangeCodeForTokens(_ code: String, verifier: String) async {
        var fields: [(String, String)] = [
            ("code", code),
            ("client_id", clientID),
            ("redirect_uri", redirectURI),
            ("grant_type", "authorization_code"),
            ("code_verifier", verifier)
        ]
        if !clientSecret.isEmpty {
            fields.append(("client_secret", clientSecret))
        }
        if await requestToken(fields) {
            await fetchUserInfo()
        }
    }

    /// Returns a valid access token, refreshing it if expired.
    func validAccessToken() async -> String? {
        guard let token = accessToken, !token.isEmpty else { return nil }
        if let expiry = Double(keychain.string(forKey: expiryKey) ?? ""),
           Date().timeIntervalSince1970 > expiry - 60 {
            let refreshedSuccessfully = await refreshAccessToken()
            guard refreshedSuccessfully, let refreshed = accessToken, !refreshed.isEmpty else {
                return nil
            }
        }
        return accessToken
    }

    private func refreshAccessToken() async -> Bool {
        guard let refresh = keychain.string(forKey: refreshTokenKey), !refresh.isEmpty else { return false }
        var fields: [(String, String)] = [
            ("refresh_token", refresh),
            ("client_id", clientID),
            ("grant_type", "refresh_token")
        ]
        if !clientSecret.isEmpty {
            fields.append(("client_secret", clientSecret))
        }
        return await requestToken(fields, isRefresh: true)
    }

    /// Sends an OAuth token request using the required form-encoded POST body.
    @discardableResult
    private func requestToken(_ fields: [(String, String)], isRefresh: Bool = false) async -> Bool {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = fields
            .map { "\(Self.formEncode($0.0))=\(Self.formEncode($0.1))" }
            .joined(separator: "&")
            .data(using: .utf8)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let token = json["access_token"] as? String else {
                let body = String(data: data, encoding: .utf8) ?? "Invalid token response"
                throw AuthError.tokenExchangeFailed(body)
            }
            storeTokens(from: json, accessToken: token)
            isSignedIn = true
            errorMessage = nil
            return true
        } catch let error as AuthError {
            if !isRefresh { errorMessage = error.errorDescription }
        } catch {
            if !isRefresh { errorMessage = AuthError.network(error).errorDescription }
        }
        return false
    }

    private func storeTokens(from json: [String: Any], accessToken: String) {
        keychain.save(accessToken, forKey: accessTokenKey)
        if let refresh = json["refresh_token"] as? String {
            keychain.save(refresh, forKey: refreshTokenKey)
        }
        if let expiresIn = (json["expires_in"] as? NSNumber)?.doubleValue {
            keychain.save(String(Date().timeIntervalSince1970 + expiresIn), forKey: expiryKey)
        }
    }

    private func fetchUserInfo() async {
        guard let token = await validAccessToken() else { return }
        var request = URLRequest(url: URL(string: "https://openidconnect.googleapis.com/v1/userinfo")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                userEmail = json["email"] as? String
                userName = json["name"] as? String
            }
        } catch {
            // Non-fatal: the user is still signed in and API requests can retry.
        }
    }

    // MARK: - PKCE and form encoding

    private static func makeCodeVerifier() -> String {
        let bytes = (0..<64).map { _ in UInt8.random(in: 0...255) }
        return base64URL(Data(bytes))
    }

    private static func randomToken() -> String {
        let bytes = (0..<32).map { _ in UInt8.random(in: 0...255) }
        return base64URL(Data(bytes))
    }

    private static func codeChallenge(_ verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formEncode(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

extension AuthService: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        guard let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let window = windowScene.windows.first(where: { $0.isKeyWindow }) ?? windowScene.windows.first else {
            return ASPresentationAnchor(frame: .zero)
        }
        return window
    }
}
