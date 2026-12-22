import SwiftUI

/// 2D YouTube browser (also used as a fallback outside VR).
struct HomeView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var youTubeService: YouTubeService

    @State private var searchText = ""
    @State private var showLogin = false
    @State private var selectedVideo: Video?

    private let columns = [
        GridItem(.adaptive(minimum: 160), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let message = youTubeService.errorMessage {
                        banner(message: message)
                    }

                    if youTubeService.isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 200)
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(youTubeService.videos) { video in
                                VideoCard(video: video)
                                    .onTapGesture { selectedVideo = video }
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle("YouTube VR")
            .searchable(text: $searchText, prompt: "Search YouTube")
            .onSubmit(of: .search) {
                Task { @MainActor in await youTubeService.search(searchText) }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showLogin = true
                    } label: {
                        Image(systemName: authService.isSignedIn ? "person.circle.fill" : "person.circle")
                    }
                }
            }
            .sheet(isPresented: $showLogin) {
                LoginView()
            }
            .sheet(item: $selectedVideo) { video in
                VideoPlayerSheet(video: video)
            }
        }
    }

    private func banner(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle.fill")
            Text(message)
                .font(.footnote)
        }
        .foregroundStyle(.orange)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
    }
}

// MARK: - Video card

struct VideoCard: View {
    let video: Video
    var focused: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncImage(url: video.thumbnailURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                case .failure:
                    Color.gray.opacity(0.3)
                case .empty:
                    Color.gray.opacity(0.2)
                        .overlay(ProgressView())
                @unknown default:
                    Color.gray.opacity(0.2)
                }
            }
            .frame(height: 100)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text(video.title)
                .font(.subheadline.bold())
                .lineLimit(2)

            Text(video.channelTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .stroke(focused ? Color.red : Color.clear, lineWidth: focused ? 3 : 0)
                .background(Color.white.opacity(focused ? 0.08 : 0.03), in: RoundedRectangle(cornerRadius: 14))
        )
        .scaleEffect(focused ? 1.04 : 1.0)
    }
}
