import AVFoundation
import M2DXCore
import Synchronization

/// The built-in sound: M2DX-Core's DX7 engine (six operators, 32 algorithms, DX7 voices), then
/// distortion and chorus on the render thread, then Apple's delay and reverb.
final class Synth {
    private let engine = AVAudioEngine()
    private let dx7 = SynthEngine()
    private let insert = Insert()
    private let delay = AVAudioUnitDelay()
    private let reverb = AVAudioUnitReverb()
    private var source: AVAudioSourceNode!
    private var space: Sound.Space?

    init() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setPreferredIOBufferDuration(0.005)   // ~5 ms, so a pad sounds the moment it's touched
        try? session.setActive(true)
        #endif
        let dx7 = self.dx7, insert = self.insert
        // the engine and the insert effects are lock-free and allocation-free on the render thread
        source = AVAudioSourceNode { _, _, frames, buffers -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            guard list.count >= 2,
                  let left = list[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = list[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            left.update(repeating: 0, count: Int(frames))
            right.update(repeating: 0, count: Int(frames))
            dx7.render(into: left, bufferR: right, frameCount: Int(frames))
            insert.process(left, right, Int(frames))
            return noErr
        }
        delay.feedback = 35
        delay.bypass = true
        reverb.bypass = true
        for node in [source!, delay, reverb] { engine.attach(node) }
        connect()
        // a USB-C interface or headphones plugged in or out, or a new sample rate: the engine stops; wire it up again
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.connect()
            self?.start()
        }
        start()
    }

    /// Wires the chain at the output's own sample rate.
    private func connect() {
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let format = AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : 48_000, channels: 2)!
        dx7.setSampleRate(Float(format.sampleRate))
        insert.sampleRate = Float(format.sampleRate)
        engine.connect(source, to: delay, format: format)
        engine.connect(delay, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: format)
    }

    /// Also restarts the engine after an interruption (a call, another app taking the audio).
    private func start() {
        guard !engine.isRunning else { return }
        do { try engine.start() } catch { print("Petalchord: audio engine did not start: \(error)") }
    }

    /// The voice, with `envelope` (if any) replacing the envelopes of its carriers, the operators you hear.
    func load(_ voice: DX7Preset, envelope: Envelope?) { Self.load(voice, envelope: envelope, into: dx7) }

    static func load(_ voice: DX7Preset, envelope: Envelope?, into dx7: SynthEngine) {
        dx7.loadDX7Preset(voice)
        guard let envelope, let carriers = DX7Algorithms.definition(for: voice.algorithm + 1)?.carriers else { return }
        dx7.beginBatch()
        for op in carriers {
            let index = 6 - op   // the engine counts operators from OP6
            dx7.setOperatorDX7EGRates(index, r1: envelope.attack, r2: envelope.decay, r3: 99, r4: envelope.release)
            dx7.setOperatorDX7EGLevels(index, l1: 99, l2: envelope.sustain, l3: envelope.sustain, l4: 0)
        }
        dx7.endBatch()
    }

    func setEffects(_ sound: Sound, tempo: Double) {
        insert.drive.store(Float(sound.drive).bitPattern, ordering: .relaxed)
        insert.chorus.store(Float(sound.chorus).bitPattern, ordering: .relaxed)
        delay.delayTime = min(sound.delayTime.beats * 60 / tempo, 2)
        delay.wetDryMix = Float(sound.delay * 50)
        delay.bypass = sound.delay == 0
        if space != sound.space {
            space = sound.space
            reverb.loadFactoryPreset([.room: .mediumRoom, .hall: .largeHall, .plate: .plate, .cathedral: .cathedral][sound.space]!)
        }
        reverb.wetDryMix = Float(sound.reverb * 70)
        reverb.bypass = sound.reverb == 0
    }

    func noteOn(_ note: Int, velocity: Int = 100) {
        start()
        dx7.sendMIDI(M2DXCore.MIDIEvent(kind: .noteOn, data1: UInt8(note), data2: UInt32(velocity) << 9))   // 7-bit to 16-bit velocity
    }

    func noteOff(_ note: Int) { dx7.sendMIDI(M2DXCore.MIDIEvent(kind: .noteOff, data1: UInt8(note), data2: 0)) }
    func allOff() { dx7.requestAllNotesOff() }

    #if os(iOS)
    /// Where the sound is going: the speaker, headphones, a USB-C interface…
    static var outputName: String { AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portName).joined(separator: ", ") }
    #endif
}

/// Distortion then a stereo chorus, run inside the render callback. Settings arrive as atomics
/// (Float bit patterns); `sampleRate` is only changed while the engine is stopped.
final class Insert: @unchecked Sendable {
    let drive = Atomic<UInt32>(0)
    let chorus = Atomic<UInt32>(0)
    var sampleRate: Float = 48_000
    private static let size = 8192   // over 40 ms at 192 kHz, more than the chorus reaches back
    private let lines = UnsafeMutablePointer<Float>.allocate(capacity: 2 * size)
    private var write = 0
    private var phase: Float = 0

    init() { lines.initialize(repeating: 0, count: 2 * Self.size) }
    deinit { lines.deallocate() }

    func process(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ frames: Int) {
        let drive = Float(bitPattern: self.drive.load(ordering: .relaxed))
        if drive > 0 {
            // tanh soft clipping; the trim keeps a chord roughly as loud as it was (measured on DX7 chords)
            let gain = 1 + 24 * drive, trim = pow(gain, -0.7)
            for i in 0..<frames {
                left[i] = tanh(gain * left[i]) * trim
                right[i] = tanh(gain * right[i]) * trim
            }
        }
        let mix = Float(bitPattern: chorus.load(ordering: .relaxed))
        guard mix > 0 else { return }
        // two delay lines swept by one 0.8 Hz LFO, a quarter turn apart for width
        let size = Self.size, step = 2 * Float.pi * 0.8 / sampleRate
        let base = 0.012 * sampleRate, depth = 0.004 * sampleRate
        for i in 0..<frames {
            lines[write] = left[i]
            lines[size + write] = right[i]
            phase += step
            if phase > 2 * .pi { phase -= 2 * .pi }
            left[i] += (read(0, base + depth * sin(phase)) - left[i]) * mix * 0.5
            right[i] += (read(size, base + depth * cos(phase)) - right[i]) * mix * 0.5
            write = (write + 1) % size
        }
    }

    /// The line's sample `delay` samples ago, between two samples by straight-line interpolation.
    private func read(_ line: Int, _ delay: Float) -> Float {
        let at = Float(write) - delay + Float(Self.size)
        let i = Int(at), t = at - Float(i)
        let a = lines[line + i % Self.size], b = lines[line + (i + 1) % Self.size]
        return a + (b - a) * t
    }
}
