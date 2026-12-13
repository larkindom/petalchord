// node web/theory.test.mjs — the browser chords match the app's (PetalchordKitTests).
import assert from "node:assert/strict";
import { RING, resolve, zone } from "./theory.js";

const type = (label) => RING.find((t) => t.label === label);
const names = (t, key = 0, scale = "major") => [0, 1, 2, 3, 4, 5, 6].map((d) => resolve(d, t, key, scale).name);

assert.deepEqual(names(null), ["C", "D", "E", "F", "G", "A", "B"]);              // the middle: major on every pad
assert.deepEqual(names(null, 9, "minor"), ["A", "B", "C", "D", "E", "F", "G"]);  // A minor's degrees
assert.deepEqual(resolve(4, null, 0, "major").notes, [55, 59, 62]);              // G3 B3 D4, as the app sends over MIDI
assert.deepEqual(
  RING.map((t) => [0, 1, 4].map((d) => resolve(d, t, 0, "major").name)),
  [["C7", "D7", "G7"], ["Cmaj7", "Dmaj7", "Gmaj7"], ["Csus2", "Dsus2", "Gsus2"], ["Csus4", "Dsus4", "Gsus4"],
   ["Caug", "Daug", "Gaug"], ["Cdim", "Ddim", "Gdim"], ["Cm", "Dm", "Gm"], ["Cm7", "Dm7", "Gm7"]]);
assert.deepEqual(["Min", "Dim", "Aug"].map((l) => resolve(1, type(l), 0, "major").numeral), ["ii", "ii°", "II+"]);
assert.deepEqual(resolve(0, null, 0, "major", 1).notes, [52, 55, 60]);           // voicing up: E G C
assert.deepEqual(resolve(0, null, 0, "major", -1).notes, [43, 48, 52]);          // voicing down: G C E
assert.deepEqual(resolve(0, null, 0, "major", 0, 1).notes, [60, 64, 67]);        // an octave up

assert.equal(zone(0, 0, 60), null);
assert.equal(zone(15, -5, 60), null);                                            // inside the middle third
assert.equal(zone(0, -50, 60).label, "7");                                       // up (screen y grows down)
assert.equal(zone(0, 50, 60).label, "Aug");
assert.equal(zone(-35, 35, 60).label, "Dim");
assert.equal(zone(-50, 1, 60).label, "Min");                                     // across the ±180° seam
assert.equal(zone(-35, -35, 60).label, "m7");
assert.equal(zone(48, -12, 60).label, "Sus2");                                   // nearest point wins
console.log("theory ok");
