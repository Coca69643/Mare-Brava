/* ---------- qualidade ---------- */
const TIERS = {
  low: { dpr: 0.9, pixels: 450e3, view: 58, lod: 20, grass: 5, parts: 20 },
  med: { dpr: 1.25, pixels: 850e3, view: 88, lod: 36, grass: 20, parts: 40 },
  high: { dpr: 1.75, pixels: 1.7e6, view: 125, lod: 56, grass: 38, parts: 60 },
  ultra: { dpr: 2.5, pixels: 3.3e6, view: 180, lod: 95, grass: 62, parts: 60 }
};
const ORDER = ['low', 'med', 'high', 'ultra'];
function detectTier() {
  const mem = navigator.deviceMemory || 4, cores = navigator.hardwareConcurrency || 4;
  let gpu = '';
  try { const x = gl.getExtension('WEBGL_debug_renderer_info'); if (x) gpu = gl.getParameter(x.UNMASKED_RENDERER_WEBGL) || ''; } catch (e) { /* oculto */ }
  if (/SwiftShader|llvmpipe|Mali-4|Mali-T|Mali-G5[12]\b|Adreno \(TM\) [345]\d\d|PowerVR (SGX|Rogue GE)/i.test(gpu) || mem <= 2) return 'low';
  if (/Adreno \(TM\) (7[3-9]\d|8\d\d)|Immortalis|Mali-G[79]\d\d|Apple (M\d|GPU)/i.test(gpu) || /iPhone|iPad/.test(navigator.userAgent)) return 'high';
  if (mem <= 3 || cores <= 4) return 'low';
  if (mem >= 8 && cores >= 8) return 'high';
  return 'med';
}
const Q = { tier: 'med', dyn: 1, base: detectTier(), ceil: 3, good: 0, frames: 0, acc: 0 };
function applyQuality() {
  Q.tier = CFG.q === 'auto' ? Q.base : CFG.q;
  Q.dyn = 1; Q.good = 0; Q.ceil = 3;
  resize();
}
function resize() {
  const t = TIERS[Q.tier], w = canvas.clientWidth || innerWidth, h = canvas.clientHeight || innerHeight;
  let s = Math.min(window.devicePixelRatio || 1, t.dpr);
  s = Math.min(s, Math.sqrt(t.pixels / (w * h))) * Q.dyn;
  const cw = Math.max(2, Math.round(w * s)), ch = Math.max(2, Math.round(h * s));
  if (canvas.width !== cw || canvas.height !== ch) { canvas.width = cw; canvas.height = ch; }
}
/* ajusta a resolução e depois o nível de detalhe conforme o FPS medido */
function adapt(dt) {
  Q.frames++; Q.acc += dt;
  if (Q.acc < 2) return;
  const fps = Q.frames / Q.acc;
  Q.frames = 0; Q.acc = 0;
  if (CFG.fps) $('fps').textContent = Math.round(fps) + ' FPS · ' + QUALITY_NAMES[Q.tier] + ' · ' + canvas.width + 'x' + canvas.height + ' · ' + Math.round(drawTris / 1000) + 'k tri';
  if (CFG.q !== 'auto') return;
  const target = CFG.eco ? 30 : 60, i = ORDER.indexOf(Q.tier);
  if (fps < target * 0.72) {
    Q.good = 0;
    if (Q.dyn > 0.7) Q.dyn -= 0.12;
    else if (i > 0) { Q.ceil = i - 1; Q.base = Q.tier = ORDER[i - 1]; Q.dyn = 0.9; }
    resize();
  } else if (fps > target * 0.93) {
    if (++Q.good >= 4) {
      Q.good = 0;
      if (Q.dyn < 1) Q.dyn = Math.min(1, Q.dyn + 0.1);
      else if (i < Q.ceil) Q.base = Q.tier = ORDER[i + 1];
      resize();
    }
  } else Q.good = 0;
}

/* ---------- desenho ---------- */
const P = new Float32Array(16), V = new Float32Array(16), VP = new Float32Array(16), mm = new Float32Array(16);
const lights = new Float32Array(12), lightCols = new Float32Array(9);
const planes = [new Float32Array(4), new Float32Array(4), new Float32Array(4), new Float32Array(4), new Float32Array(4)];
function setPlanes(m) {
  [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1]].forEach(([row, sign], k) => {
    const p = planes[k];
    for (let c = 0; c < 4; c++) p[c] = m[c * 4 + 3] + sign * m[c * 4 + row];
    const l = Math.hypot(p[0], p[1], p[2]) || 1;
    for (let c = 0; c < 4; c++) p[c] /= l;
  });
}
const inView = (x, y, z, r) => planes.every(p => p[0] * x + p[1] * y + p[2] * z + p[3] > -r);

