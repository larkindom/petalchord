import CoreMIDI
import Foundation
import Observation

@MainActor @Observable
final class AppModel {
    var song: Song { didSet { save() } }
    var selectedSection: UUID?
    var selectedStep: UUID?

    // the chord-type buttons: a quick tap latches, a press held longer only lasts while held
    var quality: Quality?
    var extensions: Set<Extension> = []
    var voicing = 0
    var octave = 0

    var recording = false
    var soundOn = true { didSet { if !soundOn { synth.allOff() } } }
    var midiChannel = 0 { didSet { midi.channel = UInt8(midiChannel) } }
    var midiDestination: MIDIUniqueID? { didSet { midi.destination = midiDestination } }

    var isPlaying = false
    var loopSection = false
    var playingStep: UUID?
    var lastPlayed: ChordSpec?

    @ObservationIgnored private let synth = Synth()
    @ObservationIgnored private let midi = MIDIOut(name: "Petalchord")
    @ObservationIgnored private var padNotes: [Int: [Int]] = [:]
    @ObservationIgnored private var playNotes: [Int] = []
    @ObservationIgnored private var playTask: Task<Void, Never>?
    @ObservationIgnored private var typePressed: [TypeKey: (at: Date, wasOn: Bool)] = [:]

    static let midiURL = FileManager.default.temporaryDirectory.appendingPathComponent("Petalchord.mid")
    @ObservationIgnored private let songURL: URL

