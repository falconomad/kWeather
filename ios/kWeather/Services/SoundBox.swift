import AVFoundation

/// Every sound of the app. They answer a touch or an event, and nothing ever plays in a loop.
///
/// - A character that appears brings its weather along: a scene of four or five seconds that fades away by itself.
/// - Things that belong together sound alike: every character has its own voice, forward and back are mirrored,
///   and everything is tuned to one scale, so that sounds can overlap.
/// - No sound is ever quite the same twice: there are several recordings of each, and the pitch varies a little.
enum Sound: String, CaseIterable {
    case note, tab, next, back, unfold, fold, thunder, plink
    case sun, hot, cloud, rain, snow, wind, fog, moon, drop, dial
}

final class SoundBox: @unchecked Sendable {
    static let shared = SoundBox()

    /// Names in the settings. Sound is on unless someone turns it off.
    static let onKey = "sound", alwaysKey = "soundInSilentMode"

    // Everything below happens on this queue, so that no touch ever waits for a sound.
    private let queue = DispatchQueue(label: "sounds", qos: .userInitiated)
    private let engine = AVAudioEngine()
    private var voices: [(player: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var turn = 0
    /// Two, so that one scene can fade out while the next begins.
    private let stages = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private var onStage = 0, ticket = 0
    /// Which scene each of them plays.
    private var playing = [0, 0]
    private var scenes: [String: AVAudioPCMBuffer] = [:]
    private var library: [Sound: [AVAudioPCMBuffer]] = [:]
    private var lastPick: [Sound: Int] = [:]
    private var lastUse = Date.distantPast
    private var isReady = false

    private init() {
        UserDefaults.standard.register(defaults: [Self.onKey: true, Self.alwaysKey: false])
        queue.async { self.prepare() }
    }

    /// - Parameters:
    ///   - pitch: in semitones.
    ///   - number: which recording to take. Without it, one is drawn that differs from the last.
    func play(_ sound: Sound, volume: Float = 1, pitch: Double = 0, number: Int? = nil) {
        guard UserDefaults.standard.bool(forKey: Self.onKey) else { return }
        queue.async { self.start(sound, volume, pitch, number) }
    }

    /// The temperature as a note: 0 is the coldest hour of the day, 1 the warmest.
    func playNote(_ level: Double) {
        let count = 13
        play(.note, volume: 0.55, number: min(count - 1, max(0, Int((level * Double(count - 1)).rounded()))))
    }

    /// The weather itself. `name` is one of the files that begin with "scene-". A new scene gently replaces the last one.
    func playScene(_ name: String, volume: Float = 1, after delay: TimeInterval = 0) {
        guard UserDefaults.standard.bool(forKey: Self.onKey) else { return }
        queue.async {
            self.ticket += 1
            let mine = self.ticket
            self.fadeOut(self.onStage)
            self.queue.asyncAfter(deadline: .now() + delay) {
                // Somebody was quicker: only the latest scene is played.
                if self.ticket == mine { self.startScene(name, volume) }
            }
        }
    }

    /// Ends a scene early, for example when the app is left.
    /// - Parameter andSleep: also switches the audio hardware off, because nobody will hear anything for a while.
    func hush(andSleep: Bool = false) {
        queue.async {
            self.ticket += 1
            self.fadeOut(self.onStage)
            guard andSleep else { return }
            let mine = self.ticket
            self.queue.asyncAfter(deadline: .now() + 0.4) {
                if self.ticket == mine, self.engine.isRunning { self.engine.stop() }
            }
        }
    }

    // MARK: On the queue

    private func startScene(_ name: String, _ volume: Float) {
        if scenes[name] == nil, let url = Bundle.main.url(forResource: "scene-" + name, withExtension: "m4a"), let file = try? AVAudioFile(forReading: url),
           let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)), (try? file.read(into: buffer)) != nil {
            // Only the last few stay in memory.
            if scenes.count > 2 { scenes.removeAll() }
            scenes[name] = buffer
        }
        guard isReady, let buffer = scenes[name], buffer.format.channelCount == 2, wake() else { return }
        onStage = 1 - onStage
        let player = stages[onStage]
        player.stop()
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil)
        player.play()
        playing[onStage] = ticket
        lastUse = .now
        rest()
    }

    private func fadeOut(_ i: Int) {
        let player = stages[i], scene = playing[i], from = player.volume, steps = 12
        guard engine.isRunning, player.isPlaying else { return }
        for step in 1...steps {
            queue.asyncAfter(deadline: .now() + Double(step) * 0.025) {
                // If this player has been given a new scene in the meantime, leave it alone.
                guard self.playing[i] == scene else { return }
                player.volume = from * Float(steps - step) / Float(steps)
                if step == steps { player.stop() }
            }
        }
    }

    /// Read from the app when a sound is wanted for the first time.
    private func recordings(of sound: Sound) -> [AVAudioPCMBuffer] {
        if let known = library[sound] { return known }
        var takes: [AVAudioPCMBuffer] = []
        for i in 0..<16 {
            let name = sound == .note ? "note-" + (i < 10 ? "0" : "") + "\(i)" : "\(sound.rawValue)-\(i)"
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"), let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else { break }
            takes.append(buffer)
        }
        library[sound] = takes
        return takes
    }

    private func prepare() {
        guard !isReady, let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else { return }
        for _ in 0..<8 {
            let player = AVAudioPlayerNode(), speed = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(speed)
            engine.connect(player, to: speed, format: format)
            engine.connect(speed, to: engine.mainMixerNode, format: format)
            voices.append((player, speed))
        }
        if let stereo = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) {
            for player in stages {
                engine.attach(player)
                engine.connect(player, to: engine.mainMixerNode, format: stereo)
            }
        }
        isReady = true
    }

    private func start(_ sound: Sound, _ volume: Float, _ pitch: Double, _ number: Int?) {
        let takes = recordings(of: sound)
        guard isReady, !takes.isEmpty, wake() else { return }
        var pick = number ?? Int.random(in: 0..<takes.count)
        if number == nil, takes.count > 1, pick == lastPick[sound] { pick = (pick + 1) % takes.count }
        lastPick[sound] = pick

        turn = (turn + 1) % voices.count
        let voice = voices[turn]
        voice.player.stop()
        // A melody must stay in tune. Everything else may drift by a hair.
        let drift = number == nil ? Double.random(in: -0.35...0.35) : 0
        voice.speed.rate = Float(pow(2, (pitch + drift) / 12))
        voice.player.volume = volume * (number == nil ? Float.random(in: 0.88...1) : 1)
        voice.player.scheduleBuffer(takes[min(pick, takes.count - 1)], at: nil)
        voice.player.play()
        lastUse = .now
        rest()
    }

    private func wake() -> Bool {
        if engine.isRunning { return true }
        let session = AVAudioSession.sharedInstance(), always = UserDefaults.standard.bool(forKey: Self.alwaysKey)
        // Music from other apps goes on. The silent switch counts, unless the person has chosen otherwise.
        try? session.setCategory(always ? .playback : .ambient, options: .mixWithOthers)
        try? session.setActive(true)
        do { try engine.start(); return true } catch { return false }
    }

    /// The audio hardware sleeps again when nothing has played for a while.
    private func rest() {
        queue.asyncAfter(deadline: .now() + 7) {
            if self.engine.isRunning, Date.now.timeIntervalSince(self.lastUse) > 6.5 { self.engine.stop() }
        }
    }

    /// After a change in the settings the next sound starts afresh.
    func settingsChanged() {
        queue.async { self.engine.stop() }
    }
}