const env = { sun: [0, 1, 0], dir: [0, 1, 0] };
function computeEnv(t) {
  const u = (t - 5.5 / 24 + 1) % 1, dayLen = 13.5 / 24;
  const a = u < dayLen ? u / dayLen * Math.PI : Math.PI * (1 + (u - dayLen) / (1 - dayLen));
  let sx = Math.cos(a), sy = Math.sin(a), sz = 0.35;
  const l = Math.hypot(sx, sy, sz);
  sx /= l; sy /= l; sz /= l;
  env.sun = [sx, sy, sz];
  const day = smooth(-0.1, 0.28, sy), dusk = Math.max(0, 1 - Math.abs(sy - 0.04) / 0.3);
  env.day = day;
  env.top = mix3(mix3([0.015, 0.03, 0.09], [0.18, 0.49, 0.88], day), [0.24, 0.27, 0.52], dusk * 0.6);
  env.hor = mix3(mix3([0.055, 0.10, 0.19], [0.68, 0.86, 0.95], day), [0.99, 0.56, 0.32], dusk * 0.85);
  const up = sy > -0.02;
  env.dir = up ? [sx, Math.max(sy, 0.12), sz] : [-sx, Math.max(-sy, 0.2), -sz];
  const sunI = up ? smooth(-0.02, 0.2, sy) : smooth(0.02, 0.25, -sy) * 0.3;
  const sunC = up ? mix3([1, 0.55, 0.3], [1, 0.93, 0.80], smooth(0.05, 0.45, sy)) : [0.45, 0.58, 0.95];
  env.sunCol = [sunC[0] * sunI * 0.78, sunC[1] * sunI * 0.78, sunC[2] * sunI * 0.78];
  env.sky = mix3([0.19, 0.25, 0.42], [0.56, 0.64, 0.74], day);
  env.gnd = mix3([0.11, 0.14, 0.22], [0.40, 0.36, 0.30], day);
  env.tint = up ? mix3([1, 0.5, 0.2], [1, 0.94, 0.75], smooth(0, 0.4, sy)) : [0, 0, 0];
  env.star = 1 - smooth(-0.15, 0.08, sy);
  env.cloudCol = mix3(mix3([0.10, 0.13, 0.22], [0.97, 0.98, 1.0], day), [1.0, 0.70, 0.52], dusk * 0.7);
  const rain = G.mode === 'menu' ? 0 : G.rain;
  if (rain > 0) {
    const grey = mix3([0.05, 0.07, 0.11], [0.40, 0.45, 0.52], day);
    env.top = mix3(env.top, [grey[0] * 0.75, grey[1] * 0.75, grey[2] * 0.8], rain * 0.85);
    env.hor = mix3(env.hor, grey, rain * 0.85);
    env.cloudCol = mix3(env.cloudCol, [grey[0] * 1.15, grey[1] * 1.15, grey[2] * 1.15], rain);
    env.sunCol = env.sunCol.map(v => v * (1 - rain * 0.7));
    env.tint = env.tint.map(v => v * (1 - rain));
    env.star *= 1 - rain;
  }
  if (G.flash > 0 && Math.sin(G.flash * 70) > -0.3) {
    env.hor = mix3(env.hor, [0.85, 0.88, 1], G.flash * 2.4);
    env.sky = env.sky.map(v => v + G.flash * 2);
  }
}

function setLights(cam) {
  lights.fill(0); lightCols.fill(0);
  for (let i = 0; i < 3; i++) lights[i * 4 + 3] = 0.001;
  const night = 1 - env.day * 0.8;
  const flick = 0.92 + Math.sin(G.time * 13) * 0.05 + Math.sin(G.time * 7.3) * 0.04;
  let n = 0;
  const add = (x, y, z, r, k) => {
    if (n >= 3) return;
    lights.set([x, y, z, r], n * 4);
    lightCols.set([0.95 * k, 0.52 * k, 0.22 * k], n * 3);
    n++;
  };
  if (G.mode !== 'menu' && G.torchOn) add(cam.x, cam.y + 0.1, cam.z, 13, night * flick);
  if (G.structs) G.structs.filter(s => s.type === 'fire').sort((a, b) => Math.hypot(a.x - cam.x, a.z - cam.z) - Math.hypot(b.x - cam.x, b.z - cam.z)).forEach(s => add(s.x, s.y + 0.9, s.z, 12, (0.35 + night * 0.9) * flick));
}

