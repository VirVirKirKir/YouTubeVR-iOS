import SwiftUI
import CoreMotion

/// The VR layout is deliberately built like the YouTube VR screen: a dark
/// virtual room, navigation on the left, the current video in the center and
/// recommendations on the right. It is rendered in SwiftUI so the layout stays
/// crisp in both eyes instead of becoming a grid of SceneKit cards.
struct VRMenuContentView: View {
    var items: [Video]
    var selectedIndex: Int
    var section: VRSection
    var quaternion: CMQuaternion
    var stereoMode: Bool
    var isTracking: Bool
    var isControllerConnected: Bool
    var statusMessage: String?
    var onSelectSection: (VRSection) -> Void
    var onSelectItem: (Int) -> Void
    var onOpenVideo: (Video) -> Void
    var onSearch: () -> Void
    var onRecenter: () -> Void
    var onToggleStereo: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let useStereo = stereoMode && geometry.size.width > geometry.size.height * 1.15
            if useStereo {
                HStack(spacing: 8) {
                    makeEye()
                    makeEye()
                }
                .padding(8)
            } else {
                makeEye()
                    .padding(8)
            }
        }
        .background(Color.black)
        .rotation3DEffect(headRotation.angle, axis: headRotation.axis, perspective: 0.35)
    }

    private func makeEye() -> some View {
        VRMenuEye(content: VRMenuContent(
            items: items,
            selectedIndex: selectedIndex,
            section: section,
            isTracking: isTracking,
            isControllerConnected: isControllerConnected,
            statusMessage: statusMessage,
            onSelectSection: onSelectSection,
            onSelectItem: onSelectItem,
            onOpenVideo: onOpenVideo,
            onSearch: onSearch,
            onRecenter: onRecenter,
            onToggleStereo: onToggleStereo
        ))
    }

    private var headRotation: HeadRotation {
        let q = quaternion
        let norm = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
        guard norm > 0.0001 else {
            return HeadRotation(angle: .zero, axis: (0, 0, 1))
        }
        var x = q.x / norm
        var y = q.y / norm
        var z = q.z / norm
        var w = q.w / norm
        if w < 0 {
            x = -x
            y = -y
            z = -z
            w = -w
        }
        w = max(-1, min(1, w))
        let angle = 2 * acos(w)
        let sinHalf = sqrt(max(0, 1 - w * w))
        guard sinHalf > 0.0001 else {
            return HeadRotation(angle: .zero, axis: (0, 0, 1))
        }
        return HeadRotation(
            angle: Angle(radians: angle),
            axis: (CGFloat(x / sinHalf), CGFloat(y / sinHalf), CGFloat(z / sinHalf))
        )
    }

    private struct HeadRotation {
        let angle: Angle
        let axis: (x: CGFloat, y: CGFloat, z: CGFloat)
    }
}

/// Scales one fixed-design eye to the available space while preserving the
/// proportions of the reference layout.
private struct VRMenuEye<Content: View>: View {
    let content: Content

    var body: some View {
        GeometryReader { geometry in
            // The reference menu floats inside a large, dark eye/room rather
            // than filling the complete eye with a grid of cards.
            let scale = max(0.1, min(geometry.size.width / 870, geometry.size.height / 560))
            ZStack {
                RoundedRectangle(cornerRadius: 76)
                    .fill(Color(red: 0.055, green: 0.065, blue: 0.080))
                RoundedRectangle(cornerRadius: 76)
                    .stroke(Color.white.opacity(0.035), lineWidth: 1)
                content
                    .scaleEffect(scale)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 76))
        }
    }
}

private struct VRMenuContent: View {
    var items: [Video]
    var selectedIndex: Int
    var section: VRSection
    var isTracking: Bool
    var isControllerConnected: Bool
    var statusMessage: String?
    var onSelectSection: (VRSection) -> Void
    var onSelectItem: (Int) -> Void
    var onOpenVideo: (Video) -> Void
    var onSearch: () -> Void
    var onRecenter: () -> Void
    var onToggleStereo: () -> Void

    private let recommendationsPerPage = 5

    private var currentItem: Video? {
        guard items.indices.contains(selectedIndex) else { return items.first }
        return items[selectedIndex]
    }

    private var recommendationStart: Int {
        (selectedIndex / recommendationsPerPage) * recommendationsPerPage
    }

