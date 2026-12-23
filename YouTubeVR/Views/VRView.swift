import SwiftUI
import CoreMotion

enum VRSection: String, CaseIterable {
    case home = "Home"
    case trending = "Trending"
    case subscriptions = "Subscriptions"
    case library = "Library"
    case history = "History"
    case yourVideos = "Your videos"
    case watchLater = "Watch later"
    case likedVideos = "Liked videos"
    case search = "Search"
}

/// VR-first YouTube browser. The menu follows the YouTube VR reference:
/// navigation on the left, the current video in the center and recommendations
/// on the right. CoreMotion rotates the virtual room and GameController input
/// keeps the same navigation available without touch.
struct VRView: View {
    @EnvironmentObject private var authService: AuthService
    @EnvironmentObject private var youTubeService: YouTubeService
    @EnvironmentObject private var motionService: MotionService
    @EnvironmentObject private var joyConService: JoyConService

    @State private var selectedIndex = 0
    @State private var section: VRSection = .home
    @State private var channelMode = false
    @State private var selectedVideo: Video?
    @State private var showSearch = false
    @State private var searchText = ""
    @State private var stereoMode = AppSettings.stereoMode
    @State private var nextStickMove = Date()

    private let gridColumns = 1

    private var allItems: [Video] {
        var items: [Video]
        if section == .subscriptions && !channelMode {
            items = youTubeService.channels.map { channel in
                Video(
                    id: channel.id,
                    title: channel.title,
                    channelTitle: "Channel",
                    thumbnailURL: channel.thumbnailURL
                        ?? URL(string: "https://i.ytimg.com/vi/aqz-KE-bpKQ/hqdefault.jpg")!
                )
            }
        } else {
            items = youTubeService.videos
        }
        return items.isEmpty ? Video.featured : items
    }

    private var statusMessage: String? {
        if let message = youTubeService.errorMessage, !message.isEmpty {
            if message.localizedCaseInsensitiveContains("API key") {
                return "Demo videos · add an API key or sign in in Settings"
            }
            return message
        }
        if !motionService.isMotionAvailable {
            return "CoreMotion is unavailable on this device"
        }
        return nil
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let video = selectedVideo {
                VRPlayerView(video: video) {
                    selectedVideo = nil
                }
            } else {
                VRMenuContentView(
                    items: allItems,
                    selectedIndex: selectedIndex,
                    section: section,
                    quaternion: motionService.displayQuaternion,
                    stereoMode: stereoMode,
                    isTracking: motionService.isTracking,
                    isControllerConnected: joyConService.isConnected,
                    statusMessage: statusMessage,
                    onSelectSection: { activateSection($0) },
                    onSelectItem: { selectedIndex = $0 },
                    onOpenVideo: { selectedVideo = $0 },
                    onSearch: { showSearch = true },
                    onRecenter: { motionService.recenter() },
                    onToggleStereo: {
                        stereoMode.toggle()
                        AppSettings.stereoMode = stereoMode
                    }
                )
                .ignoresSafeArea()
            }
        }
        .sheet(isPresented: $showSearch) {
            VRSearchSheet(text: $searchText) { query in
                showSearch = false
                Task { @MainActor in
                    await youTubeService.search(query)
                }
            }
        }
        .onAppear {
            stereoMode = AppSettings.stereoMode
            motionService.start()
            joyConService.startListening()
            bindJoyCon()
            Task { @MainActor in
                if section == .subscriptions && !channelMode {
                    await youTubeService.loadSubscriptions()
                } else if youTubeService.videos.isEmpty {
                    await youTubeService.loadTrending()
                }
            }
        }
        .onDisappear {
            motionService.stop()
            clearJoyConCallbacks()
        }
        .onReceive(Timer.publish(every: 0.16, on: .main, in: .common).autoconnect()) { _ in
            handleStickNavigation()
        }
        .onChange(of: allItems.count) { _, newCount in
            if newCount == 0 {
                selectedIndex = 0
            } else {
                selectedIndex = min(selectedIndex, newCount - 1)
            }
        }
    }

    // MARK: - Joy-Con actions

    private func bindJoyCon() {
        joyConService.onConfirm = { confirmSelection() }
        joyConService.onBack = { goBack() }
        joyConService.onMenuButton = { cycleSection() }
        joyConService.onHomeButton = { motionService.recenter() }
        joyConService.onDPad = { direction in moveFocus(direction) }
        joyConService.onStick = { _, _ in }
    }

    private func clearJoyConCallbacks() {
        joyConService.onConfirm = nil
        joyConService.onBack = nil
        joyConService.onMenuButton = nil
        joyConService.onHomeButton = nil
        joyConService.onDPad = nil
        joyConService.onStick = nil
    }

    private func confirmSelection() {
        guard selectedVideo == nil, allItems.indices.contains(selectedIndex) else { return }
        let item = allItems[selectedIndex]
        if section == .subscriptions && !channelMode {
            Task { @MainActor in
                await youTubeService.loadChannelVideos(channelID: item.id)
                channelMode = true
                selectedIndex = 0
            }
        } else {
            selectedVideo = item
        }
    }

    private func goBack() {
        if selectedVideo != nil {
            selectedVideo = nil
            return
        }
        if channelMode {
            channelMode = false
            selectedIndex = 0
            Task { @MainActor in await youTubeService.loadSubscriptions() }
            return
        }
        if section != .home {
            activateSection(.home)
        } else {
            selectedIndex = 0
        }
    }

    private func cycleSection() {
        let cases = VRSection.allCases
        guard let current = cases.firstIndex(of: section) else { return }
        activateSection(cases[(current + 1) % cases.count])
    }

    private func activateSection(_ newSection: VRSection) {
        section = newSection
        selectedIndex = 0
        channelMode = false
        selectedVideo = nil
        switch newSection {
        case .home, .trending, .library, .history, .yourVideos, .watchLater, .likedVideos:
            Task { @MainActor in await youTubeService.loadTrending() }
        case .subscriptions:
            Task { @MainActor in await youTubeService.loadSubscriptions() }
        case .search:
            showSearch = true
        }
    }

    private func moveFocus(_ direction: JoyConDirection) {
        guard selectedVideo == nil, !allItems.isEmpty else { return }
        let last = allItems.count - 1
        switch direction {
        case .left:
            selectedIndex = max(0, selectedIndex - gridColumns)
        case .right:
            selectedIndex = min(last, selectedIndex + gridColumns)
        case .up:
            selectedIndex = max(0, selectedIndex - gridColumns)
        case .down:
            selectedIndex = min(last, selectedIndex + gridColumns)
        }
    }

    private func handleStickNavigation() {
        guard selectedVideo == nil, joyConService.isConnected else { return }
        let x = joyConService.stickX
        let y = joyConService.stickY
        guard max(abs(x), abs(y)) > 0.55, Date() >= nextStickMove else { return }
        if abs(y) >= abs(x) {
            moveFocus(y > 0 ? .up : .down)
        } else {
            moveFocus(x > 0 ? .right : .left)
        }
        nextStickMove = Date().addingTimeInterval(0.22)
    }
}

// MARK: - VR player and search

private struct VRPlayerView: View {
    let video: Video
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VideoPlayerView(videoID: video.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            Button("Close", action: onClose)
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .padding()
        }
        .background(.black)
    }
}

private struct VRSearchSheet: View {
    @Binding var text: String
    let onSearch: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Search YouTube") {
                    TextField("Videos, channels, topics…", text: $text, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle("VR Search")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Search") { onSearch(text) }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
