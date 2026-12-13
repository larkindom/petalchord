# Petalchord

A free chord sketchpad for iPhone and iPad. Pick a key, play a whole chord with one finger, change its type with a
second, arrange the chords into sections, and send it all to Ableton Live (or any DAW) as MIDI.

![The Mac preview](docs/mac-preview.png)

## What it does

- **7 chord pads**, the chords of your key (major or minor), coloured by function: tonic, subdominant, dominant.
- **Chord types**: Maj, Min, Dim, Aug, Sus2, Sus4, plus 6, 7, M7 and 9 on top. Tap a type to latch it, or hold it
  while you play for a one-off. With no type, a pad plays the key's own chord; **7** adds the key's own seventh
  (Cmaj7, Dm7, G7, Bm7b5 in C).
- **Voice** inverts the chord (each step moves the lowest note up an octave, or the highest down); **Oct** shifts it.
- **Arrange**: turn on Rec (●) and every chord you play lands in the current section. Tap a chord to hear it;
  long-press it to change its length, move, duplicate, replace or delete it. Long-press a section to rename,
  duplicate or delete it. Chords are stored as scale degrees, so changing the key transposes the whole song.
- **Play** loops the song (or, with the loop button on ⟲¹, the current section) at the tempo you set.
- **MIDI out**, live, while you play and during playback. **Export** (the share button) a `.mid` file of the
  whole song to drag into Live.
- A built-in two-operator FM electric piano, which you can turn off in Settings when Live does the sound.
- The song saves itself.

## Build it

You need Xcode 16 or newer (free, from the Mac App Store).

1. Open `Petalchord.xcodeproj`.
2. Select the **Petalchord** target › **Signing & Capabilities**: choose your Team and change the bundle identifier
   from `com.example.petalchord` to one of your own (for example `com.yourname.petalchord`).
3. Pick your iPhone (or a simulator) and press Run.

With a free Apple ID the app runs on your own iPhone for 7 days at a time; a paid developer account removes that limit.

**Without Xcode**, the chord engine, the MIDI and the screen also run as a Mac window, handy for trying it with Live:

```
cd PetalchordKit
swift run PetalchordMac
```

Tests: open the package in Xcode and press ⌘U, or `swift test` in `PetalchordKit` (with only the Command Line Tools,
add `-Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks` and the same path as
`-Xlinker -rpath`).

## Play it into Ableton Live

Petalchord always sends on a virtual MIDI port called **Petalchord**, and also to the one destination you pick in
Settings › MIDI out (channel 1 by default).

- **Mac preview**: in Live, Settings › Link, Tempo & MIDI, set **Track** on for the input **Petalchord**. Arm a MIDI
  track with an instrument and play.
- **iPhone over Wi-Fi** (same network): on the Mac open **Audio MIDI Setup** › Window › Show MIDI Studio and
  double-click **Network**. Add a session under My Sessions (+) and tick it; under Directory select the iPhone and
  press Connect. In Petalchord, Settings › MIDI out › **Send to: Network Session 1** (Refresh if it isn't listed).
  In Live, turn on Track for that network session's input.
- **iPhone over Bluetooth**: Petalchord › Settings › **Bluetooth MIDI…** to advertise the iPhone. On the Mac, Audio MIDI
  Setup › MIDI Studio › the Bluetooth button › connect to it. Pick the new Bluetooth destination in Petalchord's
  **Send to**, and turn on Track for it in Live.
- **Or skip the cable**: export the `.mid` file (AirDrop it to the Mac) and drag it onto a MIDI track.

Turn off **Built-in sound** in Settings so you only hear Live.

## Put it on the App Store

1. Join the [Apple Developer Program](https://developer.apple.com/programs/) ($99 a year, needed even for a free app).
2. In [App Store Connect](https://appstoreconnect.apple.com), create the app with your bundle identifier.
3. **Privacy policy URL**: publish [PRIVACY.md](PRIVACY.md) (for example with GitHub Pages) and use its address.
   App Privacy: **Data Not Collected**.
4. Screenshots (6.9" iPhone, and 13" iPad since the app runs on iPad), a description, keywords, the age rating
   and the Music category.
5. In Xcode: Product › Archive › Distribute App › App Store Connect, then submit the build for review.

The export-compliance answer (no non-exempt encryption) is already in `Info.plist`. The app asks for the **audio
background mode**: iOS requires it for an app's own MIDI port, and it keeps chords and playback sounding when you
switch apps. If App Review asks, that is the reason to give.

## Layout

| Path | What |
|---|---|
| `App/` | The iOS app target: its entry point and the icon |
| `PetalchordKit/Sources/PetalchordKit/Theory.swift` | Keys, scale degrees, chord types, voicing and chord names |
| `.../Song.swift`, `.../MIDIFile.swift` | The song (sections of chords) and its export as a Standard MIDI File |
| `.../AppModel.swift` | Pads, chord-type buttons, recording, arranging, playback, saving |
| `.../Synth.swift`, `.../MIDIOut.swift` | The built-in FM voice (AVAudioEngine) and MIDI out (CoreMIDI) |
| `.../Views.swift` | The SwiftUI screens |
| `PetalchordKit/Sources/PetalchordMac` | The Mac preview window |

## Not in v1

A DX7 (6-operator) engine, sync to Live's tempo (Ableton Link or MIDI clock), an AUv3 plug-in, more than one saved
song, and a separate bass part. The DX7 is planned with [M2DX-Core](https://github.com/hakaru/M2DX-Core)
(Apache-2.0); stay with MIT- or Apache-licensed code, since GPL code cannot go on the App Store.

## License

MIT, see [LICENSE](LICENSE).
