import Foundation
import Testing
@testable import PetalchordKit

private func chord(_ degree: Int, _ quality: Quality? = nil, _ ext: Set<Extension> = [], voicing: Int = 0,
                   key: Int = 0, scale: ScaleKind = .major) -> ChordSpec.Resolved {
    ChordSpec(degree: degree, quality: quality, extensions: ext, voicing: voicing).resolve(key: key, scale: scale)
}

@Test func inKeyTriadsOfCMajor() {
    #expect((0..<7).map { chord($0).name } == ["C", "Dm", "Em", "F", "G", "Am", "Bdim"])
    #expect(chord(0).notes == [48, 52, 55])
    #expect((0..<7).map { romanNumeral(degree: $0, key: 0, scale: .major) } == ["I", "ii", "iii", "IV", "V", "vi", "vii°"])
    #expect([Quality.maj, .min, .aug].map { romanNumeral(degree: 1, key: 0, scale: .major, quality: $0) } == ["II", "ii", "II+"])
}

@Test func inKeyTriadsOfAMinor() {
    #expect((0..<7).map { chord($0, key: 9, scale: .minor).name } == ["Am", "Bdim", "C", "Dm", "Em", "F", "G"])
}

@Test func sevenFollowsTheKeyUnlessAQualityIsHeld() {
    #expect(chord(0, nil, [.seven]).name == "Cmaj7")
    #expect(chord(4, nil, [.seven]).name == "G7")
    #expect(chord(6, nil, [.seven]).name == "Bm7b5")
    #expect(chord(0, .maj, [.seven]).name == "C7")
    #expect(chord(1, .min, [.seven, .nine]).name == "Dm9")
}

@Test func qualitiesAndAddedNotes() {
    #expect(chord(4, .sus4).name == "Gsus4")
    #expect(chord(4, .sus4).notes == [55, 60, 62])
    #expect(chord(0, nil, [.nine]).name == "Cadd9")
    #expect(chord(5, nil, [.nine]).name == "Am(add9)")
    #expect(chord(0, nil, [.six, .nine]).name == "C6/9")
    #expect(chord(1, nil, [.six]).name == "Dm6")
    #expect(chord(0, nil, [.maj7, .nine]).name == "Cmaj9")
    #expect(chord(0, .sus2, [.nine]).name == "Csus2(add9)")
}

@Test func voicingInverts() {
    #expect(chord(0, voicing: 1).notes == [52, 55, 60])
    #expect(chord(0, voicing: -1).notes == [43, 48, 52])
}

@Test func midiFileHasOneNoteOnPerChordNote() {
    var song = Song()
    song.sections[0].steps = [Step(chord: ChordSpec(degree: 0)), Step(chord: ChordSpec(degree: 4, extensions: [.seven]), beats: 2)]
    let bytes = [UInt8](MIDIFile.data(for: song))
    #expect(Array(bytes[0..<4]) == Array("MThd".utf8))
    #expect(Array(bytes[14..<18]) == Array("MTrk".utf8))
    let trackLength = Int(bytes[18]) << 24 | Int(bytes[19]) << 16 | Int(bytes[20]) << 8 | Int(bytes[21])
    #expect(bytes.count == 22 + trackLength)
    #expect(Array(bytes.suffix(3)) == [0xFF, 0x2F, 0x00])
    // 3 + 4 notes; a note-on's data byte (velocity 100) follows its note number
    #expect(zip(bytes, bytes.dropFirst(2)).filter { $0.0 == 0x90 && $0.1 == 100 }.count == 7)
}

@Test func vlqEncodes() {
    #expect(MIDIFile.vlq(0) == [0x00])
    #expect(MIDIFile.vlq(0x7F) == [0x7F])
    #expect(MIDIFile.vlq(0x80) == [0x81, 0x00])
    #expect(MIDIFile.vlq(1920) == [0x8F, 0x00])
}
