import Foundation
import M2DXCore
import Testing
@testable import PetalchordKit

private let rate = 48_000

/// A C major chord on `voice`: RMS of each 10 ms block, held for `hold` seconds, then released for `tail` seconds.
private func levels(_ voice: String, envelope: Envelope?, hold: Double = 1, tail: Double = 1.5) -> [Float] {
    let engine = SynthEngine()
    engine.setSampleRate(Float(rate))
    Synth.load(DX7FactoryPresets.customPresets.first { $0.name == voice }!, envelope: envelope, into: engine)
    var out: [Float] = []
    var l = [Float](repeating: 0, count: rate / 100), r = l
    func render(_ seconds: Double) {
        for _ in 0..<Int(seconds * 100) {
            l.withUnsafeMutableBufferPointer { a in r.withUnsafeMutableBufferPointer { b in engine.render(into: a.baseAddress!, bufferR: b.baseAddress!, frameCount: rate / 100) } }
            out.append((l.reduce(0) { $0 + $1 * $1 } / Float(l.count)).squareRoot())
        }
    }
    for n in [60, 64, 67] { engine.sendMIDI(M2DXCore.MIDIEvent(kind: .noteOn, data1: UInt8(n), data2: 100 << 9)) }
    render(hold)
    for n in [60, 64, 67] { engine.sendMIDI(M2DXCore.MIDIEvent(kind: .noteOff, data1: UInt8(n), data2: 0)) }
    render(tail)
    return out
}

@Test func envelopeShapesTheVolume() {
    let own = levels("E.PIANO 1", envelope: nil)
    let slow = levels("E.PIANO 1", envelope: Envelope(attack: 25, decay: 99, sustain: 99, release: 99))
    let long = levels("E.PIANO 1", envelope: Envelope(attack: 99, decay: 99, sustain: 99, release: 30))
    // a slow attack: the first 50 ms are much quieter than the voice's own fast one, and it gets there later
    #expect(slow[0..<5].max()! < own[0..<5].max()! / 4)
    #expect(slow[90] > slow[2] * 4)
    // a long release: half a second after letting go the chord is still sounding; with the voice's own, far less
    #expect(long[150] > long[99] / 10)
    #expect(long[150] > own[150] * 3)
}

@Test func distortionAndChorus() {
    // two partials at about a DX7 chord's level (peak 0.25)
    let chord: [Float] = (0..<4800).map { i in
        let t = Double(i)
        return Float(0.15 * sin(t * 0.06) + 0.1 * sin(t * 0.09))
    }
    func run(drive: Float, chorus: Float) -> [Float] {
        let insert = Insert()
        insert.drive.store(drive.bitPattern, ordering: .relaxed)
        insert.chorus.store(chorus.bitPattern, ordering: .relaxed)
        var l = chord, r = chord
        l.withUnsafeMutableBufferPointer { a in r.withUnsafeMutableBufferPointer { b in insert.process(a.baseAddress!, b.baseAddress!, 4800) } }
        return l
    }
    func rms(_ x: [Float]) -> Float { (x.reduce(0) { $0 + $1 * $1 } / Float(x.count)).squareRoot() }

    #expect(run(drive: 0, chorus: 0) == chord)   // both off: untouched
    for drive: Float in [0.25, 1] {
        let out = run(drive: drive, chorus: 0)
        #expect(out.allSatisfy { abs($0) <= 1 })
        #expect(rms(out) > rms(chord) / 2 && rms(out) < rms(chord) * 2)   // within 6 dB
    }
    let wet = run(drive: 0, chorus: 1)
    #expect(wet.allSatisfy { $0.isFinite && abs($0) < 1 })
    #expect(wet != chord && rms(wet) > rms(chord) / 3)
}

@Test func soundSettingsSaveWithTheSong() throws {
    var song = Song()
    song.sound.envelope = Envelope(attack: 50, decay: 40, sustain: 70, release: 30)
    song.sound.chorus = 0.5
    song.sound.space = .plate
    let back = try JSONDecoder().decode(Song.self, from: JSONEncoder().encode(song))
    #expect(back.sound == song.sound)
}
