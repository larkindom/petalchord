import CoreMIDI
import M2DXCore
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import CoreAudioKit
#endif

// The palette, taken from the illustration the look is based on: an olive wall, paper, ink line work,
// tree green, sky, pink walls and a mustard sweater.
private func rgb(_ hex: Int) -> Color {
    Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}
private let wall = rgb(0xBDBE85)
private let paper = rgb(0xF4F1EA)
private let ink = rgb(0x1D1B1B)
private let faded = ink.opacity(0.75)   // secondary text; 5:1 on the wall
private let green = rgb(0x2F7A45)       // a shade darker than the trees, so paper text on it passes 4.5:1
private let sky = rgb(0xA8D8F0)
private let pink = rgb(0xF3C9CF)       // buttons and the selected thing, nothing else
private let mustard = rgb(0xE9D44F)     // whatever is on or sounding

/// I, IV and V green; ii, iii, vi and vii° sky: the fill and the text on it.
private func padColors(_ degree: Int) -> (fill: Color, text: Color) {
    [(green, paper), (sky, ink), (sky, ink), (green, paper), (green, paper), (sky, ink), (sky, ink)][degree]
}

/// A flat fill with an ink outline, like the illustration; mustard while pressed.
private struct InkButton: ButtonStyle {
    var fill = pink

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(configuration.isPressed ? mustard : fill))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ink, lineWidth: 1.5))
            .foregroundStyle(ink)
            .contentShape(RoundedRectangle(cornerRadius: 10))
    }
}

public struct ContentView: View {
    @State private var model = AppModel()
    @State private var showSettings = false
    @FocusState private var keyboardFocus: Bool

    public init() {}
    init(model: AppModel) { _model = State(initialValue: model) }   // for looking at a given song and mode

    public var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(AppModel.Mode.allCases, id: \.self) { mode in
                    Button(mode.rawValue) { model.mode = mode }
                        .buttonStyle(InkButton(fill: model.mode == mode ? pink : paper))
                        .accessibilityAddTraits(model.mode == mode ? .isSelected : [])
                }
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .buttonStyle(InkButton())
                    .accessibilityLabel("Settings")
            }
            KeyBar(model: model)
            switch model.mode {
            case .play: ChordDisplay(model: model).frame(maxHeight: .infinity)   // centered in the space above the wheel
            case .arrange: ArrangeView(model: model)
            case .sound: SoundView(model: model)
            }
            TypeArea(model: model)
            PadGrid(model: model, tall: model.mode == .play)
        }
        .padding()
        .foregroundStyle(ink)
        .background(wall.ignoresSafeArea())
        .preferredColorScheme(.light)
        .tint(pink)
        .sheet(isPresented: $showSettings, onDismiss: { keyboardFocus = true }) { SettingsView(model: model) }
        // play from a Mac or iPad keyboard (AppModel.key)
        // shortcut: after typing in a text field (renaming a section) the keys go quiet until the mode is changed
        .focusable()
        .focused($keyboardFocus)
        .focusEffectDisabled()
        .onAppear { keyboardFocus = true }
        .onChange(of: model.mode) { keyboardFocus = true }
        .onKeyPress(phases: [.down, .up]) { press in
            guard press.modifiers.subtracting([.shift, .capsLock]).isEmpty, let c = press.characters.first
            else { return .ignored }
            return model.key(c, down: press.phase == .down) ? .handled : .ignored
        }
    }
}

/// On every screen: the key and its scale in one menu (C maj, C min, C# maj, …), and the voice.
private struct KeyBar: View {
    @Bindable var model: AppModel

    /// 0…23: the key times two, plus one for minor.
    static func name(_ i: Int) -> String { "\(noteNames[i / 2]) \(i % 2 == 0 ? "maj" : "min")" }

    var body: some View {
        let key = Binding(get: { model.song.key * 2 + (model.song.scale == .minor ? 1 : 0) },
                          set: { model.song.key = $0 / 2; model.song.scale = $0 % 2 == 0 ? .major : .minor })
        HStack {
            Text("Key").font(.subheadline).foregroundStyle(faded)
            Menu {
                Picker("Key", selection: key) {
                    ForEach(0..<24, id: \.self) { Text(Self.name($0)).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(Self.name(key.wrappedValue))
                    Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                }
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(InkButton())
            .fixedSize()
            .accessibilityLabel("Key")
            .accessibilityValue(Self.name(key.wrappedValue))
            VoiceMenu(model: model)
        }
    }
}

extension View {
    /// Drag this onto another of its kind to move it there.
    fileprivate func reorderable(_ id: UUID, move: @escaping (UUID) -> Void) -> some View {
        draggable(id.uuidString).dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            move(dragged)
            return true
        }
    }
}

private struct Chip: View {
    let text: String
    let selected: Bool
    let playing: Bool

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 9).fill(playing ? mustard : selected ? pink : paper))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(ink, lineWidth: selected ? 2.5 : 1.5))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

