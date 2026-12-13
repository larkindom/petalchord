import Foundation

public let noteNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

public enum ScaleKind: String, Codable, CaseIterable, Identifiable {
    case major, minor
    public var id: Self { self }
    var steps: [Int] { self == .major ? [0, 2, 4, 5, 7, 9, 11] : [0, 2, 3, 5, 7, 8, 10] }
}

/// A chord's quality. None: the key's own triad.
public enum Quality: String, Codable, CaseIterable, Identifiable {
    case maj, min, dim, aug, sus2, sus4
    public var id: Self { self }
    public var label: String { ["Maj", "Min", "Dim", "Aug", "Sus2", "Sus4"][Self.allCases.firstIndex(of: self)!] }
    var intervals: [Int] {
        switch self {
        case .maj: [0, 4, 7]
        case .min: [0, 3, 7]
        case .dim: [0, 3, 6]
        case .aug: [0, 4, 8]
        case .sus2: [0, 2, 7]
        case .sus4: [0, 5, 7]
        }
    }
    var suffix: String { ["", "m", "dim", "aug", "sus2", "sus4"][Self.allCases.firstIndex(of: self)!] }
}

/// Notes added on top; any number at once.
public enum Extension: String, Codable, CaseIterable, Identifiable {
    case six, seven, maj7, nine
    public var id: Self { self }
    public var label: String { ["6", "7", "M7", "9"][Self.allCases.firstIndex(of: self)!] }
}

/// The eight chord types around the wheel, clockwise from the top, alike ones side by side: the sevenths across the
/// top, Sus2 and Sus4 on the right, Aug and Dim below, Min on the left between Dim and m7.
/// None: the middle, a major chord on every pad.
public enum ChordType: String, CaseIterable, Identifiable {
    case seven, maj7, sus2, sus4, aug, dim, min, min7
    public var id: Self { self }
    public var label: String { ["7", "M7", "Sus2", "Sus4", "Aug", "Dim", "Min", "m7"][Self.allCases.firstIndex(of: self)!] }
    var quality: Quality { [.maj, .maj, .sus2, .sus4, .aug, .dim, .min, .min][Self.allCases.firstIndex(of: self)!] }
    var extensions: Set<Extension> { [[.seven], [.maj7], [], [], [], [], [], [.seven]][Self.allCases.firstIndex(of: self)!] }
}

public struct ChordSpec: Codable, Hashable {
    public var degree: Int                  // 0...6: the scale degree in the song's key
    public var quality: Quality?            // nil: the key's own triad
    public var extensions: Set<Extension> = []
    public var voicing = 0                  // +n: the lowest note up an octave n times; -n: the highest down
    public var octave = 0

    public init(degree: Int, quality: Quality? = nil, extensions: Set<Extension> = [], voicing: Int = 0, octave: Int = 0) {
        self.degree = degree
        self.quality = quality
        self.extensions = extensions
        self.voicing = voicing
        self.octave = octave
    }

    public struct Resolved: Hashable {
        public let name: String
        public let notes: [Int]             // MIDI note numbers, low to high
        public let quality: Quality         // the triad actually played (for in-key chords, the key's)
    }

    public func resolve(key: Int, scale: ScaleKind) -> Resolved {
        let s = scale.steps
        func tone(_ i: Int) -> Int { s[i % 7] + 12 * (i / 7) }   // the scale tone i steps above the tonic
        let root = tone(degree)
        let triad = quality?.intervals ?? [0, tone(degree + 2) - root, tone(degree + 4) - root]
        let q = quality ?? Self.quality(third: triad[1], fifth: triad[2])

        var seventh: Int?
        if extensions.contains(.maj7) { seventh = 11 }
        else if extensions.contains(.seven) { seventh = quality == nil ? tone(degree + 6) - root : 10 }  // in key: the key's own 7th

        var intervals = triad
        if let seventh { intervals.append(seventh) }
        if extensions.contains(.six) { intervals.append(9) }
        if extensions.contains(.nine) { intervals.append(14) }

        var notes = intervals.map { 48 + key + root + $0 + 12 * octave }.sorted()
        for _ in 0..<max(voicing, 0) { notes[0] += 12; notes.sort() }
        for _ in 0..<max(-voicing, 0) { notes[notes.count - 1] -= 12; notes.sort() }
        notes = notes.map { min(max($0, 0), 127) }

        let name = noteNames[(key + root) % 12]
            + Self.suffix(q, seventh: seventh, six: extensions.contains(.six), nine: extensions.contains(.nine))
        return Resolved(name: name, notes: notes, quality: q)
    }

    static func quality(third: Int, fifth: Int) -> Quality {
        switch (third, fifth) {
        case (3, 6): .dim
        case (3, _): .min
        case (4, 8): .aug
        default: .maj
        }
    }

    static func suffix(_ q: Quality, seventh: Int?, six: Bool, nine: Bool) -> String {
        var s: String
        switch seventh {
        case 10?: s = ["7", "m7", "m7b5", "7#5", "7sus2", "7sus4"][Quality.allCases.firstIndex(of: q)!]
        case 11?: s = ["maj7", "m(maj7)", "dim(maj7)", "maj7#5", "maj7sus2", "maj7sus4"][Quality.allCases.firstIndex(of: q)!]
        default: s = q.suffix
        }
        if nine, seventh != nil { s = s.replacingOccurrences(of: "7", with: "9") }
        let add = six ? (nine && seventh == nil ? "6/9" : "6") : (nine && seventh == nil ? "add9" : "")
        if !add.isEmpty {
            let bare = seventh == nil && (q == .maj || (q == .min && add != "add9"))
            s += bare ? add : "(\(add))"
        }
        return s
    }
}

/// "I", "ii", "vii°": the degree's numeral, cased by the key's own triad.
/// `quality`: of the chord the pad plays; nil: the key's own chord on that degree.
public func romanNumeral(degree: Int, key: Int, scale: ScaleKind, quality: Quality? = nil) -> String {
    let n = ["I", "II", "III", "IV", "V", "VI", "VII"][degree]
    switch quality ?? ChordSpec(degree: degree).resolve(key: key, scale: scale).quality {
    case .min: return n.lowercased()
    case .dim: return n.lowercased() + "°"
    case .aug: return n + "+"
    default: return n
    }
}
