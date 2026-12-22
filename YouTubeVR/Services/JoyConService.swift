import Foundation
import GameController
import Combine

enum JoyConDirection {
    case up, down, left, right
}

/// Left Joy-Con support via the GameController framework (Bluetooth).
/// iOS exposes a single Joy-Con as a standard gamepad:
///   left stick  -> cursor / focus movement
///   D-pad       -> focus movement
///   L button    -> confirm / select   (leftTrigger)
///   ZL button   -> back               (rightTrigger)
///   minus (−)   -> menu toggle        (buttonMenu)
///   capture     -> recenter head view (buttonHome)
///   stick click -> confirm            (leftStick.button)
@MainActor
final class JoyConService: ObservableObject {
    @Published var isConnected = false
    @Published var controllerName = ""
    @Published var isLeftJoyCon = false
    @Published var isJoyCon = false
    @Published var stickX: Float = 0
    @Published var stickY: Float = 0
    @Published var pressedButtons: Set<String> = []
    @Published var lastInputAt = Date()

    // Action callbacks (wired by the VR view while it is on screen)
    var onConfirm: (() -> Void)?
    var onBack: (() -> Void)?
    var onMenuButton: (() -> Void)?
    var onHomeButton: (() -> Void)?
    var onDPad: ((JoyConDirection) -> Void)?
    var onStick: ((Float, Float) -> Void)?

    private var controller: GCController?
    private var buttonStates: [String: Bool] = [:]
    private var cancellables = Set<AnyCancellable>()

    func startListening() {
        GCController.startWirelessControllerDiscovery()
        NotificationCenter.default.addObserver(
            self, selector: #selector(controllersDidConnect),
            name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(controllersDidDisconnect),
            name: .GCControllerDidDisconnect, object: nil)
        for controller in GCController.controllers() {
            attach(controller)
        }
    }

    func stopListening() {
        GCController.stopWirelessControllerDiscovery()
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Controller discovery

    @objc private func controllersDidConnect(_ notification: Notification) {
        guard let controller = notification.object as? GCController else { return }
        attach(controller)
    }

    @objc private func controllersDidDisconnect(_ notification: Notification) {
        guard let controller = notification.object as? GCController else { return }
        if controller == self.controller {
            detach()
        }
    }

    private func attach(_ candidate: GCController) {
        let name = candidate.name
        let vendor = candidate.vendorName ?? ""
        let looksLikeJoyCon = name.localizedCaseInsensitiveContains("joy-con")
            || vendor.localizedCaseInsensitiveContains("nintendo")
        let isLeft = name.localizedCaseInsensitiveContains("(L)")
            || name.localizedCaseInsensitiveContains("left")

        // Prefer a left Joy-Con; accept any Joy-Con; accept any gamepad as fallback.
        if let current = controller {
            let currentIsLeft = isLeftJoyCon
            if currentIsLeft && !isLeft { return }        // keep the left one
            if !looksLikeJoyCon && currentIsLeft { return }
        }
        if controller != nil && !looksLikeJoyCon && !isLeft { return }

        controller = candidate
        isConnected = true
        controllerName = name
        isJoyCon = looksLikeJoyCon
        isLeftJoyCon = isLeft
        bindGamepad(candidate.extendedGamepad)
    }

    private func detach() {
        controller = nil
        isConnected = false
        controllerName = ""
        isLeftJoyCon = false
        isJoyCon = false
        stickX = 0
        stickY = 0
        pressedButtons = []
        buttonStates = [:]
    }

    // MARK: - Input binding

    private func bindGamepad(_ gamepad: GCExtendedGamepad?) {
        guard let gamepad else { return }

        gamepad.leftStick.valueChangedHandler = { [weak self] _, x, y in
            Task { @MainActor in
                guard let self else { return }
                self.stickX = x
                self.stickY = y
                self.lastInputAt = Date()
                self.onStick?(x, y)
            }
        }

        bindButton(gamepad.dpad.up, key: "dpadUp") { [weak self] in self?.onDPad?(.up) }
        bindButton(gamepad.dpad.down, key: "dpadDown") { [weak self] in self?.onDPad?(.down) }
        bindButton(gamepad.dpad.left, key: "dpadLeft") { [weak self] in self?.onDPad?(.left) }
        bindButton(gamepad.dpad.right, key: "dpadRight") { [weak self] in self?.onDPad?(.right) }

        // L button (left shoulder on a left Joy-Con)
        bindButton(gamepad.leftTrigger, key: "L") { [weak self] in self?.onConfirm?() }
        // ZL button
        bindButton(gamepad.rightTrigger, key: "ZL") { [weak self] in self?.onBack?() }
        // minus (−)
        bindButton(gamepad.buttonMenu, key: "minus") { [weak self] in self?.onMenuButton?() }
        // capture button
        bindButton(gamepad.buttonHome, key: "capture") { [weak self] in self?.onHomeButton?() }
        // stick click
        bindButton(gamepad.leftStick.button, key: "stickClick") { [weak self] in self?.onConfirm?() }
    }

    private func bindButton(_ element: GCGamepadElement?, key: String, action: @escaping () -> Void) {
        guard let element else { return }
        element.valueChangedHandler = { [weak self] _, value in
            Task { @MainActor in
                guard let self else { return }
                let pressed = value > 0.5
                let wasPressed = self.buttonStates[key] ?? false
                self.buttonStates[key] = pressed
                if pressed {
                    self.pressedButtons.insert(key)
                    self.lastInputAt = Date()
                } else {
                    self.pressedButtons.remove(key)
                }
                if pressed && !wasPressed {
                    action()
                }
            }
        }
    }
}
