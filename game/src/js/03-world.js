/* ---------- ilha ---------- */
const N = 128, CELL = 2, HALF = 128, CC = 16, NC = 8;
const H = new Float32Array((N + 1) * (N + 1));
const W = { seed: 0, noise: null, pond: { x: 0, z: 0, level: 3 }, peak: { x: 0, z: 0 }, spawn: { x: 0, z: 90 }, objs: [], chunks: [], water: null, pondMesh: null };

function heightAt(x, z) {
  const gx = (x + HALF) / CELL, gz = (z + HALF) / CELL;
  if (gx < 0 || gz < 0 || gx >= N || gz >= N) return -6;
  const i = gx | 0, j = gz | 0, fx = gx - i, fz = gz - j, k = j * (N + 1) + i;
  const a = H[k], b = H[k + 1], c = H[k + N + 2], d = H[k + N + 1];
  return fz > fx ? a + (d - a) * fz + (c - d) * fx : a + (b - a) * fx + (c - b) * fz;
}
function slopeY(x, z) {
  const dx = heightAt(x + 1, z) - heightAt(x - 1, z), dz = heightAt(x, z + 1) - heightAt(x, z - 1);
  return 2 / Math.hypot(dx, 2, dz);
}

function genHeights() {
  const r = rng(W.seed ^ 0x51ed), n = W.noise;
  const ang = -Math.PI * (0.55 + r() * 0.5);
  W.peak = { x: Math.cos(ang) * 46, z: Math.sin(ang) * 46 };
  W.pond = { x: 14 + r() * 16, z: 4 + r() * 18, level: 3 };
  const raw = (x, z) => {
    let d = Math.hypot(x, z) / 112 + (n(x / 38, z / 38) - 0.5) * 0.55;
    const base = smooth(1.02, 0.6, d);
    let h = -5 + base * 6.4 + base * n(x / 30 + 11, z / 30 + 5, 4) * 6.5 * smooth(0.95, 0.45, d);
    const pd = Math.hypot(x - W.peak.x, z - W.peak.z) / 34;
    if (pd < 1.4) h += Math.exp(-pd * pd * 3) * (16 + n(x / 9, z / 9) * 9) * base;
    return h;
  };
  W.pond.level = clamp(raw(W.pond.x, W.pond.z), 2.4, 5);
  for (let j = 0; j <= N; j++) for (let i = 0; i <= N; i++) {
    const x = i * CELL - HALF, z = j * CELL - HALF;
    let h = raw(x, z);
    const d = Math.hypot(x - W.pond.x, z - W.pond.z);
    if (d < 17) {
      h = lerp(h, W.pond.level, smooth(17, 9, d));
      if (d < 9) h = W.pond.level - 1.7 * smooth(9, 3, d);
    }
    H[j * (N + 1) + i] = h;
  }
  let z = HALF - 2;
  while (z > 0 && heightAt(0, z) < 0.75) z -= 0.5;
  W.spawn = { x: 0, z: z - 1 };
}

function groundColor(x, z, h, ny, r) {
  const n = W.noise;
  let c;
  const dp = Math.hypot(x - W.pond.x, z - W.pond.z);
  if (dp < 8.6) c = [0.55, 0.47, 0.31];
  else if (h < -0.4) c = [0.62, 0.58, 0.40];
  else if (h < 1.35 + n(x / 7, z / 7) * 0.5) c = h < 0.35 ? [0.66, 0.56, 0.38] : [0.80, 0.69, 0.45];
  else if (ny < 0.74 || h > 14 + n(x / 6, z / 6) * 4) c = h > 21 ? [0.66, 0.66, 0.68] : [0.47, 0.45, 0.45];
  else {
    c = mix3([0.45, 0.66, 0.22], [0.24, 0.49, 0.20], smooth(0.4, 0.62, n(x / 28 + 7, z / 28 + 3)));
    if (n(x / 6 + 31, z / 6) > 0.67) c = [0.52, 0.58, 0.24];
  }
  const v = 0.93 + r() * 0.12;
  return [c[0] * v, c[1] * v, c[2] * v];
}

