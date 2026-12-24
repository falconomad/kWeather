import MetalKit
import SwiftUI
import UIKit

/// One object on its own, for the loading screen.
struct ObjectView: UIViewRepresentable {
    var input: ObjectInput

    func makeUIView(context: Context) -> StageView {
        let view = StageView()
        view.attachGestures(to: view)
        return view
    }
    func updateUIView(_ view: StageView, context: Context) {
        view.input = input
        view.input.calm = context.environment.accessibilityReduceMotion
    }
    static func dismantleUIView(_ view: StageView, coordinator: ()) { view.isPaused = true }
}

/// The stage behind the whole main screen. There is only one, and it stays alive when an iPhone Duo folds.
/// That is how the same object can travel from one screen to the other, and how its light reaches every edge.
///
/// It draws in two parts. The light fills the screen, but is soft and cheap. The object is sharp and costly, and has
/// a small view of its own inside the scrolling page, and a thread of its own, see `Figure`. So the system moves it
/// together with the text, and neither has to wait for the other.
struct StageLayer: UIViewRepresentable {
    var input: ObjectInput
    var stage: Stage
    var hinge: HingeFeed
    var light: LightModel
    var glass: GlassFeed
    var particles = SkyParticles()
    var isAsleep: Bool

    func makeUIView(context: Context) -> StageView {
        let view = StageView()
        view.stage = stage
        stage.view = view
        if let pad = stage.pad { view.settle(in: pad) }
        return view
    }
    func updateUIView(_ view: StageView, context: Context) {
        view.input = input
        view.input.calm = context.environment.accessibilityReduceMotion
        view.hinge = hinge
        view.light = light
        view.glass = glass
        view.particles = particles
        view.isPaused = isAsleep
        if isAsleep { Tilt.shared.want(false) }
    }
    static func dismantleUIView(_ view: StageView, coordinator: ()) {
        view.isPaused = true
        Tilt.shared.want(false)
    }
}

/// What the layout tells the stage: where the object belongs right now.
@MainActor
final class Stage {
    enum Layout { case stack, pages, lake }
    weak var view: StageView?
    weak var pad: UIView?
    var layout = Layout.stack
    /// The fold, if there is one: its height for a lake, its distance from the left for two pages.
    var fold: CGFloat?
    /// True while a finger or its momentum moves the page.
    var isScrolling = false
}

/// The object's place in the layout. The stage puts the object's own view in here, and touches are passed on.
struct ObjectPad: UIViewRepresentable {
    var stage: Stage
    var layout: Stage.Layout
    var fold: CGFloat?

    func makeUIView(context: Context) -> UIView {
        let pad = UIView()
        pad.backgroundColor = .clear
        stage.isScrolling = false        // a new layout starts at rest
        return pad
    }
    func updateUIView(_ pad: UIView, context: Context) {
        stage.pad = pad
        stage.layout = layout
        stage.fold = fold
        stage.view?.settle(in: pad)
    }
}

/// What every drawing needs, made once and in the background, so that the first screen doesn't wait for it.
@MainActor
enum Studio {
    static let device = MTLCreateSystemDefaultDevice()
    static let queue = device?.makeCommandQueue()
    private(set) static var object: MTLRenderPipelineState?
    fileprivate private(set) static var light: MTLRenderPipelineState?
    fileprivate private(set) static var sky: MTLRenderPipelineState?
    private(set) static var glass: MTLRenderPipelineState?
    private static var isWarm = false

    static func warmUp() {
        guard !isWarm, let device, let library = device.makeDefaultLibrary() else { return }
        isWarm = true
        make(device, library, "objectVertex", "objectFragment") { object = $0 }
        make(device, library, "objectVertex", "lightFragment") { light = $0 }
        make(device, library, "skyVertex", "skyFragment", blends: true) { sky = $0 }
        make(device, library, "glassVertex", "glassFragment", blends: true) { glass = $0 }
    }

