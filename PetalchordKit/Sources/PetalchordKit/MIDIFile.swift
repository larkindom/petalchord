import Foundation

/// A Standard MIDI File (format 0) of a song: every section in order, one chord per step, at the song's tempo.
public enum MIDIFile {
    static let ppq = 480

    public static func data(for song: Song, channel: UInt8 = 0) -> Data {
        var events: [(tick: Int, bytes: [UInt8])] = []
        var tick = 0
        for step in song.sections.flatMap(\.steps) {
            let end = tick + step.beats * ppq
            for n in step.chord.resolve(key: song.key, scale: song.scale).notes {
                events.append((tick, [0x90 | channel, UInt8(n), 100]))
                events.append((end, [0x80 | channel, UInt8(n), 0]))
            }
            tick = end
        }
        // at the same tick, note-offs (0x8n) before note-ons (0x9n), so a repeated note restrikes
        events.sort { $0.tick != $1.tick ? $0.tick < $1.tick : $0.bytes[0] < $1.bytes[0] }

        let usPerBeat = Int(60_000_000 / max(song.tempo, 1))
        var track: [UInt8] = [0x00, 0xFF, 0x51, 0x03, UInt8(usPerBeat >> 16 & 0xFF), UInt8(usPerBeat >> 8 & 0xFF), UInt8(usPerBeat & 0xFF)]
        var last = 0
        for e in events {
            track += vlq(e.tick - last) + e.bytes
            last = e.tick
        }
        track += [0x00, 0xFF, 0x2F, 0x00]

        var out: [UInt8] = Array("MThd".utf8) + be32(6) + [0, 0, 0, 1, UInt8(ppq >> 8), UInt8(ppq & 0xFF)]
        out += Array("MTrk".utf8) + be32(track.count) + track
        return Data(out)
    }

    static func vlq(_ value: Int) -> [UInt8] {
        var v = value, bytes = [UInt8(v & 0x7F)]
        while v > 0x7F {
            v >>= 7
            bytes.insert(UInt8(v & 0x7F) | 0x80, at: 0)
        }
        return bytes
    }

    static func be32(_ v: Int) -> [UInt8] { [UInt8(v >> 24 & 0xFF), UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
}