extension View {
    fileprivate func renameAlert(model: AppModel, renaming: Binding<UUID?>, newName: Binding<String>) -> some View {
        alert("Rename section", isPresented: Binding(get: { renaming.wrappedValue != nil }, set: { if !$0 { renaming.wrappedValue = nil } })) {
            TextField("Name", text: newName)
            Button("OK") { if let id = renaming.wrappedValue { model.renameSection(id, newName.wrappedValue) } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct StepCard: View {
    @Bindable var model: AppModel
    let step: Step
    let width: CGFloat?   // nil: as wide as the grid cell

    var body: some View {
        let name = model.resolve(step.chord).name
        let playing = model.playingStep == step.id
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
            Text("\(step.beats) beat\(step.beats == 1 ? "" : "s")").font(.caption2).foregroundStyle(faded)
        }
        .padding(8)
        .frame(width: width, height: 60, alignment: .topLeading)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(playing ? mustard : model.selectedStep == step.id ? pink : paper))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ink, lineWidth: model.selectedStep == step.id ? 2.5 : 1.5))
        .contentShape(Rectangle())
        .onTapGesture { model.tapStep(step) }
        .contextMenu {
            Picker("Length", selection: Binding(get: { step.beats }, set: { model.setBeats(step.id, $0) })) {
                ForEach([1, 2, 3, 4, 6, 8], id: \.self) { Text("\($0) beat\($0 == 1 ? "" : "s")").tag($0) }
            }
            Button("Move left") { model.moveStep(step.id, by: -1) }
            Button("Move right") { model.moveStep(step.id, by: 1) }
            Button("Duplicate") { model.duplicateStep(step.id) }
            Button("Replace with last played chord") { model.replaceStep(step.id) }
                .disabled(model.lastPlayed == nil)
            Button("Delete", role: .destructive) { model.deleteStep(step.id) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(step.beats) beats")
        .accessibilityAddTraits(.isButton)
    }
}

private struct TransportBar: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Button { model.togglePlay() } label: {
                Image(systemName: model.isPlaying ? "stop.fill" : "play.fill").frame(width: 28)
            }
            .accessibilityLabel(model.isPlaying ? "Stop" : "Play")

            Button { model.loopSection.toggle() } label: {
                Image(systemName: model.loopSection ? "repeat.1" : "repeat")
            }
            .accessibilityLabel(model.loopSection ? "Looping this section" : "Looping the song")

            Spacer()
            Stepper(value: $model.song.tempo, in: 40...240, step: 1) {
                Text("\(Int(model.song.tempo)) bpm").font(.subheadline).monospacedDigit()
            }
            .fixedSize()

            ShareLink(item: AppModel.midiURL) { Image(systemName: "square.and.arrow.up") }
                .disabled(model.song.steps.isEmpty)
                .accessibilityLabel("Export MIDI file")
        }
        .buttonStyle(InkButton())
    }
}

/// Play mode: the chord you're playing in a small square; the last one stays, unlit, once you let go.
private struct ChordDisplay: View {
    let model: AppModel

    var body: some View {
        let chord = model.lastPlayed.map { model.resolve($0) }
        VStack(spacing: 4) {
            Text(chord?.name ?? "–").font(.title.weight(.bold)).lineLimit(1).minimumScaleFactor(0.5)
            Text(chord?.notes.map { noteNames[$0 % 12] }.joined(separator: " ") ?? "").font(.caption).foregroundStyle(faded)
        }
        .padding(8)
        .frame(width: 112, height: 112)
        .background(RoundedRectangle(cornerRadius: 16).fill(model.padNotes.isEmpty ? paper : mustard))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ink, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chord")
        .accessibilityValue(chord?.name ?? "none yet")
    }
}

// MARK: - Arrange

