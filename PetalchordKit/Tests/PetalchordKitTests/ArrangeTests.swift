import Foundation
import Testing
@testable import PetalchordKit

@MainActor private func freshModel() -> AppModel {
    let model = AppModel(folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    model.soundOn = false
    return model
}

@MainActor private func tap(_ model: AppModel, _ degree: Int) {
    model.pressPad(degree)
    model.releasePad(degree)
}

@MainActor @Test func arrangePadsInsertAfterTheSelectedChord() {
    let model = freshModel()
    tap(model, 0)                       // Play mode: nothing is added
    #expect(model.song.sections[0].steps.isEmpty)

    model.mode = .arrange
    for degree in [0, 3, 4] { tap(model, degree) }   // C F G
    var names: [String] { model.song.sections[0].steps.map { model.resolve($0.chord).name } }
    #expect(names == ["C", "F", "G"])

    model.selectedStep = model.song.sections[0].steps[0].id
    model.typeDown(.min); model.typeUp(.min)
    tap(model, 5)                       // Am after C
    model.clearType()
    #expect(names == ["C", "Am", "F", "G"])

    let steps = model.song.sections[0].steps
    model.moveStep(steps[3].id, to: steps[0].id)      // drag G onto C: G first
    #expect(names == ["G", "C", "Am", "F"])
    model.moveStep(steps[0].id, to: steps[2].id)      // drag C onto F: C after F
    #expect(names == ["G", "Am", "F", "C"])
}

@MainActor @Test func songOrderWithRepeats() throws {
    let model = freshModel()
    model.mode = .arrange
    let verse = model.song.order[0], chorus = model.song.order[1]
    model.select(verse)
    tap(model, 0)                       // Verse: C
    model.select(chorus)
    tap(model, 4)                       // Chorus: G
    model.repeatEntry(verse.id)         // Verse Verse Chorus
    #expect(model.song.steps.map { model.resolve($0.chord).name } == ["C", "C", "G"])

    model.moveEntry(chorus.id, to: verse.id)          // Chorus Verse Verse
    #expect(model.song.order.map { model.song.section($0.section)!.name } == ["Chorus", "Verse", "Verse"])

    model.copyEntry(chorus.id)          // a second chorus to change on its own
    #expect(model.song.order.count == 4 && model.song.sections.count == 3)
    #expect(model.song.section(model.song.order[1].section)!.steps.count == 1)

    // the exported MIDI file follows the order: four chords, so 4 × 3 note-ons
    let midi = [UInt8](MIDIFile.data(for: model.song))
    #expect(midi.indices.dropLast(2).filter { midi[$0] == 0x90 && midi[$0 + 2] == 100 }.count == 12)

    model.removeFromSong(model.song.order[0].id)
    model.deleteSection(model.song.order[0].section)  // the copy: gone from the song too
    #expect(model.song.order.map { model.song.section($0.section)!.name } == ["Verse", "Verse"])

    // songs saved before song order still open, in section order
    let old = #"{"sections":[{"id":"\#(UUID())","name":"A","steps":[]},{"id":"\#(UUID())","name":"B","steps":[]}]}"#
    let song = try JSONDecoder().decode(Song.self, from: Data(old.utf8))
    #expect(song.order.map { song.section($0.section)!.name } == ["A", "B"])
}

@Test func stickDirections() {
    let r = 60.0
    #expect(TypeStick.zone(0, 0, radius: r) == nil)
    #expect(TypeStick.zone(15, -5, radius: r) == nil)          // inside the middle third
    #expect(TypeStick.zone(0, -50, radius: r) == .seven)       // up (screen y grows down)
    #expect(TypeStick.zone(35, -35, radius: r) == .maj7)
    #expect(TypeStick.zone(50, 0, radius: r) == .sus2)
    #expect(TypeStick.zone(35, 35, radius: r) == .sus4)
    #expect(TypeStick.zone(0, 50, radius: r) == .aug)
    #expect(TypeStick.zone(-35, 35, radius: r) == .dim)
    #expect(TypeStick.zone(-50, 0, radius: r) == .min)
    #expect(TypeStick.zone(-35, -35, radius: r) == .min7)
    #expect(TypeStick.zone(48, -12, radius: r) == .sus2)       // nearest point wins
}

@MainActor @Test func stickHoldsAndLatches() {
    let model = freshModel()
    model.typeDown(.min7)               // pushed and held…
    #expect(model.chordType == .min7)
    #expect(model.resolve(model.spec(degree: 0)).name == "Cm7")
    model.typeUp(.min7)                 // …a quick push latches
    #expect(model.chordType == .min7)
    model.clearType()                   // tap the middle
    #expect(model.chordType == nil)

    // the middle and each type on every pad: C major's I, ii and V
    #expect([0, 1, 4].map { model.resolve(model.spec(degree: $0)).name } == ["C", "D", "G"])
    let names = ChordType.allCases.map { type in
        model.typeDown(type)
        defer { model.typeUp(type); model.clearType() }
        return [0, 1, 4].map { model.resolve(model.spec(degree: $0)).name }
    }
    #expect(names == [["C7", "D7", "G7"], ["Cmaj7", "Dmaj7", "Gmaj7"], ["Csus2", "Dsus2", "Gsus2"], ["Csus4", "Dsus4", "Gsus4"],
                      ["Caug", "Daug", "Gaug"], ["Cdim", "Ddim", "Gdim"], ["Cm", "Dm", "Gm"], ["Cm7", "Dm7", "Gm7"]])
}
