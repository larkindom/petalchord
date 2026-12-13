import AVFoundation
import os

/// A small two-operator FM voice (an electric-piano-like tone), 16 voices.
final class Synth {
    private let engine = AVAudioEngine()
    // shortcut: the render thread takes a lock shared with the UI thread; fine for these short sections,
    // move to a lock-free event queue if dropouts ever show up.
    private let voices: OSAllocatedUnfairLock<Voices>

    init() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let format = AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : 48_000, channels: 1)!
        let voices = OSAllocatedUnfairLock(initialState: Voices(sampleRate: Float(format.sampleRate)))
        self.voices = voices
        let source = AVAudioSourceNode(format: format) { _, _, frames, buffers -> OSStatus in
            guard let out = UnsafeMutableAudioBufferListPointer(buffers)[0].mData?.assumingMemoryBound(to: Float.self)
            else { return noErr }
            voices.withLockUnchecked { $0.render(into: out, frames: Int(frames)) }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        start()
    }

    /// Also restarts the engine after an interruption (a call, another app taking the audio).
    private func start() {
        guard !engine.isRunning else { return }
        do { try engine.start() } catch { print("Petalchord: audio engine did not start: \(error)") }
    }

    func noteOn(_ note: Int, velocity: Int = 100) {
        start()
        voices.withLockUnchecked { $0.noteOn(note, velocity: velocity) }
    }

    func noteOff(_ note: Int) { voices.withLockUnchecked { $0.noteOff(note) } }
    func allOff() { voices.withLockUnchecked { $0.allOff() } }
}

struct Voices {
    struct Voice {
        var note = -1, active = false, released = false, age = 0
        var step: Float = 0, carrier: Float = 0, modulator: Float = 0
        var gain: Float = 0, env: Float = 0, index: Float = 0
    }

    private var voices = [Voice](repeating: Voice(), count: 16)
    private let sampleRate: Float
    private let attack: Float, decay: Float, release: Float, brightness: Float

    init(sampleRate: Float) {
        self.sampleRate = sampleRate
        attack = 1 / (0.004 * sampleRate)
        decay = exp(-1 / (1.2 * sampleRate))
        release = exp(-1 / (0.15 * sampleRate))
        brightness = exp(-1 / (0.4 * sampleRate))
    }

    mutating func noteOn(_ note: Int, velocity: Int) {
        let i = voices.firstIndex { $0.active && $0.note == note }
            ?? voices.firstIndex { !$0.active }
            ?? voices.indices.max { (voices[$0].released ? 1 : 0, voices[$0].age) < (voices[$1].released ? 1 : 0, voices[$1].age) }!
        let freq = 440 * pow(2, Float(note - 69) / 12)
        voices[i] = Voice(note: note, active: true, step: 2 * .pi * freq / sampleRate,
                          carrier: voices[i].carrier, gain: Float(velocity) / 127, env: voices[i].active ? voices[i].env : 0, index: 2.2)
    }

    mutating func noteOff(_ note: Int) {
        for i in voices.indices where voices[i].active && voices[i].note == note { voices[i].released = true }
    }

    mutating func allOff() {
        for i in voices.indices { voices[i].released = true }
    }

    mutating func render(into out: UnsafeMutablePointer<Float>, frames: Int) {
        for f in 0..<frames { out[f] = 0 }
        for i in voices.indices where voices[i].active {
            var v = voices[i]
            for f in 0..<frames {
                if v.released {
                    v.env *= release
                } else if v.age < Int(1 / attack) {
                    v.env = min(1, v.env + attack)
                } else {
                    v.env = 0.3 + (v.env - 0.3) * decay
                }
                v.index = 0.6 + (v.index - 0.6) * brightness
                out[f] += sin(v.carrier + v.index * sin(v.modulator)) * v.env * v.gain
                v.carrier += v.step
                v.modulator += v.step
                if v.carrier > 2 * .pi { v.carrier -= 2 * .pi }
                if v.modulator > 2 * .pi { v.modulator -= 2 * .pi }
                v.age += 1
            }
            if v.released && v.env < 0.0005 { v.active = false }
            voices[i] = v
        }
        for f in 0..<frames { out[f] = tanh(out[f] * 0.2) }
    }
}
