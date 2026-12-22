import SwiftUI
import CoreMotion

enum VRSection: String, CaseIterable {
    case home = "Home"
    case trending = "Trending"
    case subscriptions = "Subscriptions"
    case search = "Search"
}

/// VR-first YouTube browser. The SceneKit menu reacts to CoreMotion and the
/// left Joy-Con; the same data source powers the ordinary 2D Home tab.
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
    @State private var showHelp = false

    private let cardsPerPage = 6
    private let gridColumns = 3

    // MARK: - Content

    private var allItems: [Video] {
        if section == .subscriptions && !channelMode {
            return youTubeService.channels.map { channel in
                Video(
                    id: channel.id,
                    title: channel.title,
                    channelTitle: "Channel",
                    thumbnailURL: channel.thumbnailURL
                        ?? URL(string: "https://i.ytimg.com/vi/aqz-KE-bpKQ/hqdefault.jpg")!
                )
            }
        }
        return youTubeService.videos
    }

    private var pageStart: Int {
        (selectedIndex / cardsPerPage) * cardsPerPage
    }

    private var visibleItems: [Video] {
        let start = min(pageStart, allItems.count)
        return Array(allItems.dropFirst(start).prefix(cardsPerPage))
    }

    private var visibleSelectedIndex: Int {
        max(0, selectedIndex - pageStart)
    }

    private var sceneTitle: String {
        if channelMode { return "Channel videos" }
        switch section {
        case .home: return "YouTube VR · Home"
        case .trending: return "YouTube VR · Trending"
        case .subscriptions: return "Your subscriptions"
        case .search: return "YouTube VR · Search"
        }
    }

    private var sceneSubtitle: String {
        if let message = youTubeService.errorMessage, !message.isEmpty {
            return message
        }
        if allItems.isEmpty {
            return "No items yet — add an API key or sign in with Google"
        }
        return "\(allItems.count) items · \(motionService.isTracking ? "head tracking on" : "head tracking off")"
    }

    // MARK: - View

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let video = selectedVideo {
                VRPlayerView(video: video) {
                    selectedVideo = nil
                }
            } else {
                sceneView

                VStack {
                    HStack(spacing: 12) {
                        Label(motionService.isTracking ? "Head tracking" : "Motion unavailable",
                              systemImage: motionService.isTracking ? "location.fill" : "location.slash.fill")
                            .font(.caption.bold())
                        Spacer()
                        Button("Recenter") { motionService.recenter() }
                            .buttonStyle(.bordered)
                        Button(stereoMode ? "Mono" : "Stereo") {
                            stereoMode.toggle()
                            AppSettings.stereoMode = stereoMode
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding()

                    Spacer()

                    if let message = youTubeService.errorMessage, !message.isEmpty {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.center)
                            .padding(8)
                            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
                            .padding(.horizontal)
                    }

                    if showHelp {
                        Text("Stick / D-pad: move focus\nL or stick click: open\nZL: back\n−: next section\nCapture: recenter")
                            .font(.caption)
                            .multilineTextAlignment(.leading)
                            .padding()
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                            .padding()
                    }

                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 5) {
                            Label(joyConService.isConnected ? joyConService.controllerName : "Pair left Joy-Con in Bluetooth settings",
                                  systemImage: "gamecontroller.fill")
                                .font(.caption.bold())
                            Text("L / stick click: select   ZL: back   −: section   Capture: recenter")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))

                        Spacer()

                        if joyConService.isLeftJoyCon {
                            JoyConModelView(
                                stickX: joyConService.stickX,
                                stickY: joyConService.stickY,
                                pressedButtons: joyConService.pressedButtons,
                                interactive: false
                            )
                            .frame(width: 105, height: 135)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .allowsHitTesting(false)
                        }
                    }
                    .padding()
                }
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

    @ViewBuilder
    private var sceneView: some View {
        if stereoMode {
            HStack(spacing: 2) {
                vrScene(eyeOffset: -0.07)
                vrScene(eyeOffset: 0.07)
            }
        } else {
            vrScene(eyeOffset: 0)
        }
    }

    private func vrScene(eyeOffset: Float) -> some View {
        VRMenuSceneView(
            quaternion: motionService.displayQuaternion,
            title: sceneTitle,
            subtitle: sceneSubtitle,
            items: visibleItems,
            selectedIndex: visibleSelectedIndex,
            eyeOffset: eyeOffset
        )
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
            return
        }
        showHelp.toggle()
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
        case .home, .trending:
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
            selectedIndex = max(0, selectedIndex - 1)
        case .right:
            selectedIndex = min(last, selectedIndex + 1)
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