    private static func make(_ device: MTLDevice, _ library: MTLLibrary, _ vertex: String, _ fragment: String, blends: Bool = false,
                             done: @escaping @MainActor (MTLRenderPipelineState?) -> Void) {
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: vertex)
        d.fragmentFunction = library.makeFunction(name: fragment)
        guard let target = d.colorAttachments[0] else { return }
        target.pixelFormat = .bgra8Unorm
        if blends {
            target.isBlendingEnabled = true
            target.sourceRGBBlendFactor = .one
            target.sourceAlphaBlendFactor = .one
            target.destinationRGBBlendFactor = .oneMinusSourceAlpha
            target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        device.makeRenderPipelineState(descriptor: d) { state, _ in
            DispatchQueue.main.async { done(state) }
        }
    }
}

/// A clear Metal view that can say whether the last pictures are still being drawn.
class Canvas3D: MTKView {
    fileprivate var waiting = 0
    #if MEASURE
    var measureTag = "glass"
    #endif

    init() {
        super.init(frame: .zero, device: Studio.device)
        isOpaque = false
        backgroundColor = .clear
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        colorPixelFormat = .bgra8Unorm
        framebufferOnly = true
        autoResizeDrawable = false
    }

    required init(coder: NSCoder) { fatalError("Not used from a storyboard") }

    /// Pictures are ordered a little early or late, but the screen changes at even intervals. Even steps look smoother.
    static func evenStep(_ passed: Double) -> Double {
        let even = max(1, (passed * 60).rounded()) / 60
        return min(0.05, abs(passed - even) < 0.006 ? even : passed)
    }

    func fit(_ size: CGSize, sharpness: CGFloat) {
        let pixels = CGSize(width: (size.width * sharpness).rounded(), height: (size.height * sharpness).rounded())
        if pixels.width > 0, pixels.height > 0, drawableSize != pixels { drawableSize = pixels }
    }

    /// Draws one picture. It leaves the picture out when two are still on their way, because waiting for them
    /// would hold up the finger on the screen.
    func paint(_ draw: (MTLRenderCommandEncoder) -> Void, done: ((Double) -> Void)? = nil) {
        guard waiting < 2, let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = Studio.queue?.makeCommandBuffer(), let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        draw(encoder)
        encoder.endEncoding()
        buffer.present(drawable)
        waiting += 1
        #if MEASURE
        let handed = CACurrentMediaTime(), who = measureTag
        #endif
        buffer.addCompletedHandler { [weak self] finished in
            let seconds = finished.gpuEndTime - finished.gpuStartTime
            DispatchQueue.main.async {
                #if MEASURE
                Measure.finished(who, chip: seconds, at: handed)
                #endif
                self?.waiting -= 1
                done?(seconds)
            }
        }
        buffer.commit()
    }
}

final class StageView: Canvas3D, MTKViewDelegate, UIGestureRecognizerDelegate {
    var input = ObjectInput()
    var stage: Stage?
    var hinge: HingeFeed?
    var light: LightModel?
    var glass: GlassFeed?
    var particles = SkyParticles()

    /// The movement as it was at the beginning of this round. `figure` has the real one.
    private var motion = ObjectMotion()
    private var last = CACurrentMediaTime(), clock = 0.0
    private let haptic = UIImpactFeedbackGenerator(style: .soft)
    private let snapHaptic = UIImpactFeedbackGenerator(style: .rigid)

    /// The object's own view. It lives in the pad, so it scrolls with the page.
    private let figureView = FigureView()
    private let figure: Figure
    private var isTouched = false
    /// How much wider the figure is than the object's frame, so that flames and glow have room to fade.
    private static let margin = 1.75 / 1.34
    private var isBlank = false

    /// What was on screen in the last frame, to notice a change of screens.
    private var lastLayout: Stage.Layout?
    private var lastWidth: CGFloat = 0
    private var hadFold = false
    private var shaken = 0.0, poured = 0.0

