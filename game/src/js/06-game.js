/* ---------- regras ---------- */
const DAY_LEN = 480;
const ITEMS = { wood: 'Madeira', stone: 'Pedra', fiber: 'Fibra', leather: 'Couro', fruit: 'Frutas', coco: 'Coco', cooked: 'Carne assada', meat: 'Carne crua' };
const FOODS = { fruit: { food: 9, water: 4 }, cooked: { food: 38, hp: 6 }, coco: { food: 10, water: 26 }, meat: { food: 12, hp: -8 } };
const TOOLS = { hand: 'Mãos', axe: 'Machado', pick: 'Picareta', spear: 'Lança', bow: 'Arco' };
const RECIPES = [
  { id: 'axe', name: 'Machado', done: 'Machado pronto', desc: 'Corta madeira 3 vezes mais rápido', cost: { wood: 3, stone: 2, fiber: 2 } },
  { id: 'pick', name: 'Picareta', done: 'Picareta pronta', desc: 'Quebra rochas 3 vezes mais rápido', cost: { wood: 3, stone: 3, fiber: 2 } },
  { id: 'spear', name: 'Lança', done: 'Lança pronta', desc: 'Mais alcance e dano na caça', cost: { wood: 4, stone: 1, fiber: 3 } },
  { id: 'bow', name: 'Arco', done: 'Arco pronto, com 8 flechas', desc: 'Acerta de longe. Vem com 8 flechas', cost: { wood: 5, fiber: 8 } },
  { id: 'arrows', name: 'Flechas', done: '+6 flechas', desc: 'Mais 6 flechas para o arco', cost: { wood: 2, stone: 2, fiber: 1 } },
  { id: 'torch', name: 'Tocha', done: 'Tocha pronta', desc: 'Ilumina a noite e intimida onças', cost: { wood: 2, fiber: 3 } },
  { id: 'fire', name: 'Fogueira', done: 'Fogueira acesa', desc: 'Assa carne e afasta onças', cost: { wood: 6, stone: 4 }, build: true },
  { id: 'flask', name: 'Cantil', done: 'Cantil pronto. Encha na lagoa', desc: 'Leva 3 goles da lagoa com você', cost: { leather: 2, fiber: 4 } },
  { id: 'shelter', name: 'Abrigo', done: 'Abrigo construído', desc: 'Durma à noite e renasça aqui', cost: { wood: 14, fiber: 10 }, build: true },
  { id: 'raft', name: 'Jangada', done: 'Jangada construída', desc: 'Sua saída da ilha. Monte na beira do mar', cost: { wood: 30, fiber: 24, leather: 4 }, build: true }
];
const STRUCT_R = { fire: 0.65, shelter: 1.25, raft: 1.4 };
const PROVISIONS = { coco: 4, cooked: 3 };

const G = { mode: 'menu', time: 0, parts: [], animals: [], shots: [], rain: 0, flash: 0, shake: 0, cam: { x: 0, y: 20, z: 0, yaw: 0, pitch: -0.3 } };

function resetState() {
  Object.assign(G, {
    t: 0.31, day: 1, hp: 100, food: 80, water: 75, stam: 100, tired: false,
    inv: { wood: 0, stone: 0, fiber: 0, leather: 0, fruit: 0, coco: 0, cooked: 0, meat: 0 },
    tools: { hand: true }, cur: 'hand', torchOn: false, flask: 0, flags: {}, structs: [], animals: [], parts: [],
    cool: 0, swing: 0, target: null, saveT: 0, arrows: 0, shots: [], raining: false, rain: 0, rainT: 140 + Math.random() * 120, dripT: 0, thunderT: 8, flash: 0, alphaT: 35, spawnT: 20, jagT: 25, stepD: 0, bob: 0, ambT: 4, shake: 0,
    p: { x: W.spawn.x, z: W.spawn.z, y: 0, vy: 0, yaw: 0, pitch: -0.05, ground: true }
  });
  G.p.y = heightAt(G.p.x, G.p.z);
}

const isNight = () => G.t > 0.79 || G.t < 0.23;
const hasStruct = type => G.structs.some(s => s.type === type);

/* ---------- salvamento ---------- */
function serialize() {
  return {
    v: 1, seed: W.seed, t: G.t, day: G.day, p: [G.p.x, G.p.z, G.p.yaw, G.p.pitch], hp: G.hp, food: G.food, water: G.water,
    inv: G.inv, tools: G.tools, arrows: G.arrows, cur: G.cur, torchOn: G.torchOn, flask: G.flask, flags: G.flags,
    structs: G.structs.map(s => [s.type, s.x, s.z, s.yaw]),
    objs: W.objs.filter(o => o.gone || o.hp < OBJ[o.type].hp || (!o.fruit && (o.type === 'bush' || o.type === 'palm'))).map(o => [o.id, o.hp, o.gone ? 1 : 0, o.fruit ? 1 : 0, o.regrow])
  };
}
let lastSave = null;
function save() {
  if (!G.inv || G.hp <= 0 || G.mode === 'menu' || G.flags.won) return;
  lastSave = serialize();
  store.set('marebrava_save', lastSave);
}
const readSave = () => { const d = store.get('marebrava_save') || lastSave; return d && d.v === 1 ? d : null; };
function clearSave() { lastSave = null; try { localStorage.removeItem('marebrava_save'); } catch (e) { /* armazenamento bloqueado */ } }

