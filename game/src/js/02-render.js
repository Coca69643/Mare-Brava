/* ---------- preferências ---------- */
const store = {
  get(k) { try { return JSON.parse(localStorage.getItem(k)); } catch (e) { return null; } },
  set(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch (e) { return false; } }
};
const CFG = Object.assign({ q: 'auto', sens: 1, sound: true, music: true, size: '1', lefty: false, eco: false, fps: false }, store.get('marebrava_cfg') || {});
const saveCfg = () => store.set('marebrava_cfg', CFG);

/* ---------- WebGL ---------- */
const canvas = $('gl');
const glOpts = { antialias: CFG.q === 'auto' ? (navigator.deviceMemory || 4) > 3 : CFG.q !== 'low', alpha: false, stencil: false, powerPreference: 'high-performance' };
const gl = canvas.getContext('webgl', glOpts) || canvas.getContext('experimental-webgl', glOpts);
if (!gl) {
  $('menu').innerHTML = '<div class="card"><h2>Este aparelho não abriu o 3D</h2><p>O navegador não liberou o WebGL. Feche outros apps e abra o jogo de novo, ou tente pelo Chrome ou Safari.</p></div>';
  throw new Error('WebGL indisponível');
}

function program(vs, fs, attribs) {
  const p = gl.createProgram();
  for (const [type, src] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]) {
    const s = gl.createShader(type);
    gl.shaderSource(s, src);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    gl.attachShader(p, s);
  }
  attribs.forEach((a, i) => gl.bindAttribLocation(p, i, a));
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
  const u = {};
  const n = gl.getProgramParameter(p, gl.ACTIVE_UNIFORMS);
  for (let i = 0; i < n; i++) {
    const name = gl.getActiveUniform(p, i).name.replace('[0]', '');
    u[name] = gl.getUniformLocation(p, name);
  }
  return { p, u };
}

/* Iluminação por vértice: custa pouco em GPU de entrada. */
const MAIN = program(`
attribute vec3 aPos; attribute vec3 aNor; attribute vec4 aCol;
uniform mat4 uVP, uM;
uniform vec3 uSunDir, uSunCol, uSkyAmb, uGndAmb, uCam, uFog;
uniform vec4 uL[3]; uniform vec3 uLC[3];
uniform vec2 uFogR; uniform float uTime, uEmit, uWave;
varying vec3 vCol;
void main(){
  vec4 w = uM * vec4(aPos, 1.0);
  float sw = aCol.a;
  w.x += sin(uTime*1.7 + w.x*0.35 + w.z*0.25) * sw * 0.22;
  w.z += cos(uTime*1.3 + w.x*0.21) * sw * 0.14;
  float wv = sin(w.x*0.22 + uTime*1.5) + cos(w.z*0.31 + uTime*1.1);
  w.y += wv * 0.055 * uWave;
  vec3 n = normalize(mat3(uM[0].xyz, uM[1].xyz, uM[2].xyz) * aNor);
  vec3 light = mix(uGndAmb, uSkyAmb, n.y*0.5+0.5) + uSunCol * max(dot(n, uSunDir), 0.0);
  for (int i = 0; i < 3; i++) {
    vec3 l = uL[i].xyz - w.xyz;
    float d = length(l);
    float a = max(0.0, 1.0 - d / uL[i].w);
    light += uLC[i] * a * a * (max(dot(n, l / max(d, 0.01)), 0.0) * 0.7 + 0.3);
  }
  light *= 1.0 + uWave * sin(w.x*0.9 + w.z*0.7 + uTime*2.0) * 0.05;
  vec3 c = mix(aCol.rgb * light, aCol.rgb, uEmit);
  float f = clamp((distance(w.xyz, uCam) - uFogR.x) / (uFogR.y - uFogR.x), 0.0, 1.0);
  vCol = mix(c, uFog, f);
  gl_Position = uVP * w;
}`, `
precision mediump float;
uniform float uAlpha;
varying vec3 vCol;
void main(){ gl_FragColor = vec4(vCol, uAlpha); }`, ['aPos', 'aNor', 'aCol']);

