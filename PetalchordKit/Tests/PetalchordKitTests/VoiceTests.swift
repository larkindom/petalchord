import Foundation
import M2DXCore
import Testing
@testable import PetalchordKit

/// A valid DX7 32-voice bulk dump: header, 4096 voice bytes, checksum, end.
private func bank(fill: UInt8) -> Data {
    let voices = [UInt8](repeating: fill, count: 4096)
    let sum = voices.reduce(0) { ($0 + Int($1)) & 0x7F }
    return Data([0xF0, 0x43, 0x00, 0x09, 0x20, 0x00] + voices + [UInt8((128 - sum) & 0x7F), 0xF7])
}

@Test func songsSavedBeforeVoicesStillOpen() throws {
    let old = #"{"key":2,"scale":"minor","tempo":90,"sections":[{"id":"\#(UUID())","name":"Verse","steps":[]}]}"#
    let song = try JSONDecoder().decode(Song.self, from: Data(old.utf8))
    #expect(song.key == 2 && song.scale == .minor && song.voice == "E.PIANO 1")
}

@MainActor @Test func importedBankIsKeptAndSelectable() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = AppModel(folder: folder)
    model.soundOn = false
    #expect(model.voice.name == "E.PIANO 1")

    let notABank = folder.appendingPathComponent("notes.txt")
    try Data("hello".utf8).write(to: notABank)
    #expect(!model.importBank(from: notABank))
    #expect(model.userBank.isEmpty)

    let file = folder.appendingPathComponent("mine.syx")
    try bank(fill: 0x20).write(to: file)
    #expect(model.importBank(from: file))
    #expect(model.userBank.count == 32)

    model.song.voice = "user/3"
    #expect(model.voice == model.userBank[3])
    model.song.voice = "user/99"   // gone: falls back to the first factory voice
    #expect(model.voice == DX7FactoryPresets.customPresets[0])

    model.song.voice = "user/3"
    let reopened = AppModel(folder: folder)
    #expect(reopened.userBank.count == 32 && reopened.song.voice == "user/3")
}

/// The engine as Synth drives it: the default voice, a 7-bit velocity scaled to 16 bits.
@Test func defaultVoiceSounds() {
    let engine = SynthEngine()
    engine.setSampleRate(48_000)
    engine.loadDX7Preset(DX7FactoryPresets.customPresets.first { $0.name == "E.PIANO 1" }!)
    var left = [Float](repeating: 0, count: 4800), right = left
    func rms() -> Float {
        left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in engine.render(into: l.baseAddress!, bufferR: r.baseAddress!, frameCount: 4800) }
        }
        return (left.reduce(0) { $0 + $1 * $1 } / 4800).squareRoot()
    }
    #expect(rms() == 0)
    for note in [60, 64, 67] { engine.sendMIDI(M2DXCore.MIDIEvent(kind: .noteOn, data1: UInt8(note), data2: 100 << 9)) }
    let playing = rms()
    #expect(playing > 0.01 && playing < 1)
    for note in [60, 64, 67] { engine.sendMIDI(M2DXCore.MIDIEvent(kind: .noteOff, data1: UInt8(note), data2: 0)) }
    for _ in 0..<20 { _ = rms() }   // 2 s of release
    #expect(rms() < playing / 10)
}