function buildTerrain(ch) {
  const b = new Builder(), r = rng(W.seed + ch.cx * 97 + ch.cz * 1013);
  let lo = 99, hi = -99;
  for (let j = ch.cz * CC; j < (ch.cz + 1) * CC; j++) for (let i = ch.cx * CC; i < (ch.cx + 1) * CC; i++) {
    const k = j * (N + 1) + i, x = i * CELL - HALF, z = j * CELL - HALF;
    const A = [x, H[k], z], B = [x + CELL, H[k + 1], z], C = [x + CELL, H[k + N + 2], z + CELL], D = [x, H[k + N + 1], z + CELL];
    if (Math.max(A[1], B[1], C[1], D[1]) < -3.5) continue;
    for (const t of [[A, D, C], [A, C, B]]) {
      const mx = (t[0][0] + t[1][0] + t[2][0]) / 3, mz = (t[0][2] + t[1][2] + t[2][2]) / 3;
      const mh = (t[0][1] + t[1][1] + t[2][1]) / 3;
      b.tri(t[0], t[1], t[2], groundColor(mx, mz, mh, slopeY(mx, mz), r));
      lo = Math.min(lo, mh); hi = Math.max(hi, mh);
    }
  }
  ch.terrain = b.mesh();
  if (lo > hi) lo = hi = -4;
  ch.y = (lo + hi) / 2;
  ch.radius = Math.hypot(23, (hi - lo) / 2 + 5);
}

/* ---------- vegetação e rochas ---------- */
const OBJ = {
  tree: { name: 'Árvore', hp: 9, r: 0.38, h: 4 },
  palm: { name: 'Coqueiro', hp: 7, r: 0.3, h: 4 },
  rock: { name: 'Rocha', hp: 9, r: 0.8, h: 1 },
  bush: { name: 'Arbusto de frutas', hp: 1, r: 0, h: 0.8 },
  fiber: { name: 'Capim de fibra', hp: 1, r: 0, h: 0.8 }
};
const chunkAt = (x, z) => {
  const i = clamp(((x + HALF) / (CC * CELL)) | 0, 0, NC - 1), j = clamp(((z + HALF) / (CC * CELL)) | 0, 0, NC - 1);
  return W.chunks[j * NC + i];
};
function addObj(type, x, z, s, r) {
  const o = { id: W.objs.length, type, x, z, y: heightAt(x, z), s, rot: r() * TAU, v: r() < 0.5 ? 0 : 1, seed: (r() * 1e9) | 0, hp: OBJ[type].hp, gone: false, fruit: type === 'bush' || type === 'palm', regrow: 0 };
  W.objs.push(o);
  chunkAt(x, z).objs.push(o);
  return o;
}

function genObjects() {
  const r = rng(W.seed ^ 0xbeef), n = W.noise, sp = W.spawn;
  W.objs = [];
  for (let gz = -120; gz < 120; gz += 4) for (let gx = -120; gx < 120; gx += 4) {
    const x = gx + (r() - 0.5) * 3.2, z = gz + (r() - 0.5) * 3.2, roll = r(), s = 0.8 + r() * 0.55;
    const h = heightAt(x, z);
    if (h < 0.55 || Math.hypot(x - W.pond.x, z - W.pond.z) < 9.5 || Math.hypot(x - sp.x, z - sp.z) < 8) continue;
    const ny = slopeY(x, z);
    let t = null;
    if (h < 1.8) t = roll < 0.11 ? 'palm' : roll < 0.14 ? 'rock' : null;
    else if (h > 12 || ny < 0.78) t = roll < 0.3 ? 'rock' : null;
    else if (n(x / 28 + 7, z / 28 + 3) > 0.5) t = roll < 0.48 ? 'tree' : roll < 0.54 ? 'bush' : roll < 0.62 ? 'fiber' : roll < 0.66 ? 'rock' : null;
    else t = roll < 0.07 ? 'tree' : roll < 0.13 ? 'bush' : roll < 0.27 ? 'fiber' : roll < 0.33 ? 'rock' : roll < 0.35 ? 'palm' : null;
    if (t) addObj(t, x, z, t === 'rock' ? 0.6 + r() * 0.8 : s, r);
  }
  /* recursos garantidos perto de onde o jogador acorda */
  const near = [['fiber', -3, -3], ['fiber', 4, -4], ['fiber', 2, -8], ['rock', -5, -6], ['rock', 6, -7], ['tree', -7, -12], ['tree', 7, -13], ['tree', 1, -16], ['bush', -2, -11], ['palm', -7, -2], ['palm', 8, -3]];
  for (const [t, dx, dz] of near) addObj(t, sp.x + dx, sp.z + dz, t === 'rock' ? 0.75 : 1, r);
  for (let i = 0; i < 9; i++) {
    const a = i / 9 * TAU + r() * 0.4, d = 10.5 + r() * 2;
    addObj(i % 3 ? 'fiber' : 'bush', W.pond.x + Math.cos(a) * d, W.pond.z + Math.sin(a) * d, 1, r);
  }
}