    private var recommendationItems: [Video] {
        let start = min(recommendationStart, items.count)
        return Array(items.dropFirst(start).prefix(recommendationsPerPage))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            HStack(alignment: .top, spacing: 12) {
                leftNavigation
                    .frame(width: 135)
                centerColumn
                    .frame(width: 290)
                recommendations
                    .frame(width: 215)
            }
            .frame(height: 315)
            bottomBar
        }
        .padding(14)
        .frame(width: 700, height: 420)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button(action: { onSelectSection(.home) }) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            YouTubeLogo()
            Spacer()
            Button(action: onSearch) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            Image(systemName: "person.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(Color(white: 0.65))
        }
        .frame(height: 34)
    }

    private var leftNavigation: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(VRSection.allCases, id: \.self) { item in
                navigationRow(item)
            }
            Spacer(minLength: 2)
            Text(isControllerConnected ? "Left Joy-Con connected" : "Pair left Joy-Con in Bluetooth")
                .font(.system(size: 8))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .padding(.horizontal, 6)
            if let statusMessage, !statusMessage.isEmpty {
                Text(statusMessage)
                    .font(.system(size: 8))
                    .foregroundStyle(.orange)
                    .lineLimit(3)
                    .padding(.horizontal, 6)
            }
        }
        .frame(height: 315, alignment: .top)
    }

    private func navigationRow(_ item: VRSection) -> some View {
        Button(action: { onSelectSection(item) }) {
            HStack(spacing: 7) {
                Image(systemName: icon(for: item))
                    .frame(width: 14)
                    .font(.system(size: 11))
                Text(item.rawValue)
                    .font(.system(size: 10, weight: item == section ? .semibold : .regular))
                    .lineLimit(1)
                Spacer()
                if item == section {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 4, height: 4)
                }
            }
            .frame(height: 23)
            .padding(.horizontal, 6)
            .background(
                item == section ? Color.red.opacity(0.24) : Color.clear,
                in: RoundedRectangle(cornerRadius: 5)
            )
            .foregroundStyle(item == section ? .white : Color(white: 0.72))
        }
        .buttonStyle(.plain)
    }

    private func icon(for item: VRSection) -> String {
        switch item {
        case .home: return "house"
        case .trending: return "flame"
        case .subscriptions: return "play.rectangle.stack"
        case .library: return "folder"
        case .history: return "clock"
        case .yourVideos: return "video"
        case .watchLater: return "bookmark"
        case .likedVideos: return "heart"
        case .search: return "magnifyingglass"
        }
    }

    private var centerColumn: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack {
                if let item = currentItem {
                    thumbnail(item.thumbnailURL, height: 165)
                    Color.black.opacity(0.18)
                    Button(action: { onOpenVideo(item) }) {
                        ZStack {
                            Circle()
                                .fill(Color.black.opacity(0.58))
                                .frame(width: 42, height: 42)
                            Image(systemName: "play.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(.white)
                                .offset(x: 1)
                        }
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.black.opacity(0.35)
                    Text("No videos")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 165)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            Text(currentItem?.title ?? "YouTube VR")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
            Text(currentItem?.channelTitle ?? "")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(height: 315, alignment: .top)
    }

    private var recommendations: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Up next")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.leading, 3)
            ForEach(Array(recommendationItems.enumerated()), id: \.element.id) { offset, item in
                let index = recommendationStart + offset
                Button(action: { onSelectItem(index) }) {
                    HStack(spacing: 7) {
                        thumbnail(item.thumbnailURL, height: 43)
                            .frame(width: 76)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.system(size: 9, weight: .semibold))
                                .lineLimit(2)
                            Text(item.channelTitle)
                                .font(.system(size: 8))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(3)
                    .background(
                        index == selectedIndex ? Color.red.opacity(0.25) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 5)
                    )
                    .foregroundStyle(index == selectedIndex ? .white : Color(white: 0.78))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 315, alignment: .top)
    }

    private var bottomBar: some View {
        VStack(spacing: 5) {
            HStack(spacing: 15) {
                Button(action: { onSelectItem(max(0, selectedIndex - 1)) }) {
                    Image(systemName: "gobackward")
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                Button(action: {
                    if let item = currentItem { onOpenVideo(item) }
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.16))
                            .frame(width: 25, height: 25)
                        Image(systemName: "play.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.white)
                            .offset(x: 1)
                    }
                }
                .buttonStyle(.plain)
                Button(action: onRecenter) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                Button(action: onToggleStereo) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                Spacer()
                Text(isTracking ? "Head tracking on" : "Motion unavailable")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Text("1:00")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.25))
                        Capsule()
                            .fill(Color.red)
                            .frame(width: geometry.size.width * 0.35)
                    }
                }
                .frame(height: 3)
                Text("3:33")
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(height: 43)
    }

    private func thumbnail(_ url: URL?, height: CGFloat) -> some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            case .failure:
                Color.gray.opacity(0.25)
            case .empty:
                Color.gray.opacity(0.18)
                    .overlay(ProgressView().scaleEffect(0.6))
            @unknown default:
                Color.gray.opacity(0.18)
            }
        }
        .frame(height: height)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }
}

private struct YouTubeLogo: View {
    var body: some View {
        HStack(spacing: 3) {
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.red)
                    .frame(width: 20, height: 13)
                Image(systemName: "play.fill")
                    .font(.system(size: 7))
                    .foregroundStyle(.white)
                    .offset(x: 1)
            }
            Text("YouTube")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
        }
    }
}