/// The song large: the order of sections, then the selected section's chords. Pads add chords after the selected one.
private struct ArrangeView: View {
    @Bindable var model: AppModel
    @State private var renaming: UUID?
    @State private var newName = ""

    var body: some View {
        let section = model.song.sections[model.sectionIndex]
        VStack(alignment: .leading, spacing: 10) {
            SongLane(model: model, renaming: $renaming, newName: $newName)
            HStack(alignment: .firstTextBaseline) {
                Text(section.name).font(.headline)
                Text("\(section.steps.count) chord\(section.steps.count == 1 ? "" : "s") · \(section.steps.map(\.beats).reduce(0, +)) beats")
                    .font(.caption).foregroundStyle(faded)
            }
            ScrollView {
                if section.steps.isEmpty {
                    Text("Tap a pad to add its chord here. Drag chords to reorder them; long-press one for its length and more.")
                        .font(.footnote).foregroundStyle(faded)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 6)], spacing: 6) {
                    ForEach(section.steps) { step in
                        StepCard(model: model, step: step, width: nil)
                            .reorderable(step.id) { model.moveStep($0, to: step.id) }
                    }
                }
            }
            TransportBar(model: model)
        }
        .renameAlert(model: model, renaming: $renaming, newName: $newName)
        .onAppear {
            if model.selectedEntry == nil,
               let entry = model.song.order.first(where: { $0.section == model.selectedSection }) ?? model.song.order.first {
                model.select(entry)
            }
        }
    }
}

private struct SongLane: View {
    @Bindable var model: AppModel
    @Binding var renaming: UUID?
    @Binding var newName: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text("Song").font(.caption.weight(.semibold)).foregroundStyle(faded)
                if model.song.order.isEmpty {
                    Text("Add a section with +").font(.footnote).foregroundStyle(faded)
                }
                ForEach(model.song.order) { entry in
                    let name = model.song.section(entry.section)?.name ?? ""
                    Chip(text: name, selected: model.selectedEntry == entry.id, playing: model.playingEntry == entry.id)
                        .onTapGesture { model.select(entry) }
                        .contextMenu {
                            Button("Repeat") { model.repeatEntry(entry.id) }
                            Button("Make a copy to change") { model.copyEntry(entry.id) }
                            Button("Rename section") { newName = name; renaming = entry.section }
                            Button("Remove from song", role: .destructive) { model.removeFromSong(entry.id) }
                            Button("Delete section everywhere", role: .destructive) { model.deleteSection(entry.section) }
                                .disabled(model.song.sections.count < 2)
                        }
                        .reorderable(entry.id) { model.moveEntry($0, to: entry.id) }
                }
                Menu {
                    Button("New section") { model.addSection() }
                    Divider()
                    ForEach(model.song.sections) { section in
                        Button("Add \(section.name)") { model.addToSong(section.id) }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(InkButton())
                .fixedSize()
                .accessibilityLabel("Add to song")
            }
        }
    }
}

// MARK: - Sound

private struct SoundView: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                EnvelopeEditor(model: model)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Effects").font(.headline)
                    EffectRow(name: "Dist", value: $model.song.sound.drive)
                    EffectRow(name: "Chorus", value: $model.song.sound.chorus)
                    EffectRow(name: "Delay", value: $model.song.sound.delay)
                    Picker("Delay time", selection: $model.song.sound.delayTime) {
                        ForEach(Sound.DelayTime.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.leading, 70)
                    .accessibilityLabel("Delay time, in beats of the song's tempo")
                    EffectRow(name: "Reverb", value: $model.song.sound.reverb)
                    Picker("Space", selection: $model.song.sound.space) {
                        ForEach(Sound.Space.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.leading, 70)
                    .accessibilityLabel("Reverb space")
                }
                Text("These shape the built-in sound only; the MIDI going to Live is unchanged. Each song keeps its own.")
                    .font(.footnote).foregroundStyle(faded)
            }
        }
    }
}

private struct EffectRow: View {
    let name: String
    @Binding var value: Double

