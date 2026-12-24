import MetalKit
import SwiftUI
import UIKit

/// Water drops on the glass, above the whole app. It sleeps until something splashes.
struct GlassView: UIViewRepresentable {
    var feed: GlassFeed
    var sky: Sky
    /// Nobody sees the glass. The drops wait.
    var isAsleep = false

    func makeUIView(context: Context) -> GlassMetalView {
        let view = GlassMetalView()
        view.feed = feed
        feed.splash = { [weak view] point, direction, count in view?.splash(from: point, direction: direction, count: count) }
        return view
    }

    func updateUIView(_ view: GlassMetalView, context: Context) {
        view.sky = sky
        view.isAsleep = isAsleep
    }
    static func dismantleUIView(_ view: GlassMetalView, coordinator: ()) { view.isPaused = true }
}

final class GlassMetalView: Canvas3D, MTKViewDelegate {
    var sky = Sky(top: .zero, bottom: .one, daylight: 1)
    var feed: GlassFeed?
    var isAsleep = false {
        didSet {
            guard isAsleep != oldValue, !drops.isEmpty else { return }
            last = CACurrentMediaTime()
            isPaused = isAsleep
        }
    }

    private struct Drop {
        var from: SIMD2<Double>, to: SIMD2<Double>      // the flight from the cloud to the glass
        var radius: Double
        var seed = Double.random(in: 0...1), wait = Double.random(in: 0.25...1.3), life = Double.random(in: 4...6.5)
        var age = 0.0
        var place = SIMD2<Double>(), speed = SIMD2<Double>(), sinceBead = 0.0
        static let flight = 0.26
    }
    /// Same memory layout as GlassDrop and GlassScene in Glass.metal.
    private struct DropData { var place: SIMD4<Float>; var look: SIMD4<Float> }
    private struct SceneData { var size: SIMD4<Float>; var top: SIMD4<Float>; var bottom: SIMD4<Float> }

    private var drops: [Drop] = []
    private var last = 0.0
    private var down = SIMD2<Double>(0, 1)
    private let limit = 64

    override init() {
        super.init()
        isUserInteractionEnabled = false
        preferredFramesPerSecond = 60
        isPaused = true
        isHidden = true
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("Not used from a storyboard") }

    /// `velocity` in points per second. Zero scatters the drops all around, anything else throws them that way.
    func splash(from window: CGPoint, direction velocity: CGVector, count: Int) {
        guard bounds.width > 0, !isAsleep, !UIAccessibility.isReduceMotionEnabled else { return }
        let origin = convert(window, from: nil), start = SIMD2(Double(origin.x), Double(origin.y))
        let v = SIMD2(Double(velocity.dx), Double(velocity.dy)), speed = (v.x * v.x + v.y * v.y).squareRoot()
        let width = Double(bounds.width), height = Double(bounds.height)
        for i in 0..<count {
            let thrown = speed > 60
            let angle = thrown ? atan2(v.y, v.x) + Double.random(in: -0.55...0.55) : Double.random(in: 0...(2 * Double.pi))
            // The harder the throw, the further across the screen they land.
            let reach = thrown ? min(max(width, height) * 0.85, 90 + speed * 0.42) : 210
            let far = reach * Double.random(in: 0.25...1).squareRoot()
            var to = start + SIMD2(cos(angle), sin(angle)) * far
            to.x = min(max(to.x, 10), width - 10)
            to.y = min(max(to.y, 40), height - 20)
            drops.append(Drop(from: start, to: to, radius: i % 3 == 0 ? .random(in: 14...23) : .random(in: 4...11), age: -Double(i) * 0.018))
        }
        // Water that is already there gets carried along.
        if speed > 60 { for i in drops.indices where drops[i].age > Drop.flight { drops[i].speed += v * 0.22 } }
        if drops.count > limit { drops.removeFirst(drops.count - limit) }
        if isPaused { last = CACurrentMediaTime() }
        isHidden = false
        isPaused = false
    }

