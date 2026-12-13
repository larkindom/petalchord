// node web/song.test.mjs — arranging and MIDI export match the app's (ArrangeTests).
import assert from "node:assert/strict";
import { Arranger, chordOf, loadSong, midiFile } from "./song.js";

const a = new Arranger();
const chord = (degree, type = null) => ({ degree, type, voicing: 0, octave: 0 });
const names = () => a.section.steps.map((s) => chordOf(s.chord, a.song).name);

for (const d of [0, 3, 4]) a.insert(chord(d));                       // C F G
assert.deepEqual(names(), ["C", "F", "G"]);
a.selectedStep = a.section.steps[0].id;
a.insert(chord(5, "Min"));                                            // Am after the selected C
assert.deepEqual(names(), ["C", "Am", "F", "G"]);
const [c, am, f, g] = a.section.steps.map((s) => s.id);
a.moveStep(g, c);                                                     // drag G onto C
assert.deepEqual(names(), ["G", "C", "Am", "F"]);
a.moveStep(c, f);                                                     // drag C onto F, to its right
assert.deepEqual(names(), ["G", "Am", "F", "C"]);
a.moveStepBy(g, 1);
assert.deepEqual(names(), ["Am", "G", "F", "C"]);
a.duplicateStep(am); a.deleteStep(am); a.setBeats(f, 2); a.replaceStep(g, chord(4, "7"));
assert.deepEqual(names(), ["Am", "G7", "F", "C"]);
assert.equal(a.section.steps[2].beats, 2);

// the song order: Verse, Verse, Chorus, a copy to change
const [verse, chorus] = a.song.order;
a.select(chorus.id); a.insert(chord(4));                              // Chorus: G
a.repeatEntry(verse.id);
assert.deepEqual(a.song.order.map((e) => a.sectionById(e.section).name), ["Verse", "Verse", "Chorus"]);
a.copyEntry(chorus.id);
assert.deepEqual(a.song.order.map((e) => a.sectionById(e.section).name), ["Verse", "Verse", "Chorus", "Chorus 2"]);
assert.equal(a.section.name, "Chorus 2");
assert.equal(a.steps.length, 4 + 4 + 1 + 1);
a.moveEntry(a.song.order[3].id, a.song.order[0].id);
assert.equal(a.sectionById(a.song.order[0].section).name, "Chorus 2");

// MIDI: one note-on per chord tone, in song order, at the tempo
const midi = midiFile(a.song);
assert.deepEqual([...midi.slice(0, 4)].map((b) => String.fromCharCode(b)).join(""), "MThd");
const noteOns = [...midi].filter((b, i) => (b & 0xf0) === 0x90 && midi[i + 2] === 100).length;
assert.equal(noteOns, 10 * 3 + 2);                                    // ten chords, two of them G7 with four notes
assert.deepEqual([...midi.slice(26, 29)], [0x09, 0x27, 0xc0]);        // 600,000 µs a beat: 100 bpm

// deleting a section takes it out of the song; the last one stays
a.removeFromSong(a.song.order[0].id);
const chorusId = chorus.section;
a.deleteSection(chorusId);
assert.ok(!a.song.order.some((e) => e.section === chorusId));
for (const s of [...a.song.sections]) a.deleteSection(s.id);
assert.equal(a.song.sections.length, 1);

// saving and loading
assert.deepEqual(loadSong(JSON.stringify(a.song)).sections, a.song.sections);
assert.equal(loadSong("not json"), null);
assert.equal(loadSong('{"sections": []}'), null);
console.log("song ok");