    /// `folder`: where the song is kept (tests pass their own).
    init(folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Petalchord", isDirectory: true)) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        songURL = folder.appendingPathComponent("song.json")
        if let data = try? Data(contentsOf: songURL) {
            if let song = try? JSONDecoder().decode(Song.self, from: data) {
                self.song = song
            } else {
                // keep an unreadable song rather than overwrite it with the new one
                try? FileManager.default.moveItem(at: songURL, to: folder.appendingPathComponent("song-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
                self.song = Song()
            }
        } else {
            self.song = Song()
        }
        selectedSection = song.sections.first?.id
        save()
    }

    private func save() {
        try? JSONEncoder().encode(song).write(to: songURL, options: .atomic)
        try? MIDIFile.data(for: song).write(to: Self.midiURL, options: .atomic)
    }

    // MARK: chords

    func spec(degree: Int) -> ChordSpec {
        ChordSpec(degree: degree, quality: quality, extensions: extensions, voicing: voicing, octave: octave)
    }

    func resolve(_ chord: ChordSpec) -> ChordSpec.Resolved { chord.resolve(key: song.key, scale: song.scale) }

    func pressPad(_ degree: Int) {
        guard padNotes[degree] == nil else { return }
        let chord = spec(degree: degree)
        let notes = resolve(chord).notes
        padNotes[degree] = notes
        notesOn(notes)
        lastPlayed = chord
        if recording { append(chord) }
    }

    func releasePad(_ degree: Int) {
        if let notes = padNotes.removeValue(forKey: degree) { notesOff(notes) }
    }

    private func notesOn(_ notes: [Int]) {
        for n in notes {
            if soundOn { synth.noteOn(n) }
            midi.noteOn(n)
        }
    }

    private func notesOff(_ notes: [Int]) {
        for n in notes {
            synth.noteOff(n)
            midi.noteOff(n)
        }
    }

    enum TypeKey: Hashable {
        case quality(Quality), ext(Extension)
    }

    func isOn(_ key: TypeKey) -> Bool {
        switch key {
        case .quality(let q): quality == q
        case .ext(let e): extensions.contains(e)
        }
    }

    private func set(_ key: TypeKey, _ on: Bool) {
        switch key {
        case .quality(let q): if on { quality = q } else if quality == q { quality = nil }
        case .ext(let e): if on { extensions.insert(e) } else { extensions.remove(e) }
        }
    }

    func typeDown(_ key: TypeKey) {
        guard typePressed[key] == nil else { return }
        typePressed[key] = (.now, isOn(key))
        set(key, true)
    }

    func typeUp(_ key: TypeKey) {
        guard let press = typePressed.removeValue(forKey: key) else { return }
        if press.wasOn || Date.now.timeIntervalSince(press.at) > 0.35 { set(key, false) }
    }

    // MARK: arranging

    var sectionIndex: Int { song.sections.firstIndex { $0.id == selectedSection } ?? 0 }

    private func append(_ chord: ChordSpec) {
        let step = Step(chord: chord)
        song.sections[sectionIndex].steps.append(step)
        selectedStep = step.id
    }

    private func locate(_ id: UUID) -> (section: Int, step: Int)? {
        for (s, section) in song.sections.enumerated() {
            if let i = section.steps.firstIndex(where: { $0.id == id }) { return (s, i) }
        }
        return nil
    }

    func tapStep(_ step: Step) {
        selectedStep = step.id
        guard !isPlaying else { return }
        let notes = resolve(step.chord).notes
        notesOn(notes)
        Task {
            try? await Task.sleep(for: .seconds(0.8))
            notesOff(notes)
        }
    }

    func setBeats(_ id: UUID, _ beats: Int) {
        if let at = locate(id) { song.sections[at.section].steps[at.step].beats = beats }
    }

    func moveStep(_ id: UUID, by offset: Int) {
        guard let at = locate(id) else { return }
        let to = at.step + offset
        guard song.sections[at.section].steps.indices.contains(to) else { return }
        song.sections[at.section].steps.swapAt(at.step, to)
    }

    func duplicateStep(_ id: UUID) {
        guard let at = locate(id) else { return }
        var copy = song.sections[at.section].steps[at.step]
        copy.id = UUID()
        song.sections[at.section].steps.insert(copy, at: at.step + 1)
    }

    func replaceStep(_ id: UUID) {
        if let at = locate(id), let lastPlayed { song.sections[at.section].steps[at.step].chord = lastPlayed }
    }

    func deleteStep(_ id: UUID) {
        if let at = locate(id) { song.sections[at.section].steps.remove(at: at.step) }
    }

    func addSection() {
        let section = SongSection(name: "Section \(song.sections.count + 1)")
        song.sections.append(section)
        selectedSection = section.id
    }

    func renameSection(_ id: UUID, _ name: String) {
        if let i = song.sections.firstIndex(where: { $0.id == id }), !name.isEmpty { song.sections[i].name = name }
    }

    func duplicateSection(_ id: UUID) {
        guard let i = song.sections.firstIndex(where: { $0.id == id }) else { return }
        var copy = song.sections[i]
        copy.id = UUID()
        copy.name += " 2"
        for s in copy.steps.indices { copy.steps[s].id = UUID() }
        song.sections.insert(copy, at: i + 1)
        selectedSection = copy.id
    }

    func deleteSection(_ id: UUID) {
        guard song.sections.count > 1, let i = song.sections.firstIndex(where: { $0.id == id }) else { return }
        song.sections.remove(at: i)
        if selectedSection == id { selectedSection = song.sections[max(i - 1, 0)].id }
    }

    func newSong() {
        stop()
        song = Song()
        selectedSection = song.sections.first?.id
        selectedStep = nil
    }

    // MARK: playback

    func togglePlay() { isPlaying ? stop() : play() }

    // shortcut: timed with Task.sleep on the main actor (a few ms of jitter, fine for chord changes);
    // schedule MIDI with timestamps ahead of time if it ever needs to be sample-tight or synced to Live's clock.
    func play() {
        stop()
        isPlaying = true
        playTask = Task {
            let clock = ContinuousClock()
            var next = clock.now
            while !Task.isCancelled {
                // read again every pass, so edits are heard on the next loop
                let steps = loopSection ? song.sections[sectionIndex].steps : song.sections.flatMap(\.steps)
                if steps.isEmpty { stop(); return }
                for step in steps {
                    let notes = resolve(step.chord).notes
                    playingStep = step.id
                    notesOn(notes)
                    playNotes = notes
                    next = next.advanced(by: .seconds(Double(step.beats) * 60 / song.tempo))
                    do { try await clock.sleep(until: next) } catch { return }   // stop() has silenced them
                    notesOff(notes)
                    playNotes = []
                }
            }
        }
    }

    func stop() {
        playTask?.cancel()
        playTask = nil
        notesOff(playNotes)
        playNotes = []
        isPlaying = false
        playingStep = nil
    }
}