function setCommon(u, fogCol, f0, f1) {
  gl.uniform3fv(u.uSunDir, env.dir);
  gl.uniform3fv(u.uSunCol, env.sunCol);
  gl.uniform3fv(u.uSkyAmb, env.sky);
  gl.uniform3fv(u.uGndAmb, env.gnd);
  gl.uniform3fv(u.uFog, fogCol);
  gl.uniform2f(u.uFogR, f0, f1);
  gl.uniform4fv(u.uL, lights);
  gl.uniform3fv(u.uLC, lightCols);
  gl.uniform1f(u.uTime, G.time);
  gl.uniform1f(u.uEmit, 0);
  gl.uniform1f(u.uWave, 0);
  gl.uniform1f(u.uAlpha, 1);
}

const visible = [];
function render() {
  const cam = G.cam, t = TIERS[Q.tier], u = MAIN.u;
  const aspect = canvas.width / canvas.height, fovy = aspect < 1 ? 1.27 : 1.08;
  mPerspective(P, fovy, aspect, 0.12, 900);
  mView(V, cam.x, cam.y, cam.z, cam.yaw, cam.pitch);
  mMul(VP, P, V);
  setPlanes(VP);
  computeEnv(G.mode === 'menu' ? 0.69 : G.t);
  setLights(cam);

  const under = cam.y < 0;
  const view = G.mode === 'menu' ? 290 : t.view * (1 - G.rain * 0.22);
  const fog = under ? [0.02 + env.day * 0.05, 0.1 + env.day * 0.3, 0.14 + env.day * 0.34] : env.hor;
  gl.viewport(0, 0, canvas.width, canvas.height);
  gl.clearColor(fog[0], fog[1], fog[2], 1);
  gl.depthMask(true);
  gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
  gl.enable(gl.DEPTH_TEST);
  gl.depthFunc(gl.LEQUAL);
  gl.enable(gl.CULL_FACE);
  gl.disable(gl.BLEND);

  gl.useProgram(MAIN.p);
  for (let i = 0; i < 3; i++) gl.enableVertexAttribArray(i);
  setCommon(u, fog, under ? 1 : view * 0.42, under ? 16 : view);
  gl.uniform3f(u.uCam, cam.x, cam.y, cam.z);
  gl.uniformMatrix4fv(u.uVP, false, VP);
  drawCalls = 0; drawTris = 0;

  visible.length = 0;
  for (const ch of W.chunks) {
    const dx = Math.max(0, Math.abs(ch.x - cam.x) - 16), dz = Math.max(0, Math.abs(ch.z - cam.z) - 16);
    ch.d = Math.hypot(dx, dz);
    if (ch.d < view && inView(ch.x, ch.y, ch.z, ch.radius)) visible.push(ch);
  }
  visible.sort((a, b) => a.d - b.d);
  for (const ch of visible) {
    draw(ch.terrain);
    draw(ch.d < t.lod ? ch.hi : ch.lo);
  }
  if (t.grass) { gl.disable(gl.CULL_FACE); for (const ch of visible) if (ch.d < t.grass) draw(ch.grass); gl.enable(gl.CULL_FACE); }

  /* sombras no chão */
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  gl.depthMask(false);
  gl.enable(gl.POLYGON_OFFSET_FILL);
  gl.polygonOffset(-2, -4);
  gl.uniform1f(u.uEmit, 1);
  gl.uniform1f(u.uAlpha, 0.16 + env.day * 0.22 * (1 - G.rain * 0.6));
  for (const ch of visible) if (ch.d < t.lod * 1.3) draw(ch.shade);
  for (const a of G.animals) {
    if (Math.hypot(a.x - cam.x, a.z - cam.z) > t.lod * 1.3) continue;
    const k = a.type === 'crab' ? 0.35 : a.type === 'alpha' ? 1.4 : 0.85;
    draw(M.blob, mModel(mm, a.x, a.y + 0.06, a.z, 0, 0, k));
  }
  gl.disable(gl.POLYGON_OFFSET_FILL);
  gl.depthMask(true);
  gl.disable(gl.BLEND);
  gl.uniform1f(u.uEmit, 0);
  gl.uniform1f(u.uAlpha, 1);

  if (G.structs) for (const s of G.structs) {
    if (!inView(s.x, s.y + 1, s.z, 3)) continue;
    draw(M[s.type], mModel(mm, s.x, s.y + (s.type === 'raft' ? Math.sin(G.time * 1.4) * 0.04 : 0), s.z, s.yaw));
  }
  for (const a of G.animals) {
    if (Math.hypot(a.x - cam.x, a.z - cam.z) > view || !inView(a.x, a.y + 0.6, a.z, 2)) continue;
    drawAnimal(a);
  }
  for (const s of G.shots) draw(M.arrow, mModel(mm, s.x, s.y, s.z, Math.atan2(-s.vx, -s.vz), Math.atan2(s.vy, Math.hypot(s.vx, s.vz))));
  for (const q of G.parts) draw(q.mesh, mModel(mm, q.x, q.y, q.z, q.rot, q.rot));

  /* chamas e olhos brilham sem depender da luz */
  gl.uniform1f(u.uEmit, 1);
  if (G.structs) for (const s of G.structs) {
    if (s.type !== 'fire' || !inView(s.x, s.y + 1, s.z, 2)) continue;
    const k = 0.9 + Math.sin(G.time * 11 + s.x) * 0.1;
    draw(M.flame, mModel(mm, s.x, s.y + 0.12, s.z, G.time * 2.3, 0, 0.85, (k + Math.sin(G.time * 17) * 0.12) * 0.85));
    if (Math.random() < 0.05 && G.parts.length < t.parts) G.parts.push({ x: s.x, y: s.y + 0.7, z: s.z, mesh: M.chipFire, vx: (Math.random() - 0.5) * 0.5, vy: 5.5, vz: (Math.random() - 0.5) * 0.5, life: 0.45, rot: 0 });
  }
  if (env.day < 0.5) for (const a of G.animals) if (isCat(a) && inView(a.x, a.y + 1, a.z, 2)) {
    gl.uniform2f(u.uFogR, view * 1.5, view * 2);
    draw(a.type === 'alpha' ? M.alphaEyes : M.jagEyes, mModel(mm, a.x, a.y, a.z, a.yaw, 0, a.type === 'alpha' ? 1.5 : 1));
    gl.uniform2f(u.uFogR, view * 0.42, view);
  }
  gl.uniform1f(u.uEmit, 0);

  /* céu depois do que é opaco: não pinta pixels à toa */
  if (!under) drawSky(cam, fovy, aspect);

  gl.useProgram(MAIN.p);
  for (let i = 0; i < 3; i++) gl.enableVertexAttribArray(i);
  gl.enable(gl.BLEND);
  gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
  gl.disable(gl.CULL_FACE);
  gl.depthMask(false);
  gl.uniform1f(u.uWave, 1);
  gl.uniform1f(u.uAlpha, 0.76);
  draw(W.water);
  draw(W.pondMesh);
  gl.depthMask(true);
  gl.disable(gl.BLEND);
  gl.enable(gl.CULL_FACE);
  gl.uniform1f(u.uWave, 0);
  gl.uniform1f(u.uAlpha, 1);

  if (G.mode !== 'menu' && G.rain > 0.02) {
    gl.enable(gl.BLEND);
    gl.disable(gl.CULL_FACE);
    gl.depthMask(false);
    gl.uniform1f(u.uEmit, 0.6);
    gl.uniform1f(u.uAlpha, 0.5 * G.rain);
    const fall = (G.time * 13) % 12;
    for (let k = 0; k < 2; k++) draw(M.rain, mModel(mm, cam.x, cam.y - 6 - fall + k * 12, cam.z));
    gl.depthMask(true);
    gl.enable(gl.CULL_FACE);
    gl.disable(gl.BLEND);
    gl.uniform1f(u.uEmit, 0);
    gl.uniform1f(u.uAlpha, 1);
  }

  if (G.mode !== 'menu') drawHands(aspect, fovy);
}

