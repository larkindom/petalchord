import CoreMIDI
import SwiftUI
#if os(iOS)
import CoreAudioKit
#endif

private let ink = Color(red: 0.07, green: 0.06, blue: 0.09)
private let card = Color.white.opacity(0.07)
private let petal = Color(red: 0.96, green: 0.56, blue: 0.74)

/// Tonic (I iii vi), subdominant (ii IV) and dominant (V vii) chords get their own colour.
private func padHue(_ degree: Int) -> Double { [0.52, 0.11, 0.52, 0.11, 0.93, 0.52, 0.93][degree] }

public struct ContentView: View {
    @State private var model = AppModel()
    @State private var showSettings = false

    public init() {}

    public var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("petalchord").font(.title3.weight(.semibold)).foregroundStyle(petal)
                Spacer()
                Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3").font(.title3) }
                    .accessibilityLabel("Settings")
            }
            KeyBar(model: model)
            ArrangerView(model: model)
            Spacer(minLength: 0)
            TypeBar(model: model)
            PadGrid(model: model)
        }
        .padding()
        .background(ink.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .tint(petal)
        .sheet(isPresented: $showSettings) { SettingsView(model: model) }
    }
}

private struct KeyBar: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack {
            Picker("Key", selection: $model.song.key) {
                ForEach(0..<12, id: \.self) { Text(noteNames[$0]).tag($0) }
            }
            .pickerStyle(.menu)
            .fixedSize()
            Picker("Scale", selection: $model.song.scale) {
                Text("Major").tag(ScaleKind.major)
                Text("Minor").tag(ScaleKind.minor)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 170)
            Spacer()
        }
    }
}

// MARK: - Arranger

private struct ArrangerView: View {
    @Bindable var model: AppModel
    @State private var renaming: UUID?
    @State private var newName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.song.sections) { section in
                        let selected = section.id == model.song.sections[model.sectionIndex].id
                        Text(section.name)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(selected ? petal.opacity(0.35) : card))
                            .onTapGesture { model.selectedSection = section.id }
                            .contextMenu {
                                Button("Rename") { newName = section.name; renaming = section.id }
                                Button("Duplicate") { model.duplicateSection(section.id) }
                                Button("Delete", role: .destructive) { model.deleteSection(section.id) }
                                    .disabled(model.song.sections.count < 2)
                            }
                            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    }
                    Button { model.addSection() } label: { Image(systemName: "plus").padding(6) }
                        .accessibilityLabel("Add section")
                }
            }

            StepStrip(model: model)
            TransportBar(model: model)
        }
        .alert("Rename section", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("OK") { if let renaming { model.renameSection(renaming, newName) } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct StepStrip: View {
    @Bindable var model: AppModel

    var body: some View {
        let steps = model.song.sections[model.sectionIndex].steps
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if steps.isEmpty {
                        Text("Turn on Rec, then play the pads to add chords here.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .frame(height: 64)
                    }
                    ForEach(steps) { step in
                        StepCard(model: model, step: step).id(step.id)
                    }
                }
            }
            .onChange(of: model.selectedStep) { _, id in withAnimation { proxy.scrollTo(id) } }
            .onChange(of: model.playingStep) { _, id in if let id { withAnimation { proxy.scrollTo(id) } } }
        }
    }
}

private struct StepCard: View {
    @Bindable var model: AppModel
    let step: Step

    var body: some View {
        let name = model.resolve(step.chord).name
        let playing = model.playingStep == step.id
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
            Text("\(step.beats) beat\(step.beats == 1 ? "" : "s")").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(8)
        .frame(width: CGFloat(44 + step.beats * 14), height: 64, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(playing ? petal.opacity(0.55) : card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(petal, lineWidth: model.selectedStep == step.id ? 2 : 0))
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
        HStack(spacing: 14) {
            Button { model.togglePlay() } label: {
                Image(systemName: model.isPlaying ? "stop.fill" : "play.fill").font(.title2).frame(width: 36)
            }
            .accessibilityLabel(model.isPlaying ? "Stop" : "Play")

            Button { model.recording.toggle() } label: {
                Image(systemName: "record.circle").font(.title2)
                    .foregroundStyle(model.recording ? Color.red : Color.secondary)
            }
            .accessibilityLabel("Record chords")
            .accessibilityAddTraits(model.recording ? .isSelected : [])

            Button { model.loopSection.toggle() } label: {
                Image(systemName: model.loopSection ? "repeat.1" : "repeat").font(.title3)
            }
            .accessibilityLabel(model.loopSection ? "Looping this section" : "Looping the song")

            Spacer()
            Stepper(value: $model.song.tempo, in: 40...240, step: 1) {
                Text("\(Int(model.song.tempo)) bpm").font(.subheadline).monospacedDigit()
            }
            .fixedSize()

            ShareLink(item: AppModel.midiURL) { Image(systemName: "square.and.arrow.up").font(.title3) }
                .disabled(model.song.sections.allSatisfy(\.steps.isEmpty))
                .accessibilityLabel("Export MIDI file")
        }
    }
}

// MARK: - Chord types and pads

private struct TypeBar: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(Quality.allCases) { TypeButton(model: model, key: .quality($0), label: $0.label) }
            }
            HStack(spacing: 6) {
                ForEach(Extension.allCases) { TypeButton(model: model, key: .ext($0), label: $0.label) }
                Divider().frame(height: 28)
                SmallStepper(label: "Voice", value: $model.voicing, range: -3...3)
                SmallStepper(label: "Oct", value: $model.octave, range: -2...2)
            }
        }
    }
}

private struct TypeButton: View {
    let model: AppModel
    let key: AppModel.TypeKey
    let label: String

    var body: some View {
        let on = model.isOn(key)
        Text(label)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(on ? petal : card))
            .foregroundStyle(on ? Color.black : Color.primary)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in model.typeDown(key) }
                .onEnded { _ in model.typeUp(key) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.typeDown(key); model.typeUp(key) }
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
                Text(label).font(.system(size: 9)).foregroundStyle(.secondary)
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

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(0..<7, id: \.self) { Pad(model: model, degree: $0) }
        }
    }
}

private struct Pad: View {
    let model: AppModel
    let degree: Int
    @State private var down = false

    var body: some View {
        let name = model.resolve(model.spec(degree: degree)).name
        let numeral = romanNumeral(degree: degree, key: model.song.key, scale: model.song.scale)
        VStack(alignment: .leading) {
            Text(numeral).font(.caption.weight(.medium)).opacity(0.75)
            Spacer(minLength: 0)
            Text(name).font(.title3.weight(.bold)).lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14)
            .fill(Color(hue: padHue(degree), saturation: 0.55, brightness: down ? 0.95 : 0.5)))
        .foregroundStyle(down ? Color.black : Color.white)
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
                Section("Sound") {
                    Toggle("Built-in sound", isOn: $model.soundOn)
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