const TRUNK = [0.44, 0.29, 0.17];
function emitObject(b, o, lod) {
  const r = rng(o.seed);
  b.at(o.x, o.y - 0.08, o.z, o.rot, o.s);
  if (o.type === 'tree') {
    if (o.gone) { b.stem(0, 0, 0, 0.27, 0.22, 0.45, 5, TRUNK); return; }
    const g = o.v ? [0.13, 0.38, 0.22] : [0.22, 0.50, 0.18];
    if (lod) {
      b.stem(0, 0, 0, 0.22, 0.18, 1.4, 3, TRUNK, 0, 0, false);
      if (o.v) b.cone(0, 1.1, 0, 1.45, 3.6, 5, g, 0, false);
      else b.blob(0, 3, 0, 1.6, 1.5, 1.6, g, 0, null, OCT);
    } else if (o.v) {
      b.stem(0, 0, 0, 0.24, 0.17, 1.7, 5, TRUNK, 0, 0, false);
      b.cone(0, 1.2, 0, 1.5, 2.1, 7, g, 0.12);
      b.cone(0, 2.35, 0, 1.15, 2.0, 7, [g[0] * 1.15, g[1] * 1.15, g[2] * 1.1], 0.22);
    } else {
      b.stem(0, 0, 0, 0.27, 0.16, 2.5, 5, TRUNK, 0, 0, false);
      b.blob(0, 3.2, 0, 1.55, 1.25, 1.55, g, 0.35, r, ICO, 0.1);
      b.blob(0.7, 2.6, 0.3, 0.8, 0.65, 0.8, [g[0] * 1.2, g[1] * 1.15, g[2]], 0.3, r, ICO, 0.14);
    }
  } else if (o.type === 'palm') {
    if (o.gone) { b.stem(0, 0, 0, 0.22, 0.2, 0.4, 5, TRUNK); return; }
    const bend = o.v ? 1 : 0.6, top = [bend * 0.9, 3.9, 0];
    if (lod) b.stem(0, 0, 0, 0.2, 0.12, 3.9, 3, [0.55, 0.42, 0.26], bend * 0.9, 0, false);
    else {
      b.stem(0, 0, 0, 0.23, 0.18, 1.4, 5, [0.55, 0.42, 0.26], bend * 0.15, 0, false);
      b.stem(bend * 0.15, 1.4, 0, 0.19, 0.15, 1.3, 5, [0.50, 0.38, 0.23], bend * 0.25, 0, false);
      b.stem(bend * 0.4, 2.7, 0, 0.16, 0.11, 1.2, 5, [0.55, 0.42, 0.26], bend * 0.5, 0, false);
    }
    const leaves = lod ? 5 : 7;
    for (let i = 0; i < leaves; i++) {
      const a = i / leaves * TAU + r() * 0.3, len = 2.1 + r() * 0.5, c = i % 2 ? [0.20, 0.55, 0.20] : [0.33, 0.64, 0.20];
      const dx = Math.cos(a), dz = Math.sin(a), px = -dz * 0.42, pz = dx * 0.42;
      const mid = [top[0] + dx * len * 0.5, top[1] + 0.35, top[2] + dz * len * 0.5], end = [top[0] + dx * len, top[1] - 0.7, top[2] + dz * len];
      const l = [mid[0] + px, mid[1] - 0.12, mid[2] + pz], rr = [mid[0] - px, mid[1] - 0.12, mid[2] - pz];
      b.leaf(top, l, rr, c, 0, 0.08, 0.08);
      b.leaf(l, end, rr, c, 0.08, 0.25, 0.08);
    }
    if (o.fruit && !lod) for (let i = 0; i < 3; i++) {
      const a = i / 3 * TAU;
      b.blob(top[0] + Math.cos(a) * 0.22, top[1] - 0.25, top[2] + Math.sin(a) * 0.22, 0.19, 0.22, 0.19, [0.45, 0.30, 0.10], 0, null, OCT);
    }
  } else if (o.type === 'rock') {
    if (o.gone) { b.blob(0, 0.05, 0, 0.35, 0.12, 0.35, [0.45, 0.44, 0.44], 0.5, r, OCT); return; }
    const c = o.v ? [0.55, 0.54, 0.55] : [0.49, 0.47, 0.44];
    b.blob(0, 0.35, 0, 0.95, 0.75, 0.85, c, 0.55, r, lod ? OCT : ICO);
    if (!lod) b.blob(0.65, 0.15, 0.3, 0.42, 0.35, 0.42, [c[0] * 0.9, c[1] * 0.9, c[2] * 0.9], 0.5, r, OCT);
  } else if (o.type === 'bush') {
    b.blob(0, 0.35, 0, 0.65, 0.5, 0.65, [0.17, 0.44, 0.17], 0.4, r, lod ? OCT : ICO, 0.04);
    if (o.fruit && !lod) for (let i = 0; i < 7; i++) {
      const a = r() * TAU, e = 0.25 + r() * 0.9;
      b.blob(Math.cos(a) * Math.cos(e) * 0.66, 0.35 + Math.sin(e) * 0.5, Math.sin(a) * Math.cos(e) * 0.66, 0.085, 0.085, 0.085, [0.86, 0.12, 0.22], 0, null, OCT, 0.04);
    }
  } else if (o.type === 'fiber') {
    if (o.gone || lod) return;
    for (let i = 0; i < 9; i++) {
      const a = r() * TAU, d = r() * 0.35, x = Math.cos(a) * d, z = Math.sin(a) * d, h = 0.65 + r() * 0.55;
      b.leaf([x - 0.06, 0, z], [x + 0.06, 0, z], [x + Math.cos(a) * 0.3, h, z + Math.sin(a) * 0.3], i % 3 ? [0.74, 0.78, 0.28] : [0.86, 0.80, 0.38], 0, 0, 0.3);
    }
  }
}
const SHADE = { tree: 1.7, palm: 1.0, rock: 1.15, bush: 0.85 };
function shadowDisc(b, x, z, r) {
  const at = (px, pz) => [px, heightAt(px, pz) + 0.05, pz];
  for (let i = 0; i < 8; i++) {
    const a = i / 8 * TAU, c = (i + 1) / 8 * TAU;
    b.tri(at(x, z), at(x + Math.cos(c) * r, z + Math.sin(c) * r), at(x + Math.cos(a) * r, z + Math.sin(a) * r), [0, 0, 0]);
  }
}
function buildObjects(ch) {
  const hi = new Builder(), lo = new Builder(), sh = new Builder();
  for (const o of ch.objs) {
    emitObject(hi, o, false); emitObject(lo, o, true);
    if (!o.gone && SHADE[o.type]) shadowDisc(sh, o.x, o.z, SHADE[o.type] * o.s);
  }
  ch.shade = sh.mesh(ch.shade);
  ch.hi = hi.mesh(ch.hi);
  ch.lo = lo.mesh(ch.lo);
  ch.dirty = false;
}