const SKY = program(`
attribute vec2 aPos;
uniform vec3 uF, uR, uU;
varying vec3 vRay;
void main(){ vRay = uF + uR*aPos.x + uU*aPos.y; gl_Position = vec4(aPos, 1.0, 1.0); }`, `
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
uniform vec3 uTop, uHor, uSun, uSunTint;
uniform float uStar, uCloud, uTime;
uniform vec3 uCloudCol;
varying vec3 vRay;
float h21(vec2 p){ return fract(sin(dot(p, vec2(41.3, 289.1))) * 4375.85); }
float vn(vec2 p){
  vec2 i = floor(p), f = fract(p); f = f*f*(3.0 - 2.0*f);
  return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void main(){
  vec3 d = normalize(vRay);
  vec3 c = mix(uHor, uTop, sqrt(clamp(d.y, 0.0, 1.0)));
  float s = dot(d, uSun);
  c += uSunTint * (smoothstep(0.9990, 0.9994, s) + pow(max(s, 0.0), 24.0) * 0.22);
  if (uStar > 0.0 && d.y > 0.03) {
    float m = dot(d, -uSun);
    c += vec3(0.82, 0.86, 0.95) * smoothstep(0.9991, 0.9994, m) * uStar;
    vec3 g = floor(d * 230.0);
    float h = fract(sin(dot(g, vec3(12.9898, 78.233, 37.719))) * 4375.8545);
    c += vec3(step(0.9972, h)) * uStar * smoothstep(0.03, 0.3, d.y) * 0.75;
  }
  if (uCloud > 0.0 && d.y > 0.0) {
    vec2 q = d.xz / (d.y + 0.22) * 1.5 + vec2(mod(uTime, 4000.0) * 0.012, 3.0);
    float n = vn(q) * 0.62 + vn(q * 2.7) * 0.28 + vn(q * 6.1) * 0.10;
    c = mix(c, uCloudCol, smoothstep(1.0 - uCloud, 1.24 - uCloud, n) * smoothstep(0.02, 0.2, d.y) * 0.88);
  }
  gl_FragColor = vec4(c, 1.0);
}`, ['aPos']);

const skyBuf = gl.createBuffer();
gl.bindBuffer(gl.ARRAY_BUFFER, skyBuf);
gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);

/* ---------- malhas ---------- */
const ICO = (() => {
  const t = (1 + Math.sqrt(5)) / 2, l = Math.hypot(1, t);
  const v = [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]].map(p => p.map(c => c / l));
  const f = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8], [3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]];
  return { v, f };
})();
const OCT = {
  v: [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]],
  f: [[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]]
};

