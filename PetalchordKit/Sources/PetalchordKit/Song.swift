import Foundation

public struct Step: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var chord: ChordSpec
    public var beats = 4
}

public struct SongSection: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var name: String
    public var steps: [Step] = []
}

/// One place in the song's order; the same section can come up more than once.
public struct Entry: Codable, Identifiable, Hashable {
    public var id = UUID()
    public var section: UUID
}

/// One volume envelope for every voice, in DX7 units: rates 0–99 (99 is fastest) and a sustain level 0–99.
public struct Envelope: Codable, Hashable {
    public var attack: Int, decay: Int, sustain: Int, release: Int
}

/// How the built-in sound is shaped. MIDI out is not affected.
public struct Sound: Codable, Hashable {
    public var envelope: Envelope?          // nil: each voice keeps its own envelopes
    public var drive = 0.0, chorus = 0.0, delay = 0.0, reverb = 0.0   // 0 is off, 1 is full
    public var delayTime = DelayTime.dottedEighth
    public var space = Space.hall

    public enum DelayTime: String, Codable, CaseIterable, Identifiable {
        case sixteenth, eighth, dottedEighth, quarter
        public var id: Self { self }
        public var beats: Double { [0.25, 0.5, 0.75, 1][Self.allCases.firstIndex(of: self)!] }
        public var label: String { ["1/16", "1/8", "1/8.", "1/4"][Self.allCases.firstIndex(of: self)!] }
    }

    public enum Space: String, Codable, CaseIterable, Identifiable {
        case room, hall, plate, cathedral
        public var id: Self { self }
        public var label: String { rawValue.capitalized }
    }
}

/// Chords are kept as scale degrees, so changing the key transposes the whole song.
public struct Song: Codable, Hashable {
    public var key = 0
    public var scale = ScaleKind.major
    public var tempo = 100.0
    public var voice = "E.PIANO 1"          // the DX7 voice: a factory voice's name, or "user/<n>" for your bank's n-th
    public var sound = Sound()
    public var sections = [SongSection(name: "Verse"), SongSection(name: "Chorus")]
    public var order: [Entry] = []          // the song: sections in the order they play
    public init() { order = sections.map { Entry(section: $0.id) } }

    public func section(_ id: UUID) -> SongSection? { sections.first { $0.id == id } }

    /// Every chord of the song, in play order.
    public var steps: [Step] { order.compactMap { section($0.section) }.flatMap(\.steps) }

    // a song saved before a field existed still opens, with that field's default
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Song()
        key = try c.decodeIfPresent(Int.self, forKey: .key) ?? d.key
        scale = try c.decodeIfPresent(ScaleKind.self, forKey: .scale) ?? d.scale
        tempo = try c.decodeIfPresent(Double.self, forKey: .tempo) ?? d.tempo
        voice = try c.decodeIfPresent(String.self, forKey: .voice) ?? d.voice
        sound = try c.decodeIfPresent(Sound.self, forKey: .sound) ?? d.sound
        sections = try c.decodeIfPresent([SongSection].self, forKey: .sections) ?? d.sections
        let ids = Set(sections.map(\.id))
        order = try c.decodeIfPresent([Entry].self, forKey: .order)?.filter { ids.contains($0.section) }
            ?? sections.map { Entry(section: $0.id) }
    }
}