function loadGame(d) {
  genWorld(d.seed);
  resetState();
  Object.assign(G, { t: d.t, day: d.day, hp: d.hp, food: d.food, water: d.water, cur: d.cur, torchOn: d.torchOn, flask: d.flask, flags: d.flags });
  Object.assign(G.inv, d.inv);
  G.tools = d.tools;
  G.arrows = d.arrows || 0;
  [G.p.x, G.p.z, G.p.yaw, G.p.pitch] = d.p;
  G.p.y = heightAt(G.p.x, G.p.z);
  for (const [type, x, z, yaw] of d.structs) addStruct(type, x, z, yaw);
  for (const [id, hp, gone, fruit, regrow] of d.objs) {
    const o = W.objs[id];
    if (!o) continue;
    Object.assign(o, { hp, gone: !!gone, fruit: !!fruit, regrow });
    chunkAt(o.x, o.z).dirty = true;
  }
  populate();
}
function newGame(seed) {
  genWorld(seed);
  resetState();
  populate();
}

/* ---------- itens, fabricação e construção ---------- */
function gain(id, n) { G.inv[id] += n; toastGain(id, n); }
const canPay = cost => Object.entries(cost).every(([k, v]) => G.inv[k] >= v);
const pay = cost => { for (const [k, v] of Object.entries(cost)) G.inv[k] -= v; };

function addStruct(type, x, z, yaw) {
  const h = heightAt(x, z);
  G.structs.push({ type, x, z, yaw, y: type === 'raft' ? Math.max(h, -0.05) : h });
}
function buildSpot(type) {
  const d = type === 'fire' ? 2.3 : 3.3, p = G.p;
  const x = p.x - Math.sin(p.yaw) * d, z = p.z - Math.cos(p.yaw) * d, h = heightAt(x, z), r = STRUCT_R[type];
  const dp = Math.hypot(x - W.pond.x, z - W.pond.z);
  if (type === 'raft') {
    if (h < -1 || h > 1.6 || dp < 14) return { err: 'Vá até a praia e olhe para o mar' };
  } else {
    if (h < 0.5 || dp < 8.8) return { err: 'Molhado demais. Afaste-se da água' };
    if (slopeY(x, z) < 0.82) return { err: 'Inclinado demais. Procure chão plano' };
  }
  const blocked = W.objs.some(o => !o.gone && OBJ[o.type].r && Math.hypot(o.x - x, o.z - z) < OBJ[o.type].r * o.s + r)
    || G.structs.some(s => Math.hypot(s.x - x, s.z - z) < STRUCT_R[s.type] + r);
  return blocked ? { err: 'Tem algo no caminho. Escolha outro ponto' } : { x, z };
}
function craft(id) {
  const rec = RECIPES.find(r => r.id === id);
  if (!canPay(rec.cost)) { SFX.no(); return false; }
  if (id === 'arrows' && !G.tools.bow) { toast('Faça o arco primeiro', 'bad'); SFX.no(); return false; }
  if (rec.build) {
    const spot = buildSpot(id);
    if (spot.err) { toast(spot.err, 'bad'); SFX.no(); return false; }
    addStruct(id, spot.x, spot.z, G.p.yaw + (id === 'shelter' ? Math.PI : 0));
  } else if (id === 'arrows') G.arrows += 6;
  else {
    G.tools[id] = true;
    if (id === 'bow') G.arrows += 8;
    if (id === 'torch') G.torchOn = true;
    else if (id !== 'flask') G.cur = id;
  }
  pay(rec.cost);
  G.flags[id] = true;
  SFX.craft(); buzz(30);
  toast(rec.done, 'good');
  save();
  refreshHotbar();
  return true;
}

/* ---------- consumo ---------- */
function consume(id) {
  const f = FOODS[id];
  if (!f || G.inv[id] < 1) return;
  G.inv[id]--;
  G.food = clamp(G.food + (f.food || 0), 0, 100);
  G.water = clamp(G.water + (f.water || 0), 0, 100);
  if (f.hp) G.hp = clamp(G.hp + f.hp, 1, 100);
  if (id === 'meat') { toast('Carne crua fez mal. Asse na fogueira', 'bad'); flashHurt(); }
  else toast('Comeu: ' + ITEMS[id], 'good');
  SFX.eat();
}
function drinkFlask() {
  if (G.flask < 1) return;
  G.flask--;
  G.water = clamp(G.water + 35, 0, 100);
  SFX.drink(); toast('Bebeu do cantil', 'good');
}
/* o que o botão de consumo vai usar agora */
function bestConsumable() {
  const thirsty = G.water < G.food;
  if (thirsty && G.flask > 0 && G.water < 80) return 'flask';
  if (thirsty && G.inv.coco > 0) return 'coco';
  if (G.food < 55 && G.inv.cooked > 0) return 'cooked';
  return ['fruit', 'cooked', 'coco', 'meat'].find(k => G.inv[k] > 0) || (G.flask > 0 ? 'flask' : null);
}
function quickConsume() {
  const id = bestConsumable();
  if (!id) { toast('Nada para comer. Procure arbustos e coqueiros', 'bad'); SFX.no(); return; }
  if (id === 'flask') drinkFlask(); else consume(id);
}