function buildGrass(ch) {
  const b = new Builder(), r = rng(W.seed + 7 + ch.cx * 31 + ch.cz * 517);
  const x0 = ch.cx * CC * CELL - HALF, z0 = ch.cz * CC * CELL - HALF;
  for (let i = 0; i < 260; i++) {
    const x = x0 + r() * CC * CELL, z = z0 + r() * CC * CELL, h = heightAt(x, z);
    if (h < 1.9 || h > 12 || slopeY(x, z) < 0.85 || Math.hypot(x - W.pond.x, z - W.pond.z) < 8.6) continue;
    const c = r() < 0.035 ? (r() < 0.5 ? [0.98, 0.84, 0.25] : [0.93, 0.42, 0.62]) : mix3([0.42, 0.68, 0.20], [0.30, 0.56, 0.18], r());
    for (let k = 0; k < 3; k++) {
      const a = r() * TAU, px = x + Math.cos(a) * 0.16, pz = z + Math.sin(a) * 0.16;
      b.leaf([px - 0.05, h - 0.04, pz], [px + 0.05, h - 0.04, pz], [px + Math.cos(a) * 0.14, h + 0.24 + r() * 0.22, pz + Math.sin(a) * 0.14], c, 0, 0, 0.2);
    }
  }
  ch.grass = b.mesh(ch.grass);
}

