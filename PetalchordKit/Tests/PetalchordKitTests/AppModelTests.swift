import CoreMIDI
import Foundation
import os
import Testing
@testable import PetalchordKit

/// Listens to every MIDI source named "Petalchord" and keeps the words it receives.
private final class Listener {
    let words = OSAllocatedUnfairLock(initialState: [UInt32]())
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()

    init() {
        MIDIClientCreateWithBlock("PetalchordTests" as CFString, &client, nil)
        let words = self.words
        MIDIInputPortCreateWithProtocol(client, "in" as CFString, ._1_0, &port) { list, _ in
            // CoreMIDI may merge messages sent at the same time into one packet: read every word
            for packet in list.unsafeSequence() {
                let count = min(Int(packet.pointee.wordCount), 64)
                withUnsafeBytes(of: packet.pointee.words) { raw in
                    words.withLock { w in for i in 0..<count { w.append(raw.load(fromByteOffset: 4 * i, as: UInt32.self)) } }
                }
            }
        }
        for i in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(i)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &name)
            if name?.takeRetainedValue() as String? == "Petalchord" { MIDIPortConnectSource(port, source, nil) }
        }
    }
}

@MainActor @Test func padsRecordChordsAndSendMIDI() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let model = AppModel(folder: folder)
    model.soundOn = false
    let listener = Listener()

    model.mode = .arrange
    model.pressPad(4)
    model.releasePad(4)
    model.typeDown(.sus4)   // a quick tap latches
    model.typeUp(.sus4)
    #expect(model.chordType == .sus4)
    model.pressPad(0)
    model.releasePad(0)
    model.typeDown(.sus4)   // and a second tap clears it
    model.typeUp(.sus4)
    #expect(model.chordType == nil)

    let steps = model.song.sections[0].steps
    #expect(steps.map { model.resolve($0.chord).name } == ["G", "Csus4"])

    try await Task.sleep(for: .milliseconds(300))
    let received = listener.words.withLock { $0 }
    #expect(received.contains(0x2090_3764))   // note on, channel 1, G3 (55), velocity 100
    #expect(received.contains(0x2080_3700))   // its note off
    #expect(received.count == 2 * (3 + 3))

    // playback loops the song, and stop leaves no note hanging
    model.song.tempo = 240
    for step in steps { model.setBeats(step.id, 1) }
    model.play()
    try await Task.sleep(for: .milliseconds(700))   // 0.25 s a chord: G, Csus4, G
    #expect(model.isPlaying)
    model.stop()
    try await Task.sleep(for: .milliseconds(200))
    #expect(!model.isPlaying && model.playingStep == nil)
    let all = listener.words.withLock { $0 }
    let ons = all.filter { $0 >> 20 == 0x209 }.count, offs = all.filter { $0 >> 20 == 0x208 }.count
    #expect(ons >= 6 + 9 && ons == offs)

    // the song survives a restart
    let reopened = AppModel(folder: folder)
    #expect(reopened.song.sections[0].steps.count == 2)
}

@MainActor @Test func computerKeyboardPlays() {
    let model = AppModel(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    model.soundOn = false
    model.mode = .arrange
    #expect(model.key("w", down: true))      // hold 7…
    #expect(model.key("K", down: true))      // …and play V; Shift or Caps Lock doesn't matter
    #expect(model.key("k", down: false))
    #expect(model.key("w", down: false))
    #expect(model.key("a", down: true))      // a quick tap of A keeps Min
    #expect(model.key("a", down: false))
    #expect(model.chordType == .min)
    #expect(model.key("i", down: true))
    #expect(model.key("i", down: false))
    #expect(model.key("s", down: true))      // the middle
    #expect(model.chordType == nil)
    #expect(!model.key("m", down: true))     // not a key the instrument uses
    let names = model.song.sections[model.sectionIndex].steps.map { model.resolve($0.chord).name }
    #expect(names.suffix(2) == ["G7", "Cm"])
}