/* ---------- animais ---------- */
const SPECIES = {
  boar: { name: 'Javali', hp: 9, speed: 1.3, run: 4.6, dmg: 11, h: 0.7, loot: { meat: 3, leather: 2 } },
  jaguar: { name: 'Onça-preta', hp: 15, speed: 2.6, run: 6.0, dmg: 17, h: 0.85, loot: { meat: 2, leather: 2 } },
  alpha: { name: 'Onça Alfa', hp: 55, speed: 2.9, run: 6.3, dmg: 24, h: 1.2, loot: { meat: 8, leather: 6 } },
  crab: { name: 'Caranguejo', hp: 1, speed: 0.6, run: 2.3, dmg: 0, h: 0.2, loot: { meat: 1 } }
};
const isCat = a => a.type === 'jaguar' || a.type === 'alpha';
function spawnAnimal(type, x, z) {
  const a = { type, x, z, y: heightAt(x, z), yaw: Math.random() * TAU, hp: SPECIES[type].hp, state: 'idle', timer: Math.random() * 3, cool: 0, walk: 0, flash: 0, side: Math.random() < 0.5 ? 1 : -1 };
  G.animals.push(a);
  return a;
}
function findSpot(minH, maxH, awayFrom, minD, maxD = 400) {
  for (let i = 0; i < 80; i++) {
    const x = (Math.random() - 0.5) * 220, z = (Math.random() - 0.5) * 220, h = heightAt(x, z), d = Math.hypot(x - awayFrom.x, z - awayFrom.z);
    if (h > minH && h < maxH && d > minD && d < maxD && slopeY(x, z) > 0.8) return { x, z };
  }
  return null;
}
function populate() {
  G.animals = [];
  for (let i = 0; i < 9; i++) { const s = findSpot(1.8, 9, W.spawn, 28); if (s) spawnAnimal('boar', s.x, s.z); }
  for (let i = 0; i < 14; i++) { const s = findSpot(0.15, 1.1, W.spawn, 6, i < 5 ? 40 : 400); if (s) spawnAnimal('crab', s.x, s.z); }
}
function walkable(x, z, type) {
  const h = heightAt(x, z);
  if (type === 'crab') return h > -0.15 && h < 1.7;
  return h > 0.35 && slopeY(x, z) > 0.6;
}
function pushOut(e, rad) {
  const cx = ((e.x + HALF) / (CC * CELL)) | 0, cz = ((e.z + HALF) / (CC * CELL)) | 0;
  for (let j = cz - 1; j <= cz + 1; j++) for (let i = cx - 1; i <= cx + 1; i++) {
    if (i < 0 || j < 0 || i >= NC || j >= NC) continue;
    for (const o of W.chunks[j * NC + i].objs) {
      const or = OBJ[o.type].r;
      if (!or || o.gone) continue;
      const dx = e.x - o.x, dz = e.z - o.z, min = or * o.s + rad, d2 = dx * dx + dz * dz;
      if (d2 < min * min && d2 > 1e-4) { const d = Math.sqrt(d2); e.x = o.x + dx / d * min; e.z = o.z + dz / d * min; }
    }
  }
  for (const s of G.structs) {
    const dx = e.x - s.x, dz = e.z - s.z, min = STRUCT_R[s.type] + rad, d2 = dx * dx + dz * dz;
    if (d2 < min * min && d2 > 1e-4) { const d = Math.sqrt(d2); e.x = s.x + dx / d * min; e.z = s.z + dz / d * min; }
  }
}
function moveAnimal(a, dx, dz, speed, dt) {
  const l = Math.hypot(dx, dz);
  if (l < 1e-4) return false;
  dx /= l; dz /= l;
  const nx = a.x + dx * speed * dt, nz = a.z + dz * speed * dt;
  const want = Math.atan2(-dx, -dz);
  let diff = ((want - a.yaw + Math.PI) % TAU + TAU) % TAU - Math.PI;
  a.yaw += diff * Math.min(1, dt * 8);
  if (!walkable(nx, nz, a.type)) return false;
  a.x = nx; a.z = nz; a.walk += speed * dt;
  return true;
}
function hurtPlayer(n) {
  if (G.mode === 'end') return;
  G.hp = Math.max(0, G.hp - n);
  G.shake = 0.35;
  SFX.hurt(); flashHurt(); buzz(90);
}
function updateAnimals(dt) {
  const p = G.p;
  const fire = G.structs.find(s => s.type === 'fire' && Math.hypot(s.x - p.x, s.z - p.z) < 8);
  for (let i = G.animals.length - 1; i >= 0; i--) {
    const a = G.animals[i], S = SPECIES[a.type];
    const dx = p.x - a.x, dz = p.z - a.z, d = Math.hypot(dx, dz);
    a.flash = Math.max(0, a.flash - dt);
    a.cool = Math.max(0, a.cool - dt);
    if (d > 90 && !isCat(a)) continue;
    a.timer -= dt;
    if (isCat(a)) {
      const boss = a.type === 'alpha';
      if (!isNight() || (!boss && a.hp < 4)) a.state = 'flee';
      if (a.state === 'flee') {
        if (!moveAnimal(a, -dx, -dz, S.run * 0.8, dt)) moveAnimal(a, -dz, dx, S.run * 0.8, dt);
        if (d > 45) { G.animals.splice(i, 1); continue; }
      } else {
        let fireNear = null;
        for (const s of G.structs) if (s.type === 'fire' && Math.hypot(s.x - a.x, s.z - a.z) < (boss ? 6 : 11)) fireNear = s;
        if (fireNear) { moveAnimal(a, a.x - fireNear.x, a.z - fireNear.z, S.speed * 1.4, dt); a.state = 'stalk'; a.timer = Math.max(a.timer, 2); }
        else if (a.state === 'lunge') {
          if (fire && !boss) a.state = 'stalk';
          else if (d > (boss ? 2.2 : 1.7)) { if (!moveAnimal(a, dx, dz, S.run, dt)) moveAnimal(a, -dz * a.side, dx * a.side, S.speed, dt); if (a.timer < 0) { a.state = 'stalk'; a.timer = 3; } }
          else if (a.cool <= 0) { hurtPlayer(S.dmg); a.cool = 1.5; a.state = 'retreat'; a.timer = 1.6; }
        } else if (a.state === 'retreat') {
          if (!moveAnimal(a, -dx, -dz, S.speed * 1.7, dt)) a.side *= -1;
          if (a.timer < 0) { a.state = 'stalk'; a.timer = 2 + Math.random() * 3; }
        } else {
          const ring = G.torchOn ? 9 : 7;
          const out = d > ring + 1.5 ? 1 : d < ring - 1.5 ? -1 : 0;
          if (!moveAnimal(a, dx * out - dz * a.side * 0.7, dz * out + dx * a.side * 0.7, S.speed * (d > 16 ? 1.7 : 1), dt)) a.side *= -1;
          if (a.timer < 0 && d < 16 && (!fire || boss)) {
            if (boss || !G.torchOn || Math.random() < 0.4) { a.state = 'lunge'; a.timer = 4; SFX.roar(); }
            else a.timer = 3;
          }
        }
      }
    } else if (a.type === 'boar') {
      if (a.state === 'angry') {
        if (a.hp <= 3) a.state = 'flee';
        else if (d > 1.5) { if (!moveAnimal(a, dx, dz, S.run, dt)) moveAnimal(a, -dz * a.side, dx * a.side, S.speed * 2, dt); }
        else if (a.cool <= 0) { hurtPlayer(S.dmg); a.cool = 1.7; }
        if (a.timer < 0 || d > 25) { a.state = 'idle'; a.timer = 2; }
      } else if (a.state === 'flee') {
        if (!moveAnimal(a, -dx, -dz, S.run * 0.75, dt)) moveAnimal(a, -dz * a.side, dx * a.side, S.run * 0.75, dt);
        if (a.timer < 0 || d > 30) { a.state = 'idle'; a.timer = 3; }
      } else wander(a, S, dt);
    } else {
      if (d < 3.2) { if (!moveAnimal(a, -dx, -dz, S.run, dt)) moveAnimal(a, -dz * a.side, dx * a.side, S.run, dt); }
      else wander(a, S, dt);
    }
    pushOut(a, a.type === 'crab' ? 0.2 : 0.5);
    a.y = heightAt(a.x, a.z);
  }

  G.spawnT -= dt;
  if (G.spawnT < 0) {
    G.spawnT = 60;
    for (const [type, min, lo, hi] of [['boar', 7, 1.8, 9], ['crab', 10, 0.15, 1.1]]) {
      if (G.animals.filter(a => a.type === type).length < min) { const s = findSpot(lo, hi, p, 40); if (s) spawnAnimal(type, s.x, s.z); }
    }
  }
  if (isNight()) {
    G.jagT -= dt;
    const max = G.day > 1 ? 2 : 1;
    if (G.jagT < 0 && G.animals.filter(a => a.type === 'jaguar').length < max) {
      G.jagT = 35;
      const s = findSpot(0.8, 14, p, 22, 40);
      if (s) { const j = spawnAnimal('jaguar', s.x, s.z); j.state = 'stalk'; j.timer = 7; SFX.roar(); toast('Uma onça está rondando', 'bad'); }
    }
  } else G.jagT = 25;
  if (isNight() && G.day >= 3 && !G.flags.alphaDown && !G.animals.some(a => a.type === 'alpha')) {
    G.alphaT -= dt;
    if (G.alphaT < 0) {
      const s = findSpot(0.8, 14, p, 24, 42);
      if (s) { const j = spawnAnimal('alpha', s.x, s.z); j.state = 'stalk'; j.timer = 6; SFX.roar(); toast('A Onça Alfa saiu para caçar', 'bad'); }
      G.alphaT = 20;
    }
  }
}
function wander(a, S, dt) {
  if (a.timer < 0) { a.state = a.state === 'walk' ? 'idle' : 'walk'; a.timer = 1.5 + Math.random() * 4; if (a.state === 'walk') a.dir = Math.random() * TAU; }
  if (a.state === 'walk' && !moveAnimal(a, Math.cos(a.dir), Math.sin(a.dir), S.speed, dt)) a.dir += 2.3;
}
function damageAnimal(a, dmg) {
  const S = SPECIES[a.type];
  a.hp -= dmg;
  a.flash = 0.2;
  burst(a.x, a.y + S.h, a.z, M.chipBlood, 7);
  SFX.hit(); buzz(25);
  if (a.hp <= 0) {
    G.animals.splice(G.animals.indexOf(a), 1);
    for (const [k, v] of Object.entries(S.loot)) gain(k, v);
    if (a.type === 'alpha') { G.flags.alphaDown = true; SFX.win(); toast('Você venceu a Onça Alfa', 'good'); toast('Amuleto dela: correr cansa a metade', 'good'); save(); }
    return;
  }
  const dx = a.x - G.p.x, dz = a.z - G.p.z, l = Math.hypot(dx, dz) || 1;
  if (walkable(a.x + dx / l * 0.5, a.z + dz / l * 0.5, a.type)) { a.x += dx / l * 0.5; a.z += dz / l * 0.5; }
  if (a.type === 'boar') { a.state = 'angry'; a.timer = 12; a.cool = Math.max(a.cool, 0.6); }
  if (a.type === 'jaguar' || (a.type === 'alpha' && Math.random() < 0.35)) { a.state = 'retreat'; a.timer = 1.4; }
}

