// The browser's sound: a two-operator FM voice per note (a sine bent by a sine, the DX7's idea in miniature),
// then Dist, Chorus, Delay and Reverb, set up as the app's Synth.swift does.

/** index: [start, settles to, over seconds], as multiples of the note's frequency; env: attack, decay, sustain, release. */
export const VOICES = {
  "E.Piano": { ratio: 1, index: [2.2, 0.25, 1.0], env: [0.003, 2.2, 0.12, 0.4] },
  "Bells":   { ratio: 3.5, index: [3, 0.15, 2.5], env: [0.002, 3.5, 0, 1.6] },
  "Organ":   { ratio: 2, index: [0.9, 0.9, 1], env: [0.01, 0.1, 1, 0.08] },
  "Strings": { ratio: 1, index: [1.4, 1.4, 1], env: [0.35, 0.5, 0.85, 0.9] },
  "Brass":   { ratio: 1, index: [0.4, 2.6, 0.12], env: [0.05, 0.4, 0.8, 0.25] },
  "Pluck":   { ratio: 1, index: [3.5, 0, 0.3], env: [0.002, 0.9, 0, 0.3] },
};

// The envelope sliders read 0…1 as time (right is slower) and sustain as a level, as in the app.
const SPAN = { attack: [0.002, 3], decay: [0.05, 3], release: [0.02, 3] };
export const envTime = (part, v) => SPAN[part][0] * (SPAN[part][1] / SPAN[part][0]) ** v;
const sliderOf = (part, t) => Math.min(1, Math.max(0, Math.log(t / SPAN[part][0]) / Math.log(SPAN[part][1] / SPAN[part][0])));

/** A voice's own envelope as slider values, for turning the editor on from where the voice is. */
export function envelopeOf(voice) {
  const [a, d, s, r] = (VOICES[voice] ?? VOICES["E.Piano"]).env;
  return { attack: sliderOf("attack", a), decay: sliderOf("decay", d), sustain: s, release: sliderOf("release", r) };
}

const SPACES = {   // reverb length, and how bright its tail is (1 is unfiltered noise)
  room: { seconds: 0.6, bright: 0.6 }, hall: { seconds: 2.2, bright: 0.35 },
  plate: { seconds: 1.4, bright: 0.9 }, cathedral: { seconds: 4.5, bright: 0.25 },
};

export class Engine {
  ctx = null;
  #fx = { sound: null, tempo: 100 };

  /** Builds the sound on first use; browsers only allow that from a touch, click or key. */
  start() {
    if (!this.ctx) this.#build();
    if (this.ctx.state !== "running") this.ctx.resume();
    return this.ctx;
  }

  #build() {
    if (navigator.audioSession) navigator.audioSession.type = "playback";   // iPhone: sound even with the ringer on silent
    const ac = (this.ctx = new AudioContext({ latencyHint: "interactive" }));
    const master = new GainNode(ac);
    master.connect(new DynamicsCompressorNode(ac, { threshold: -12, ratio: 8 })).connect(ac.destination);

    // Dist, then Chorus: two short delays swept by one slow LFO in opposite directions, panned apart
    this.input = new GainNode(ac, { gain: 0.7 });
    this.shaper = new WaveShaperNode(ac, { oversample: "2x" });
    this.dry = new GainNode(ac);
    this.wet = new GainNode(ac, { gain: 0 });
    const mix = new GainNode(ac), lfo = new OscillatorNode(ac, { frequency: 0.8 });
    lfo.start();
    this.input.connect(this.shaper).connect(this.dry).connect(mix);
    for (const side of [-1, 1]) {
      const line = new DelayNode(ac, { delayTime: 0.012, maxDelayTime: 0.05 });
      lfo.connect(new GainNode(ac, { gain: 0.004 * side })).connect(line.delayTime);
      this.shaper.connect(line).connect(new StereoPannerNode(ac, { pan: side })).connect(this.wet);
    }
    this.wet.connect(mix);
    mix.connect(master);

    // Delay: a send that feeds back on itself; Reverb: a send into a convolver of shaped noise
    this.delaySend = new GainNode(ac, { gain: 0 });
    this.delay = new DelayNode(ac, { maxDelayTime: 2 });
    mix.connect(this.delaySend).connect(this.delay).connect(master);
    this.delay.connect(new GainNode(ac, { gain: 0.35 })).connect(this.delay);
    this.reverbSend = new GainNode(ac, { gain: 0 });
    this.reverb = new ConvolverNode(ac);
    mix.connect(this.reverbSend).connect(this.reverb).connect(master);

