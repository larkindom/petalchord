// The song and its arranging, as PetalchordKit's AppModel and MIDIFile do it. The page saves the song itself.
import { RING, resolve } from "./theory.js";

// shortcut: not crypto.randomUUID, which Safari only offers on https pages and this is served over plain http on Wi-Fi
const uid = () => Math.random().toString(36).slice(2, 10) + Date.now().toString(36);

/** Verse and Chorus, empty, in that order; 100 bpm; no effects. Chords are { degree, type, voicing, octave },
 *  `type` a RING label or null for major, so changing the key transposes the whole song. */
export function newSong() {
  const sections = [{ id: uid(), name: "Verse", steps: [] }, { id: uid(), name: "Chorus", steps: [] }];
  return {
    key: 0, scale: "major", tempo: 100, voice: "E.Piano",
    sound: { envelope: null, drive: 0, chorus: 0, delay: 0, reverb: 0, delayBeats: 0.75, space: "hall" },
    sections, order: sections.map((s) => ({ id: uid(), section: s.id })),
  };
}

/** The chord a step plays in the song's key. */
export function chordOf(spec, song) {
  return resolve(spec.degree, RING.find((t) => t.label === spec.type) ?? null, song.key, song.scale, spec.voicing, spec.octave);
}

/** A song and what's selected in it, with the edits Arrange makes. */
export class Arranger {
  constructor(song = newSong()) {
    this.song = song;
    this.selectedEntry = song.order[0]?.id ?? null;
    this.selectedSection = song.order[0]?.section ?? song.sections[0].id;
    this.selectedStep = null;
  }

  get section() { return this.song.sections.find((s) => s.id === this.selectedSection) ?? this.song.sections[0]; }
  sectionById(id) { return this.song.sections.find((s) => s.id === id); }

  /** Every step in play order, repeats included. */
  get steps() { return this.song.order.flatMap((e) => this.sectionById(e.section)?.steps ?? []); }

  /** What playback goes through: the song order, or only the selected section. */
  parts(loopSection) {
    return loopSection
      ? [{ entry: null, steps: this.section.steps }]
      : this.song.order.map((e) => ({ entry: e.id, steps: this.sectionById(e.section)?.steps ?? [] }));
  }

  // ---- chords in the selected section

  /** After the selected chord if it is in this section, otherwise at the end; the new chord becomes the selected one. */
  insert(chord) {
    const steps = this.section.steps, step = { id: uid(), chord: { ...chord }, beats: 4 };
    const i = steps.findIndex((s) => s.id === this.selectedStep);
    steps.splice(i < 0 ? steps.length : i + 1, 0, step);
    this.selectedStep = step.id;
  }

  locate(id) {
    for (const section of this.song.sections) {
      const i = section.steps.findIndex((s) => s.id === id);
      if (i >= 0) return { steps: section.steps, i };
    }
    return null;
  }

  setBeats(id, beats) { const at = this.locate(id); if (at) at.steps[at.i].beats = beats; }

  moveStepBy(id, offset) {
    const at = this.locate(id), to = at ? at.i + offset : -1;
    if (to < 0 || to >= at.steps.length) return;
    [at.steps[at.i], at.steps[to]] = [at.steps[to], at.steps[at.i]];
  }

  /** A drag that ends on `target`: the chord takes its place. */
  moveStep(id, target) {
    const from = this.locate(id), to = this.locate(target);
    if (id === target || !from || !to || from.steps !== to.steps) return;
    from.steps.splice(to.i, 0, ...from.steps.splice(from.i, 1));
  }

  duplicateStep(id) {
    const at = this.locate(id);
    if (at) at.steps.splice(at.i + 1, 0, { ...structuredClone(at.steps[at.i]), id: uid() });
  }

  replaceStep(id, chord) { const at = this.locate(id); if (at && chord) at.steps[at.i].chord = { ...chord }; }

  deleteStep(id) { const at = this.locate(id); if (at) at.steps.splice(at.i, 1); }

  // ---- sections and the song order

  select(entryId) {
    const entry = this.song.order.find((e) => e.id === entryId);
    if (!entry) return;
    this.selectedEntry = entry.id;
    this.selectedSection = entry.section;
  }

  /** A new, empty section at the end of the song. */
  addSection() {
    const section = { id: uid(), name: `Section ${this.song.sections.length + 1}`, steps: [] };
    this.song.sections.push(section);
    this.addToSong(section.id);
  }