/* ---------- partículas ---------- */
function burst(x, y, z, mesh, n, up = 2.5) {
  for (let i = 0; i < n; i++) G.parts.push({ x, y, z, mesh, vx: (Math.random() - 0.5) * 3, vy: Math.random() * up, vz: (Math.random() - 0.5) * 3, life: 0.45 + Math.random() * 0.35, rot: Math.random() * TAU });
  if (G.parts.length > 60) G.parts.splice(0, G.parts.length - 60);
}

/* ---------- mira e ação ---------- */
function findTarget() {
  const p = G.p, fx = -Math.sin(p.yaw), fz = -Math.cos(p.yaw), spear = G.tools.spear;
  let best = null, bs = -1e9;
  const consider = (kind, ref, x, z, rad, reach, minDot, bonus) => {
    const dx = x - p.x, dz = z - p.z, d = Math.hypot(dx, dz), gap = d - rad;
    if (gap > reach) return;
    const dot = d > 0.01 ? (dx * fx + dz * fz) / d : 1;
    if (dot < minDot - (gap < 0.6 ? 0.25 : 0)) return;
    const s = dot * 3 - Math.max(0, gap) * 0.45 + bonus;
    if (s > bs) { bs = s; best = { kind, ref, dist: gap }; }
  };
  for (const a of G.animals) consider('animal', a, a.x, a.z, a.type === 'alpha' ? 0.9 : 0.5, spear ? 3.2 : 2.1, 0.82, 0.9);
  if (p.pitch < 0.75) for (const s of G.structs) consider('struct', s, s.x, s.z, STRUCT_R[s.type], 2.2, 0.85, 0.2);
  const cx = ((p.x + HALF) / (CC * CELL)) | 0, cz = ((p.z + HALF) / (CC * CELL)) | 0;
  for (let j = cz - 1; j <= cz + 1; j++) for (let i = cx - 1; i <= cx + 1; i++) {
    if (i < 0 || j < 0 || i >= NC || j >= NC) continue;
    for (const o of W.chunks[j * NC + i].objs) {
      if (o.gone) continue;
      const low = o.type === 'bush' || o.type === 'fiber' || o.type === 'rock';
      if (low && p.pitch > 0.3) continue;
      if ((o.type === 'bush') && !o.fruit) continue;
      consider('obj', o, o.x, o.z, Math.max(OBJ[o.type].r * o.s, 0.4), 2.0, 0.84, 0);
    }
  }
  if (!best) {
    const dp = Math.hypot(p.x - W.pond.x, p.z - W.pond.z);
    const ax = p.x + fx * 1.8 - W.pond.x, az = p.z + fz * 1.8 - W.pond.z;
    if (dp < 8.6 || (Math.hypot(ax, az) < 8.4 && p.pitch < -0.1)) best = { kind: 'pond' };
    else if (p.pitch < -0.35 && heightAt(p.x + fx * 1.5, p.z + fz * 1.5) < -0.05) best = { kind: 'sea' };
  }
  return best;
}
const bowAims = t => G.cur === 'bow' && (!t || t.kind === 'animal' || t.kind === 'sea');
function targetInfo(t) {
  if (bowAims(t)) {
    const verb = 'Atirar<small>' + G.arrows + (G.arrows === 1 ? ' flecha' : ' flechas') + '</small>';
    if (t && t.kind === 'animal') return { verb, name: SPECIES[t.ref.type].name, bar: t.ref.hp / SPECIES[t.ref.type].hp };
    return { verb, name: '' };
  }
  if (!t) return { verb: 'Bater', name: '' };
  if (t.kind === 'pond') return { verb: 'Beber', name: 'Lagoa de água doce' };
  if (t.kind === 'sea') return { verb: 'Provar', name: 'Mar' };
  if (t.kind === 'animal') return { verb: 'Atacar', name: SPECIES[t.ref.type].name, bar: t.ref.hp / SPECIES[t.ref.type].hp };
  if (t.kind === 'struct') {
    const type = t.ref.type;
    if (type === 'fire') return { verb: G.inv.meat ? 'Assar' : 'Aquecer', name: 'Fogueira' };
    if (type === 'shelter') return { verb: 'Dormir', name: 'Abrigo' };
    return { verb: 'Zarpar', name: 'Jangada' };
  }
  const o = t.ref, def = OBJ[o.type];
  if (o.type === 'bush') return { verb: 'Colher', name: def.name };
  if (o.type === 'fiber') return { verb: 'Colher', name: def.name };
  if (o.type === 'palm' && o.fruit) return { verb: 'Colher', name: 'Coqueiro com cocos' };
  return { verb: o.type === 'rock' ? 'Minerar' : 'Cortar', name: def.name, bar: o.hp / def.hp };
}
const touchObj = o => { chunkAt(o.x, o.z).dirty = true; };

