import Foundation
import Combine

enum YouTubeServiceError: LocalizedError {
    case missingAPIKey
    case requiresSignIn
    case network(Error)
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No YouTube Data API key. Add one in Settings or sign in with Google."
        case .requiresSignIn:
            return "This section needs Google sign-in (Subscriptions / Library)."
        case .network(let error):
            return "Network error: \(error.localizedDescription)"
        case .apiError(let message):
            return "YouTube API error: \(message)"
        }
    }
}

/// Client for the YouTube Data API v3.
/// Works with an API key (browsing/search) or a Google OAuth access token (personal sections).
@MainActor
final class YouTubeService: ObservableObject {
    @Published var videos: [Video] = []
    @Published var channels: [Channel] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    weak var authService: AuthService?

    private let session = URLSession.shared
    private let decoder = JSONDecoder()

    var hasAPIKey: Bool { !AppSettings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: - Public API

    /// Loads trending videos (needs API key or sign-in), falls back to featured list.
    func loadTrending() async {
        isLoading = true
        defer { isLoading = false }
        do {
            videos = try await fetchTrending()
            errorMessage = nil
        } catch {
            videos = Video.featured
            errorMessage = error.localizedDescription
        }
    }

    func search(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            videos = try await fetchSearch(query: q)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Channels the signed-in user is subscribed to (OAuth only).
    func loadSubscriptions() async {
        isLoading = true
        defer { isLoading = false }
        do {
            channels = try await fetchSubscriptions()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadChannelVideos(channelID: String) async {
        isLoading = true
        defer { isLoading = false }
        do {
            videos = try await fetchChannelVideos(channelID: channelID)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Requests

    private func makeRequest(path: String, queryItems: [URLQueryItem]) async throws -> Data {
        let token: String?
        if let authService {
            token = await authService.validAccessToken()
        } else {
            token = nil
        }
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/\(path)")!
        var items = queryItems

        if token == nil {
            if hasAPIKey {
                items.append(URLQueryItem(name: "key", value: AppSettings.apiKey))
            } else {
                throw YouTubeServiceError.missingAPIKey
            }
        }
        components.queryItems = items
        guard let url = components.url else { throw YouTubeServiceError.apiError("Bad URL") }

        var request = URLRequest(url: url)
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw YouTubeServiceError.apiError("Invalid response")
            }
            if http.statusCode != 200 {
                let body = String(data: data, encoding: .utf8) ?? ""
                throw YouTubeServiceError.apiError("HTTP \(http.statusCode): \(body)")
            }
            return data
        } catch let error as YouTubeServiceError {
            throw error
        } catch {
            throw YouTubeServiceError.network(error)
        }
    }

    private func fetchTrending() async throws -> [Video] {
        let data = try await makeRequest(path: "videos", queryItems: [
            URLQueryItem(name: "part", value: "snippet,statistics"),
            URLQueryItem(name: "chart", value: "mostViewed"),
            URLQueryItem(name: "maxResults", value: "24"),
            URLQueryItem(name: "regionCode", value: "US")
        ])
        let response = try decoder.decode(VideoListResponse.self, from: data)
        return response.items.map { item in
            Video(id: item.id,
                  title: item.snippet.title,
                  channelTitle: item.snippet.channelTitle,
                  thumbnailURL: thumbnailURL(item.snippet.thumbnails, videoID: item.id),
                  viewCount: item.statistics?.viewCount,
                  publishedAt: item.snippet.publishedAt)
        }
    }

    private func fetchSearch(query: String) async throws -> [Video] {
        let data = try await makeRequest(path: "search", queryItems: [
            URLQueryItem(name: "part", value: "snippet"),
            URLQueryItem(name: "type", value: "video"),
            URLQueryItem(name: "maxResults", value: "24"),
            URLQueryItem(name: "q", value: query)
        ])
        let response = try decoder.decode(SearchListResponse.self, from: data)
        return response.items.compactMap { item -> Video? in
            guard let videoID = item.id.videoId else { return nil }
            return Video(id: videoID,
                         title: item.snippet.title,
                         channelTitle: item.snippet.channelTitle,
                         thumbnailURL: thumbnailURL(item.snippet.thumbnails, videoID: videoID),
                         publishedAt: item.snippet.publishedAt)
        }
    }

    private func fetchSubscriptions() async throws -> [Channel] {
        guard let authService else { throw YouTubeServiceError.requiresSignIn }
        guard let token = await authService.validAccessToken(), !token.isEmpty else {
            throw YouTubeServiceError.requiresSignIn
        }
        let data = try await makeRequest(path: "subscriptions", queryItems: [
            URLQueryItem(name: "part", value: "snippet"),
            URLQueryItem(name: "mine", value: "true"),
            URLQueryItem(name: "maxResults", value: "50")
        ])
        let response = try decoder.decode(ChannelListResponse.self, from: data)
        return response.items.map { item in
            Channel(id: item.id,
                    title: item.snippet.title,
                    thumbnailURL: channelThumbnailURL(item.snippet.thumbnails))
        }
    }

    private func channelThumbnailURL(_ thumbnails: Thumbnails) -> URL? {
        guard let value = thumbnails.medium?.url else { return nil }
        return URL(string: value)
    }

    private func fetchChannelVideos(channelID: String) async throws -> [Video] {
        let data = try await makeRequest(path: "search", queryItems: [
            URLQueryItem(name: "part", value: "snippet"),
            URLQueryItem(name: "type", value: "video"),
            URLQueryItem(name: "channelId", value: channelID),
            URLQueryItem(name: "order", value: "date"),
            URLQueryItem(name: "maxResults", value: "24")
        ])
        let response = try decoder.decode(SearchListResponse.self, from: data)
        return response.items.compactMap { item -> Video? in
            guard let videoID = item.id.videoId else { return nil }
            return Video(id: videoID,
                         title: item.snippet.title,
                         channelTitle: item.snippet.channelTitle,
                         thumbnailURL: thumbnailURL(item.snippet.thumbnails, videoID: videoID),
                         publishedAt: item.snippet.publishedAt)
        }
    }

    private func thumbnailURL(_ thumbnails: Thumbnails, videoID: String) -> URL {
        for candidate in [thumbnails.high?.url, thumbnails.medium?.url, thumbnails.`default`?.url].compactMap({ $0 }) {
            if let url = URL(string: candidate) { return url }
        }
        return URL(string: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg")!
    }
}
