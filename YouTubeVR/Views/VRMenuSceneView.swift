import SwiftUI
import SceneKit
import CoreMotion
import UIKit

/// SceneKit backdrop for the VR menu. The world node is rotated by the inverse
/// device rotation supplied by MotionService, so the menu stays fixed in space.
struct VRMenuSceneView: UIViewRepresentable {
    var quaternion: CMQuaternion
    var title: String
    var subtitle: String
    var items: [Video]
    var selectedIndex: Int
    var eyeOffset: Float = 0

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.makeScene()
        view.backgroundColor = .black
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.preferredFramesPerSecond = 60
        context.coordinator.update(
            quaternion: quaternion,
            title: title,
            subtitle: subtitle,
            items: items,
            selectedIndex: selectedIndex,
            eyeOffset: eyeOffset
        )
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.update(
            quaternion: quaternion,
            title: title,
            subtitle: subtitle,
            items: items,
            selectedIndex: selectedIndex,
            eyeOffset: eyeOffset
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        private var world: SCNNode?
        private var cameraNode: SCNNode?
        private var headerNode: SCNNode?
        private var subtitleNode: SCNNode?
        private var cardBackgrounds: [SCNNode] = []
        private var cardTitleNodes: [SCNNode] = []
        private var cardChannelNodes: [SCNNode] = []
        private var contentSignature = ""

        func makeScene() -> SCNScene {
            let scene = SCNScene()
            let world = SCNNode()
            scene.rootNode.addChildNode(world)
            self.world = world

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 0.8
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let key = SCNLight()
            key.type = .directional
            key.intensity = 1.0
            let keyNode = SCNNode()
            keyNode.position = SCNVector3(2, 3, 4)
            keyNode.light = key
            scene.rootNode.addChildNode(keyNode)

            // Dark virtual room / backdrop.
            let backdrop = SCNNode(geometry: SCNPlane(width: 8, height: 5))
            backdrop.position = SCNVector3(0, 0, -0.35)
            backdrop.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.025, green: 0.025, blue: 0.035, alpha: 1)
            backdrop.geometry?.firstMaterial?.lightingModel = .constant
            world.addChildNode(backdrop)

            headerNode = makeTextNode(fontSize: 54, color: .white)
            headerNode?.position = SCNVector3(-3.1, 1.75, 0.05)
            if let node = headerNode {
                world.addChildNode(node)
            }

            subtitleNode = makeTextNode(fontSize: 25, color: UIColor(white: 0.75, alpha: 1))
            subtitleNode?.position = SCNVector3(-3.1, 1.35, 0.05)
            if let node = subtitleNode {
                world.addChildNode(node)
            }

            // Six large cards: three columns by two rows, like a VR video shelf.
            let xs: [Float] = [-1.65, 0, 1.65]
            let ys: [Float] = [0.45, -0.65]
            for row in 0..<2 {
                for column in 0..<3 {
                    let card = makeCard()
                    card.node.position = SCNVector3(xs[column], ys[row], 0)
                    world.addChildNode(card.node)
                    cardBackgrounds.append(card.background)
                    cardTitleNodes.append(card.title)
                    cardChannelNodes.append(card.channel)
                }
            }

            let footer = makeTextNode(fontSize: 22, color: UIColor(white: 0.65, alpha: 1))
            footer.position = SCNVector3(-3.1, -1.65, 0.05)
            setText(footer, "L / stick click: select    ZL: back    −: section    Capture: recenter", fontSize: 22, color: UIColor(white: 0.65, alpha: 1), maxWidth: 6.8)
            world.addChildNode(footer)

            let cameraNode = SCNNode()
            let camera = SCNCamera()
            camera.fieldOfView = 52
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(0, 0, 5.2)
            cameraNode.look(at: SCNVector3(0, 0, 0))
            scene.rootNode.addChildNode(cameraNode)
            self.cameraNode = cameraNode

            return scene
        }

        private func makeCard() -> (node: SCNNode, background: SCNNode, title: SCNNode, channel: SCNNode) {
            let node = SCNNode()
            let background = SCNNode(geometry: SCNPlane(width: 1.42, height: 0.88))
            background.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1)
            background.geometry?.firstMaterial?.lightingModel = .constant
            node.addChildNode(background)

            // Red accent strip makes the cards recognizable as YouTube cards.
            let accent = SCNNode(geometry: SCNPlane(width: 1.42, height: 0.08))
            accent.position = SCNVector3(0, 0.40, 0.02)
            accent.geometry?.firstMaterial?.diffuse.contents = UIColor.red
            accent.geometry?.firstMaterial?.lightingModel = .constant
            node.addChildNode(accent)