function act() {
  if (G.cool > 0 || G.mode !== 'play') return;
  const t = findTarget();
  if (bowAims(t)) return shoot();
  G.cool = 0.5;
  if (!t) { G.swing = 1; SFX.swing(); return; }
  if (t.kind === 'sea') { G.cool = 1; toast('Água salgada. Beba na lagoa', 'bad'); SFX.no(); return; }
  if (t.kind === 'pond') {
    G.cool = 0.85;
    G.water = clamp(G.water + 22, 0, 100);
    G.flags.drank = true;
    if (G.tools.flask && G.flask < 3) { G.flask = 3; toast('Cantil cheio', 'good'); }
    SFX.drink(); return;
  }
  if (t.kind === 'struct') return useStruct(t.ref);
  G.swing = 1;
  if (t.kind === 'animal') {
    G.cur = G.tools.spear ? 'spear' : G.tools.axe ? 'axe' : G.tools.pick ? 'pick' : 'hand';
    G.cool = G.cur === 'spear' ? 0.6 : 0.5;
    refreshHotbar();
    damageAnimal(t.ref, { hand: 1.2, axe: 3, pick: 2.5, spear: 5 }[G.cur]);
    return;
  }
  const o = t.ref;
  if (o.type === 'bush') { gain('fruit', 3); o.fruit = false; o.regrow = G.day + 1; SFX.leaf(); burst(o.x, o.y + 0.5, o.z, M.chipLeaf, 6); touchObj(o); return; }
  if (o.type === 'fiber') { gain('fiber', 3); o.gone = true; o.regrow = G.day + 1; SFX.leaf(); burst(o.x, o.y + 0.5, o.z, M.chipLeaf, 6); touchObj(o); return; }
  if (o.type === 'palm' && o.fruit) { gain('coco', 2); o.fruit = false; o.regrow = G.day + 2; SFX.leaf(); touchObj(o); return; }
  const stone = o.type === 'rock';
  const best = stone ? 'pick' : 'axe';
  G.cur = G.tools[best] ? best : 'hand';
  refreshHotbar();
  const dmg = Math.min(o.hp, G.cur === best ? 3 : 1);
  o.hp -= dmg;
  gain(stone ? 'stone' : 'wood', dmg);
  if (stone) SFX.stone(); else SFX.wood();
  const k = 0.45 / (Math.hypot(G.p.x - o.x, G.p.z - o.z) || 1);
  burst(lerp(o.x, G.p.x, k), o.y + (stone ? 0.55 : 1.3), lerp(o.z, G.p.z, k), stone ? M.chipStone : M.chipWood, 6);
  G.shake = Math.max(G.shake, 0.08); buzz(15);
  if (o.hp <= 0) {
    o.gone = true; o.regrow = G.day + 3;
    burst(o.x, o.y + (stone ? 0.5 : 3), o.z, stone ? M.chipStone : M.chipLeaf, 18, 3.5);
    touchObj(o);
  }
}
function useStruct(s) {
  G.cool = 0.8;
  if (s.type === 'fire') {
    if (G.inv.meat > 0) { G.inv.meat--; gain('cooked', 1); noise(3000, 0.5, 0.3, 0, 'highpass'); }
    else toast('Traga carne crua para assar');
  } else if (s.type === 'shelter') {
    if (!isNight() && G.t < 0.75) { toast('Só dá para dormir perto da noite'); return; }
    if (G.animals.some(a => isCat(a) && Math.hypot(a.x - G.p.x, a.z - G.p.z) < 12)) { toast('Perigo por perto. Não dá para dormir', 'bad'); return; }
    sleep();
  } else {
    const missing = Object.entries(PROVISIONS).filter(([k, v]) => G.inv[k] < v);
    if (missing.length) { toast('Para a viagem: ' + PROVISIONS.coco + ' cocos e ' + PROVISIONS.cooked + ' carnes assadas', 'bad'); SFX.no(); return; }
    victory();
  }
}
function newDay() {
  G.day++;
  for (const o of W.objs) {
    if (o.regrow && G.day >= o.regrow && Math.hypot(o.x - G.p.x, o.z - G.p.z) > 12) {
      Object.assign(o, { gone: false, hp: OBJ[o.type].hp, fruit: o.type === 'bush' || o.type === 'palm', regrow: 0 });
      touchObj(o);
    }
  }
  toast('Dia ' + G.day, 'good');
}
function sleep() {
  G.mode = 'sleep';
  $('fade').style.opacity = 1;
  setTimeout(() => {
    if (G.t > 0.5) newDay();
    G.t = 0.27;
    G.food = Math.max(5, G.food - 16);
    G.water = Math.max(5, G.water - 20);
    G.hp = clamp(G.hp + 45, 0, 100);
    G.animals = G.animals.filter(a => !isCat(a));
    G.shots = [];
    G.mode = 'play';
    $('fade').style.opacity = 0;
    save();
  }, 1100);
}
function respawn() {
  const s = G.structs.find(x => x.type === 'shelter');
  G.p.x = s ? s.x + 2 : W.spawn.x;
  G.p.z = s ? s.z + 2 : W.spawn.z;
  G.p.y = heightAt(G.p.x, G.p.z);
  G.p.vy = 0;
  for (const k of ['wood', 'stone', 'fiber', 'meat', 'fruit', 'coco', 'cooked']) G.inv[k] = Math.floor(G.inv[k] / 2);
  Object.assign(G, { hp: 70, food: Math.max(G.food, 55), water: Math.max(G.water, 55), stam: 100, t: 0.28 });
  G.animals = G.animals.filter(a => !isCat(a) && a.state !== 'angry');
}