class Builder {
  constructor() { this.p = []; this.n = []; this.c = []; this.at(0, 0, 0); }
  at(x, y, z, yaw = 0, s = 1) {
    this.tx = x; this.ty = y; this.tz = z; this.cs = Math.cos(yaw); this.sn = Math.sin(yaw); this.s = s;
    return this;
  }
  xf(v) {
    const x = v[0] * this.s, y = v[1] * this.s, z = v[2] * this.s;
    return [this.tx + x * this.cs + z * this.sn, this.ty + y, this.tz - x * this.sn + z * this.cs];
  }
  tri(a, b, c, col, sa = 0, sb = sa, sc = sa) {
    a = this.xf(a); b = this.xf(b); c = this.xf(c);
    const ux = b[0] - a[0], uy = b[1] - a[1], uz = b[2] - a[2];
    const vx = c[0] - a[0], vy = c[1] - a[1], vz = c[2] - a[2];
    let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
    const l = Math.hypot(nx, ny, nz) || 1;
    nx /= l; ny /= l; nz /= l;
    this.p.push(a[0], a[1], a[2], b[0], b[1], b[2], c[0], c[1], c[2]);
    this.n.push(nx, ny, nz, nx, ny, nz, nx, ny, nz);
    this.c.push(col[0], col[1], col[2], sa, col[0], col[1], col[2], sb, col[0], col[1], col[2], sc);
  }
  quad(a, b, c, d, col) { this.tri(a, b, c, col); this.tri(a, c, d, col); }
  box(cx, cy, cz, w, h, d, col) {
    const x0 = cx - w / 2, x1 = cx + w / 2, y0 = cy - h / 2, y1 = cy + h / 2, z0 = cz - d / 2, z1 = cz + d / 2;
    this.quad([x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], col);
    this.quad([x1, y0, z0], [x0, y0, z0], [x0, y1, z0], [x1, y1, z0], col);
    this.quad([x1, y0, z1], [x1, y0, z0], [x1, y1, z0], [x1, y1, z1], col);
    this.quad([x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0], col);
    this.quad([x0, y1, z1], [x1, y1, z1], [x1, y1, z0], [x0, y1, z0], col);
    this.quad([x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], col);
  }
  /* tronco de cone; (ox,oz) desloca o topo */
  stem(x, y, z, r0, r1, h, sides, col, ox = 0, oz = 0, cap = true) {
    for (let i = 0; i < sides; i++) {
      const a = i / sides * TAU, b = (i + 1) / sides * TAU;
      const p0 = [x + Math.cos(a) * r0, y, z + Math.sin(a) * r0], p1 = [x + Math.cos(b) * r0, y, z + Math.sin(b) * r0];
      const q0 = [x + ox + Math.cos(a) * r1, y + h, z + oz + Math.sin(a) * r1], q1 = [x + ox + Math.cos(b) * r1, y + h, z + oz + Math.sin(b) * r1];
      this.quad(p0, q0, q1, p1, col);
      if (cap) this.tri([x + ox, y + h, z + oz], q1, q0, col);
    }
  }
  cone(x, y, z, r, h, sides, col, sway = 0, base = true) {
    for (let i = 0; i < sides; i++) {
      const a = i / sides * TAU, b = (i + 1) / sides * TAU;
      const p0 = [x + Math.cos(a) * r, y, z + Math.sin(a) * r], p1 = [x + Math.cos(b) * r, y, z + Math.sin(b) * r];
      this.tri(p0, [x, y + h, z], p1, col, 0, sway, 0);
      if (base) this.tri([x, y, z], p0, p1, col);
    }
  }
  blob(x, y, z, rx, ry, rz, col, jit = 0, rand = null, shape = ICO, sway = 0) {
    const v = shape.v.map(p => {
      const k = rand ? 1 + (rand() - 0.5) * jit : 1;
      return [x + p[0] * rx * k, y + p[1] * ry * k, z + p[2] * rz * k];
    });
    for (const f of shape.f) this.tri(v[f[0]], v[f[1]], v[f[2]], col, sway);
  }
  /* folha visível dos dois lados */
  leaf(a, b, c, col, sa = 0, sb = 0, sc = 0) { this.tri(a, b, c, col, sa, sb, sc); this.tri(a, c, b, col, sa, sc, sb); }
  mesh(m) {
    const n = this.p.length / 3;
    const ab = new ArrayBuffer(n * 20), f = new Float32Array(ab), i8 = new Int8Array(ab), u8 = new Uint8Array(ab);
    for (let v = 0; v < n; v++) {
      f[v * 5] = this.p[v * 3]; f[v * 5 + 1] = this.p[v * 3 + 1]; f[v * 5 + 2] = this.p[v * 3 + 2];
      const o = v * 20 + 12;
      for (let k = 0; k < 3; k++) i8[o + k] = this.n[v * 3 + k] * 127;
      for (let k = 0; k < 4; k++) u8[o + 4 + k] = clamp(this.c[v * 4 + k], 0, 1) * 255;
    }
    m = m || { vbo: gl.createBuffer(), count: 0 };
    gl.bindBuffer(gl.ARRAY_BUFFER, m.vbo);
    gl.bufferData(gl.ARRAY_BUFFER, ab, gl.STATIC_DRAW);
    m.count = n;
    return m;
  }
}
const freeMesh = m => { if (m) gl.deleteBuffer(m.vbo); };

const IDENT = new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
let drawCalls = 0, drawTris = 0;
function draw(m, model = IDENT) {
  if (!m || !m.count) return;
  gl.uniformMatrix4fv(MAIN.u.uM, false, model);
  gl.bindBuffer(gl.ARRAY_BUFFER, m.vbo);
  gl.vertexAttribPointer(0, 3, gl.FLOAT, false, 20, 0);
  gl.vertexAttribPointer(1, 3, gl.BYTE, true, 20, 12);
  gl.vertexAttribPointer(2, 4, gl.UNSIGNED_BYTE, true, 20, 16);
  gl.drawArrays(gl.TRIANGLES, 0, m.count);
  drawCalls++; drawTris += m.count / 3;
}
