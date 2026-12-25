/* ---------- som sintetizado (sem arquivos) ---------- */
let AC = null, master = null, noiseBuf = null, seaGain = null, rainGain = null, musicT = 1, chordI = 0;
function initAudio() {
  if (AC) { if (AC.state === 'suspended') AC.resume().catch(() => {}); return; }
  const Ctor = window.AudioContext || window.webkitAudioContext;
  if (!Ctor) return;
  try {
    AC = new Ctor();
    master = AC.createGain();
    master.gain.value = CFG.sound ? 0.6 : 0;
    master.connect(AC.destination);
    noiseBuf = AC.createBuffer(1, AC.sampleRate * 2, AC.sampleRate);
    const d = noiseBuf.getChannelData(0);
    let last = 0;
    for (let i = 0; i < d.length; i++) { last = last * 0.6 + (Math.random() * 2 - 1) * 0.4; d[i] = last * 2; }
    const src = AC.createBufferSource(), f = AC.createBiquadFilter();
    src.buffer = noiseBuf; src.loop = true; f.type = 'lowpass'; f.frequency.value = 420;
    seaGain = AC.createGain(); seaGain.gain.value = 0;
    src.connect(f); f.connect(seaGain); seaGain.connect(master); src.start();
    const rs = AC.createBufferSource(), hp = AC.createBiquadFilter();
    rs.buffer = noiseBuf; rs.loop = true; hp.type = 'highpass'; hp.frequency.value = 1800;
    rainGain = AC.createGain(); rainGain.gain.value = 0;
    rs.connect(hp); hp.connect(rainGain); rainGain.connect(master); rs.start();
  } catch (e) { AC = null; }
}
addEventListener('pointerdown', () => { if (AC && AC.state === 'suspended') AC.resume().catch(() => {}); });
function tone(type, f0, f1, dur, vol, delay = 0) {
  if (!AC || !CFG.sound) return;
  const t = AC.currentTime + delay, o = AC.createOscillator(), g = AC.createGain();
  o.type = type;
  o.frequency.setValueAtTime(f0, t);
  o.frequency.exponentialRampToValueAtTime(f1, t + dur);
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  o.connect(g); g.connect(master); o.start(t); o.stop(t + dur);
}
function noise(freq, dur, vol, delay = 0, type = 'lowpass') {
  if (!AC || !CFG.sound) return;
  const t = AC.currentTime + delay, s = AC.createBufferSource(), f = AC.createBiquadFilter(), g = AC.createGain();
  s.buffer = noiseBuf; f.type = type; f.frequency.value = freq;
  g.gain.setValueAtTime(vol, t);
  g.gain.exponentialRampToValueAtTime(0.001, t + dur);
  s.connect(f); f.connect(g); g.connect(master); s.start(t, Math.random()); s.stop(t + dur);
}
function pad(freq, dur, vol, delay = 0, attack = 1.4) {
  const t = AC.currentTime + delay, o = AC.createOscillator(), g = AC.createGain();
  o.type = 'triangle'; o.frequency.value = freq;
  g.gain.setValueAtTime(0.0001, t);
  g.gain.linearRampToValueAtTime(vol, t + attack);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  o.connect(g); g.connect(master); o.start(t); o.stop(t + dur);
}
/* mar, chuva e uma música calma gerada na hora */
function ambience(dt, rain, shore, night) {
  if (!AC || !CFG.sound) return;
  const t = AC.currentTime;
  if (seaGain) seaGain.gain.setTargetAtTime(0.04 + shore * 0.22, t, 0.6);
  if (rainGain) rainGain.gain.setTargetAtTime(rain * 0.2, t, 0.4);
  if (!CFG.music || (musicT -= dt) > 0) return;
  musicT = 4.4;
  const root = (night ? [110, 87.31, 98, 82.41] : [130.81, 174.61, 146.83, 196])[chordI++ % 4];
  for (const m of night ? [1, 1.189, 1.498] : [1, 1.26, 1.498]) pad(root * m, 5, 0.022);
  const scale = night ? [2, 2.378, 2.67, 2.997, 3.564] : [2, 2.245, 2.52, 2.997, 3.364];
  for (let k = 0; k < 3; k++) if (Math.random() < 0.6) pad(root * scale[Math.random() * 5 | 0], 1.5, 0.03, 0.6 + k * 1.15, 0.03);
}
const SFX = {
  thunder() { noise(220, 1.6, 0.8, 0.35); noise(100, 2.4, 0.9, 0.6); },
  wood() { noise(900, 0.14, 0.9); tone('triangle', 180, 70, 0.12, 0.5); },
  stone() { noise(3200, 0.07, 0.6, 0, 'highpass'); tone('square', 700, 300, 0.05, 0.12); },
  leaf() { noise(2500, 0.18, 0.35, 0, 'bandpass'); },
  swing() { noise(700, 0.12, 0.25, 0, 'bandpass'); },
  hit() { tone('sawtooth', 140, 50, 0.15, 0.35); noise(500, 0.12, 0.7); },
  hurt() { tone('sawtooth', 260, 80, 0.3, 0.3); },
  eat() { for (let i = 0; i < 3; i++) noise(1400, 0.08, 0.45, i * 0.16, 'bandpass'); },
  drink() { for (let i = 0; i < 4; i++) tone('sine', 320 + i * 40, 560 + i * 40, 0.09, 0.25, i * 0.13); },
  craft() { noise(1000, 0.1, 0.6); tone('triangle', 520, 520, 0.14, 0.25, 0.1); tone('triangle', 780, 780, 0.22, 0.25, 0.24); },
  no() { tone('square', 160, 130, 0.14, 0.12); },
  step(wet) { noise(wet ? 1600 : 520, 0.07, wet ? 0.22 : 0.14); },
  roar() { tone('sawtooth', 150, 62, 0.8, 0.28); tone('sawtooth', 157, 66, 0.8, 0.2); noise(380, 0.8, 0.5); },
  cricket() { for (let i = 0; i < 3; i++) tone('sine', 4100, 4050, 0.04, 0.035, i * 0.07); },
  bird() { tone('sine', 2100, 3000, 0.09, 0.06); tone('sine', 2700, 1900, 0.12, 0.05, 0.13); },
  win() { [523, 659, 784, 1047].forEach((f, i) => tone('triangle', f, f, 0.4, 0.25, i * 0.18)); }
};
const buzz = ms => { try { navigator.vibrate && navigator.vibrate(ms); } catch (e) { /* sem vibração */ } };
