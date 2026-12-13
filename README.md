# Petalchord

A free chord sketchpad for iPhone and iPad. Pick a key, play a whole chord with one finger, change its type with a
second, arrange the chords into sections, and send it all to Ableton Live (or any DAW) as MIDI.

<p align="center">
  <img src="docs/play.png" width="260" alt="Play: the chord square lit with Dm7, the wheel latched on m7, and the seven pads reading Cm7 to Bm7">
  <img src="docs/arrange.png" width="260" alt="Arrange: the song's sections Verse, Verse, Chorus, the Verse's chords C Am F G, and play, loop, tempo and export">
  <img src="docs/sound.png" width="260" alt="Sound: the envelope curve and its four sliders, then Dist, Chorus and Delay">
</p>
<p align="center"><sub>Play, Arrange and Sound, from the Mac preview</sub></p>

## What it does

Three modes, switched at the top: **Play**, **Arrange** and **Sound**. The key and voice menus sit under them, and
the chord-type wheel and the pads stay at the bottom in all three.

- **Key**: one menu with all 24 keys: C maj, C min, C# maj, C# min…
- **7 chord pads**, one per degree of your key, three over four: I ii iii on top, IV V vi vii below. I, IV and V are
  green; ii, iii, vi and vii blue. Each pad's numeral follows the chord it plays (ii over D minor, II over D major).
- **Chord-type wheel**, the only way to pick a type. The middle is **Maj**: with the wheel left alone, every pad plays
  a major chord. Push toward one of eight points while you play, alike types side by side: **7** and **M7** at the
  top, **Sus2** and **Sus4** on the right, **Aug** and **Dim** at the bottom, **Min** and **m7** on the left (C7, Cmaj7,
  Csus2, Csus4, Caug, Cdim, Cm, Cm7 on the C pad). It springs back to the middle. A quick push keeps that type until
  you push it again or tap the middle.
- **Voice** inverts the chord (each step moves the lowest note up an octave, or the highest down); **Oct** shifts it.
- **Play**: the key and voice, the chord you're playing in a small square (lit while it sounds), the wheel and the pads.
- **Arrange**: the song large. Tap a pad to add its chord after the selected one. Drag chords to reorder them;
  long-press one for its length, duplicate, replace or delete. The **Song** lane lines up sections in play order,
  repeats included (Verse, Verse, Chorus…): drag to reorder, long-press to repeat, copy, rename or remove, **+** to
  add. Chords are stored as scale degrees, so changing the key transposes the whole song.
