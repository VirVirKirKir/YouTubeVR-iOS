import Foundation
import GameController
import Combine

enum JoyConDirection {
    case up, down, left, right
}

/// Left Joy-Con support via GameController (Bluetooth).
/// The standard extended-gamepad profile is preferred. A polling fallback for
/// physicalInputProfile also supports a lone Joy-Con on newer iOS versions.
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
    private var isListening = false

    // Fallback state for controllers without an extendedGamepad profile.
    private var fallbackProfile: GCPhysicalInputProfile?
    private var fallbackButtons: [String: GCControllerButtonInput] = [:]
    private var fallbackActions: [String: () -> Void] = [:]
    private var fallbackStick: GCControllerDirectionPad?
    private var fallbackTimer: Timer?

    func startListening() {
        guard !isListening else { return }
        isListening = true
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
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
        guard isListening else { return }
        isListening = false
        GCController.stopWirelessControllerDiscovery()
        NotificationCenter.default.removeObserver(self)
        detach()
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
        if let current = controller, current === candidate { return }

        let category = candidate.productCategory
        let vendor = candidate.vendorName ?? ""
        let displayName = vendor.isEmpty ? category : "\(category) · \(vendor)"
        let looksLikeJoyCon = category.localizedCaseInsensitiveContains("joy-con")
            || category.localizedCaseInsensitiveContains("joycon")
            || vendor.localizedCaseInsensitiveContains("nintendo")
        let normalizedCategory = category.lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let isLeft = normalizedCategory.contains("(l)")
            || normalizedCategory.contains("left")
            || normalizedCategory.contains("joy-con-l")
            || normalizedCategory.contains("joycon-l")
            || normalizedCategory.hasSuffix("-l")
        // A lone right Joy-Con is not the requested controller. Prefer a left
        // Joy-Con when both sides are connected, but retain a conventional
        // gamepad as a fallback for devices that do not expose Joy-Con names.
        if looksLikeJoyCon && !isLeft {
            return
        }
        if let current = controller {
            if isLeftJoyCon && !(looksLikeJoyCon && isLeft) { return }
            if current !== candidate && isJoyCon && !looksLikeJoyCon { return }
        }

        stopFallback()
        buttonStates.removeAll()
        pressedButtons = []
        controller = candidate
        isConnected = true
        controllerName = displayName
        isJoyCon = looksLikeJoyCon
        isLeftJoyCon = looksLikeJoyCon && isLeft

        if let gamepad = candidate.extendedGamepad {
            bindGamepad(gamepad)
        } else {
            bindFallback(candidate)
        }
    }

    private func detach() {
        stopFallback()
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

    // MARK: - Standard extended gamepad

    private func bindGamepad(_ gamepad: GCExtendedGamepad?) {
        guard let gamepad else { return }

        gamepad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in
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

        if isJoyCon {
            // A Joy-Con exposes L/ZL through shoulder/trigger elements.
            bindButton(gamepad.leftShoulder, key: "L") { [weak self] in self?.onConfirm?() }
            bindButton(gamepad.leftTrigger, key: "ZL") { [weak self] in self?.onBack?() }
            bindButton(gamepad.rightShoulder, key: "R") { [weak self] in self?.onConfirm?() }
            bindButton(gamepad.rightTrigger, key: "ZR") { [weak self] in self?.onBack?() }
        } else {
            // Conventional gamepad fallback.
            bindButton(gamepad.leftTrigger, key: "L") { [weak self] in self?.onConfirm?() }
            bindButton(gamepad.rightTrigger, key: "ZL") { [weak self] in self?.onBack?() }
        }
        bindButton(gamepad.buttonMenu, key: "minus") { [weak self] in self?.onMenuButton?() }
        bindButton(gamepad.buttonOptions, key: "options") { [weak self] in self?.onMenuButton?() }
        bindButton(gamepad.buttonHome, key: "capture") { [weak self] in self?.onHomeButton?() }
        bindButton(gamepad.leftThumbstickButton, key: "stickClick") { [weak self] in self?.onConfirm?() }
    }

    private func bindButton(_ element: GCControllerButtonInput?, key: String, action: @escaping () -> Void) {
        guard let element else { return }
        element.valueChangedHandler = { [weak self] _, value, pressed in
            Task { @MainActor in
                self?.updateButton(key: key, value: value, pressed: pressed, action: action)
            }
        }
    }

    private func updateButton(key: String, value: Float, pressed: Bool? = nil, action: @escaping () -> Void) {
        let isPressed = pressed ?? (value > 0.5)
        let wasPressed = buttonStates[key] ?? false
        buttonStates[key] = isPressed
        if isPressed {
            pressedButtons.insert(key)
            lastInputAt = Date()
        } else {
            pressedButtons.remove(key)
        }
        if isPressed && !wasPressed {
            action()
        }
    }

    // MARK: - Physical profile fallback (lone Joy-Con)

    private func bindFallback(_ candidate: GCController) {
        guard let profile = candidate.physicalInputProfile else { return }
        fallbackProfile = profile

        let stick = findDPad(in: profile, aliases: ["Left Thumbstick", "Left Stick", "leftThumbstick"])
        let dpad = findDPad(in: profile, aliases: ["Direction Pad", "D-pad", "directionPad"])
        // Some iOS versions expose a lone Joy-Con's stick only as its
        // Direction Pad. In that case use its axes and avoid firing the same
        // navigation twice through both axes and digital button callbacks.
        fallbackStick = stick ?? dpad

        if stick != nil || dpad == nil {
            bindFallbackButton(dpad?.up ?? findButton(in: profile, aliases: ["D-pad Up", "Up"]),
                               key: "dpadUp") { [weak self] in self?.onDPad?(.up) }
            bindFallbackButton(dpad?.down ?? findButton(in: profile, aliases: ["D-pad Down", "Down"]),
                               key: "dpadDown") { [weak self] in self?.onDPad?(.down) }
            bindFallbackButton(dpad?.left ?? findButton(in: profile, aliases: ["D-pad Left", "Left"]),
                               key: "dpadLeft") { [weak self] in self?.onDPad?(.left) }
            bindFallbackButton(dpad?.right ?? findButton(in: profile, aliases: ["D-pad Right", "Right"]),
                               key: "dpadRight") { [weak self] in self?.onDPad?(.right) }
        }

        bindFallbackButton(findButton(in: profile, aliases: ["Left Shoulder", "L", "leftShoulder"]),
                           key: "L") { [weak self] in self?.onConfirm?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Left Trigger", "ZL", "leftTrigger"]),
                           key: "ZL") { [weak self] in self?.onBack?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Right Shoulder", "R", "rightShoulder"]),
                           key: "R") { [weak self] in self?.onConfirm?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Right Trigger", "ZR", "rightTrigger"]),
                           key: "ZR") { [weak self] in self?.onBack?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Button A", "A", "buttonA"]),
                           key: "A") { [weak self] in self?.onConfirm?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Button B", "B", "buttonB"]),
                           key: "B") { [weak self] in self?.onBack?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Options", "Minus", "buttonOptions"]),
                           key: "minus") { [weak self] in self?.onMenuButton?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Menu", "Plus", "buttonMenu"]),
                           key: "menu") { [weak self] in self?.onMenuButton?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Home", "Capture", "buttonHome"]),
                           key: "capture") { [weak self] in self?.onHomeButton?() }
        bindFallbackButton(findButton(in: profile, aliases: ["Left Thumbstick Button", "L3", "leftThumbstickButton"]),
                           key: "stickClick") { [weak self] in self?.onConfirm?() }

        startFallbackTimer()
    }

    private func bindFallbackButton(_ button: GCControllerButtonInput?, key: String, action: @escaping () -> Void) {
        guard let button else { return }
        fallbackButtons[key] = button
        fallbackActions[key] = action
    }

    private func startFallbackTimer() {
        fallbackTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollFallbackInput()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        fallbackTimer = timer
    }

    private func pollFallbackInput() {
        for (key, button) in fallbackButtons {
            guard let action = fallbackActions[key] else { continue }
            updateButton(key: key, value: button.value, pressed: button.isPressed, action: action)
        }
        guard let stick = fallbackStick else { return }
        let x = stick.xAxis.value
        let y = stick.yAxis.value
        if abs(x - stickX) > 0.001 || abs(y - stickY) > 0.001 {
            stickX = x
            stickY = y
            lastInputAt = Date()
            onStick?(x, y)
        }
    }

    private func stopFallback() {
        fallbackTimer?.invalidate()
        fallbackTimer = nil
        fallbackProfile = nil
        fallbackButtons.removeAll()
        fallbackActions.removeAll()
        fallbackStick = nil
    }

    // MARK: - Physical element lookup

    private func findButton(in profile: GCPhysicalInputProfile, aliases: [String]) -> GCControllerButtonInput? {
        for alias in aliases {
            if let button = profile.buttons[alias] { return button }
        }
        for (key, button) in profile.buttons where elementMatches(button, key: key, aliases: aliases) {
            return button
        }
        return nil
    }

    private func findDPad(in profile: GCPhysicalInputProfile, aliases: [String]) -> GCControllerDirectionPad? {
        for alias in aliases {
            if let dpad = profile.dpads[alias] { return dpad }
        }
        for (key, dpad) in profile.dpads where elementMatches(dpad, key: key, aliases: aliases) {
            return dpad
        }
        return nil
    }

    private func elementMatches(_ element: GCControllerElement, key: String, aliases: [String]) -> Bool {
        for alias in aliases {
            if key.caseInsensitiveCompare(alias) == .orderedSame || element.aliases.contains(alias) {
                return true
            }
        }
        return false
    }
}
