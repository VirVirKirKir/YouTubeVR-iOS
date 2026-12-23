import Foundation

// MARK: - Domain models

struct Video: Identifiable, Hashable {
    let id: String
    let title: String
    let channelTitle: String
    let thumbnailURL: URL
    let viewCount: String?
    let publishedAt: String?
    let duration: String?

    init(id: String, title: String, channelTitle: String, thumbnailURL: URL,
         viewCount: String? = nil, publishedAt: String? = nil, duration: String? = nil) {
        self.id = id
        self.title = title
        self.channelTitle = channelTitle
        self.thumbnailURL = thumbnailURL
        self.viewCount = viewCount
        self.publishedAt = publishedAt
        self.duration = duration
    }
}

struct Channel: Identifiable, Hashable {
    let id: String
    let title: String
    let thumbnailURL: URL?
}

// MARK: - YouTube Data API v3 DTOs

struct SearchListResponse: Decodable {
    let items: [SearchListItem]
}

struct SearchListItem: Decodable {
    let id: SearchItemID
    let snippet: Snippet
}

struct SearchItemID: Decodable {
    let videoId: String?
    let channelId: String?
}

struct Snippet: Decodable {
    let title: String
    let channelTitle: String
    let publishedAt: String
    let thumbnails: Thumbnails
}

struct Thumbnails: Decodable {
    let high: ThumbnailURL?
    let medium: ThumbnailURL?
    let `default`: ThumbnailURL?
}

struct ThumbnailURL: Decodable {
    let url: String
}

struct VideoListResponse: Decodable {
    let items: [VideoListItem]
}

struct VideoListItem: Decodable {
    let id: String
    let snippet: Snippet
    let statistics: Statistics?
}

struct Statistics: Decodable {
    let viewCount: String?
}

struct ChannelListResponse: Decodable {
    let items: [ChannelListItem]
}

struct ChannelListItem: Decodable {
    let id: String
    let snippet: SubscriptionSnippet
}

/// subscriptions.list uses a different snippet shape from videos/search.
struct SubscriptionSnippet: Decodable {
    let title: String
    let thumbnails: Thumbnails
}

// MARK: - Featured (works without any API key / sign-in)

extension Video {
    /// Hand-picked popular videos shown before the user adds an API key or signs in.
    static let featured: [Video] = [
        Video(id: "LXb3EKWsInQ",
              title: "Costa Rica in 4K 60fps HDR (ULTRA HD)",
              channelTitle: "Jacob + Katie Schwarz",
              thumbnailURL: URL(string: "https://i.ytimg.com/vi/LXb3EKWsInQ/hqdefault.jpg")!),
        Video(id: "aqz-KE-bpKQ",
              title: "Big Buck Bunny 4K 60fps",
              channelTitle: "Blender Foundation",
              thumbnailURL: URL(string: "https://i.ytimg.com/vi/aqz-KE-bpKQ/hqdefault.jpg")!),
        Video(id: "YE7VzlLtp-4",
              title: "Big Buck Bunny — Official Blender Foundation Movie",
              channelTitle: "Blender Foundation",
              thumbnailURL: URL(string: "https://i.ytimg.com/vi/YE7VzlLtp-4/hqdefault.jpg")!),
        Video(id: "WhWc3b3KhnY",
              title: "Sintel — Fantasy Short Film",
              channelTitle: "Blender Foundation",
              thumbnailURL: URL(string: "https://i.ytimg.com/vi/WhWc3b3KhnY/hqdefault.jpg")!),
        Video(id: "1La4QzGeaaQ",
              title: "Tears of Steel — Sci-Fi Short Film",
              channelTitle: "Blender Foundation",
              thumbnailURL: URL(string: "https://i.ytimg.com/vi/1La4QzGeaaQ/hqdefault.jpg")!),
        Video(id: "eRsGy_F2vJw",
              title: "Elephants Dream — Open Movie by Orange Studio",
              channelTitle: "Blender Foundation",
              thumbnailURL: URL(string: "https://i.ytimg.com/vi/eRsGy_F2vJw/hqdefault.jpg")!)
    ]
}

// MARK: - App settings (persisted in UserDefaults)

enum AppSettings {
    private enum Keys {
        static let apiKey = "settings.youtube_api_key"
        static let clientID = "settings.google_oauth_client_id"
        static let clientSecret = "settings.google_oauth_client_secret"
        static let redirectURI = "settings.google_oauth_redirect_uri"
        static let stereoMode = "settings.vr_stereo_mode"
        static let sensitivity = "settings.vr_sensitivity"
    }

    static var apiKey: String {
        get { UserDefaults.standard.string(forKey: Keys.apiKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Keys.apiKey) }
    }

    static var clientID: String {
        get { UserDefaults.standard.string(forKey: Keys.clientID) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Keys.clientID) }
    }

    static var clientSecret: String {
        get { UserDefaults.standard.string(forKey: Keys.clientSecret) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Keys.clientSecret) }
    }

    /// Optional override for a web OAuth client. Leave empty for the native iOS flow.
    static var redirectURI: String {
        get { UserDefaults.standard.string(forKey: Keys.redirectURI) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: Keys.redirectURI) }
    }

    static var stereoMode: Bool {
        get {
            if UserDefaults.standard.object(forKey: Keys.stereoMode) == nil { return true }
            return UserDefaults.standard.bool(forKey: Keys.stereoMode)
        }
        set { UserDefaults.standard.set(newValue, forKey: Keys.stereoMode) }
    }

    static var sensitivity: Double {
        get {
            let v = UserDefaults.standard.double(forKey: Keys.sensitivity)
            return v == 0 ? 1.0 : v
        }
        set { UserDefaults.standard.set(newValue, forKey: Keys.sensitivity) }
    }
}
