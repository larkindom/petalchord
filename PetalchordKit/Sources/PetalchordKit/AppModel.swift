import AVFoundation
import CoreMIDI
import Foundation
import M2DXCore
import Observation

@MainActor @Observable
final class AppModel {
    var song: Song {
        didSet {
            if song.voice != oldValue.voice || song.sound.envelope != oldValue.sound.envelope { synth.load(voice, envelope: song.sound.envelope) }
            if song.sound != oldValue.sound || song.tempo != oldValue.tempo { synth.setEffects(song.sound, tempo: song.tempo) }
            save()
        }
    }

    enum Mode: String, CaseIterable { case play = "Play", arrange = "Arrange", sound = "Sound" }
    var mode = Mode.play
    var selectedSection: UUID?
    var selectedStep: UUID?
    var selectedEntry: UUID?

    // the chord-type wheel: a quick push latches, a push held longer only lasts while held
    var chordType: ChordType?
    var voicing = 0
    var octave = 0

    var soundOn = true { didSet { if !soundOn { synth.allOff() } } }
    var midiChannel = 0 { didSet { midi.channel = UInt8(midiChannel) } }
    var midiDestination: MIDIUniqueID? { didSet { midi.destination = midiDestination } }

    var isPlaying = false
    var loopSection = false
    var playingStep: UUID?
    var playingEntry: UUID?
    var lastPlayed: ChordSpec?
    var userBank: [DX7Preset] = []    // your imported .syx bank
    #if os(iOS)
    var outputName = Synth.outputName
    #endif

    @ObservationIgnored private let synth = Synth()
    @ObservationIgnored private let midi = MIDIOut(name: "Petalchord")
    private(set) var padNotes: [Int: [Int]] = [:]   // the pads held down and their notes
    @ObservationIgnored private var playNotes: [Int] = []
    @ObservationIgnored private var playTask: Task<Void, Never>?
    @ObservationIgnored private var typePressed: [ChordType: (at: Date, wasOn: Bool)] = [:]

    static let midiURL = FileManager.default.temporaryDirectory.appendingPathComponent("Petalchord.mid")
    @ObservationIgnored private let songURL: URL
    @ObservationIgnored private let bankURL: URL