    /// Pixels per point of the object. It starts at the screen's own scale and drops only if the phone can't keep up.
    private var sharpness: CGFloat = 0
    private var gpuTime = 0.0, late = 0, early = 0
    /// How long things must go well before it dares to draw sharper again. Twice as long after every setback, so it never swings to and fro.
    private var patience = 120
    private var pacing = Pacing(), sinceCheck = 10.0, lastForm: Form?
    /// The most pictures a second that this screen can show.
    private var fastest = 60
    /// The rain, snow and stars that are on screen. They follow `particles` softly.
    private var flow = SkyFlow()
    /// The light changes slowly. It is only drawn again when it would look different.
    private var sinceLight = 1.0, lastLight = SIMD4<Double>(repeating: .infinity)

    override init() {
        figure = Figure(layer: figureView.metal, queue: Studio.queue)
        super.init()
        Studio.warmUp()
        preferredFramesPerSecond = 60
        delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(left), name: UIApplication.didEnterBackgroundNotification, object: nil)
        #if MEASURE
        measureTag = "light"
        #endif
    }

    required init(coder: NSCoder) { fatalError("Not used from a storyboard") }

    /// The stage sleeps, and so does the character. It wakes up with the next round of `draw`.
    override var isPaused: Bool {
        didSet { if isPaused { figure.run(nil) } }
    }

    @objc private func left() { change { $0.rest() } }

    /// Fingers, the fold and the weather change the real movement, and the copy in here follows.
    @discardableResult
    private func change<T>(_ work: (inout ObjectMotion) -> T) -> T {
        let result = figure.change(work)
        motion = figure.now
        return result
    }

    /// Moves the object into a new place in the layout.
    func settle(in pad: UIView) {
        guard figureView.superview !== pad else { return }
        // Clear out whatever an earlier stage left here: a second, frozen object and its gestures.
        pad.subviews.forEach { $0.removeFromSuperview() }
        pad.gestureRecognizers?.forEach(pad.removeGestureRecognizer)
        // A finger that was still down can't tell any more when it leaves.
        if isTouched { isTouched = false; change { $0.release() } }
        pad.addSubview(figureView)
        attachGestures(to: pad)
    }

    func attachGestures(to target: UIView) {
        let press = UILongPressGestureRecognizer(target: self, action: #selector(pressed))
        press.minimumPressDuration = 0
        press.cancelsTouchesInView = false
        press.delegate = self
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
        pan.delegate = self
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        [press, pan, tap].forEach(target.addGestureRecognizer)
    }

    // MARK: Place

    /// Centre and half size of the object in points, with everything the fold does to it.
    private var placement: (centre: CGPoint, half: CGFloat) {
        guard let stage else {
            return (CGPoint(x: bounds.midX, y: bounds.midY), max(1, min(bounds.width, bounds.height) / 2))
        }
        var box = bounds
        if let pad = stage.pad, pad.window != nil { box = convert(pad.bounds, from: pad) }
        var half = max(1, min(box.width, box.height) / 2), x = box.midX, y = box.midY
        let gone = CGFloat(motion.gone), hidden = max(0, gone)
        switch stage.layout {
        case .lake:
            // Closing the phone lets the object set into the lake. Opening it is a sunrise.
            half *= 0.92
            y += gone * ((stage.fold ?? box.maxY) - y + half * 0.95)
        case .pages:
            // Out of the left border when the phone opens, and back over it when it closes.
            guard stage.fold != nil else { break }
            x -= gone * (x + half * 0.95)
            half *= 1 - 0.25 * hidden
        case .stack:
            // The left border of the open phone is the right border of the closed one. So it comes in from there, in a small arc.
            x += gone * (bounds.width - x + half * 0.95)
            y -= sin(min(1, hidden) * .pi) * half * 0.28
            half *= 1 - 0.25 * hidden
        }
        return (CGPoint(x: x, y: y), half)
    }

    /// The same scene goes on living when the phone folds, so a new layout means: the object has to move house.
    private func noticeNewScreen() {
        guard let stage, bounds.width > 0 else { return }
        let hasFold = stage.fold != nil
        defer { lastLayout = stage.layout; lastWidth = bounds.width; hadFold = hasFold }
        guard let lastLayout else { return }
        let isNew = lastLayout != stage.layout || abs(lastWidth - bounds.width) > 60
        let folds = hasFold || hadFold || hinge?.angle != nil
        if isNew && folds {
            change { $0.enter() }
            haptic.impactOccurred(intensity: 0.5)
            if abs(lastWidth - bounds.width) > 60 { SoundBox.shared.play(bounds.width > lastWidth ? .unfold : .fold, volume: 0.6) }
        }
    }

    // MARK: Drawing

    override func layoutSubviews() {
        super.layoutSubviews()
        resize()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        resize()
    }

    /// The lake mirrors the object, so there both are drawn in one picture. So is a small preview.
    private var isWhole: Bool { stage == nil || stage?.layout == .lake }

    private func resize() {
        guard window != nil else { return }
        if sharpness == 0 { sharpness = max(2, traitCollection.displayScale) }
        // Light alone is so soft that one pixel per point is enough. Stars and rain need a little more.
        let isSoft = flow.isEmpty
        fit(bounds.size, sharpness: isWhole ? sharpness : isSoft ? 1 : 1.5)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        #if MEASURE
        let start = CACurrentMediaTime()
        defer { Measure.drew("stage", since: start) }
        #endif
        guard let window, convert(bounds, to: window).intersects(window.bounds) else {
            if preferredFramesPerSecond != 6 { preferredFramesPerSecond = 6 }
            last = CACurrentMediaTime()
            figure.run(nil)
            return
        }
        // Wait for the layout to say where the object belongs.
        if let stage, (stage.pad?.window == nil || (stage.pad?.bounds.width ?? 0) < 2) { figure.run(nil); return }
        let now = CACurrentMediaTime(), dt = Self.evenStep(now - last)
        last = now
        if !input.calm { clock += dt }
        if stage != nil { flow.step(dt, toward: particles, calm: input.calm) }
        noticeNewScreen()
        resize()

        let isWet = [.rain, .storm, .snowflake].contains(input.form)
        if stage != nil { Tilt.shared.want((isWet || flow.isFalling) && !input.calm) }
        let down = isWet || flow.isFalling ? Tilt.shared.down(for: window.windowScene?.interfaceOrientation ?? .portrait) : SIMD2(0, 1)
        // While the page scrolls, a phone without time to spare keeps the object as it is. It still moves with the page.
        let isScrolling = stage?.isScrolling ?? false, holds = isScrolling && gpuTime > 0.006
        var cue = Figure.Cue(input: input, hinge: stage == nil ? nil : hinge?.angle, role: stage?.fold != nil ? .followsHinge : .leavesSpine, lean: down.x)
        cue.isHeld = holds
        cue.pipeline = Studio.object
        if isWhole {
            if !holds { figure.play(dt, cue) }
        } else {
            place(&cue)
            figure.direct(cue)
        }
        motion = figure.now
        if !holds {
            let news = change { (snap: $0.takeSnap(), shake: $0.takeShake(), thunder: $0.takeThunder()) }
            if news.snap { snapHaptic.impactOccurred(); splash(10) }
            if stage != nil { pour(down.x, dt) }
            if news.shake { splash(7) }
            if let loudness = news.thunder { SoundBox.shared.play(.thunder, volume: Float(loudness), pitch: loudness < 1 ? -3 : 0) }
        }
        var isLively = motion.isBusy
        if isWhole, !input.calm {
            let pours = motion.isPouring && pacing.affordsDrops(chip: gpuTime)
            isLively = isLively || pours || input.form == .pinwheel || motion.isBlinking
        }
        pace(isLively: isLively, isScrolling: isScrolling, dt)
        shareLight()

        if isWhole {
            figureView.isHidden = true
            figure.run(nil)
            if !holds { drawWhole() }
        } else {
            for seconds in figure.takeTimes() {
                pacing.figureTook(seconds, canBeCheaper: sharpness > 2)
                adapt(seconds, rate: min(60, pacing.figureRate))
            }
            runFigure()
            sinceLight += dt
            if needsLight() { drawLight() }
        }
    }

    private func setting(_ scale: Double, _ centre: CGPoint, _ size: CGSize) -> ObjectStage {
        let half = Double(placement.half) * scale
        var spot = ObjectStage(centre: SIMD2(Double(centre.x), Double(centre.y)) * scale, halfSize: half)
        spot.pressesSideways = stage?.layout == .pages
        spot.screen = SIMD2(Double(size.width), Double(size.height)) * scale
        spot.scale = scale
        spot.lightsScreen = stage != nil
        return spot
    }

    private func drawWhole() {
        guard let pipeline = Studio.object, bounds.width > 0 else { return }
        let scale = Double(drawableSize.width / bounds.width)
        var spot = setting(scale, placement.centre, bounds.size)
        if stage?.layout == .lake, let fold = stage?.fold { spot.waterline = Double(fold) * scale }
        var uniforms = motion.uniforms(spot, input)
        isBlank = false
        if alpha != 1 { alpha = 1 }
        paint({ encoder in
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ObjectUniforms>.stride, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<ObjectUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            self.drawParticles(encoder)
        }, done: { [weak self] seconds in
            guard let self else { return }
            adapt(seconds, rate: preferredFramesPerSecond)
        })
    }

    /// Rain needs every frame, and so does light that moves. At rest ten times a second is plenty for rays that drift as slowly as clouds.
    private func needsLight() -> Bool {
        let place = placement
        let x: Double = Double(place.centre.x) + motion.light.x * 100, y: Double = Double(place.centre.y) + motion.light.y * 100
        let now = SIMD4<Double>(x, y, motion.gone, Double(place.half))
        let change = now - lastLight
        let moves = !(abs(change.x) + abs(change.y) + abs(change.z) * 100 + abs(change.w) < 0.25)
        guard moves || flow.isFalling || motion.morph < 1 || motion.isFlashing || sinceLight > 0.098 else { return false }
        lastLight = now
        sinceLight = 0
        return true
    }

    /// The light of the sun or moon on the whole screen, with stars, rain and snow in front of it.
    private func drawLight() {
        guard let pipeline = Studio.light, bounds.width > 0 else { return }
        let shines = [motion.from, motion.to].contains { [.sun, .sunCloud, .moon, .moonCloud, .storm].contains($0) }
        let isEmpty = !shines && flow.isEmpty
        if isEmpty && isBlank { return }        // nothing to see, nothing to pay for
        isBlank = isEmpty && waiting < 2
        // An empty layer costs the screen as much as a full one, unless it is switched off.
        alpha = isEmpty ? 0 : 1
        let scale = Double(drawableSize.width / bounds.width)
        var uniforms = motion.uniforms(setting(scale, placement.centre, bounds.size), input)
        paint { encoder in
            if shines {
                encoder.setRenderPipelineState(pipeline)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ObjectUniforms>.stride, index: 0)
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<ObjectUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
            self.drawParticles(encoder)
        }
    }

    /// After an hour everything in the sky is exactly where it began, so its clock can start again unseen. Sky.metal counts on it.
    private static let round = 3600.0

    /// Same memory layout as SkyInfo in Sky.metal.
    private struct SkyInfo { var size: SIMD4<Float>; var look: SIMD4<Float> }

    private func drawParticles(_ encoder: MTLRenderCommandEncoder) {
        guard stage != nil, let pipeline = Studio.sky else { return }
        guard !flow.isEmpty else { return }
        encoder.setRenderPipelineState(pipeline)
        let size = SIMD4<Float>(Float(bounds.width), Float(bounds.height), Float(clock.truncatingRemainder(dividingBy: Self.round)), Float(Tilt.shared.lean))
        func draw(_ kind: Float, _ amount: Double) {
            guard amount > 0 else { return }
            let count = Int(amount.rounded(.up))
            var info = SkyInfo(size: size, look: SIMD4<Float>(kind, Float(flow.wind), Float(flow.stars), Float(amount)))
            encoder.setVertexBytes(&info, length: MemoryLayout<SkyInfo>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
        }
        draw(0, flow.stars > 0 ? Double(SkyParticles.starCount) : 0)
        draw(1, flow.rain)
        draw(2, flow.snow)
    }

    /// Puts the figure's view in its place, and tells the figure how large everything is in there.
    private func place(_ cue: inout Figure.Cue) {
        guard let pad = stage?.pad else { return }
        let side = max(2, (min(pad.bounds.width, pad.bounds.height) * CGFloat(Self.margin)).rounded(.up)), place = placement
        let size = CGSize(width: side, height: side)
        if figureView.isHidden { figureView.isHidden = false }
        if figureView.bounds.size != size { figureView.bounds.size = size }
        var centre = convert(place.centre, to: pad)
        if motion.gone == 0, stage?.isScrolling == false, let window {
            // Between two pixels everything would look soft. So the picture sits exactly on the pixels of the screen.
            let pixel = max(1, traitCollection.displayScale), corner = pad.convert(CGPoint(x: centre.x - side / 2, y: centre.y - side / 2), to: window)
            centre.x += (corner.x * pixel).rounded() / pixel - corner.x
            centre.y += (corner.y * pixel).rounded() / pixel - corner.y
        }
        if figureView.center != centre { figureView.center = centre }
        figureView.fit(side, sharpness: sharpness)
        cue.side = Double(side)
        cue.half = Double(place.half)
        cue.pressesSideways = stage?.layout == .pages
    }

    /// Scrolled away, there is nothing to draw. While the object comes or goes it may start out of sight.
    private func runFigure() {
        let isSeen = motion.gone != 0 || convert(figureView.bounds, from: figureView).intersects(bounds)
        figure.run(isSeen ? pacing.figureRate : nil)
    }

    /// Sets the pace that `Pacing` finds right.
    private func pace(isLively: Bool, isScrolling: Bool, _ dt: Double) {
        // Asking the system costs time, and the answer rarely changes.
        sinceCheck += dt
        if sinceCheck > 2 {
            sinceCheck = 0
            let info = ProcessInfo.processInfo
            pacing.isLowPower = info.isLowPowerModeEnabled
            fastest = window?.windowScene?.screen.maximumFramesPerSecond ?? 60
            pacing.heat = Pacing.Heat(rawValue: info.thermalState.rawValue) ?? .nominal
            let sharpest = CGFloat(pacing.sharpest(native: Double(max(2, traitCollection.displayScale))))
            if sharpness > sharpest { sharpness = sharpest; resize() }
        }
        if isScrolling || input.form != lastForm || motion.gone != 0 { pacing.wake() }
        lastForm = input.form
        pacing.step(dt, isLively: isLively, isScrolling: isScrolling, isFalling: flow.isFalling)
        pacing.stepFigure(dt, isTouched: isTouched, isBusy: motion.isBusy, isStill: input.calm, isScrolling: isScrolling, fastest: fastest)
        let wanted = pacing.rate
        if preferredFramesPerSecond != wanted {
            preferredFramesPerSecond = wanted
            #if MEASURE
            Measure.changedRate()
            #endif
        }
        glass?.isSlow = pacing.isSlow
    }

    /// Keeps the animation smooth on older phones, and never goes below 2 pixels per point.
    ///
    /// A phone that has little to do slows its graphics chip down, and then each picture takes longer. That is no reason to
    /// draw less sharply. It only counts when a picture nearly misses its turn, many times in a row. And it can recover.
    private func adapt(_ seconds: Double, rate: Int) {
        gpuTime = gpuTime == 0 ? seconds : gpuTime * 0.9 + seconds * 0.1
        #if !targetEnvironment(simulator)
        let turn = 1 / Double(max(rate, 1)), native = CGFloat(pacing.sharpest(native: Double(max(2, traitCollection.displayScale))))
        late = seconds > turn * 0.75 ? late + 1 : 0
        // One step sharper costs up to half as much again. It must still fit.
        early = seconds < turn * 0.45 ? early + 1 : 0
        if late > 30, sharpness > 2 {
            sharpness = max(2, sharpness - 0.5)
            patience = min(20_000, max(900, patience * 2))
        } else if early > patience, sharpness < native, pacing.maySharpen {
            sharpness = min(native, sharpness + 0.5)
        } else {
            return
        }
        late = 0
        early = 0
        resize()
        #endif
    }

    private func shareLight() {
        guard let light else { return }
        let place = placement, unit = place.half / 1.34, at = motion.light
        let spot = CGPoint(x: place.centre.x + CGFloat(at.x) * unit, y: place.centre.y - CGFloat(at.y) * unit)
        light.move(to: convert(spot, to: nil), offset: CGVector(dx: at.x, dy: at.y), presence: 1 - motion.gone)
    }

    // MARK: Water on the glass

    private var isRaining: Bool { input.form == .rain || input.form == .storm }

    private func splash(_ count: Int, _ velocity: CGVector = .zero) {
        guard isRaining else { return }
        glass?.splash?(convert(placement.centre, to: nil), velocity, count)
    }

    /// Tilting the phone pours water out of the cloud, across the glass to the lower side.
    private func pour(_ lean: Double, _ dt: Double) {
        Tilt.shared.settle(lean, dt)
        let change = lean - poured
        guard abs(change) > 0.14 else { return }
        poured = lean
        // Only when tilting further, not on the way back to upright.
        if abs(lean) > 0.18, change * lean > 0 { splash(5, CGVector(dx: lean * 900, dy: 420)) }
    }

    // MARK: Touch

    private func point(_ p: CGPoint) -> SIMD2<Float> {
        let place = placement
        return SIMD2(Float((p.x - place.centre.x) / place.half), Float((place.centre.y - p.y) / place.half)) * 1.34
    }

    @objc private func pressed(_ press: UILongPressGestureRecognizer) {
        switch press.state {
        case .began:
            pacing.wake()
            isTouched = true
            let place = point(press.location(in: self))
            change { $0.touch(at: place) }
            haptic.prepare()
        case .ended, .cancelled, .failed:
            isTouched = false
            change { $0.release() }
        default: break
        }
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        let v = pan.velocity(in: self)
        pacing.wake()
        switch pan.state {
        case .began, .changed:
            let d = pan.translation(in: self)
            let place = point(pan.location(in: self)), unit = Double(placement.half / 1.34)
            change { $0.drag(to: place, by: SIMD2(Double(d.x), Double(d.y)), unit: unit) }
            pan.setTranslation(.zero, in: self)
            // Shaking the cloud throws water across the screen, the way you move it.
            shaken += Double(hypot(d.x, d.y))
            if shaken > 26 {
                shaken = 0
                splash(2, CGVector(dx: v.x, dy: v.y))
                if isRaining { SoundBox.shared.play(.plink, volume: 0.5) }
            }
        default:
            change { $0.release() }
            shaken = 0
            if hypot(v.x, v.y) > 450 { splash(9, CGVector(dx: v.x, dy: v.y)) }
        }
    }

    @objc private func tapped() {
        change { $0.tap(); $0.release() }
        // The storm answers with its own lightning.
        if input.form != .storm {
            let voice = input.form.voice(isHot: input.isHot)
            SoundBox.shared.play(voice.sound, volume: voice.volume)
        }
        splash(9)
        haptic.impactOccurred(intensity: input.form == .storm ? 1 : 0.7)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        g is UILongPressGestureRecognizer || other is UILongPressGestureRecognizer
    }

    /// Sideways drags move or turn the object. Up and down still scrolls the page, except on the object itself
    /// when it is something you hold: the sun, the moon or a rain cloud.
    override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
        guard let pan = g as? UIPanGestureRecognizer else { return true }
        if [.sun, .moon, .rain, .storm].contains(input.form) {
            let p = pan.location(in: self), c = placement.centre
            if hypot(p.x - c.x, p.y - c.y) < placement.half * 0.62 { return true }
        }
        let v = pan.velocity(in: self)
        return abs(v.x) > abs(v.y)
    }
}