  /** Plays `sectionId` again at the end of the song. */
  addToSong(sectionId) {
    const entry = { id: uid(), section: sectionId };
    this.song.order.push(entry);
    this.select(entry.id);
  }

  /** The same section once more, right after this place. */
  repeatEntry(id) {
    const i = this.song.order.findIndex((e) => e.id === id);
    if (i < 0) return;
    const entry = { id: uid(), section: this.song.order[i].section };
    this.song.order.splice(i + 1, 0, entry);
    this.select(entry.id);
  }

  /** A copy of this place's section to change on its own (a second verse), right after it. */
  copyEntry(id) {
    const i = this.song.order.findIndex((e) => e.id === id);
    if (i < 0) return;
    const from = this.sectionById(this.song.order[i].section);
    const copy = { id: uid(), name: `${from.name} 2`, steps: from.steps.map((s) => ({ ...structuredClone(s), id: uid() })) };
    this.song.sections.splice(this.song.sections.indexOf(from) + 1, 0, copy);
    const entry = { id: uid(), section: copy.id };
    this.song.order.splice(i + 1, 0, entry);
    this.select(entry.id);
  }

  removeFromSong(id) { this.song.order = this.song.order.filter((e) => e.id !== id); }

  /** As moveStep, for places in the song. */
  moveEntry(id, target) {
    const from = this.song.order.findIndex((e) => e.id === id), to = this.song.order.findIndex((e) => e.id === target);
    if (id === target || from < 0 || to < 0) return;
    this.song.order.splice(to, 0, ...this.song.order.splice(from, 1));
  }

  renameSection(id, name) { const s = this.sectionById(id); if (s && name?.trim()) s.name = name.trim(); }

  /** Gone from the song too; the last section stays. */
  deleteSection(id) {
    const i = this.song.sections.findIndex((s) => s.id === id);
    if (this.song.sections.length < 2 || i < 0) return;
    this.song.order = this.song.order.filter((e) => e.section !== id);
    this.song.sections.splice(i, 1);
    if (this.selectedSection === id) {
      this.selectedSection = this.song.sections[Math.max(i - 1, 0)].id;
      this.selectedEntry = this.song.order.find((e) => e.section === this.selectedSection)?.id ?? null;
    }
  }
}

/** A Standard MIDI File (format 0): the song in song order, one chord per step, at the song's tempo, channel 1. */
export function midiFile(song) {
  const ppq = 480, events = [];
  let tick = 0;
  for (const step of new Arranger(song).steps) {
    const end = tick + step.beats * ppq;
    for (const n of chordOf(step.chord, song).notes) {
      events.push([tick, [0x90, n, 100]], [end, [0x80, n, 0]]);
    }
    tick = end;
  }
  // at the same tick, note-offs before note-ons, so a repeated note restrikes
  events.sort((a, b) => a[0] - b[0] || a[1][0] - b[1][0]);

  const vlq = (v) => { const out = [v & 0x7f]; while ((v >>= 7) > 0) out.unshift((v & 0x7f) | 0x80); return out; };
  const be32 = (v) => [(v >>> 24) & 255, (v >>> 16) & 255, (v >>> 8) & 255, v & 255];
  const us = Math.round(60_000_000 / Math.max(song.tempo, 1));
  const track = [0x00, 0xff, 0x51, 0x03, (us >> 16) & 255, (us >> 8) & 255, us & 255];
  let last = 0;
  for (const [t, bytes] of events) { track.push(...vlq(t - last), ...bytes); last = t; }
  track.push(0x00, 0xff, 0x2f, 0x00);
  const ascii = (s) => [...s].map((c) => c.charCodeAt(0));
  return new Uint8Array([...ascii("MThd"), ...be32(6), 0, 0, 0, 1, ppq >> 8, ppq & 255, ...ascii("MTrk"), ...be32(track.length), ...track]);
}

/** A saved song, or null when there is none or it doesn't look like one. */
export function loadSong(json) {
  try {
    const song = JSON.parse(json);
    if (!Array.isArray(song?.sections) || !song.sections.length || !Array.isArray(song.order)) return null;
    return { ...newSong(), ...song, sound: { ...newSong().sound, ...song.sound } };
  } catch { return null; }
}