    var body: some View {
        HStack {
            Text(name).font(.subheadline).frame(width: 62, alignment: .leading)
            Slider(value: $value, in: 0...1)
            Text(value == 0 ? "Off" : "\(Int((value * 100).rounded()))%")
                .font(.caption.monospacedDigit()).foregroundStyle(faded)
                .frame(width: 36, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct EnvelopeEditor: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { model.song.sound.envelope != nil }, set: { model.useEnvelope($0) })) {
                Text("Envelope").font(.headline)
            }
            if let envelope = model.song.sound.envelope {
                EnvelopeCurve(envelope: envelope).frame(height: 64)
                // the sliders read as time (right is slower), the DX7 stores rates (99 is fastest)
                EffectRow(name: "Attack", value: time(\.attack))
                EffectRow(name: "Decay", value: time(\.decay))
                EffectRow(name: "Sustain", value: Binding(
                    get: { Double(envelope.sustain) / 99 },
                    set: { model.song.sound.envelope?.sustain = Int(($0 * 99).rounded()) }))
                EffectRow(name: "Release", value: time(\.release))
            } else {
                Text("Each voice uses its own. Turn it on to shape how every note fades in, holds and fades out.")
                    .font(.footnote).foregroundStyle(faded)
            }
        }
    }

    private func time(_ rate: WritableKeyPath<Envelope, Int>) -> Binding<Double> {
        Binding(get: { Double(99 - (model.song.sound.envelope?[keyPath: rate] ?? 99)) / 99 },
                set: { model.song.sound.envelope?[keyPath: rate] = 99 - Int(($0 * 99).rounded()) })
    }
}

private struct EnvelopeCurve: View {
    let envelope: Envelope

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func span(_ rate: Int) -> Double { Double(99 - rate) / 99 * w * 0.27 + 2 }
            let a = span(envelope.attack), d = span(envelope.decay), r = span(envelope.release)
            let s = h - Double(envelope.sustain) / 99 * h
            var path = Path()
            path.move(to: CGPoint(x: 0, y: h))
            path.addLine(to: CGPoint(x: a, y: 0))
            path.addLine(to: CGPoint(x: a + d, y: s))
            path.addLine(to: CGPoint(x: w - r - 4, y: s))   // held while the pad is down
            path.addLine(to: CGPoint(x: w - 4, y: h))
            context.fill(path, with: .color(sky))
            context.stroke(path, with: .color(ink), lineWidth: 2)
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(paper))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ink, lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}

/// The DX7 voice: M2DX-Core's factory voices by category, your imported bank, and the import.
private struct VoiceMenu: View {
    @Bindable var model: AppModel
    @State private var importing = false
    @State private var importFailed = false

    var body: some View {
        Menu {
            ForEach(DX7FactoryPresets.banks, id: \.name) { bank in
                Menu(bank.name.capitalized) {
                    ForEach(bank.presets) { voiceButton($0.name, id: $0.name) }
                }
            }
            if !model.userBank.isEmpty {
                Menu("Your bank") {
                    ForEach(model.userBank.indices, id: \.self) { voiceButton(model.userBank[$0].name, id: "user/\($0)") }
                }
            }
            Divider()
            Button("Import DX7 bank (.syx)…") { importing = true }
        } label: {
            HStack(spacing: 6) {
                Label(model.voice.name.trimmingCharacters(in: .whitespaces), systemImage: "pianokeys")
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(InkButton())
        .fixedSize()
        .accessibilityLabel("Voice: \(model.voice.name)")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.data]) { result in
            if case .success(let url) = result { importFailed = !model.importBank(from: url) }
        }
        .alert("That file isn't a DX7 bank", isPresented: $importFailed) {
            Button("OK") {}
        } message: {
            Text("Pick a .syx file with a 32-voice DX7 bulk dump (4,104 bytes).")
        }
    }

    private func voiceButton(_ name: String, id: String) -> some View {
        Button {
            model.song.voice = id
        } label: {
            let title = name.trimmingCharacters(in: .whitespaces)
            if model.song.voice == id { Label(title, systemImage: "checkmark") } else { Text(title) }
        }
    }
}

// MARK: - Chord types and pads

/// The chord-type wheel, with the voicing and octave steppers on either side.
private struct TypeArea: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack {
            SmallStepper(label: "Voice", value: $model.voicing, range: -3...3)
            Spacer(minLength: 4)
            TypeStick(model: model).frame(width: 156, height: 156)
            Spacer(minLength: 4)
            SmallStepper(label: "Oct", value: $model.octave, range: -2...2)
        }
    }
}

/// Push toward a chord type while you play; it springs back to the middle, Maj.
/// A quick push keeps that type until you push it again or tap the middle.
struct TypeStick: View {
    let model: AppModel
    @State private var knob = CGSize.zero
    @State private var held: ChordType?
    @State private var moved = false

