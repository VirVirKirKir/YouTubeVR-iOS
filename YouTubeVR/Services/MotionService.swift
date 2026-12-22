import Foundation
import CoreMotion
import Combine

/// Head tracking via CoreMotion device motion.
/// Publishes the rotation of the device relative to the "recentered" orientation
/// as a quaternion that VR views use to rotate the virtual world.
@MainActor
final class MotionService: ObservableObject {
    /// Rotation to apply to the virtual world (device space).
    /// Identity right after `recenter()`.
    @Published var displayQuaternion = CMQuaternion(x: 0, y: 0, z: 0, w: 1)
    @Published var isTracking = false
    @Published var isMotionAvailable = false

    private let manager = CMMotionManager()
    private var baseQuaternion = CMQuaternion(x: 0, y: 0, z: 0, w: 1)
    private var currentQuaternion = CMQuaternion(x: 0, y: 0, z: 0, w: 1)
    private var hasBase = false
    private var hasReceivedMotion = false

    init() {
        isMotionAvailable = manager.isDeviceMotionAvailable
    }

    func start() {
        guard manager.isDeviceMotionAvailable, !isTracking else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        hasBase = false
        hasReceivedMotion = false
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let motion = motion else { return }
            let q = motion.attitude.quaternion
            Task { @MainActor in
                self?.handle(quaternion: q)
            }
        }
        isTracking = true
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        isTracking = false
    }

    /// Makes the current head orientation the "forward" direction.
    func recenter() {
        guard hasReceivedMotion else {
            displayQuaternion = CMQuaternion(x: 0, y: 0, z: 0, w: 1)
            return
        }
        baseQuaternion = currentQuaternion
        hasBase = true
        displayQuaternion = CMQuaternion(x: 0, y: 0, z: 0, w: 1)
    }

    private func handle(quaternion: CMQuaternion) {
        currentQuaternion = quaternion
        hasReceivedMotion = true
        if !hasBase {
            baseQuaternion = quaternion
            hasBase = true
        }
        // World must stay fixed in space: rotate it by the inverse of the head rotation.
        // q_display = conj(q_current) * q_base
        displayQuaternion = Self.multiply(Self.conjugate(quaternion), baseQuaternion)
    }

    // MARK: - Quaternion math (Hamilton product)

    static func conjugate(_ q: CMQuaternion) -> CMQuaternion {
        CMQuaternion(x: -q.x, y: -q.y, z: -q.z, w: q.w)
    }

    static func multiply(_ a: CMQuaternion, _ b: CMQuaternion) -> CMQuaternion {
        CMQuaternion(
            x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
            w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
        )
    }
}

// MARK: - 3x3 matrix helpers (used to build the VR world transform)

struct Mat3 {
    /// Row-major 3x3 matrix.
    var m: [Double]

    static func identity() -> Mat3 { Mat3(m: [1, 0, 0, 0, 1, 0, 0, 0, 1]) }

    static func fromQuaternion(_ q: CMQuaternion) -> Mat3 {
        let x = q.x, y = q.y, z = q.z, w = q.w
        return Mat3(m: [
            1 - 2 * (y * y + z * z), 2 * (x * y - z * w),     2 * (x * z + y * w),
            2 * (x * y + z * w),     1 - 2 * (x * x + z * z), 2 * (y * z - x * w),
            2 * (x * z - y * w),     2 * (y * z + x * w),     1 - 2 * (x * x + y * y)
        ])
    }

    func transposed() -> Mat3 {
        Mat3(m: [m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]])
    }

    func multiplied(by other: Mat3) -> Mat3 {
        var r = [Double](repeating: 0, count: 9)
        for row in 0..<3 {
            for col in 0..<3 {
                var sum = 0.0
                for k in 0..<3 {
                    sum += m[row * 3 + k] * other.m[k * 3 + col]
                }
                r[row * 3 + col] = sum
            }
        }
        return Mat3(m: r)
    }

    static func rotationX(degrees: Double) -> Mat3 {
        let a = degrees * .pi / 180
        let c = cos(a), s = sin(a)
        return Mat3(m: [1, 0, 0, 0, c, -s, 0, s, c])
    }

    static func rotationY(degrees: Double) -> Mat3 {
        let a = degrees * .pi / 180
        let c = cos(a), s = sin(a)
        return Mat3(m: [c, 0, s, 0, 1, 0, -s, 0, c])
    }

    static func rotationZ(degrees: Double) -> Mat3 {
        let a = degrees * .pi / 180
        let c = cos(a), s = sin(a)
        return Mat3(m: [c, -s, 0, s, c, 0, 0, 0, 1])
    }
}