    private func step(_ dt: Double) {
        // Tilt the phone and the water runs where gravity takes it.
        let gravity = Tilt.shared.down(for: window?.windowScene?.interfaceOrientation ?? .portrait)
        down += (gravity - down) * min(1, dt * 8)
        let pull = (down.x * down.x + down.y * down.y).squareRoot()
        var beads: [Drop] = []

        for i in drops.indices {
            drops[i].age += dt
            let age = drops[i].age
            if age < Drop.flight {
                let t = max(0, age / Drop.flight), ease = 1 - (1 - t) * (1 - t)
                drops[i].place = drops[i].from + (drops[i].to - drops[i].from) * ease
                continue
            }
            // Small drops cling to the glass. Heavy ones let go after a moment.
            let grip = age < drops[i].wait ? 30.0 : 11.5
            let weight = max(0, drops[i].radius * pull - grip)
            let target = down * (weight * 26)
            drops[i].speed += (target - drops[i].speed) * min(1, dt * 2.4)
            let v = drops[i].speed, fast = (v.x * v.x + v.y * v.y).squareRoot()
            guard fast > 1 else { continue }
            let wander = sin((drops[i].place.x + drops[i].place.y) * 0.045 + drops[i].seed * 9) * 0.12
            drops[i].place += SIMD2(v.x - v.y * wander, v.y + v.x * wander) * dt
            drops[i].radius -= fast * dt * 0.010
            // A running drop leaves small beads behind.
            drops[i].sinceBead += fast * dt
            if drops[i].radius > 8, drops[i].sinceBead > 17 {
                drops[i].sinceBead = 0
                let behind = drops[i].radius * 1.2 / max(fast, 1)
                let spot = drops[i].place - v * behind
                beads.append(Drop(from: spot, to: spot, radius: .random(in: 1.6...3.6), life: .random(in: 1.6...3), age: Drop.flight, place: spot))
            }
        }
        if drops.count + beads.count <= limit { drops += beads }
        let area = bounds.insetBy(dx: -40, dy: -40)
        drops.removeAll { $0.age > $0.life || $0.radius < 1.2 || ($0.age > Drop.flight && !area.contains(CGPoint(x: $0.place.x, y: $0.place.y))) }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        step(Self.evenStep(now - last))
        last = now
        let wanted = feed?.isSlow == true ? 30 : 60
        if preferredFramesPerSecond != wanted { preferredFramesPerSecond = wanted }

        let data = drops.filter { $0.age > 0 }.map { d -> DropData in
            let landed = d.age - Drop.flight, v = d.speed
            let size = landed < 0 ? 0.35 + 0.45 * (d.age / Drop.flight) : 1 - 0.20 * exp(-landed * 12) * cos(landed * 24)
            let fade = min(1, max(0, (d.life - d.age) / 0.8))
            let fast = (v.x * v.x + v.y * v.y).squareRoot()
            let way = fast > 24 ? v : down
            let shape = SIMD4(Float(d.place.x), Float(d.place.y), Float(d.radius * size), Float(1.03 + min(0.45, fast / 380)))
            return DropData(place: shape, look: SIMD4(Float(fade), Float(d.seed), Float(atan2(-way.x, way.y)), 0))
        }
        fit(bounds.size, sharpness: max(2, traitCollection.displayScale))
        paint { encoder in
            guard !data.isEmpty, let pipeline = Studio.glass else { return }
            var scene = SceneData(size: SIMD4(Float(bounds.width), Float(bounds.height), 0, 0), top: SIMD4(sky.top, 1), bottom: SIMD4(sky.bottom, 1))
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(data, length: MemoryLayout<DropData>.stride * data.count, index: 0)
            encoder.setVertexBytes(&scene, length: MemoryLayout<SceneData>.stride, index: 1)
            encoder.setFragmentBytes(&scene, length: MemoryLayout<SceneData>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: data.count)
        }
        if drops.isEmpty {
            isPaused = true
            isHidden = true             // otherwise the screen would still mix in an empty layer
            // Three pictures as large as the screen are a lot of memory for a few drops.
            DispatchQueue.main.async { [weak self] in
                if self?.isPaused == true { self?.releaseDrawables() }
            }
        }
    }
}