function drawSky(cam, fovy, aspect) {
  const u = SKY.u, th = Math.tan(fovy / 2);
  const cy = Math.cos(cam.yaw), sy = Math.sin(cam.yaw), cx = Math.cos(cam.pitch), sx = Math.sin(cam.pitch);
  gl.useProgram(SKY.p);
  gl.disableVertexAttribArray(1);
  gl.disableVertexAttribArray(2);
  gl.bindBuffer(gl.ARRAY_BUFFER, skyBuf);
  gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  gl.uniform3f(u.uF, -sy * cx, sx, -cy * cx);
  gl.uniform3f(u.uR, cy * th * aspect, 0, -sy * th * aspect);
  gl.uniform3f(u.uU, sy * sx * th, cx * th, cy * sx * th);
  gl.uniform3fv(u.uTop, env.top);
  gl.uniform3fv(u.uHor, env.hor);
  gl.uniform3fv(u.uSun, env.sun);
  gl.uniform3fv(u.uSunTint, env.tint);
  gl.uniform1f(u.uStar, env.star);
  gl.uniform1f(u.uTime, G.time);
  gl.uniform1f(u.uCloud, G.rain > 0.05 ? 0.45 + G.rain * 0.45 : Q.tier === 'low' ? 0 : 0.43);
  gl.uniform3fv(u.uCloudCol, env.cloudCol);
  gl.depthMask(false);
  gl.disable(gl.CULL_FACE);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
  gl.enable(gl.CULL_FACE);
  gl.depthMask(true);
}