            let title = makeTextNode(fontSize: 27, color: .white)
            title.position = SCNVector3(-0.60, 0.10, 0.04)
            node.addChildNode(title)

            let channel = makeTextNode(fontSize: 21, color: UIColor(white: 0.72, alpha: 1))
            channel.position = SCNVector3(-0.60, -0.22, 0.04)
            node.addChildNode(channel)

            return (node, background, title, channel)
        }

        private func makeTextNode(fontSize: CGFloat, color: UIColor) -> SCNNode {
            let node = SCNNode()
            setText(node, "", fontSize: fontSize, color: color)
            return node
        }

        private func setText(_ node: SCNNode?, _ value: String, fontSize: CGFloat, color: UIColor, maxWidth: CGFloat? = nil) {
            guard let node else { return }
            let text = SCNText(string: value, extrusionDepth: 0)
            text.font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
            text.firstMaterial?.diffuse.contents = color
            text.firstMaterial?.lightingModel = .constant
            text.firstMaterial?.isDoubleSided = true
            node.geometry = text

            // SCNText uses font-point geometry. Scale it into the small world
            // occupied by the menu cards and shrink long labels to fit.
            let baseScale: CGFloat = 0.018
            var scale = baseScale
            if let maxWidth, !value.isEmpty {
                let estimatedWidth = CGFloat(value.count) * fontSize * 0.52 * baseScale
                if estimatedWidth > maxWidth {
                    scale = baseScale * (maxWidth / estimatedWidth)
                }
            }
            node.scale = SCNVector3(Float(scale), Float(scale), Float(scale))
        }

        func update(quaternion: CMQuaternion,
                    title: String,
                    subtitle: String,
                    items: [Video],
                    selectedIndex: Int,
                    eyeOffset: Float) {
            world?.rotation = quaternionToRotation(quaternion)
            cameraNode?.position = SCNVector3(eyeOffset, 0, 5.2)
            cameraNode?.look(at: SCNVector3(0, 0, 0))

            let signature = "\(title)|\(subtitle)|\(selectedIndex)|" + items.map { "\($0.id):\($0.title)" }.joined(separator: "|")
            guard signature != contentSignature else { return }
            contentSignature = signature

            setText(headerNode, shortened(title, 42), fontSize: 54, color: .white, maxWidth: 7.0)
            setText(subtitleNode, shortened(subtitle, 70), fontSize: 25, color: UIColor(white: 0.75, alpha: 1), maxWidth: 7.0)

            for index in 0..<6 {
                guard index < items.count else {
                    cardBackgrounds[index].isHidden = true
                    cardTitleNodes[index].isHidden = true
                    cardChannelNodes[index].isHidden = true
                    continue
                }
                let item = items[index]
                cardBackgrounds[index].isHidden = false
                cardTitleNodes[index].isHidden = false
                cardChannelNodes[index].isHidden = false
                cardBackgrounds[index].geometry?.firstMaterial?.diffuse.contents = index == selectedIndex
                    ? UIColor(red: 0.65, green: 0.05, blue: 0.08, alpha: 1)
                    : UIColor(red: 0.12, green: 0.12, blue: 0.14, alpha: 1)
                setText(cardTitleNodes[index], shortened(item.title, 25), fontSize: 27, color: .white, maxWidth: 1.25)
                setText(cardChannelNodes[index], shortened(item.channelTitle, 28), fontSize: 21, color: UIColor(white: 0.72, alpha: 1), maxWidth: 1.25)
            }
        }

        private func shortened(_ value: String, _ limit: Int) -> String {
            value.count > limit ? String(value.prefix(limit - 1)) + "…" : value
        }

        private func quaternionToRotation(_ q: CMQuaternion) -> SCNVector4 {
            let norm = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
            guard norm > 0.0001 else { return SCNVector4(0, 0, 1, 0) }
            var x = q.x / norm
            var y = q.y / norm
            var z = q.z / norm
            var w = q.w / norm
            // Use the shortest equivalent rotation (q and -q are identical).
            if w < 0 {
                x = -x; y = -y; z = -z; w = -w
            }
            w = max(-1, min(1, w))
            let angle = 2 * acos(w)
            let sinHalf = sqrt(max(0, 1 - w * w))
            guard sinHalf > 0.0001 else { return SCNVector4(0, 0, 1, 0) }
            return SCNVector4(Float(x / sinHalf), Float(y / sinHalf), Float(z / sinHalf), Float(angle))
        }
    }
}