/* ---------- atualização ---------- */
function updatePlayer(dt, input) {
  const p = G.p;
  const mag = Math.min(1, Math.hypot(input.mx, input.my));
  const wading = p.y < 0.02;
  const running = input.run && mag > 0.5 && !G.tired;
  const speed = (running ? 5.8 : 3.5) * (wading ? 0.6 : 1);
  if (mag > 0.05) {
    const fx = -Math.sin(p.yaw), fz = -Math.cos(p.yaw), rx = -fz, rz = fx;
    const l = Math.hypot(input.mx, input.my);
    const vx = (rx * input.mx - fx * input.my) / l * mag * speed * dt, vz = (rz * input.mx - fz * input.my) / l * mag * speed * dt;
    const ok = (x, z) => { const h = heightAt(x, z); return h > -1.05 && (h - p.y < 0.45 || slopeY(x, z) > 0.55 || h < p.y); };
    if (ok(p.x + vx, p.z + vz)) { p.x += vx; p.z += vz; }
    else if (ok(p.x + vx, p.z)) p.x += vx;
    else if (ok(p.x, p.z + vz)) p.z += vz;
    pushOut(p, 0.35);
    if (p.ground) {
      G.bob += Math.hypot(vx, vz) * 2.1;
      G.stepD += Math.hypot(vx, vz);
      if (G.stepD > 1.6) { G.stepD = 0; SFX.step(wading); }
    }
  }
  if (running) { G.stam -= dt * (G.flags.alphaDown ? 5.5 : 11); if (G.stam <= 0) { G.stam = 0; G.tired = true; toast('Sem fôlego'); } }
  else { G.stam = Math.min(100, G.stam + dt * (mag > 0.05 ? 11 : 20)); if (G.stam > 30) G.tired = false; }

  const ground = heightAt(p.x, p.z);
  if (input.jump && p.ground && G.stam > 6) { p.vy = 5.2; p.ground = false; G.stam -= 6; }
  input.jump = false;
  if (p.ground && ground > p.y - 0.6) p.y = ground;
  else {
    p.vy -= 15 * dt;
    p.y += p.vy * dt;
    if (p.y <= ground) { p.y = ground; p.vy = 0; p.ground = true; }
    else p.ground = false;
  }

  const effort = running ? 1.6 : 1;
  G.food = Math.max(0, G.food - dt * 0.13 * effort);
  G.water = Math.max(0, G.water - dt * 0.18 * effort * (G.rain > 0.5 ? 0.5 : 1));
  if (G.food <= 0 || G.water <= 0) G.hp = Math.max(0, G.hp - dt * (G.food <= 0 && G.water <= 0 ? 1.6 : 0.8));
  else if (G.food > 35 && G.water > 35) G.hp = Math.min(100, G.hp + dt * 0.55);
}
function update(dt, input) {
  updatePlayer(dt, input);
  const before = G.t;
  G.t = (G.t + dt / DAY_LEN) % 1;
  if (G.t < before) newDay();
  if (before <= 0.73 && G.t > 0.73) toast(hasStruct('fire') || G.torchOn ? 'Vai anoitecer' : 'Vai anoitecer. Faça uma fogueira ou tocha', 'bad');
  G.cool = Math.max(0, G.cool - dt);
  G.swing = Math.max(0, G.swing - dt * 3.2);
  G.shake = Math.max(0, G.shake - dt * 1.4);
  if (input.act) act();
  if (G.mode !== 'play') return;
  updateAnimals(dt);
  updateShots(dt);
  updateWeather(dt);
  ambience(dt, G.rain, smooth(5, 0.3, G.p.y), isNight());
  G.ambT -= dt;
  if (G.ambT < 0) { G.ambT = 3 + Math.random() * 5; if (isNight()) SFX.cricket(); else SFX.bird(); }
  G.saveT += dt;
  if (G.saveT > 15) { G.saveT = 0; save(); }
  if (G.hp <= 0) die();
}
/* ---------- arco ---------- */
function shoot() {
  if (G.arrows < 1) { G.cool = 0.6; toast('Sem flechas. Fabrique mais na mochila', 'bad'); SFX.no(); return; }
  G.arrows--; G.cool = 0.75; G.swing = 1;
  const p = G.p, ey = p.y + 1.55, v = 36;
  let dx = -Math.sin(p.yaw) * Math.cos(p.pitch), dy = Math.sin(p.pitch), dz = -Math.cos(p.yaw) * Math.cos(p.pitch);
  /* ajuda de mira: no toque, acertar um alvo pequeno é difícil */
  let best = null, bestErr = 9;
  for (const a of G.animals) {
    const tx = a.x - p.x, ty = a.y + SPECIES[a.type].h * 0.8 - ey, tz = a.z - p.z, flat = Math.hypot(tx, tz);
    if (flat > 32 || flat < 0.1) continue;
    /* folga maior na vertical: no morro é difícil mirar com o dedo */
    const side = Math.acos(clamp((-Math.sin(p.yaw) * tx - Math.cos(p.yaw) * tz) / flat, -1, 1));
    const up = Math.abs(Math.atan2(ty, flat) - p.pitch), err = side + up * 0.4;
    if (side < 0.09 + 0.7 / flat && up < 0.32 && err < bestErr) { bestErr = err; best = { tx, ty, tz, d: Math.hypot(tx, ty, tz) }; }
  }
  if (best) {
    const time = best.d / v;
    dx = best.tx / best.d; dy = (best.ty + 4.5 * time * time) / best.d; dz = best.tz / best.d;
    const l = Math.hypot(dx, dy, dz);
    dx /= l; dy /= l; dz /= l;
  }
  G.shots.push({ x: p.x + dx * 0.6, y: ey - 0.1 + dy * 0.6, z: p.z + dz * 0.6, vx: dx * v, vy: dy * v, vz: dz * v, stuck: 0 });
  noise(1800, 0.12, 0.35, 0, 'bandpass'); tone('triangle', 420, 160, 0.09, 0.18);
}
const blocksArrow = (x, y, z) => chunkAt(x, z).objs.some(o => !o.gone && OBJ[o.type].r && y < o.y + OBJ[o.type].h * o.s && Math.hypot(o.x - x, o.z - z) < OBJ[o.type].r * o.s);
function updateShots(dt) {
  for (let i = G.shots.length - 1; i >= 0; i--) {
    const s = G.shots[i];
    if (s.stuck) {
      s.stuck -= dt;
      if (Math.hypot(s.x - G.p.x, s.z - G.p.z) < 1.4 && Math.abs(s.y - G.p.y) < 2.2) { G.arrows++; G.shots.splice(i, 1); toast('Flecha recolhida', 'good'); SFX.leaf(); }
      else if (s.stuck <= 0) G.shots.splice(i, 1);
      continue;
    }
    const h = dt / 6;
    for (let k = 0; k < 6; k++) {
      s.vy -= 9 * h; s.x += s.vx * h; s.y += s.vy * h; s.z += s.vz * h;
      const hit = G.animals.find(a => Math.hypot(a.x - s.x, a.z - s.z) < (a.type === 'alpha' ? 1.1 : a.type === 'crab' ? 0.45 : 0.75) && s.y > a.y - 0.2 && s.y < a.y + SPECIES[a.type].h + 0.6);
      if (hit) { G.shots.splice(i, 1); damageAnimal(hit, 6); break; }
      const ground = heightAt(s.x, s.z);
      if (Math.abs(s.x) > HALF || Math.abs(s.z) > HALF || (s.y < 0 && ground < 0)) { G.shots.splice(i, 1); break; }
      if (s.y <= ground || blocksArrow(s.x, s.y, s.z)) { s.stuck = 45; s.y = Math.max(s.y, ground + 0.08); noise(900, 0.06, 0.3); break; }
    }
  }
}

