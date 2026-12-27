import AVFoundation
import UIKit

/// Music layers that build up with the rules, plus effects. Follows the phone's silent switch.
final class Sound {
    enum Effect: String, CaseIterable { case whoosh, warning, rule, impact, start }

    private let engine = AVAudioEngine()
    private let music = AVAudioMixerNode()
    private let muffle = AVAudioUnitEQ(numberOfBands: 1)
    private var layers: [(player: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = []
    private var effects: [Effect: AVAudioPCMBuffer] = [:]
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var targets: [Float] = [0, 0, 0, 0, 0]
    private var activating = false
    private var cutoff: Float = 18000
    private let bump = UIImpactFeedbackGenerator(style: .medium)
    private let crash = UINotificationFeedbackGenerator()

    var isMuted = UserDefaults.standard.bool(forKey: "muted") {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: "muted")
            isMuted ? engine.pause() : start()
        }
    }

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        let format = AVAudioFormat(standardFormatWithSampleRate: 22050, channels: 1)!
        engine.attach(music); engine.attach(muffle)
        engine.connect(music, to: muffle, format: nil)
        engine.connect(muffle, to: engine.mainMixerNode, format: nil)
        // All five layers together peak at 1.24, so leave room for them and the effects.
        music.outputVolume = 0.55
        muffle.bands[0].filterType = .lowPass
        muffle.bands[0].frequency = cutoff
        muffle.bands[0].bypass = false
        for i in 0..<5 {
            guard let b = load("layer\(i)") else { continue }
            let p = AVAudioPlayerNode()
            engine.attach(p); engine.connect(p, to: music, format: format)
            p.volume = 0
            layers.append((p, b))
        }
        for e in Effect.allCases { effects[e] = load(e.rawValue) }
        for _ in 0..<6 {
            let p = AVAudioPlayerNode()
            engine.attach(p); engine.connect(p, to: engine.mainMixerNode, format: format)
            voices.append(p)
        }
        for name in [Notification.Name.AVAudioEngineConfigurationChange, UIApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.start() }
        }
        start()
    }

    private func load(_ name: String) -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: b)) != nil else { return nil }
        return b
    }

    private func start() {
        guard !isMuted, !engine.isRunning, !activating else { return }
        activating = true
        // Audio route negotiation can block. Keep it off the render thread.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            try? AVAudioSession.sharedInstance().setActive(true)
            DispatchQueue.main.async { [weak self] in self?.beginPlayback() }
        }
    }

    private func beginPlayback() {
        activating = false
        guard !isMuted, !engine.isRunning else { return }
        guard (try? engine.start()) != nil else { return }
        // Same start time for every layer keeps them in step.
        let soon = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.1))
        for l in layers {
            l.player.stop()
            l.player.scheduleBuffer(l.buffer, at: nil, options: .loops)
            l.player.play(at: soon)
        }
    }

    /// 0 is silence, 1 the basic beat, 5 everything.
    func setLayers(_ n: Int) {
        for i in targets.indices { targets[i] = i < n ? 1 : 0 }
    }
    func cut() {
        setLayers(0)
        for l in layers { l.player.volume = 0 }
    }
    func update(_ dt: Float, muffled: Bool) {
        for (i, l) in layers.enumerated() where l.player.volume != targets[i] {
            let v = l.player.volume, step = dt * 2
            l.player.volume = targets[i] > v ? min(targets[i], v + step) : max(targets[i], v - step)
        }
        let goal: Float = muffled ? 420 : 18000
        if cutoff != goal {
            cutoff += (goal - cutoff) * min(1, dt * 14)
            if abs(cutoff - goal) < 5 { cutoff = goal }
            muffle.bands[0].frequency = cutoff
        }
    }

    func play(_ e: Effect, volume: Float = 1) {
        guard engine.isRunning, let b = effects[e] else { return }
        let v = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        v.stop(); v.volume = volume
        v.scheduleBuffer(b); v.play()
    }

    func tap() { bump.impactOccurred() }
    func thud() { crash.notificationOccurred(.error) }
}
