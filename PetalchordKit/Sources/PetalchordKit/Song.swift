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

/// Chords are kept as scale degrees, so changing the key transposes the whole song.
public struct Song: Codable, Hashable {
    public var key = 0
    public var scale = ScaleKind.major
    public var tempo = 100.0
    public var sections = [SongSection(name: "Verse"), SongSection(name: "Chorus")]
    public init() {}
}