extension ObjectInput {
    /// The scene that belongs to this character in this mood.
    var scene: String {
        switch form {
        case .sun: return isHot ? "hot" : "sun"
        case .sunCloud: return isHot ? "hot" : "suncloud"
        case .cloud: return "cloud"
        case .rain: return wetness > 0.6 ? "rain" : "drizzle"
        case .storm: return "storm"
        case .snowflake: return "snow"
        case .pinwheel: return "wind"
        case .fog: return "fog"
        case .moon, .moonCloud: return "moon"
        case .drop: return "drop"
        case .dial: return "dial"
        }
    }
}

extension Form {
    /// The voice of a character when you touch it.
    func voice(isHot: Bool) -> (sound: Sound, volume: Float) {
        switch self {
        case .sun: return isHot ? (.hot, 0.9) : (.sun, 0.75)
        case .sunCloud: return isHot ? (.hot, 0.8) : (.sun, 0.6)
        case .cloud: return (.cloud, 0.9)
        case .rain: return (.rain, 0.8)
        case .storm: return (.thunder, 0.9)
        case .snowflake: return (.snow, 0.8)
        case .pinwheel: return (.wind, 0.9)
        case .fog: return (.fog, 0.7)
        case .moon, .moonCloud: return (.moon, 0.7)
        case .drop: return (.drop, 0.8)
        case .dial: return (.dial, 0.7)
        }
    }
}