    /// Around the wheel, in degrees counterclockwise from the right, in ChordType's order (alike types side by side).
    static let ring: [(type: ChordType, angle: Double)] = [
        (.seven, 90), (.maj7, 45), (.sus2, 0), (.sus4, -45), (.aug, -90), (.dim, -135), (.min, 180), (.min7, 135),
    ]

    /// Which way the stick points, `dx`/`dy` from the middle in screen points (y down); nil inside the middle third.
    static func zone(_ dx: Double, _ dy: Double, radius: Double) -> ChordType? {
        guard (dx * dx + dy * dy).squareRoot() > radius / 3 else { return nil }
        let angle = atan2(-dy, dx) * 180 / .pi
        return ring.min { abs(remainder($0.angle - angle, 360)) < abs(remainder($1.angle - angle, 360)) }!.type
    }

    var body: some View {
        GeometryReader { geo in
            let r = min(geo.size.width, geo.size.height) / 2
            ZStack {
                Circle().fill(paper).overlay(Circle().strokeBorder(ink, lineWidth: 1.5))
                ForEach(Self.ring, id: \.type) { item in
                    let on = model.chordType == item.type
                    Text(item.type.label)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 8).fill(on ? mustard : .clear))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ink, lineWidth: on ? 1.5 : 0))
                        .offset(x: cos(item.angle * .pi / 180) * r * 0.75, y: -sin(item.angle * .pi / 180) * r * 0.75)
                }
                Circle()
                    .fill(model.chordType == nil ? paper : mustard)
                    .overlay(Circle().strokeBorder(ink, lineWidth: 1.5))
                    .frame(width: r * 0.7, height: r * 0.7)
                    .overlay(Text(model.chordType?.label ?? "Maj").font(.caption2.weight(.semibold)))
                    .offset(knob)
            }
            .frame(width: r * 2, height: r * 2)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let dx = drag.location.x - r, dy = drag.location.y - r
                    let reach = min(1, r * 0.4 / max((dx * dx + dy * dy).squareRoot(), 1))
                    knob = CGSize(width: dx * reach, height: dy * reach)
                    let zone = Self.zone(dx, dy, radius: r)
                    if zone != nil { moved = true }
                    guard zone != held else { return }
                    if let held { model.typeUp(held) }
                    if let zone { model.typeDown(zone) }
                    held = zone
                }
                .onEnded { _ in
                    if let held { model.typeUp(held) } else if !moved { model.clearType() }
                    held = nil
                    moved = false
                    withAnimation(.spring(duration: 0.25)) { knob = .zero }
                })
        }
        .sensoryFeedback(.selection, trigger: model.chordType)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chord type")
        .accessibilityValue(model.chordType?.label ?? "Maj")
        .accessibilityAdjustableAction { direction in
            let all: [ChordType?] = [nil] + ChordType.allCases
            let i = all.firstIndex(of: model.chordType) ?? 0
            let next = all[(i + (direction == .increment ? 1 : all.count - 1)) % all.count]
            if let next { model.typeDown(next); model.typeUp(next) } else { model.clearType() }
        }
    }
}

private struct SmallStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    var body: some View {
        HStack(spacing: 2) {
            Button { value = max(value - 1, range.lowerBound) } label: { Image(systemName: "minus").frame(width: 22, height: 28) }
            VStack(spacing: 0) {
                Text(label).font(.system(size: 9)).foregroundStyle(faded)
                Text(value > 0 ? "+\(value)" : "\(value)").font(.caption.monospacedDigit())
            }
            .frame(minWidth: 28)
            Button { value = min(value + 1, range.upperBound) } label: { Image(systemName: "plus").frame(width: 22, height: 28) }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            value = direction == .increment ? min(value + 1, range.upperBound) : max(value - 1, range.lowerBound)
        }
    }
}

private struct PadGrid: View {
    let model: AppModel
    let tall: Bool   // Play mode: the pads grow into the free space
    @State private var width: CGFloat = 0