function drawAnimal(a) {
  const u = MAIN.u;
  if (a.flash > 0) gl.uniform1f(u.uEmit, 1);
  const moving = a.state !== 'idle';
  const cs = Math.cos(a.yaw), sn = Math.sin(a.yaw);
  const bounce = moving && a.type !== 'crab' ? Math.abs(Math.sin(a.walk * 3)) * 0.05 : 0;
  const k = a.type === 'alpha' ? 1.5 : 1;
  draw(M[a.type], mModel(mm, a.x, a.y + bounce, a.z, a.yaw, 0, k));
  if (a.type !== 'crab') {
    const jag = isCat(a), leg = jag ? M.jagLeg : M.boarLeg;
    const lx = (jag ? 0.23 : 0.29) * k, lz = (jag ? 0.6 : 0.46) * k, hy = (jag ? 0.62 : 0.46) * k;
    for (let i = 0; i < 4; i++) {
      const x = (i & 1 ? 1 : -1) * lx, z = (i & 2 ? 1 : -1) * lz;
      const swing = moving ? Math.sin(a.walk * (jag ? 2.6 : 4) + (i === 0 || i === 3 ? 0 : Math.PI)) * 0.55 : 0;
      draw(leg, mModel(mm, a.x + x * cs + z * sn, a.y + hy + bounce, a.z - x * sn + z * cs, a.yaw, swing, k));
    }
  }
  gl.uniform1f(u.uEmit, 0);
}

