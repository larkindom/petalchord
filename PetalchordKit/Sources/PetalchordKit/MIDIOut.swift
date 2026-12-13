import CoreMIDI

/// MIDI out: always on a virtual port named "Petalchord" (other apps on this device, or Live when this runs on the Mac),
/// and on one chosen destination (Network Session over Wi-Fi, a Bluetooth link, a USB interface).
final class MIDIOut {
    struct Destination: Identifiable, Hashable {
        let id: MIDIUniqueID
        let name: String
    }

    var channel: UInt8 = 0
    var destination: MIDIUniqueID?
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var source = MIDIEndpointRef()

    init(name: String) {
        var status = MIDIClientCreateWithBlock(name as CFString, &client) { _ in }
        if status == noErr { status = MIDIOutputPortCreate(client, "\(name) Out" as CFString, &port) }
        // on iOS a virtual port needs the audio background mode (Info.plist), or this fails with kMIDINotPermitted
        if status == noErr { status = MIDISourceCreateWithProtocol(client, name as CFString, ._1_0, &source) }
        if status != noErr { print("Petalchord: MIDI setup failed: \(status)") }
        #if os(iOS)
        MIDINetworkSession.default().isEnabled = true
        MIDINetworkSession.default().connectionPolicy = .anyone
        #endif
    }

    static func destinations() -> [Destination] {
        (0..<MIDIGetNumberOfDestinations()).map { i in
            let endpoint = MIDIGetDestination(i)
            var id: MIDIUniqueID = 0
            var name: Unmanaged<CFString>?
            MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &id)
            MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &name)
            return Destination(id: id, name: name?.takeRetainedValue() as String? ?? "MIDI \(i + 1)")
        }
    }

    func noteOn(_ note: Int, velocity: Int = 100) { send(0x90, note, velocity) }
    func noteOff(_ note: Int) { send(0x80, note, 0) }

    private func send(_ status: UInt8, _ data1: Int, _ data2: Int) {
        // a MIDI 1.0 channel voice message as a Universal MIDI Packet: type 2, group 0
        var word = 0x2000_0000 | UInt32(status | channel) << 16 | UInt32(data1 & 0x7F) << 8 | UInt32(data2 & 0x7F)
        var list = MIDIEventList()
        withUnsafeMutablePointer(to: &list) { list in
            let packet = MIDIEventListInit(list, ._1_0)
            MIDIEventListAdd(list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
            MIDIReceivedEventList(source, list)
            if let endpoint = destinationEndpoint() { MIDISendEventList(port, endpoint, list) }
        }
    }

    private func destinationEndpoint() -> MIDIEndpointRef? {
        guard let destination else { return nil }
        var object = MIDIObjectRef()
        var type = MIDIObjectType.destination
        return MIDIObjectFindByUniqueID(destination, &object, &type) == noErr ? object : nil
    }
}
