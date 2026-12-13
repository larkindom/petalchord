// Chords for the browser version: the same rules as PetalchordKit's Theory.swift, for the chords the wheel can make.

export const NOTE_NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"];

const STEPS = { major: [0, 2, 4, 5, 7, 9, 11], minor: [0, 2, 3, 5, 7, 8, 10] };
const TRIADS = { maj: [0, 4, 7], min: [0, 3, 7], dim: [0, 3, 6], aug: [0, 4, 8], sus2: [0, 2, 7], sus4: [0, 5, 7] };
const SUFFIX = { maj: "", min: "m", dim: "dim", aug: "aug", sus2: "sus2", sus4: "sus4" };
const SEVENTH_SUFFIX = { maj: "7", min: "m7", dim: "m7b5", aug: "7#5", sus2: "7sus2", sus4: "7sus4" };

/** The eight chord types around the wheel, clockwise from the top, alike ones side by side: the sevenths across the
 *  top, Sus2 and Sus4 on the right, Aug and Dim below, Min on the left between Dim and m7. The middle is major.
 *  `angle`: degrees counterclockwise from the right. `key`: the computer key for it, placed around S like the wheel. */
export const RING = [
  { label: "7", angle: 90, quality: "maj", seventh: 10, key: "w" },
  { label: "M7", angle: 45, quality: "maj", seventh: 11, key: "e" },
  { label: "Sus2", angle: 0, quality: "sus2", key: "d" },
  { label: "Sus4", angle: -45, quality: "sus4", key: "c" },
  { label: "Aug", angle: -90, quality: "aug", key: "x" },
  { label: "Dim", angle: -135, quality: "dim", key: "z" },
  { label: "Min", angle: 180, quality: "min", key: "a" },
  { label: "m7", angle: 135, quality: "min", seventh: 10, key: "q" },
];

/** The pads on I O P over J K L ;, laid out like the pads on screen. */
export const PAD_KEYS = ["i", "o", "p", "j", "k", "l", ";"];

/** Which way the wheel points, `dx`/`dy` from its middle in pixels (y down); null inside the middle third. */
export function zone(dx, dy, radius) {
  if (Math.hypot(dx, dy) <= radius / 3) return null;
  const angle = (Math.atan2(-dy, dx) * 180) / Math.PI;
  const off = (a) => Math.abs((((a - angle) % 360) + 540) % 360 - 180);
  return RING.reduce((best, item) => (off(item.angle) < off(best.angle) ? item : best));
}

/** The chord a pad plays: `degree` 0–6 of `key` (0 = C) in `scale` ("major" or "minor"), with a RING `type`
 *  or null for major. `voicing` +n moves the lowest note up an octave n times, -n the highest down. */
export function resolve(degree, type, key, scale, voicing = 0, octave = 0) {
  const root = STEPS[scale][degree];
  const quality = type ? type.quality : "maj";
  const intervals = [...TRIADS[quality]];
  if (type?.seventh) intervals.push(type.seventh);

  const byPitch = (a, b) => a - b;
  const notes = intervals.map((i) => 48 + key + root + i + 12 * octave).sort(byPitch);
  for (let i = 0; i < Math.max(voicing, 0); i++) { notes[0] += 12; notes.sort(byPitch); }
  for (let i = 0; i < Math.max(-voicing, 0); i++) { notes[notes.length - 1] -= 12; notes.sort(byPitch); }

  const suffix = type?.seventh === 11 ? "maj7" : type?.seventh === 10 ? SEVENTH_SUFFIX[quality] : SUFFIX[quality];
  const n = ["I", "II", "III", "IV", "V", "VI", "VII"][degree];
  const numeral = { min: n.toLowerCase(), dim: n.toLowerCase() + "°", aug: n + "+" }[quality] ?? n;
  return { name: NOTE_NAMES[(key + root) % 12] + suffix, notes: notes.map((x) => Math.min(Math.max(x, 0), 127)), numeral };
}