/* ---------- tempo ---------- */
function updateWeather(dt) {
  G.rainT -= dt;
  if (G.rainT <= 0) {
    G.raining = !G.raining;
    G.rainT = G.raining ? 50 + Math.random() * 40 : 170 + Math.random() * 150;
    toast(G.raining ? 'Vem chuva' : 'A chuva está passando');
  }
  G.rain = clamp(G.rain + (G.raining ? dt : -dt) / 6, 0, 1);
  G.flash = Math.max(0, G.flash - dt);
  if (G.rain < 0.6) return;
  if (G.tools.flask && G.flask < 3 && (G.dripT += dt) > 9) { G.dripT = 0; G.flask++; toast('A chuva pôs um gole no cantil', 'good'); }
  if ((G.thunderT -= dt) < 0) { G.thunderT = 9 + Math.random() * 16; G.flash = 0.3; SFX.thunder(); }
}

function updateParticles(dt) {
  for (let i = G.parts.length - 1; i >= 0; i--) {
    const q = G.parts[i];
    q.life -= dt; q.vy -= 9 * dt; q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt; q.rot += dt * 8;
    if (q.life <= 0) G.parts.splice(i, 1);
  }
}

function currentGoal() {
  const f = G.flags, i = G.inv;
  if (f.raft) return 'Embarque com ' + Math.min(i.coco, 4) + '/4 cocos e ' + Math.min(i.cooked, 3) + '/3 carnes assadas';
  if (!f.axe) return 'Colha o capim amarelo, quebre uma rocha e uma árvore. Fabrique um machado';
  if (!f.fire) return 'Faça uma fogueira antes de anoitecer';
  if (!f.drank) return 'Beba na lagoa. É o ponto azul do mapa';
  if (!f.spear) return 'Fabrique uma lança';
  if (!f.shelter) return 'Construa um abrigo';
  return i.leather < 4 ? 'Cace javalis: ' + i.leather + '/4 de couro' : 'Jangada na praia: ' + Math.min(i.wood, 30) + '/30 madeira, ' + Math.min(i.fiber, 24) + '/24 fibra';
}