const vmLights = new Float32Array([-0.3, 0.15, -0.5, 2.2, 0, 0, 0, 0.001, 0, 0, 0, 0.001]);
const vmCols = new Float32Array(9);
function drawHands(aspect, fovy) {
  const u = MAIN.u;
  gl.clear(gl.DEPTH_BUFFER_BIT);
  gl.uniformMatrix4fv(u.uVP, false, P);
  gl.uniform3f(u.uCam, 0, 0, 0);
  gl.uniform2f(u.uFogR, 50, 60);
  gl.uniform3f(u.uSunDir, 0.35, 0.75, 0.55);
  vmCols.fill(0);
  if (G.torchOn) { const k = 0.3 + (1 - env.day) * 0.7; vmCols.set([1.2 * k, 0.7 * k, 0.3 * k]); }
  gl.uniform4fv(u.uL, vmLights);
  gl.uniform3fv(u.uLC, vmCols);
  const halfW = Math.tan(fovy / 2) * aspect * 0.82;
  const x = Math.min(0.36, halfW * 0.6), bobX = Math.sin(G.bob) * 0.012, bobY = Math.abs(Math.cos(G.bob)) * 0.014;
  const sw = Math.sin((1 - G.swing) * Math.PI) * (G.swing > 0 ? 1 : 0);
  const spear = G.cur === 'spear', hand = G.cur === 'hand';
  const tool = M[G.cur] || M.hand;
  if (G.cur === 'bow') {
    const bx = x * 0.8 + bobX, by = -0.2 - bobY, bz = -0.82 + sw * 0.07;
    draw(tool, mModel(mm, bx, by, bz, 0.42, -0.08, 0.5));
    if (G.arrows > 0 && G.swing < 0.35) draw(M.arrow, mModel(mm, bx - 0.02, by + 0.02, bz - 0.06, 0.16, 0.03, 0.55));
  }
  else if (hand) draw(tool, mModel(mm, x * 1.1 + bobX - sw * x * 0.6, -0.36 - bobY + sw * 0.16, -0.8 - sw * 0.24, 0.5, -0.75 - sw * 0.45, 0.52));
  else if (spear) draw(tool, mModel(mm, x + bobX - sw * x * 0.4, -0.35 - bobY + sw * 0.08, -0.82 - sw * 0.42, 0.2, -1.0 - sw * 0.4, 0.52));
  else draw(tool, mModel(mm, x + bobX - sw * x * 0.55, -0.36 - bobY + sw * 0.05, -0.82 - sw * 0.14, 0.75, -0.3 - sw * 1.25, 0.54));
  if (G.torchOn) {
    const tx = -x * 1.05 + bobX, ty = -0.38 - bobY;
    draw(M.torch, mModel(mm, tx, ty, -0.82, -0.3, -0.2, 0.52));
    gl.uniform1f(u.uEmit, 1);
    draw(M.torchFlame, mModel(mm, tx, ty + 0.23, -0.865, G.time * 3, 0, 0.55, 0.55 + Math.sin(G.time * 19) * 0.09));
    gl.uniform1f(u.uEmit, 0);
  }
}

/* ---------- laço principal ---------- */
let last = performance.now(), hudT = 0, mapT = 0, carry = 0;
function frame(now) {
  requestAnimationFrame(frame);
  if (document.hidden) { last = now; return; }
  if (CFG.eco && now - last < 1000 / 30 - 3) return;
  const real = Math.min(0.25, (now - last) / 1000);
  const dt = Math.min(0.05, real);
  last = now;
  G.time += dt;
  if (G.mode === 'play') {
    readInput();
    update(dt, input);
    updateParticles(dt);
    const p = G.p, shake = G.shake;
    Object.assign(G.cam, {
      x: p.x, z: p.z,
      y: p.y + 1.62 + (p.ground ? Math.sin(G.bob * 2) * 0.028 : 0),
      yaw: p.yaw + (Math.random() - 0.5) * shake * 0.08,
      pitch: p.pitch + (Math.random() - 0.5) * shake * 0.08
    });
    if ((hudT -= dt) < 0) { hudT = 0.1; updateHUD(); }
    if ((mapT -= dt) < 0) { mapT = 0.2; drawMap(); }
  } else if (G.mode === 'menu') {
    const a = G.time * 0.035 + 1.1;
    const x = Math.cos(a) * 118, z = Math.sin(a) * 118;
    Object.assign(G.cam, { x, y: 46, z, yaw: Math.atan2(x, z), pitch: -0.45 });
  }
  const dirty = W.chunks.find(c => c.dirty);
  if (dirty) buildObjects(dirty);
  render();
  if (G.mode === 'play') adapt(real);
}

let resizeT = 0;
addEventListener('resize', () => { clearTimeout(resizeT); resizeT = setTimeout(resize, 120); resize(); });
canvas.addEventListener('webglcontextlost', e => {
  e.preventDefault();
  save();
  $('hud').hidden = true;
  show('end');
  $('endTitle').textContent = 'O 3D foi interrompido';
  $('endText').textContent = 'O celular liberou a memória gráfica. Feche e abra o jogo para continuar de onde parou.';
  $('endMain').hidden = $('endAlt').hidden = true;
  G.mode = 'lost';
});

function boot(data) {
  applyQuality();
  const d = data && data.game;
  if (d) { loadGame(d); enterPlay(); }
  else {
    const s = readSave();
    genWorld(s ? s.seed : 20261221);
    G.structs = []; G.animals = [];
    goMenu();
  }
  requestAnimationFrame(frame);
}
window.claude?.hot?.snapshot?.(() => (G.mode === 'menu' || !G.inv ? {} : { game: serialize() }));
window.claude?.hot?.ready ? window.claude.hot.ready(boot) : boot(window.claude?.hot?.data ?? {});