function buildWater() {
  const b = new Builder(), S = 4, E = 160;
  const col = h => h > -0.35 ? [0.70, 0.93, 0.88] : h > -1.6 ? [0.16, 0.74, 0.72] : h > -3.8 ? [0.05, 0.53, 0.68] : [0.04, 0.33, 0.55];
  const vert = (a, x, z) => { a.p.push(x, 0, z); a.n.push(0, 1, 0); const c = col(heightAt(x, z)); a.c.push(c[0], c[1], c[2], 0); };
  for (let z = -E; z < E; z += S) for (let x = -E; x < E; x += S) {
    if (Math.min(heightAt(x, z), heightAt(x + S, z), heightAt(x, z + S), heightAt(x + S, z + S)) > 0.3) continue;
    for (const [dx, dz] of [[0, 0], [0, S], [S, S], [0, 0], [S, S], [S, 0]]) vert(b, x + dx, z + dz);
  }
  const F = 700, deep = [0.04, 0.33, 0.55];
  for (const [x0, z0, x1, z1] of [[-F, -F, F, -E], [-F, E, F, F], [-F, -E, -E, E], [E, -E, F, E]]) b.quad([x0, 0, z0], [x0, 0, z1], [x1, 0, z1], [x1, 0, z0], deep);
  W.water = b.mesh(W.water);
  const p = new Builder(), R = 8.4, L = W.pond.level - 0.35, px = W.pond.x, pz = W.pond.z;
  for (let i = 0; i < 24; i++) {
    const a = i / 24 * TAU, c = (i + 1) / 24 * TAU;
    p.tri([px, L, pz], [px + Math.cos(c) * R, L, pz + Math.sin(c) * R], [px + Math.cos(a) * R, L, pz + Math.sin(a) * R], [0.20, 0.66, 0.68]);
  }
  W.pondMesh = p.mesh(W.pondMesh);
}

function genWorld(seed) {
  for (const c of W.chunks) [c.terrain, c.hi, c.lo, c.grass, c.shade].forEach(freeMesh);
  W.seed = seed;
  W.noise = makeNoise(seed);
  W.chunks = [];
  for (let cz = 0; cz < NC; cz++) for (let cx = 0; cx < NC; cx++)
    W.chunks.push({ cx, cz, x: (cx + 0.5) * CC * CELL - HALF, z: (cz + 0.5) * CC * CELL - HALF, y: 0, radius: 24, objs: [], dirty: true });
  genHeights();
  genObjects();
  for (const c of W.chunks) { buildTerrain(c); buildObjects(c); buildGrass(c); }
  buildWater();
}
