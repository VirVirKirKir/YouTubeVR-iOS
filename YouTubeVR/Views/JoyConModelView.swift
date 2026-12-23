import SwiftUI
import SceneKit
import QuartzCore

/// Interactive 3D model of the LEFT Joy-Con (green).
/// The stick tilts and buttons light up in real time with actual Joy-Con input.
struct JoyConModelView: UIViewRepresentable {
    var stickX: Float = 0
    var stickY: Float = 0
    var pressedButtons: Set<String> = []
    var interactive: Bool = true

    func makeUIView(context: Context) -> SCNView {
        let sceneView = SCNView()
        sceneView.scene = context.coordinator.makeScene()
        sceneView.backgroundColor = .clear
        sceneView.allowsCameraControl = interactive
        sceneView.autoenablesDefaultLighting = false
        sceneView.layer.cornerRadius = 20
        sceneView.layer.masksToBounds = true
        return sceneView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.update(stickX: stickX, stickY: stickY, pressedButtons: pressedButtons)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    // MARK: - Scene construction

    final class Coordinator {
        private var stickGroup: SCNNode?
        private var buttonNodes: [String: SCNNode] = [:]
        private var rootNode: SCNNode?

        func makeScene() -> SCNScene {
            let scene = SCNScene()
            let root = SCNNode()
            root.name = "joycon"
            scene.rootNode.addChildNode(root)
            rootNode = root

            // --- Lights ---
            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 0.55
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let key = SCNLight()
            key.type = .directional
            key.intensity = 1.1
            let keyNode = SCNNode()
            keyNode.position = SCNVector3(2, 3, 2)
            keyNode.light = key
            scene.rootNode.addChildNode(keyNode)

            let fill = SCNLight()
            fill.type = .omni
            fill.intensity = 0.5
            let fillNode = SCNNode()
            fillNode.position = SCNVector3(-2, 1, 2)
            fillNode.light = fill
            scene.rootNode.addChildNode(fillNode)

            // --- Materials ---
            let green = SCNMaterial()
            green.diffuse.contents = UIColor(red: 0.10, green: 0.80, blue: 0.30, alpha: 1)
            green.roughness.contents = 0.35
            green.metalness.contents = 0.05

            let greenDark = SCNMaterial()
            greenDark.diffuse.contents = UIColor(red: 0.05, green: 0.55, blue: 0.20, alpha: 1)
            greenDark.roughness.contents = 0.4

            let dark = SCNMaterial()
            dark.diffuse.contents = UIColor(red: 0.12, green: 0.12, blue: 0.13, alpha: 1)
            dark.roughness.contents = 0.5

            let stickCapMat = SCNMaterial()
            stickCapMat.diffuse.contents = UIColor(red: 0.16, green: 0.16, blue: 0.17, alpha: 1)
            stickCapMat.roughness.contents = 0.65

            // --- Body (rounded look: box + cylinder caps) ---
            let body = SCNNode(geometry: SCNBox(width: 1.05, height: 0.30, length: 2.05, chamferRadius: 0.09))
            body.geometry?.materials = [green]
            root.addChildNode(body)

            // Side rail (darker strip along the left edge)
            let rail = SCNNode(geometry: SCNBox(width: 0.10, height: 0.22, length: 1.9, chamferRadius: 0.04))
            rail.geometry?.materials = [greenDark]
            rail.position = SCNVector3(-0.52, 0, 0)
            root.addChildNode(rail)

            // --- Analog stick (top area) ---
            let stick = SCNNode()
            stick.position = SCNVector3(0, 0.15, -0.72)
            root.addChildNode(stick)
            stickGroup = stick

            let stickBase = SCNNode(geometry: SCNCylinder(radius: 0.17, height: 0.05))
            stickBase.geometry?.materials = [dark]
            stickBase.position = SCNVector3(0, 0.02, 0)
            stick.addChildNode(stickBase)

            let shaft = SCNNode(geometry: SCNCylinder(radius: 0.085, height: 0.14))
            shaft.geometry?.materials = [dark]
            shaft.position = SCNVector3(0, 0.10, 0)
            stick.addChildNode(shaft)

            let cap = SCNNode(geometry: SCNCylinder(radius: 0.20, height: 0.07))
            cap.geometry?.materials = [stickCapMat]
            cap.position = SCNVector3(0, 0.19, 0)
            stick.addChildNode(cap)

            let capTop = SCNNode(geometry: SCNCylinder(radius: 0.13, height: 0.03))
            capTop.geometry?.materials = [stickCapMat]
            capTop.position = SCNVector3(0, 0.235, 0)
            stick.addChildNode(capTop)

            // --- D-pad (4 buttons below the stick) ---
            let dpadOffsets: [(String, Float, Float)] = [
                ("dpadUp", 0, -0.10),
                ("dpadDown", 0, 0.10),
                ("dpadLeft", -0.10, 0),
                ("dpadRight", 0.10, 0)
            ]
            for (key, dx, dz) in dpadOffsets {
                let button = makeButton(radius: 0.075, height: 0.045, material: dark)
                button.position = SCNVector3(dx, 0.16, -0.28 + dz)
                root.addChildNode(button)
                buttonNodes[key] = button
            }

            // --- Minus (−) button (top-left) ---
            let minus = makeButton(radius: 0.06, height: 0.04, material: dark)
            minus.position = SCNVector3(-0.38, 0.16, -0.88)
            root.addChildNode(minus)
            buttonNodes["minus"] = minus

            // --- Capture button (bottom) ---
            let capture = makeButton(radius: 0.06, height: 0.04, material: dark)
            capture.position = SCNVector3(0.30, 0.16, 0.82)
            root.addChildNode(capture)
            buttonNodes["capture"] = capture

            // --- L and ZL shoulder buttons (top edge) ---
            let lButton = SCNNode(geometry: SCNBox(width: 0.55, height: 0.07, length: 0.16, chamferRadius: 0.03))
            lButton.geometry?.materials = [greenDark]
            lButton.position = SCNVector3(-0.15, 0.17, -0.95)
            root.addChildNode(lButton)
            buttonNodes["L"] = lButton

            let zlButton = SCNNode(geometry: SCNBox(width: 0.55, height: 0.07, length: 0.16, chamferRadius: 0.03))
            zlButton.geometry?.materials = [greenDark]
            zlButton.position = SCNVector3(-0.15, 0.17, -0.72)
            root.addChildNode(zlButton)
            buttonNodes["ZL"] = zlButton

            // --- LED indicator ---
            let ledMat = SCNMaterial()
            ledMat.diffuse.contents = UIColor(red: 0.2, green: 1.0, blue: 0.4, alpha: 1)
            ledMat.selfIllumination.contents = UIColor(red: 0.0, green: 0.8, blue: 0.2, alpha: 1)
            let led = SCNNode(geometry: SCNBox(width: 0.30, height: 0.02, length: 0.05, chamferRadius: 0.01))
            led.geometry?.materials = [ledMat]
            led.position = SCNVector3(0, 0.155, 0.95)
            root.addChildNode(led)

            // --- Screws (front face corners) ---
            let screwMat = SCNMaterial()
            screwMat.diffuse.contents = UIColor(red: 0.35, green: 0.35, blue: 0.35, alpha: 1)
            screwMat.metalness.contents = 0.8
            screwMat.roughness.contents = 0.3
            for (sx, sz) in [(-0.42, -0.92), (0.42, -0.92), (-0.42, 0.92), (0.42, 0.92)] as [(Float, Float)] {
                let screw = SCNNode(geometry: SCNCylinder(radius: 0.035, height: 0.02))
                screw.geometry?.materials = [screwMat]
                screw.position = SCNVector3(sx, 0.155, sz)
                root.addChildNode(screw)
            }

            // --- Pose + idle animation ---
            root.rotation = SCNVector4(1, 0, 0, -0.35) // tilt back slightly
            let float = SCNAction.sequence([
                .move(by: SCNVector3(0, 0.06, 0), duration: 1.6),
                .move(by: SCNVector3(0, -0.06, 0), duration: 1.6)
            ])
            root.runAction(.repeatForever(float))

            // --- Camera ---
            let cameraNode = SCNNode()
            let camera = SCNCamera()
            camera.usesOrthographicProjection = false
            camera.fieldOfView = 40
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(0, 1.4, 3.4)
            cameraNode.look(at: SCNVector3(0, 0, 0))
            scene.rootNode.addChildNode(cameraNode)

            return scene
        }

        private func makeButton(radius: CGFloat, height: CGFloat, material: SCNMaterial) -> SCNNode {
            let node = SCNNode(geometry: SCNCylinder(radius: radius, height: height))
            node.geometry?.materials = [material]
            return node
        }

        func update(stickX: Float, stickY: Float, pressedButtons: Set<String>) {
            // Tilt the stick with live input (SceneKit vectors use Float components).
            stickGroup?.eulerAngles = SCNVector3(stickY * 0.35, 0, stickX * 0.35)

            // Light up pressed buttons
            for (key, node) in buttonNodes {
                guard let material = node.geometry?.materials.first else { continue }
                if pressedButtons.contains(key) {
                    material.selfIllumination.contents = UIColor(red: 0.3, green: 1.0, blue: 0.5, alpha: 1)
                } else {
                    material.selfIllumination.contents = UIColor.black
                }
            }
        }
    }
}

// MARK: - Controller tab

struct ControllerView: View {
    @EnvironmentObject private var joyConService: JoyConService

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    statusCard

