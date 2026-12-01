import { saveManager } from '../core/saveManager.js';

class WebAudioEngine {
  constructor() {
    this.ctx = null;
    this.unlocked = false;
    this.engineOsc = null;
    this.engineSub = null;
    this.engineFilter = null;
    this.engineGain = null;
    this.windGain = null;
    this.musicGain = null;
    this.noiseBuffer = null;
    this.engineActive = false;
    this.musicActive = false;
    this.musicVolume = 0.06;
    this._musicTimerId = null;
    this._musicStep = 0;
    this.coinCombo = 0;
    this.lastCoinMs = 0;
    this.lastLowFuelMs = 0;
  }

  unlock() {
    if (!this.ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      this.ctx = new AC();
      this._buildNoiseBuffer();
      this._buildLoops();
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    this.unlocked = true;
    this.refreshMusic();
  }

  _buildNoiseBuffer() {
    const len = this.ctx.sampleRate;
    const buf = this.ctx.createBuffer(1, len, this.ctx.sampleRate);
    const data = buf.getChannelData(0);
    let lp = 0;
    for (let i = 0; i < len; i++) {
      const white = Math.random() * 2 - 1;
      lp = lp * 0.72 + white * 0.28;
      data[i] = lp;
    }
    this.noiseBuffer = buf;
  }

  _buildLoops() {
    const ctx = this.ctx;
    this.engineOsc = ctx.createOscillator();
    this.engineOsc.type = 'sawtooth';
    this.engineOsc.frequency.value = 54;

    this.engineSub = ctx.createOscillator();
    this.engineSub.type = 'triangle';
    this.engineSub.frequency.value = 27;

    this.engineFilter = ctx.createBiquadFilter();
    this.engineFilter.type = 'lowpass';
    this.engineFilter.frequency.value = 260;

    this.engineGain = ctx.createGain();
    this.engineGain.gain.value = 0.0;

    this.engineOsc.connect(this.engineFilter);
    this.engineSub.connect(this.engineFilter);
    this.engineFilter.connect(this.engineGain);
    this.engineGain.connect(ctx.destination);
    this.engineOsc.start();
    this.engineSub.start();

    const windSrc = ctx.createBufferSource();
    windSrc.buffer = this.noiseBuffer;
    windSrc.loop = true;
    const windFilter = ctx.createBiquadFilter();
    windFilter.type = 'bandpass';
    windFilter.frequency.value = 520;
    windFilter.Q.value = 0.7;
    this.windGain = ctx.createGain();
    this.windGain.gain.value = 0;
    windSrc.connect(windFilter);
    windFilter.connect(this.windGain);
    this.windGain.connect(ctx.destination);
    windSrc.start();

    this.musicGain = ctx.createGain();
    this.musicGain.gain.value = 0;
    this.musicGain.connect(ctx.destination);
    this._startMusicScheduler();
  }

  _startMusicScheduler() {
    if (this._musicTimerId !== null) return;
    // Driving arcade bassline notes (A minor -> F -> C -> G groove)
    const bassFreqs = [110, 110, 130.8, 110, 87.3, 87.3, 110, 87.3, 130.8, 130.8, 164.8, 130.8, 98, 98, 123.5, 98];
    const leadFreqs = [440, 0, 523.3, 0, 349.2, 0, 440, 523.3, 523.3, 0, 659.3, 0, 392, 0, 493.9, 587.3];

    this._musicTimerId = window.setInterval(() => {
      if (!this.ctx || !this.musicGain || !this.unlocked) return;
      if (this.ctx.state !== 'running' || !this.musicActive || !saveManager.data.settings.music || document.hidden) return;

      const step = this._musicStep;
      this._musicStep = (this._musicStep + 1) % 16;
      const t = this.ctx.currentTime + 0.015;

      // Soft driving bass pulse
      const bf = bassFreqs[step];
      const bassOsc = this.ctx.createOscillator();
      bassOsc.type = 'triangle';
      bassOsc.frequency.setValueAtTime(bf, t);
      const bg = this.ctx.createGain();
      bg.gain.setValueAtTime(0.001, t);
      bg.gain.linearRampToValueAtTime(0.45, t + 0.015);
      bg.gain.exponentialRampToValueAtTime(0.001, t + 0.16);
      bassOsc.connect(bg);
      bg.connect(this.musicGain);
      bassOsc.start(t);
      bassOsc.stop(t + 0.17);

      // Quarter-note soft kick thump
      if (step % 4 === 0) {
        const kick = this.ctx.createOscillator();
        kick.type = 'sine';
        kick.frequency.setValueAtTime(112, t);
        kick.frequency.exponentialRampToValueAtTime(42, t + 0.09);
        const kg = this.ctx.createGain();
        kg.gain.setValueAtTime(0.55, t);
        kg.gain.exponentialRampToValueAtTime(0.001, t + 0.1);
        kick.connect(kg);
        kg.connect(this.musicGain);
        kick.start(t);
        kick.stop(t + 0.11);
      }

      // Crisp offbeat hi-hat noise
      if (step % 2 === 1 && this.noiseBuffer) {
        const hat = this.ctx.createBufferSource();
        hat.buffer = this.noiseBuffer;
        const hp = this.ctx.createBiquadFilter();
        hp.type = 'highpass';
        hp.frequency.value = 3200;
        const hg = this.ctx.createGain();
        hg.gain.setValueAtTime(0.14, t);
        hg.gain.exponentialRampToValueAtTime(0.001, t + 0.04);
        hat.connect(hp);
        hp.connect(hg);
        hg.connect(this.musicGain);
        hat.start(t);
        hat.stop(t + 0.05);
      }

      // Sparse melodic synth shimmer
      const lf = leadFreqs[step];
      if (lf > 0) {
        const lead = this.ctx.createOscillator();
        lead.type = 'sine';
        lead.frequency.setValueAtTime(lf, t);
        const lg = this.ctx.createGain();
        lg.gain.setValueAtTime(0.001, t);
        lg.gain.linearRampToValueAtTime(0.18, t + 0.02);
        lg.gain.exponentialRampToValueAtTime(0.001, t + 0.17);
        lead.connect(lg);
        lg.connect(this.musicGain);
        lead.start(t);
        lead.stop(t + 0.18);
      }
    }, 185);
  }

  _canSfx() {
    return this.unlocked && this.ctx && saveManager.data.settings.sfx;
  }

  setMusicActive(active, volume = 0.06) {
    this.musicActive = Boolean(active);
    this.musicVolume = volume;
    this.refreshMusic();
  }

  refreshMusic() {
    if (!this.ctx || !this.musicGain) return;
    const now = this.ctx.currentTime;
    const shouldPlay = this.unlocked && this.musicActive && Boolean(saveManager.data.settings.music);
    this.musicGain.gain.setTargetAtTime(shouldPlay ? this.musicVolume : 0, now, 0.08);
  }

  setEngineActive(active) {
    this.engineActive = active;
    if (!this.engineGain || !this.ctx) return;
    if (!active || !this._canSfx()) {
      this.engineGain.gain.setTargetAtTime(0, this.ctx.currentTime, 0.05);
      if (this.windGain) this.windGain.gain.setTargetAtTime(0, this.ctx.currentTime, 0.08);
    }
  }

  updateEngine(speedRatio, gasActive, windIntensity) {
    if (!this.ctx || !this.engineGain) return;
    const now = this.ctx.currentTime;
    if (!this.engineActive || !this._canSfx()) {
      this.engineGain.gain.setTargetAtTime(0, now, 0.05);
      this.windGain.gain.setTargetAtTime(0, now, 0.08);
      return;
    }
    const r = Math.max(0, Math.min(1, speedRatio));
    const baseFreq = 48 + r * 125 + (gasActive ? 16 : 0);
    this.engineOsc.frequency.setTargetAtTime(baseFreq, now, 0.04);
    this.engineSub.frequency.setTargetAtTime(baseFreq * 0.5, now, 0.04);
    this.engineFilter.frequency.setTargetAtTime(220 + r * 900 + (gasActive ? 260 : 0), now, 0.05);
    this.engineGain.gain.setTargetAtTime(gasActive ? 0.095 : 0.045, now, 0.05);
    this.windGain.gain.setTargetAtTime(Math.max(0, Math.min(1, windIntensity)) * 0.09, now, 0.08);
  }

  playNeckSnap() {
    if (!this._canSfx()) return;
    const ctx = this.ctx;
    const now = ctx.currentTime;

    // Stage 1 + 2: Crisp visceral dual bone crack ("QIRS!")
    [0.0, 0.058].forEach((offset, idx) => {
      const t = now + offset;
      const noise = ctx.createBufferSource();
      noise.buffer = this.noiseBuffer;
      const bp = ctx.createBiquadFilter();
      bp.type = 'bandpass';
      bp.frequency.setValueAtTime(idx === 0 ? 2250 : 1650, t);
      bp.frequency.exponentialRampToValueAtTime(520, t + 0.055);
      bp.Q.value = 2.8;

      const g = ctx.createGain();
      g.gain.setValueAtTime(0.001, t);
      g.gain.linearRampToValueAtTime(idx === 0 ? 0.52 : 0.44, t + 0.003);
      g.gain.exponentialRampToValueAtTime(0.001, t + 0.068);
      noise.connect(bp);
      bp.connect(g);
      g.connect(ctx.destination);
      noise.start(t);
      noise.stop(t + 0.08);

      const click = ctx.createOscillator();
      click.type = 'triangle';
      click.frequency.setValueAtTime(idx === 0 ? 1500 : 1080, t);
      click.frequency.exponentialRampToValueAtTime(210, t + 0.042);
      const cg = ctx.createGain();
      cg.gain.setValueAtTime(0.35, t);
      cg.gain.exponentialRampToValueAtTime(0.001, t + 0.045);
      click.connect(cg);
      cg.connect(ctx.destination);
      click.start(t);
      click.stop(t + 0.05);
    });

    // Stage 3: Heavy metallic chassis crash thud
    const thud = ctx.createOscillator();
    thud.type = 'sine';
    thud.frequency.setValueAtTime(115, now);
    thud.frequency.exponentialRampToValueAtTime(32, now + 0.36);
    const tg = ctx.createGain();
    tg.gain.setValueAtTime(0.45, now);
    tg.gain.exponentialRampToValueAtTime(0.001, now + 0.38);
    thud.connect(tg);
    tg.connect(ctx.destination);
    thud.start(now);
    thud.stop(now + 0.4);
  }

  playTone(f0, f1, dur, type = 'sine', vol = 0.14) {
    if (!this._canSfx()) return;
    const now = this.ctx.currentTime;
    const osc = this.ctx.createOscillator();
    osc.type = type;
    osc.frequency.setValueAtTime(f0, now);
    osc.frequency.exponentialRampToValueAtTime(Math.max(20, f1), now + dur);
    const g = this.ctx.createGain();
    g.gain.setValueAtTime(vol, now);
    g.gain.exponentialRampToValueAtTime(0.001, now + dur);
    osc.connect(g);
    g.connect(this.ctx.destination);
    osc.start(now);
    osc.stop(now + dur + 0.01);
  }

  playCoin() {
    const ms = performance.now();
    this.coinCombo = ms - this.lastCoinMs < 1200 ? Math.min(7, this.coinCombo + 1) : 0;
    this.lastCoinMs = ms;
    const pitch = 1 + (this.coinCombo / 7) * 0.5;
    this.playTone(960 * pitch, 1480 * pitch, 0.12, 'sine', 0.16);
  }

  playFuel() {
    this.playTone(300, 740, 0.28, 'triangle', 0.18);
  }

  playLanding(impactSpeed) {
    const norm = Math.max(0, Math.min(1, (impactSpeed - 3.0) / 14.0));
    if (norm <= 0.05) return;
    this.playTone(135, 42, 0.15, 'sine', 0.06 + norm * 0.22);
  }

  playStunt(combo) {
    [523.25, 659.25, 783.99, 1046.5].forEach((freq, i) => {
      setTimeout(() => this.playTone(freq * (1 + combo * 0.08), freq * 1.05, 0.18, 'triangle', 0.12), i * 38);
    });
  }

  playNitro() {
    this.playTone(220, 880, 0.35, 'sawtooth', 0.13);
  }

  playLowFuel() {
    const ms = performance.now();
    if (ms - this.lastLowFuelMs < 900) return;
    this.lastLowFuelMs = ms;
    this.playTone(880, 820, 0.1, 'square', 0.08);
  }

  playClick() {
    this.playTone(620, 440, 0.05, 'triangle', 0.09);
  }

  playCountdown(isGo) {
    this.playTone(isGo ? 880 : 520, isGo ? 1174 : 520, isGo ? 0.22 : 0.09, isGo ? 'sawtooth' : 'triangle', 0.12);
  }
}

export const webAudio = new WebAudioEngine();