    /// `folder`: where the song is kept (tests pass their own).
    init(folder: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Petalchord", isDirectory: true)) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        songURL = folder.appendingPathComponent("song.json")
        bankURL = folder.appendingPathComponent("bank.syx")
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
        if let data = try? Data(contentsOf: bankURL) { userBank = DX7SysExParser.parse(data: data, bankName: "Your bank")?.presets ?? [] }
        selectedSection = song.sections.first?.id
        synth.load(voice, envelope: song.sound.envelope)
        synth.setEffects(song.sound, tempo: song.tempo)
        #if os(iOS)
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.outputName = Synth.outputName }
        }
        #endif
        save()
    }

    // MARK: voices

    /// The song's DX7 voice; an unknown one (a bank since replaced) falls back to the first factory voice.
    var voice: DX7Preset { preset(for: song.voice) ?? DX7FactoryPresets.customPresets[0] }

    func preset(for id: String) -> DX7Preset? {
        if id.hasPrefix("user/"), let i = Int(id.dropFirst(5)) { return userBank.indices.contains(i) ? userBank[i] : nil }
        return DX7FactoryPresets.customPresets.first { $0.name == id }
    }

    /// Replaces your bank with a DX7 32-voice bank (.syx); false when the file is not one.
    // shortcut: one imported bank at a time; keep several (and name them) if people ask.
    func importBank(from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let bank = DX7SysExParser.parse(data: data, bankName: "Your bank") else { return false }
        try? data.write(to: bankURL, options: .atomic)
        userBank = bank.presets
        synth.load(voice, envelope: song.sound.envelope)   // a song on "user/n" now has the new bank's n-th voice
        return true
    }

    /// Turns your own volume envelope on, starting from the voice's (its first carrier's), or off.
    func useEnvelope(_ on: Bool) {
        guard on else { song.sound.envelope = nil; return }
        let op = DX7Algorithms.definition(for: voice.algorithm + 1)?.carriers.first ?? 1
        let eg = voice.operators[op - 1]
        song.sound.envelope = Envelope(attack: eg.egRate1, decay: eg.egRate2, sustain: eg.egLevel3, release: eg.egRate4)
    }

    private func save() {
        try? JSONEncoder().encode(song).write(to: songURL, options: .atomic)
        try? MIDIFile.data(for: song).write(to: Self.midiURL, options: .atomic)
    }

    // MARK: chords

    func spec(degree: Int) -> ChordSpec {
        ChordSpec(degree: degree, quality: chordType?.quality ?? .maj, extensions: chordType?.extensions ?? [], voicing: voicing, octave: octave)
    }

    func resolve(_ chord: ChordSpec) -> ChordSpec.Resolved { chord.resolve(key: song.key, scale: song.scale) }

    func pressPad(_ degree: Int) {
        guard padNotes[degree] == nil else { return }
        let chord = spec(degree: degree)
        let notes = resolve(chord).notes
        padNotes[degree] = notes
        notesOn(notes)
        lastPlayed = chord
        if mode == .arrange { insert(chord) }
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

    func typeDown(_ type: ChordType) {
        guard typePressed[type] == nil else { return }
        typePressed[type] = (.now, chordType == type)
        chordType = type
    }

    /// A quick push keeps the type; a long one, or a push on the type already kept, lets it go.
    func typeUp(_ type: ChordType) {
        guard let press = typePressed.removeValue(forKey: type) else { return }
        if press.wasOn || Date.now.timeIntervalSince(press.at) > 0.35, chordType == type { chordType = nil }
    }

    /// Back to each pad's own chord in the key.
    func clearType() { chordType = nil }

    // MARK: computer keyboard

    /// The pads on I O P over J K L ;, laid out like the pads on screen: the right hand's home row and the row above.
    static let padKeys: [Character] = ["i", "o", "p", "j", "k", "l", ";"]
    /// The wheel on the eight keys around S, each where its type sits on the wheel; S is the middle.
    static let typeKeys: [Character: ChordType] =
        ["w": .seven, "e": .maj7, "d": .sus2, "c": .sus4, "x": .aug, "z": .dim, "a": .min, "q": .min7]

    /// A key went down or up, the same as touching that pad or pushing the wheel; false when it plays nothing.
    func key(_ char: Character, down: Bool) -> Bool {
        let c = Character(char.lowercased())
        if let degree = Self.padKeys.firstIndex(of: c) {
            down ? pressPad(degree) : releasePad(degree)
        } else if let type = Self.typeKeys[c] {
            down ? typeDown(type) : typeUp(type)
        } else if c == "s" {
            if down { clearType() }
        } else {
            return false
        }
        return true
    }

    // MARK: arranging

    var sectionIndex: Int { song.sections.firstIndex { $0.id == selectedSection } ?? 0 }

    /// After the selected chord if it is in this section, otherwise at the end; the new chord becomes the selected one.
    private func insert(_ chord: ChordSpec) {
        let step = Step(chord: chord)
        let steps = song.sections[sectionIndex].steps
        let at = steps.firstIndex { $0.id == selectedStep }.map { $0 + 1 } ?? steps.count
        song.sections[sectionIndex].steps.insert(step, at: at)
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

    /// A drag that ends on `target`: the chord takes its place, before it when moving left, after it when moving right.
    func moveStep(_ id: UUID, to target: UUID) {
        guard id != target, let from = locate(id), let to = locate(target), from.section == to.section else { return }
        let step = song.sections[from.section].steps.remove(at: from.step)
        song.sections[from.section].steps.insert(step, at: to.step)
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

    /// A new, empty section at the end of the song.
    func addSection() {
        let section = SongSection(name: "Section \(song.sections.count + 1)")
        let entry = Entry(section: section.id)
        song.sections.append(section)
        song.order.append(entry)
        select(entry)
    }

    // MARK: song order

    func select(_ entry: Entry) {
        selectedEntry = entry.id
        selectedSection = entry.section
    }

    /// Plays `section` again at the end of the song.
    func addToSong(_ section: UUID) {
        let entry = Entry(section: section)
        song.order.append(entry)
        select(entry)
    }

    /// The same section once more, right after this place.
    func repeatEntry(_ id: UUID) {
        guard let i = song.order.firstIndex(where: { $0.id == id }) else { return }
        let entry = Entry(section: song.order[i].section)
        song.order.insert(entry, at: i + 1)
        select(entry)
    }

    /// A copy of this place's section to change on its own (a second verse), right after it.
    func copyEntry(_ id: UUID) {
        guard let i = song.order.firstIndex(where: { $0.id == id }) else { return }
        duplicateSection(song.order[i].section)
        let entry = Entry(section: selectedSection!)
        song.order.insert(entry, at: i + 1)
        select(entry)
    }

    func removeFromSong(_ id: UUID) { song.order.removeAll { $0.id == id } }

    /// As `moveStep(_:to:)`, for places in the song.
    func moveEntry(_ id: UUID, to target: UUID) {
        guard id != target, let from = song.order.firstIndex(where: { $0.id == id }),
              let to = song.order.firstIndex(where: { $0.id == target }) else { return }
        song.order.insert(song.order.remove(at: from), at: to)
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
        song.order.removeAll { $0.section == id }
        song.sections.remove(at: i)
        if selectedSection == id { selectedSection = song.sections[max(i - 1, 0)].id }
    }

    func newSong() {
        stop()
        song = Song()
        selectedSection = song.sections.first?.id
        selectedStep = nil
        selectedEntry = nil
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
                let parts: [(entry: UUID?, steps: [Step])] = loopSection
                    ? [(nil, song.sections[sectionIndex].steps)]
                    : song.order.compactMap { e in song.section(e.section).map { (e.id, $0.steps) } }
                if parts.allSatisfy(\.steps.isEmpty) { stop(); return }
                for part in parts {
                    playingEntry = part.entry
                    for step in part.steps {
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
    }

    func stop() {
        playTask?.cancel()
        playTask = nil
        notesOff(playNotes)
        playNotes = []
        isPlaying = false
        playingStep = nil
        playingEntry = nil
    }
}
