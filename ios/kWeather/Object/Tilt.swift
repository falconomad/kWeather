import CoreMotion
import UIKit

/// Which way is down on the screen. The sensor only runs while something wet or snowy is on screen.
@MainActor
final class Tilt {
    static let shared = Tilt()
    private let sensor = CMMotionManager()
    private var isWanted = false
    /// How far the rain leans on screen, smoothed: -1 to the left, 1 to the right.
    private(set) var lean = 0.0

    func settle(_ target: Double, _ dt: Double) { lean += (target - lean) * min(1, dt * 7) }

    func want(_ on: Bool) {
        guard on != isWanted else { return }
        isWanted = on
        guard sensor.isDeviceMotionAvailable else { return }
        if on {
            sensor.deviceMotionUpdateInterval = 1 / 20
            sensor.startDeviceMotionUpdates()
        } else {
            sensor.stopDeviceMotionUpdates()
        }
    }

    /// Right and down are positive. Lying flat gives a short arrow, and the simulator always says straight down.
    func down(for orientation: UIInterfaceOrientation) -> SIMD2<Double> {
        guard let g = sensor.deviceMotion?.gravity else { return SIMD2(0, 1) }
        switch orientation {
        case .landscapeLeft: return SIMD2(g.y, g.x)
        case .landscapeRight: return SIMD2(-g.y, -g.x)
        case .portraitUpsideDown: return SIMD2(-g.x, g.y)
        default: return SIMD2(g.x, -g.y)
        }
    }
}
