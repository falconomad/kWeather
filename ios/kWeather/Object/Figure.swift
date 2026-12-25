import MetalKit
import UIKit

/// A thread that does nothing but draw characters. Text, layout and fingers keep the main thread busy now and then,
/// and a character that is drawn there has to wait for them. Here it doesn't.
private final class StageThread {
    static let shared = StageThread()
    private var loop: CFRunLoop!

    private init() {
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [unowned self] in
            loop = CFRunLoopGetCurrent()
            // A run loop without anything to listen to would end at once.
            RunLoop.current.add(NSMachPort(), forMode: .default)
            ready.signal()
            while true { autoreleasepool { _ = RunLoop.current.run(mode: .default, before: .distantFuture) } }
        }
        thread.name = "kWeather stage"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
    }

    func perform(_ work: @escaping () -> Void) {
        CFRunLoopPerformBlock(loop, CFRunLoopMode.defaultMode.rawValue, work)
        CFRunLoopWakeUp(loop)
    }
}

/// The view that shows the character. It lives in the scrolling page, so the system moves it together with the text.
final class FigureView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metal: CAMetalLayer { layer as! CAMetalLayer }

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        metal.device = Studio.device
        metal.pixelFormat = .bgra8Unorm
        metal.framebufferOnly = true
        metal.isOpaque = false
    }

    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    func fit(_ side: CGFloat, sharpness: CGFloat) {
        let pixels = (side * sharpness).rounded()
        if pixels > 0, metal.drawableSize.width != pixels { metal.drawableSize = CGSize(width: pixels, height: pixels) }
    }
}

/// The character's movement, and the drawing of it on a thread of its own.
///
/// The main thread tells it what to play (`direct`) and passes on fingers (`change`). It never waits for a drawing:
/// the lock is only held while a few numbers are counted or copied.
/// In layouts where the character is part of a larger picture, the main thread draws, and calls `play` for each picture.
final class Figure: NSObject, @unchecked Sendable {
    /// What the main thread knows and the drawing needs.
    struct Cue {
        var input = ObjectInput()
        var hinge: Double?
        var role = FoldRole.leavesSpine
        var lean = 0.0
        /// The width of the view and half the size of the object in it, in points.
        var side = 0.0, half = 0.0
        var pressesSideways = false
        /// Holds still while the page scrolls on a phone without time to spare.
        var isHeld = false
        var pipeline: MTLRenderPipelineState?
    }

    // Behind the lock
    private let lock = NSLock()
    private var motion = ObjectMotion(), cue = Cue()
    /// The moment that the movement has reached.
    private var last = CACurrentMediaTime()
    private var waiting = 0, times: [Double] = []

    private let layer: CAMetalLayer, queue: MTLCommandQueue?
    /// Only for the main thread.
    private var asked: Int?
    /// Only for the stage thread.
    private var link: CADisplayLink?

    init(layer: CAMetalLayer, queue: MTLCommandQueue?) {
        self.layer = layer
        self.queue = queue
    }

    deinit {
        guard let link else { return }
        StageThread.shared.perform { link.invalidate() }
    }

    private func locked<T>(_ work: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return work()
    }

    // MARK: For the main thread

    /// The movement as it is now.
    var now: ObjectMotion { locked { motion } }

    @discardableResult
    func change<T>(_ work: (inout ObjectMotion) -> T) -> T { locked { work(&motion) } }

    /// New instructions. While nobody draws, for example because the object has been scrolled away, the movement goes on in here.
    func direct(_ new: Cue) {
        locked {
            cue = new
            let time = CACurrentMediaTime()
            if new.isHeld { last = max(last, time) } else if time - last > 0.1 { advance(to: time, atMost: 0.15) }
        }
    }

    /// Moves on by `dt`, for a picture that the main thread draws.
    func play(_ dt: Double, _ new: Cue) {
        locked {
            cue = new
            step(dt)
            last = CACurrentMediaTime()
        }
    }

    /// How long the graphics chip needed for the pictures since the last call.
    func takeTimes() -> [Double] {
        locked {
            defer { times.removeAll(keepingCapacity: true) }
            return times
        }
    }

    /// Draws so many pictures a second from now on. Nil stops.
    func run(_ rate: Int?) {
        guard rate != asked else { return }
        asked = rate
        StageThread.shared.perform { [weak self] in
            guard let self else { return }
            guard let rate else { link?.isPaused = true; return }
            let link = link ?? makeLink()
            let most = Float(rate)
            // Above 60 the system may choose a little less when it has to. Up to 60 the pace is always even.
            link.preferredFrameRateRange = CAFrameRateRange(minimum: rate > 60 ? 80 : most, maximum: most, preferred: most)
            link.isPaused = false
        }
    }

    // MARK: On the stage thread

    /// The display link holds on to its target. This one lets go of the figure.
    private final class Bell: NSObject {
        weak var figure: Figure?
        @objc func ring(_ link: CADisplayLink) { figure?.draw(for: link.targetTimestamp) }
    }

    private func makeLink() -> CADisplayLink {
        let bell = Bell()
        bell.figure = self
        let new = CADisplayLink(target: bell, selector: #selector(Bell.ring))
        new.add(to: .current, forMode: .default)
        link = new
        return new
    }

    private func step(_ dt: Double) { motion.step(dt, cue.input, hinge: cue.hinge, role: cue.role, lean: cue.lean) }

    private func advance(to time: Double, atMost limit: Double) {
        guard time > last else { return }
        step(min(limit, time - last))
        last = time
    }

    /// Draws the character as it will be at `time`, the moment when the picture gets on the screen. So every step is even.
    /// It leaves the picture out when two are still on their way.
    private func draw(for time: Double) {
        let scene: (motion: ObjectMotion, cue: Cue, pipeline: MTLRenderPipelineState)? = locked {
            if cue.isHeld { last = max(last, time); return nil }
            advance(to: time, atMost: 0.05)
            guard waiting < 2, cue.side > 0, let pipeline = cue.pipeline else { return nil }
            waiting += 1
            return (motion, cue, pipeline)
        }
        guard let scene else { return }
        // This may have to wait for the screen. The lock is open and nobody else is on this thread, so it doesn't matter.
        guard let drawable = layer.nextDrawable(), let buffer = queue?.makeCommandBuffer() else { return finished(nil) }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return finished(nil) }

        // The size of this very picture. The main thread may already have asked for another one.
        let pixels = Double(drawable.texture.width), scale = pixels / scene.cue.side
        var spot = ObjectStage(centre: SIMD2(pixels / 2, pixels / 2), halfSize: scene.cue.half * scale)
        spot.pressesSideways = scene.cue.pressesSideways
        spot.screen = SIMD2(pixels, pixels)
        spot.scale = scale
        var uniforms = scene.motion.uniforms(spot, scene.cue.input)
        uniforms.slot.w = 1
        encoder.setRenderPipelineState(scene.pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ObjectUniforms>.stride, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<ObjectUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()

        buffer.present(drawable)
        #if MEASURE
        let handed = CACurrentMediaTime()
        #endif
        buffer.addCompletedHandler { [weak self] done in
            let seconds = done.gpuEndTime - done.gpuStartTime
            self?.finished(seconds)
            #if MEASURE
            DispatchQueue.main.async { Measure.finished("figure", chip: seconds, at: handed) }
            #endif
        }
        buffer.commit()
    }

    private func finished(_ seconds: Double?) {
        locked {
            waiting -= 1
            if let seconds, times.count < 240 { times.append(seconds) }
        }
    }
}
