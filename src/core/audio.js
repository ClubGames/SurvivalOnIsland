// Процедурный звук на WebAudio: выстрелы, удары, стоны зомби, прибой
export class Audio {
  constructor() { this.ctx = null; this.master = null; this.volume = 0.6; }

  init() {
    if (this.ctx) { if (this.ctx.state === 'suspended') this.ctx.resume(); return; }
    try {
      this.ctx = new (window.AudioContext || window.webkitAudioContext)();
    } catch (e) { return; }
    this.master = this.ctx.createGain(); this.master.gain.value = this.volume; this.master.connect(this.ctx.destination);
    const len = this.ctx.sampleRate * 2;
    this.noiseBuf = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const d = this.noiseBuf.getChannelData(0); for (let i = 0; i < len; i++) d[i] = Math.random() * 2 - 1;
    this._startAmbience();
  }

  _noise(dur, filterType, freq, gain, attack = 0.002, q = 1) {
    if (!this.ctx) return null;
    const t = this.ctx.currentTime;
    const src = this.ctx.createBufferSource(); src.buffer = this.noiseBuf;
    const f = this.ctx.createBiquadFilter(); f.type = filterType; f.frequency.value = freq; f.Q.value = q;
    const g = this.ctx.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(gain, t + attack); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    src.connect(f); f.connect(g); g.connect(this.master);
    src.start(t, Math.random()); src.stop(t + dur + 0.05);
    return { f, g };
  }
  _tone(type, f0, f1, dur, gain) {
    if (!this.ctx) return;
    const t = this.ctx.currentTime;
    const o = this.ctx.createOscillator(); o.type = type; o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(Math.max(1, f1), t + dur);
    const g = this.ctx.createGain(); g.gain.setValueAtTime(gain, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(g); g.connect(this.master); o.start(t); o.stop(t + dur + 0.05);
  }

  shot(kind = 'pistol', dist = 0) {
    const att = 1 / (1 + dist * 0.04);
    if (kind === 'shotgun') { this._noise(0.5, 'lowpass', 1800, 1.0 * att); this._tone('sine', 120, 40, 0.3, 0.6 * att); }
    else if (kind === 'rifle') { this._noise(0.45, 'lowpass', 3500, 0.9 * att); this._tone('sine', 160, 50, 0.25, 0.5 * att); }
    else { this._noise(0.25, 'lowpass', 2800, 0.7 * att); this._tone('sine', 200, 60, 0.15, 0.4 * att); }
  }
  swing() { this._noise(0.18, 'bandpass', 900, 0.25, 0.05, 2); }
  hit() { this._noise(0.12, 'lowpass', 600, 0.6); this._tone('sine', 140, 60, 0.1, 0.4); }
  hurt() { this._tone('sawtooth', 220, 110, 0.25, 0.15); this._noise(0.15, 'lowpass', 500, 0.4); }
  click() { this._tone('square', 1200, 800, 0.04, 0.1); }
  reload() { this._tone('square', 400, 300, 0.05, 0.12); setTimeout(() => this._tone('square', 700, 600, 0.05, 0.12), 300); }
  pickup() { this._tone('sine', 600, 900, 0.12, 0.2); }
  coin() { this._tone('triangle', 900, 1400, 0.1, 0.18); setTimeout(() => this._tone('triangle', 1300, 1800, 0.12, 0.15), 70); }
  eat() { for (let i = 0; i < 3; i++) setTimeout(() => this._noise(0.08, 'bandpass', 1500, 0.25, 0.01, 3), i * 120); }
  open() { this._noise(0.3, 'bandpass', 400, 0.3, 0.05, 3); this._tone('sawtooth', 90, 70, 0.3, 0.05); }
  groan(dist = 0) {
    if (!this.ctx) return;
    const att = 0.25 / (1 + dist * 0.08); if (att < 0.01) return;
    const t = this.ctx.currentTime; const dur = 0.8 + Math.random() * 0.8;
    const o = this.ctx.createOscillator(); o.type = 'sawtooth'; const base = 70 + Math.random() * 50;
    o.frequency.setValueAtTime(base, t); o.frequency.linearRampToValueAtTime(base * 0.7, t + dur);
    const lfo = this.ctx.createOscillator(); lfo.frequency.value = 6 + Math.random() * 4; const lg = this.ctx.createGain(); lg.gain.value = 8;
    lfo.connect(lg); lg.connect(o.frequency);
    const f = this.ctx.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 500;
    const g = this.ctx.createGain(); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(att, t + 0.15); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(f); f.connect(g); g.connect(this.master); o.start(t); lfo.start(t); o.stop(t + dur); lfo.stop(t + dur);
  }
  burn() { this._noise(0.6, 'highpass', 2000, 0.15, 0.1); }
  rise() { this._noise(1.2, 'lowpass', 250, 0.4, 0.3); }
  step(water = false) { this._noise(0.07, water ? 'bandpass' : 'lowpass', water ? 900 : 350, water ? 0.06 : 0.08, 0.005, 1.5); }
  _startAmbience() {
    // прибой: шум с медленной модуляцией
    const src = this.ctx.createBufferSource(); src.buffer = this.noiseBuf; src.loop = true;
    const f = this.ctx.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 420;
    const g = this.ctx.createGain(); g.gain.value = 0.05;
    const lfo = this.ctx.createOscillator(); lfo.frequency.value = 0.12; const lg = this.ctx.createGain(); lg.gain.value = 0.035;
    lfo.connect(lg); lg.connect(g.gain);
    src.connect(f); f.connect(g); g.connect(this.master); src.start(); lfo.start();
    this.ambGain = g;
  }
  setAmbience(seaProximity) { if (this.ambGain) this.ambGain.gain.setTargetAtTime(0.02 + seaProximity * 0.08, this.ctx.currentTime, 0.5); }
}

export const audio = new Audio();