                    JoyConModelView(
                        stickX: joyConService.stickX,
                        stickY: joyConService.stickY,
                        pressedButtons: joyConService.pressedButtons
                    )
                    .frame(height: 320)
                    .padding(.horizontal)

                    inputCard

                    pairingCard
                }
                .padding()
            }
            .navigationTitle("Joy-Con")
        }
    }

    private var statusCard: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(joyConService.isConnected ? Color.green : Color.gray)
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(joyConService.isConnected ? "Connected" : "Not connected")
                    .font(.headline)
                Text(joyConService.isConnected ? joyConService.controllerName : "Pair your left Joy-Con to control the VR menu")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if joyConService.isConnected {
                Label(joyConService.isLeftJoyCon ? "Left Joy-Con" : "Gamepad",
                      systemImage: "gamecontroller.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.green.opacity(0.15), in: Capsule())
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Live input", systemImage: "waveform.path.ecg")
                .font(.headline)

            HStack {
                // Stick position visual
                ZStack {
                    Circle().stroke(.gray.opacity(0.4), lineWidth: 2).frame(width: 90, height: 90)
                    Circle()
                        .fill(Color.green)
                        .frame(width: 26, height: 26)
                        .offset(x: CGFloat(joyConService.stickX) * 30,
                                y: CGFloat(-joyConService.stickY) * 30)
                }
                .frame(width: 110)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Stick: \(String(format: "%.2f", joyConService.stickX)), \(String(format: "%.2f", joyConService.stickY))")
                        .font(.caption.monospaced())
                    Text("Pressed: \(joyConService.pressedButtons.isEmpty ? "—" : joyConService.pressedButtons.sorted().joined(separator: ", "))")
                        .font(.caption.monospaced())
                    Text("Move the stick and press buttons — the 3D model reacts in real time.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private var pairingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("How to pair the left Joy-Con", systemImage: "bluetooth")
                .font(.headline)
            Text("""
            1. Hold the SYNC button on top of the left Joy-Con until the LEDs flash.
            2. Open iOS Settings → Bluetooth and tap "Joy-Con (L)".
            3. Come back here — the green 3D model will start reacting to your inputs.
            4. In VR mode: stick / D-pad moves the menu focus, L selects, ZL goes back, − opens the menu, capture recenters the view.
            """)
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