    this.drive = this.space = null;
    if (this.#fx.sound) this.setEffects(this.#fx.sound, this.#fx.tempo);
  }

  /** The song's effects: `sound` as in song.js; the delay follows `tempo`. */
  setEffects(sound, tempo) {
    this.#fx = { sound, tempo };
    if (!this.ctx) return;
    const t = this.ctx.currentTime, glide = (param, v) => param.setTargetAtTime(v, t, 0.02);
    if (this.drive !== sound.drive) {
      // tanh, trimmed so a chord stays about as loud (the app's curve)
      this.drive = sound.drive;
      const g = 1 + 24 * sound.drive, n = 1024;
      this.shaper.curve = sound.drive > 0
        ? Float32Array.from({ length: n }, (_, i) => Math.tanh(g * (i / (n - 1) * 2 - 1)) * g ** -0.7)
        : null;
    }
    glide(this.dry.gain, 1 - 0.5 * sound.chorus);
    glide(this.wet.gain, 0.5 * sound.chorus);
    this.delay.delayTime.value = Math.min((sound.delayBeats * 60) / tempo, 2);
    glide(this.delaySend.gain, sound.delay * 0.5);
    if (this.space !== sound.space) {
      this.space = sound.space;
      const { seconds, bright } = SPACES[sound.space] ?? SPACES.hall, len = Math.round(seconds * this.ctx.sampleRate);
      const ir = this.ctx.createBuffer(2, len, this.ctx.sampleRate);
      for (let c = 0; c < 2; c++) {
        const data = ir.getChannelData(c);
        let y = 0;
        for (let i = 0; i < len; i++) {
          y += ((Math.random() * 2 - 1) - y) * bright;   // a one-pole lowpass darkens the bigger spaces
          data[i] = y * Math.exp((-6.9 * i) / len);       // down 60 dB by the end
        }
      }
      this.reverb.buffer = ir;
    }
    glide(this.reverbSend.gain, sound.reverb * 0.7);
  }

  /** Starts a note at `when` (now if omitted) in `voice`; `envelope` (slider values) overrides the voice's own. */
  noteOn(midi, voice, envelope, when = 0) {
    const ac = this.start(), v = VOICES[voice] ?? VOICES["E.Piano"], t = Math.max(when, ac.currentTime + 0.005);
    const [a, d, s, r] = envelope
      ? [envTime("attack", envelope.attack), envTime("decay", envelope.decay), envelope.sustain, envTime("release", envelope.release)]
      : v.env;
    const f = 440 * 2 ** ((midi - 69) / 12), [i0, i1, it] = v.index, peak = 0.16;
    const car = new OscillatorNode(ac, { frequency: f }), mod = new OscillatorNode(ac, { frequency: f * v.ratio });
    const depth = new GainNode(ac, { gain: 0 }), amp = new GainNode(ac, { gain: 0 });
    depth.gain.setValueAtTime(i0 * f, t);
    depth.gain.setTargetAtTime(i1 * f, t, it / 3);
    amp.gain.setValueAtTime(0, t);
    amp.gain.linearRampToValueAtTime(peak, t + a);
    amp.gain.setTargetAtTime(peak * s, t + a, d / 3);
    mod.connect(depth).connect(car.frequency);
    car.connect(amp).connect(this.input);
    car.start(t);
    mod.start(t);
    return { car, mod, amp, r };
  }

  /** Lets a note go at `when` (now if omitted); a later call wins, so playback can be stopped early. */
  noteOff(note, when = 0) {
    const t = Math.max(when, this.ctx.currentTime), g = note.amp.gain;
    if (g.cancelAndHoldAtTime) g.cancelAndHoldAtTime(t);
    else { g.cancelScheduledValues(t); g.setValueAtTime(g.value, t); }
    g.setTargetAtTime(0, t, note.r / 3);
    try { note.car.stop(t + note.r * 2); note.mod.stop(t + note.r * 2); } catch { /* older browsers: stop() only once */ }
  }
}
