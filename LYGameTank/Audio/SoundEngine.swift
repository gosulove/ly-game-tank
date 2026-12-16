import Foundation
import AVFoundation

/// Zero-dependency procedural military SFX synthesizer powered by AVAudioEngine.
/// Synthesizes crisp autocannon fire, ricochets, explosions, shockwaves, and alarms into PCM buffers.
final class SoundEngine {
    static let shared = SoundEngine()

    enum SFX: Hashable {
        case playerFire
        case enemyFire
        case ricochet
        case brickHit
        case explosionSmall
        case explosionLarge
        case bombShockwave
        case pickup
        case weaponUpgrade
        case bossWarning
        case bossCharge
        case victory
        case defeat
    }

    var isMuted: Bool = false

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var playerCursor: Int = 0
    private var buffers: [SFX: AVAudioPCMBuffer] = [:]
    private let sampleRate: Double = 44100.0
    private let format: AVAudioFormat
    private let audioQueue = DispatchQueue(label: "com.leongyutrading.lygametank.sound", qos: .userInteractive)
    private var isEngineReady = false

    private init() {
        self.format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        configureAudioSession()
        setupEngineAndBuffers()
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Silently ignore if simulator or audio hardware is restricted
        }
    }

    private func setupEngineAndBuffers() {
        for _ in 0..<10 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            players.append(node)
        }
        engine.mainMixerNode.outputVolume = 0.72

        buffers[.playerFire]     = synthAutocannon(duration: 0.11, startFreq: 340, endFreq: 72, noiseMix: 0.55)
        buffers[.enemyFire]      = synthAutocannon(duration: 0.15, startFreq: 210, endFreq: 52, noiseMix: 0.48)
        buffers[.ricochet]       = synthRicochet(duration: 0.18)
        buffers[.brickHit]       = synthBrickHit(duration: 0.12)
        buffers[.explosionSmall] = synthExplosion(duration: 0.34, lowFreq: 95, punch: 0.85)
        buffers[.explosionLarge] = synthExplosion(duration: 0.75, lowFreq: 58, punch: 1.0)
        buffers[.bombShockwave]  = synthShockwave(duration: 0.92)
        buffers[.pickup]         = synthPickupChime(duration: 0.24)
        buffers[.weaponUpgrade]  = synthWeaponPowerUp(duration: 0.44)
        buffers[.bossWarning]    = synthKlaxon(duration: 0.62)
        buffers[.bossCharge]     = synthCharge(duration: 0.55)
        buffers[.victory]        = synthFanfare(victory: true)
        buffers[.defeat]         = synthFanfare(victory: false)

        do {
            try engine.start()
            isEngineReady = true
        } catch {
            isEngineReady = false
        }
    }

    func play(_ sfx: SFX, volume: Float = 1.0) {
        guard !isMuted else { return }
        audioQueue.async { [weak self] in
            guard let self else { return }
            if !self.engine.isRunning {
                do {
                    try self.engine.start()
                    self.isEngineReady = true
                } catch {
                    return
                }
            }
            guard self.isEngineReady, let buffer = self.buffers[sfx], !self.players.isEmpty else { return }
            let node = self.players[self.playerCursor % self.players.count]
            self.playerCursor = (self.playerCursor + 1) % self.players.count
            node.stop()
            node.volume = min(1.0, max(0.05, volume))
            node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
            node.play()
        }
    }

    // MARK: - Procedural Waveform Synthesizers

    private func makeBuffer(duration: Double, generator: (_ time: Double, _ progress: Double, _ prev: inout Float) -> Float) -> AVAudioPCMBuffer {
        let frameCount = AVAudioFrameCount(max(1, Int(duration * sampleRate)))
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount
        guard let channel = buffer.floatChannelData?[0] else { return buffer }

        var state: Float = 0
        for i in 0..<Int(frameCount) {
            let t = Double(i) / sampleRate
            let p = Double(i) / Double(frameCount)
            let sample = generator(t, p, &state)
            channel[i] = max(-0.98, min(0.98, sample))
        }
        return buffer
    }

    private func pseudoNoise(_ t: Double, seed: Double) -> Float {
        let raw = sin((t * 14923.7 + seed) * 12.9898) * 43758.5453
        return Float((raw - floor(raw)) * 2.0 - 1.0)
    }

    private func synthAutocannon(duration: Double, startFreq: Double, endFreq: Double, noiseMix: Float) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, prev in
            let env = Float(pow(1.0 - p, 2.4))
            let freq = startFreq + (endFreq - startFreq) * pow(p, 0.55)
            let tone = Float(sin(2.0 * .pi * freq * t))
            let n = self.pseudoNoise(t, seed: 1.7)
            let lpNoise = prev * 0.45 + n * 0.55
            prev = lpNoise
            return (tone * (1.0 - noiseMix) + lpNoise * noiseMix) * env * 0.72
        }
    }

    private func synthRicochet(duration: Double) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, _ in
            let env = Float(pow(1.0 - p, 2.0))
            let freq = 2350.0 - 1450.0 * p + 180.0 * sin(t * 75.0)
            let ping = Float(sin(2.0 * .pi * freq * t) + 0.35 * sin(2.0 * .pi * freq * 1.48 * t))
            return ping * env * 0.42
        }
    }

    private func synthBrickHit(duration: Double) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, prev in
            let env = Float(pow(1.0 - p, 1.9))
            let n = self.pseudoNoise(t, seed: 4.3)
            let filtered = prev * 0.65 + n * 0.35
            prev = filtered
            let thud = Float(sin(2.0 * .pi * (145.0 - 60.0 * p) * t)) * 0.4
            return (filtered * 0.75 + thud) * env * 0.65
        }
    }

    private func synthExplosion(duration: Double, lowFreq: Double, punch: Float) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, prev in
            let env = Float(pow(1.0 - p, 1.55))
            let n = self.pseudoNoise(t, seed: 9.1)
            let rumbleNoise = prev * 0.84 + n * 0.16
            prev = rumbleNoise
            let sub = Float(sin(2.0 * .pi * (lowFreq * (1.0 - 0.55 * p)) * t))
            return (rumbleNoise * 0.78 + sub * 0.52) * env * punch * 0.85
        }
    }

    private func synthShockwave(duration: Double) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, prev in
            let env = Float(sin(.pi * min(1.0, p * 1.25)) * pow(1.0 - p, 0.85))
            let sweepFreq = 260.0 * pow(0.16, p)
            let sub = Float(sin(2.0 * .pi * sweepFreq * t))
            let n = self.pseudoNoise(t, seed: 13.7)
            let filtered = prev * 0.88 + n * 0.12
            prev = filtered
            return (sub * 0.65 + filtered * 0.65) * env * 0.92
        }
    }

    private func synthPickupChime(duration: Double) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, _ in
            let freq = p < 0.45 ? 660.0 : 990.0
            let env = Float(pow(1.0 - p, 1.2))
            let tone = Float(sin(2.0 * .pi * freq * t) + 0.25 * sin(2.0 * .pi * freq * 2.0 * t))
            return tone * env * 0.45
        }
    }

    private func synthWeaponPowerUp(duration: Double) -> AVAudioPCMBuffer {
        let chord: [Double] = [440.0, 554.37, 659.25, 880.0]
        return makeBuffer(duration: duration) { t, p, _ in
            let idx = min(chord.count - 1, Int(p * Double(chord.count)))
            let sweep = chord[idx] * (1.0 + 0.12 * p)
            let env = Float(sin(.pi * min(1.0, p * 1.15)) * pow(1.0 - p, 0.55))
            let wave = Float(sin(2.0 * .pi * sweep * t) + 0.4 * sin(2.0 * .pi * sweep * 1.5 * t))
            return wave * env * 0.52
        }
    }

    private func synthKlaxon(duration: Double) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, _ in
            let pulse = (p < 0.42 || (p > 0.55 && p < 0.95)) ? 1.0 : 0.08
            let freq = 520.0 + 140.0 * sin(2.0 * .pi * 6.0 * t)
            let saw = Float(sin(2.0 * .pi * freq * t) + 0.45 * sin(2.0 * .pi * freq * 1.5 * t))
            return saw * Float(pulse) * 0.45
        }
    }

    private func synthCharge(duration: Double) -> AVAudioPCMBuffer {
        makeBuffer(duration: duration) { t, p, _ in
            let freq = 220.0 + 780.0 * p * p
            let env = Float(min(1.0, p * 2.2) * (1.0 - 0.2 * p))
            return Float(sin(2.0 * .pi * freq * t)) * env * 0.42
        }
    }

    private func synthFanfare(victory: Bool) -> AVAudioPCMBuffer {
        let notes: [Double] = victory ? [523.25, 659.25, 783.99, 1046.5] : [349.23, 311.13, 261.63, 196.0]
        let duration = 0.72
        return makeBuffer(duration: duration) { t, p, _ in
            let idx = min(notes.count - 1, Int(p * Double(notes.count)))
            let localP = (p * Double(notes.count)) - Double(idx)
            let env = Float(pow(1.0 - localP, 0.9))
            let freq = notes[idx]
            let s = Float(sin(2.0 * .pi * freq * t) + 0.3 * sin(2.0 * .pi * freq * 2.0 * t))
            return s * env * 0.46
        }
    }
}