    var body: some View {
        let heights: ClosedRange<CGFloat> = tall ? 84...130 : 62...62
        VStack(spacing: 8) {
            // I ii iii centered over IV V vi vii°: the same pad width, so in half a pad and a gap from each side
            HStack(spacing: 8) { ForEach(0..<3, id: \.self) { Pad(model: model, degree: $0, heights: heights) } }
                .padding(.horizontal, (width + 8) / 8)
            HStack(spacing: 8) { ForEach(3..<7, id: \.self) { Pad(model: model, degree: $0, heights: heights) } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct Pad: View {
    let model: AppModel
    let degree: Int
    let heights: ClosedRange<CGFloat>
    @State private var down = false

    var body: some View {
        let chord = model.resolve(model.spec(degree: degree))
        let name = chord.name
        let numeral = romanNumeral(degree: degree, key: model.song.key, scale: model.song.scale, quality: chord.quality)
        VStack(alignment: .leading) {
            HStack {
                Text(numeral).font(.caption.weight(.medium)).opacity(0.75)
                #if os(macOS)
                Spacer()
                Text(String(AppModel.padKeys[degree]).uppercased()).font(.caption2.weight(.bold)).opacity(0.6)
                #endif
            }
            Spacer(minLength: 0)
            Text(name).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: heights.lowerBound, maxHeight: heights.upperBound, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(down ? mustard : padColors(degree).fill))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ink, lineWidth: 2))
        .foregroundStyle(down ? ink : padColors(degree).text)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in if !down { down = true; model.pressPad(degree) } }
            .onEnded { _ in down = false; model.releasePad(degree) })
        .sensoryFeedback(.impact(weight: .light), trigger: down) { _, new in new }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(numeral), \(name)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            model.pressPad(degree)
            Task { try? await Task.sleep(for: .seconds(0.6)); model.releasePad(degree) }
        }
    }
}

// MARK: - Settings

private struct SettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var destinations: [MIDIOut.Destination] = []
    @State private var confirmNew = false
    @State private var showBluetooth = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Built-in sound", isOn: $model.soundOn)
                    #if os(iOS)
                    LabeledContent("Playing through", value: model.outputName)
                    #endif
                } header: {
                    Text("Audio out")
                } footer: {
                    #if os(iOS)
                    Text("Plug a USB-C audio interface or headphone adapter into the iPhone and the sound goes there (outputs 1 and 2). MIDI out is not affected.")
                    #else
                    Text("The sound goes to the Mac's output, set in System Settings › Sound.")
                    #endif
                }
                Section {
                    Picker("Send to", selection: $model.midiDestination) {
                        Text("Virtual port only").tag(MIDIUniqueID?.none)
                        ForEach(destinations) { Text($0.name).tag(MIDIUniqueID?.some($0.id)) }
                    }
                    Picker("Channel", selection: $model.midiChannel) {
                        ForEach(0..<16, id: \.self) { Text("\($0 + 1)").tag($0) }
                    }
                    Button("Refresh destinations") { destinations = MIDIOut.destinations() }
                    #if os(iOS)
                    Button("Bluetooth MIDI…") { showBluetooth = true }
                    #endif
                } header: {
                    Text("MIDI out")
                } footer: {
                    Text("Every chord also goes out on the virtual port \"Petalchord\". To reach Ableton Live on a Mac: connect over Wi-Fi in Audio MIDI Setup › Network, or over Bluetooth MIDI, then pick that connection here and enable it as a MIDI input in Live.")
                }
                Section {
                    Button("New song", role: .destructive) { confirmNew = true }
                }
                // Apache-2.0 asks apps that ship M2DX-Core to show its NOTICE attributions
                Section("Credits") {
                    Text("DX7 engine: M2DX-Core, © 2024-2026 Hakaru, Apache License 2.0. It contains code derived from music-synthesizer-for-android, © 2012 Google Inc., Apache License 2.0.")
                        .font(.footnote)
                    Link("github.com/hakaru/M2DX-Core", destination: URL(string: "https://github.com/hakaru/M2DX-Core")!)
                        .font(.footnote)
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Start a new song? The current one is replaced.", isPresented: $confirmNew, titleVisibility: .visible) {
                Button("New song", role: .destructive) { model.newSong(); dismiss() }
            }
            #if os(iOS)
            .sheet(isPresented: $showBluetooth) { BluetoothMIDIView() }
            #endif
        }
        .onAppear { destinations = MIDIOut.destinations() }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
    }
}

#if os(iOS)
/// The system's panel that advertises this iPhone as a Bluetooth MIDI device.
private struct BluetoothMIDIView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UINavigationController {
        UINavigationController(rootViewController: CABTMIDILocalPeripheralViewController())
    }
    func updateUIViewController(_ controller: UINavigationController, context: Context) {}
}
#endif