- **Sound**: an **ADSR envelope** for the volume (off: each voice's own), and **effects**: Dist,
  Chorus, Delay (in time with the song: 1/16, 1/8, dotted 1/8, 1/4) and Reverb (Room, Hall, Plate, Cathedral).
  Each song keeps its sound. These shape the built-in sound only, not the MIDI.
- **Play from a keyboard** (the Mac preview, or an iPad or iPhone with one attached): **I O P** over **J K L ;**
  are the pads, laid out like the pads on screen under the right hand. The wheel is the eight keys around **S**, each
  where its type sits on the wheel: **W** 7, **E** M7, **D** Sus2, **C** Sus4, **X** Aug, **Z** Dim, **A** Min, **Q**
  m7, and **S** is the middle, Maj. Hold a type key while you play a pad, or tap it to keep it, just like the wheel.
- **Playback** loops the song order (or, with the loop button on ⟲¹, the current section) at the tempo you set.
- **MIDI out**, live, while you play and during playback. **Export** (the share button) a `.mid` file of the
  whole song, in song order, to drag into Live.
- A built-in **DX7 engine** ([M2DX-Core](https://github.com/hakaru/M2DX-Core): six operators, 32 algorithms) with
  its 40 original voices (pianos, bells, basses, brass, strings, organs…). Import your own DX7 bank (a 32-voice
  `.syx` file) from the voice menu. Turn the sound off in Settings when Live does the sound.
- **Audio out** to whatever the iPhone plays through, including a USB-C audio interface or headphone adapter
  (outputs 1 and 2), at about 5 ms of latency. Settings shows where the sound is going.
- The song saves itself.

## Play it in a phone's browser

`web/` is Petalchord as a web page, for trying it on a phone without installing anything: Play, Arrange and Sound,
the wheel, the pads and the keyboard keys, with a small FM synth in the browser (E.Piano, Bells, Organ, Strings, Brass,
Pluck; not the DX7 voices). The song is kept in the browser, and Arrange's **MIDI** button saves it as a MIDI file to
drag into Live. There's no live MIDI out: iPhone browsers can't send MIDI. In Arrange, tap a chord or section to select
it, and tap it again for its length, moving, copying and deleting.

<p align="center">
  <img src="docs/phone-browser.jpg" width="260" alt="The phone-browser version's Arrange tab: a song of Verse, Chorus, Verse, the Chorus's chords Fmaj7 Gsus4 Em Am7, and the wheel and pads">
</p>

Serve the folder from the Mac, then open it on a phone on the same Wi-Fi:

```sh
cd web && python3 -m http.server 8765 --bind 0.0.0.0
```

Open `http://<the Mac's address>:8765` on the phone (System Settings › Wi-Fi › Details shows the address). Share › Add
to Home Screen opens it full screen. `node web/theory.test.mjs` and `node web/song.test.mjs` check its chords,
arranging and MIDI file against the app's.

## Build it

You need Xcode 16 or newer (free, from the Mac App Store) and an iPhone or iPad on iOS 18 or later.

1. Open `Petalchord.xcodeproj`.
2. Select the **Petalchord** target › **Signing & Capabilities**: choose your Team and change the bundle identifier
   from `com.example.petalchord` to one of your own (for example `com.yourname.petalchord`).
3. Pick your iPhone (or a simulator) and press Run. The first build downloads M2DX-Core.

Run builds in Release (the shared scheme is set that way): the DX7 engine needs the optimiser to keep up in real time.

With a free Apple ID the app runs on your own iPhone for 7 days at a time; a paid developer account removes that limit.

**Without Xcode**, the chord engine, the MIDI and the screen also run as a Mac window, handy for trying it with Live:

```
cd PetalchordKit
swift run -c release PetalchordMac
```

### Preview it and leave feedback

The Mac preview opens at the size of an iPhone 15 or 16 screen less its status bar and home indicator (393 × 759 points) and plays through the same DX7 sound and MIDI as the phone.
When something feels off, press **⌘⇧F** (or **Feedback › Leave feedback on this screen…**), say what you'd change
and press Save. A picture of the window and your note go into `feedback/FEEDBACK.md`, which git ignores, ready to
hand to whoever makes the changes.

The preview can't show touch (a mouse presses one thing at a time, so holding a chord type while you play a pad
needs a phone), haptics, or how iPhone menus and sheets look.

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
| `.../Synth.swift`, `.../MIDIOut.swift` | The built-in DX7 sound (M2DX-Core in AVAudioEngine) and MIDI out (CoreMIDI) |
| `.../Views.swift` | The SwiftUI screens |
| `PetalchordKit/Sources/PetalchordMac` | The Mac preview window |

## Not in v1

Sync to Live's tempo (Ableton Link or MIDI clock), an AUv3 plug-in, editing DX7 voices beyond the volume envelope,
choosing output channels on a multichannel interface, more than one saved song or imported bank, and a separate bass
part. Stay with MIT- or Apache-licensed code, since GPL code cannot go on the
App Store. No Yamaha factory voices are included; users bring their own banks.

## License

MIT, see [LICENSE](LICENSE). The DX7 engine, [M2DX-Core](https://github.com/hakaru/M2DX-Core), is Apache-2.0;
the app shows its attribution in Settings › Credits.
