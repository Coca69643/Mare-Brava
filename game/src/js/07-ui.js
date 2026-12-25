/* ---------- avisos ---------- */
const gains = {};
function toast(text, kind = '') {
  const box = $('toasts');
  for (const c of box.children) if (c.textContent === text) return c;
  const el = document.createElement('div');
  el.className = 'toast ' + kind;
  el.textContent = text;
  box.appendChild(el);
  while (box.children.length > 3) box.firstChild.remove();
  setTimeout(() => el.remove(), 2600);
  return el;
}
function toastGain(id, n) {
  const g = gains[id];
  if (g && g.el.isConnected && performance.now() - g.at < 1500) {
    g.n += n; g.at = performance.now();
    g.el.textContent = '+' + g.n + ' ' + ITEMS[id];
    return;
  }
  gains[id] = { n, at: performance.now(), el: toast('+' + n + ' ' + ITEMS[id], 'good') };
}
function flashHurt() {
  const h = $('hurt');
  h.style.opacity = 1;
  clearTimeout(h.t);
  h.t = setTimeout(() => { h.style.opacity = 0; }, 180);
}

/* ---------- HUD ---------- */
const hudCache = {};
function setHTML(id, html) { if (hudCache[id] !== html) { hudCache[id] = html; $(id).innerHTML = html; } }
function setBar(id, v, low) {
  const key = id + 'v', val = Math.ceil(v);
  if (hudCache[key] === val) return;
  hudCache[key] = val;
  const row = $(id);
  row.querySelector('b').style.transform = 'scaleX(' + val / 100 + ')';
  row.querySelector('span').textContent = val;
  row.classList.toggle('low', val <= low);
}
const ICONS = {
  hand: '<path d="M8 12V5a1.5 1.5 0 0 1 3 0v5V4a1.5 1.5 0 0 1 3 0v6V5a1.5 1.5 0 0 1 3 0v8c0 5-2 8-6 8-3 0-4-2-7-7-1-2 1-3 4 0z"/>',
  axe: '<path d="M4 21 15 8M12 5c3-3 8-1 8 4l-3 1c-1-2-2-3-4-3z"/>',
  pick: '<path d="M5 21 15 9M6 6c5-4 11-2 13 5"/>',
  spear: '<path d="M4 20 16 8M14 4l7-1-1 7-4-2z"/>',
  bow: '<path d="M6 3c9 2 13 9 15 15M6 3l15 15M4 20l10-10M4 20v-4M4 20h4"/>',
  torch: '<path d="m10 13 2 9 2-9zM12 2c4 4 5 6 3 9H9C7 8 9 7 12 2z"/>'
};
function refreshHotbar() {
  const owned = ['hand', 'axe', 'pick', 'spear', 'bow', 'torch'].filter(k => G.tools && G.tools[k]);
  setHTML('hotbar', owned.length < 2 ? '' : owned.map(k => {
    const on = k === 'torch' ? G.torchOn : G.cur === k;
    return '<button class="slot' + (on ? ' on' : '') + '" data-tool="' + k + '" aria-label="' + (TOOLS[k] || 'Tocha') + '"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#f7f1e1" stroke-width="2" stroke-linejoin="round" stroke-linecap="round">' + ICONS[k] + '</svg></button>';
  }).join(''));
}
function updateHUD() {
  setBar('hprow', G.hp, 30);
  setBar('foodrow', G.food, 20);
  setBar('waterrow', G.water, 20);
  setBar('stamrow', G.stam, 0);
  const h = G.t * 24, hh = h | 0, mm = ((h - hh) * 6 | 0) * 10;
  setHTML('clock', 'Dia ' + G.day + '  ' + String(hh).padStart(2, '0') + ':' + String(mm).padStart(2, '0'));
  const goal = currentGoal();
  if (hudCache.goal !== goal) { hudCache.goal = goal; $('goal').querySelector('span').textContent = goal; }
  G.target = findTarget();
  const info = targetInfo(G.target);
  setHTML('actBtn', info.verb);
  setHTML('tinfo', info.name ? info.name + (info.bar !== undefined ? '<i><b style="transform:scaleX(' + Math.max(0, info.bar).toFixed(2) + ')"></b></i>' : '') : '');
  const c = bestConsumable(), n = G.inv.fruit + G.inv.cooked + G.inv.coco + G.inv.meat + G.flask;
  const label = (c === 'flask' || c === 'coco' ? 'Beber ' : 'Comer ') + n;
  const span = $('eatBtn').querySelector('span');
  if (span.textContent !== label) span.textContent = label;
  refreshHotbar();
}

/* ---------- mapa ---------- */
let mapBase = null, mapSeed = null;
function drawMap() {
  const cv = $('map'), c = cv.getContext('2d');
  if (mapSeed !== W.seed) {
    mapSeed = W.seed;
    mapBase = document.createElement('canvas');
    mapBase.width = mapBase.height = 128;
    const mc = mapBase.getContext('2d'), img = mc.createImageData(128, 128);
    for (let j = 0; j < 128; j++) for (let i = 0; i < 128; i++) {
      const x = i * 2 - HALF, z = j * 2 - HALF, h = heightAt(x, z);
      const col = h < -1.2 ? [13, 74, 94] : h < 0 ? [38, 138, 140] : h < 1.5 ? [222, 198, 134] : h > 13 ? [138, 134, 132] : [74, 128, 54];
      const k = (j * 128 + i) * 4;
      img.data.set([col[0], col[1], col[2], 255], k);
    }
    mc.putImageData(img, 0, 0);
    mc.fillStyle = '#45bdea';
    mc.beginPath(); mc.arc((W.pond.x + HALF) / 2, (W.pond.z + HALF) / 2, 4.5, 0, TAU); mc.fill();
  }
  const S = 192, zoom = 1.35, px = (G.p.x + HALF) / 2, pz = (G.p.z + HALF) / 2, k = S / 128 * zoom;
  const X = x => S / 2 + ((x + HALF) / 2 - px) * k, Z = z => S / 2 + ((z + HALF) / 2 - pz) * k;
  c.fillStyle = '#0d4a5e';
  c.fillRect(0, 0, S, S);
  c.drawImage(mapBase, S / 2 - px * k, S / 2 - pz * k, 128 * k, 128 * k);
  const dot = (x, z, color, r) => {
    let dx = X(x) - S / 2, dz = Z(z) - S / 2;
    const d = Math.hypot(dx, dz), max = S / 2 - 10;
    if (d > max) { dx *= max / d; dz *= max / d; }
    c.fillStyle = color; c.strokeStyle = '#081c20'; c.lineWidth = 3;
    c.beginPath(); c.arc(S / 2 + dx, S / 2 + dz, r, 0, TAU); c.stroke(); c.fill();
  };
  dot(W.pond.x, W.pond.z, '#45bdea', 6);
  for (const s of G.structs) dot(s.x, s.z, s.type === 'fire' ? '#ff8c2a' : s.type === 'shelter' ? '#f3d37a' : '#ffffff', 6);
  for (const a of G.animals) if (a.type === 'jaguar' && Math.hypot(a.x - G.p.x, a.z - G.p.z) < 30) dot(a.x, a.z, '#f2604f', 5);
  c.save();
  c.translate(S / 2, S / 2);
  c.rotate(-G.p.yaw);
  c.fillStyle = '#ffb23e'; c.strokeStyle = '#1c0f00'; c.lineWidth = 2;
  c.beginPath(); c.moveTo(0, -12); c.lineTo(8, 9); c.lineTo(0, 4); c.lineTo(-8, 9); c.closePath(); c.fill(); c.stroke();
  c.restore();
}

/* ---------- mochila ---------- */
let bagTab = 'craft';
function renderBag() {
  $('tabInv').className = bagTab === 'inv' ? 'on' : '';
  $('tabCraft').className = bagTab === 'craft' ? 'on' : '';
  let html = '';
  if (bagTab === 'craft') {
    for (const r of RECIPES) {
      const done = r.id !== 'fire' && (r.build ? hasStruct(r.id) : G.tools[r.id]);
      const locked = r.id === 'arrows' && !G.tools.bow;
      const cost = Object.entries(r.cost).map(([k, v]) => '<span class="' + (G.inv[k] >= v ? 'ok' : 'no') + '">' + ITEMS[k] + ' ' + Math.min(G.inv[k], v) + '/' + v + '</span>').join('');
      html += '<div class="item"><div><strong>' + r.name + '</strong><em>' + r.desc + (r.id === 'arrows' && G.tools.bow ? '. Você tem ' + G.arrows : '') + '</em>' + (done ? '' : '<div class="cost">' + cost + '</div>') + '</div><button data-craft="' + r.id + '"' + (done || locked || !canPay(r.cost) ? ' disabled' : '') + '>' + (done ? 'Pronto' : locked ? 'Falta o arco' : r.build ? 'Construir' : 'Fabricar') + '</button></div>';
    }
  } else {
    if (G.tools.flask) html += '<div class="item"><div><strong>Cantil</strong><em>' + G.flask + ' de 3 goles</em></div><button data-flask="1"' + (G.flask ? '' : ' disabled') + '>Beber</button></div>';
    for (const [k, name] of Object.entries(ITEMS)) {
      if (!G.inv[k]) continue;
      html += '<div class="item"><div><strong>' + name + '</strong></div><span class="num">' + G.inv[k] + '</span>' + (FOODS[k] ? '<button data-eat="' + k + '">Comer</button>' : '') + '</div>';
    }
    if (!html) html = '<p>A mochila está vazia. Comece colhendo o capim amarelo perto da praia.</p>';
  }
  $('bagBody').innerHTML = html;
}

/* ---------- entrada ---------- */
const input = { mx: 0, my: 0, run: false, jump: false, act: false };
const keys = {};
let joyId = null, lookId = null, actId = null, joyX = 0, joyY = 0, lastX = 0, lastY = 0;

function look(dx, dy) {
  const k = 3.6 / Math.max(320, Math.min(innerWidth, innerHeight) * 1.15) * CFG.sens * 1.35;
  G.p.yaw -= dx * k;
  G.p.pitch = clamp(G.p.pitch - dy * k * 0.85, -1.35, 1.3);
}
function resetInput() {
  joyId = lookId = actId = null;
  input.mx = input.my = 0; input.run = input.act = input.jump = false;
  for (const k in keys) keys[k] = false;
  $('joy').hidden = true; $('joyHint').hidden = false;
}
const touch = $('touch');
touch.addEventListener('pointerdown', e => {
  e.preventDefault();
  if (G.mode !== 'play') return;
  const joySide = CFG.lefty ? e.clientX > innerWidth * 0.55 : e.clientX < innerWidth * 0.45;
  if (e.pointerType !== 'mouse' && joySide && joyId === null) {
    joyId = e.pointerId; joyX = e.clientX; joyY = e.clientY;
    const j = $('joy');
    j.hidden = false; $('joyHint').hidden = true;
    j.style.left = joyX + 'px'; j.style.top = joyY + 'px';
    j.firstChild.style.transform = '';
  } else if (lookId === null) { lookId = e.pointerId; lastX = e.clientX; lastY = e.clientY; }
  try { touch.setPointerCapture(e.pointerId); } catch (err) { /* ponteiro já solto */ }
});
touch.addEventListener('pointermove', e => {
  if (e.pointerId === joyId) {
    const R = 52;
    let dx = (e.clientX - joyX) / R, dy = (e.clientY - joyY) / R;
    const l = Math.hypot(dx, dy);
    input.run = l > 1.3;
    if (l > 1) { dx /= l; dy /= l; }
    input.mx = dx; input.my = dy;
    $('joy').classList.toggle('run', input.run);
    $('joy').firstChild.style.transform = 'translate(' + dx * R + 'px,' + dy * R + 'px)';
  } else if (e.pointerId === lookId) {
    look(e.clientX - lastX, e.clientY - lastY);
    lastX = e.clientX; lastY = e.clientY;
  }
});
function release(e) {
  if (e.pointerId === joyId) {
    joyId = null; input.mx = input.my = 0; input.run = false;
    $('joy').hidden = true; $('joyHint').hidden = false;
  }
  if (e.pointerId === lookId) lookId = null;
}
touch.addEventListener('pointerup', release);
touch.addEventListener('pointercancel', release);
touch.addEventListener('lostpointercapture', release);

/* o botão de ação também gira a câmera se o dedo arrastar */
const actBtn = $('actBtn');
let actX = 0, actY = 0;
actBtn.addEventListener('pointerdown', e => {
  e.preventDefault();
  actId = e.pointerId; actX = e.clientX; actY = e.clientY;
  input.act = true;
  act();
  try { actBtn.setPointerCapture(e.pointerId); } catch (err) { /* ponteiro já solto */ }
});
actBtn.addEventListener('pointermove', e => {
  if (e.pointerId !== actId) return;
  look(e.clientX - actX, e.clientY - actY);
  actX = e.clientX; actY = e.clientY;
});
for (const ev of ['pointerup', 'pointercancel', 'lostpointercapture']) actBtn.addEventListener(ev, e => { if (e.pointerId === actId) { actId = null; input.act = false; } });
const press = (el, fn) => {
  el.addEventListener('pointerdown', e => { e.preventDefault(); fn(e); });
  el.addEventListener('click', e => { if (e.detail === 0) fn(e); });
};
press($('jumpBtn'), () => { input.jump = true; });
press($('eatBtn'), () => { if (G.mode === 'play') quickConsume(); });
press($('bagBtn'), () => openBag());
press($('pauseBtn'), () => pauseGame());
$('hotbar').addEventListener('pointerdown', e => {
  const b = e.target.closest('[data-tool]');
  if (!b) return;
  e.preventDefault();
  const k = b.dataset.tool;
  if (k === 'torch') { G.torchOn = !G.torchOn; toast(G.torchOn ? 'Tocha acesa' : 'Tocha apagada'); }
  else G.cur = k;
  refreshHotbar();
});
addEventListener('keydown', e => {
  if (G.mode === 'bag' && (e.code === 'Escape' || e.code === 'KeyI')) return closeOverlay();
  if (G.mode === 'pause' && e.code === 'Escape') return closeOverlay();
  if (G.mode !== 'play') return;
  keys[e.code] = true;
  if (e.code === 'Space') { input.jump = true; e.preventDefault(); }
  if (e.code === 'KeyI' || e.code === 'Tab') { e.preventDefault(); openBag(); }
  if (e.code === 'KeyQ') quickConsume();
  if (e.code === 'Escape' || e.code === 'KeyP') pauseGame();
});
addEventListener('keyup', e => { keys[e.code] = false; });
function readInput() {
  const x = (keys.KeyD ? 1 : 0) - (keys.KeyA ? 1 : 0), y = (keys.KeyS ? 1 : 0) - (keys.KeyW ? 1 : 0);
  if (joyId === null) { input.mx = x; input.my = y; input.run = !!(keys.ShiftLeft || keys.ShiftRight); }
  if (actId === null) input.act = !!keys.KeyE;
  if (keys.ArrowLeft) look(-6, 0);
  if (keys.ArrowRight) look(6, 0);
  if (keys.ArrowUp) look(0, -5);
  if (keys.ArrowDown) look(0, 5);
}
document.addEventListener('contextmenu', e => e.preventDefault());

/* ---------- telas ---------- */
/* o toque que abre uma tela não pode apertar um botão dela sem querer */
let shownAt = 0;
function show(id) { shownAt = performance.now(); for (const s of ['menu', 'bag', 'pause', 'end']) $(s).hidden = s !== id; }
for (const s of ['bag', 'pause', 'end']) $(s).addEventListener('click', e => {
  if (performance.now() - shownAt < 350) { e.preventDefault(); e.stopPropagation(); }
}, true);
function openBag() {
  if (G.mode !== 'play') return;
  G.mode = 'bag'; resetInput(); renderBag(); show('bag'); $('bag').scrollTop = 0;
}
function pauseGame() {
  if (G.mode !== 'play') return;
  G.mode = 'pause'; resetInput(); save(); show('pause');
}
function closeOverlay() { G.mode = 'play'; show(null); }

function enterPlay() {
  initAudio();
  G.mode = 'play';
  resetInput();
  for (const k in hudCache) delete hudCache[k];
  show(null);
  $('hud').hidden = false;
  $('toasts').textContent = '';
  refreshHotbar();
  wakeLock();
}
let lock = null;
function wakeLock() {
  if (navigator.wakeLock && !lock) navigator.wakeLock.request('screen').then(l => { lock = l; l.addEventListener('release', () => { lock = null; }); }).catch(() => {});
}
function goMenu() {
  G.mode = 'menu';
  $('hud').hidden = true;
  show('menu');
  const d = readSave();
  $('contBtn').hidden = !d;
  if (d) $('contBtn').textContent = 'Continuar do dia ' + d.day;
  $('newBtn').textContent = d ? 'Nova ilha' : 'Começar';
  $('newBtn').className = d ? 'btn' : 'btn main';
  newArm = false;
}
let endKind = '';
function die() {
  G.mode = 'end'; endKind = 'dead'; resetInput();
  const why = G.water <= 0 ? 'A sede venceu.' : G.food <= 0 ? 'A fome venceu.' : 'Os ferimentos foram demais.';
  $('endTitle').textContent = 'Você não resistiu';
  $('endText').textContent = why + ' Você durou até o dia ' + G.day + '. Ao voltar, as ferramentas e construções continuam, e metade dos recursos se perde.';
  $('endMain').textContent = 'Acordar de novo';
  show('end');
}
function victory() {
  G.mode = 'end'; endKind = 'won'; resetInput();
  G.flags.won = true;
  clearSave();
  SFX.win();
  $('endTitle').textContent = 'Terra à vista';
  $('endText').textContent = 'Você escapou da ilha no dia ' + G.day + '.';
  $('endMain').textContent = 'Jogar em outra ilha';
  show('end');
}

const randomSeed = () => (Math.random() * 1e9) | 0;
let newArm = false;
$('contBtn').addEventListener('click', () => { const d = readSave(); if (d) { loadGame(d); enterPlay(); } });
$('newBtn').addEventListener('click', () => {
  if (readSave() && !newArm) { newArm = true; $('newBtn').textContent = 'Toque de novo para apagar o jogo salvo'; return; }
  clearSave();
  newGame(randomSeed());
  enterPlay();
  save();
  toast('Você acordou na praia', 'good');
});
$('resumeBtn').addEventListener('click', closeOverlay);
$('quitBtn').addEventListener('click', () => { save(); goMenu(); });
$('fsBtn').addEventListener('click', () => {
  const el = document.documentElement, fail = () => toast('Tela cheia indisponível neste navegador');
  if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
  else if (el.requestFullscreen) el.requestFullscreen().then(closeOverlay).catch(() => { closeOverlay(); fail(); });
  else { closeOverlay(); fail(); }
});
$('closeBag').addEventListener('click', closeOverlay);
$('tabInv').addEventListener('click', () => { bagTab = 'inv'; renderBag(); });
$('tabCraft').addEventListener('click', () => { bagTab = 'craft'; renderBag(); });
$('bagBody').addEventListener('click', e => {
  const b = e.target.closest('button');
  if (!b) return;
  if (b.dataset.craft) {
    const rec = RECIPES.find(r => r.id === b.dataset.craft);
    if (rec.build) { closeOverlay(); craft(rec.id); }
    else { craft(rec.id); renderBag(); }
  } else if (b.dataset.eat) { consume(b.dataset.eat); renderBag(); }
  else if (b.dataset.flask) { drinkFlask(); renderBag(); }
});
$('endMain').addEventListener('click', () => {
  if (endKind === 'dead') { respawn(); enterPlay(); save(); }
  else { newGame(randomSeed()); enterPlay(); save(); }
});
$('endAlt').addEventListener('click', () => {
  if (endKind === 'dead') { respawn(); G.mode = 'play'; save(); }
  goMenu();
});

const QUALITY_NAMES = { auto: 'Automático', low: 'Leve', med: 'Médio', high: 'Alto', ultra: 'Ultra' };
for (const sel of document.querySelectorAll('.qsel')) {
  sel.innerHTML = Object.entries(QUALITY_NAMES).map(([k, v]) => '<option value="' + k + '">' + v + '</option>').join('');
  sel.value = CFG.q;
  sel.addEventListener('change', () => {
    CFG.q = sel.value; saveCfg();
    for (const o of document.querySelectorAll('.qsel')) o.value = CFG.q;
    applyQuality();
  });
}
$('sens').value = CFG.sens;
$('sens').addEventListener('input', e => { CFG.sens = +e.target.value; saveCfg(); });
$('sound').checked = CFG.sound;
$('sound').addEventListener('change', e => { CFG.sound = e.target.checked; if (master) master.gain.value = CFG.sound ? 0.6 : 0; saveCfg(); });
$('eco').checked = CFG.eco;
$('eco').addEventListener('change', e => { CFG.eco = e.target.checked; saveCfg(); });
$('showfps').checked = CFG.fps;
$('showfps').addEventListener('change', e => { CFG.fps = e.target.checked; $('fps').hidden = !CFG.fps; saveCfg(); });
$('fps').hidden = !CFG.fps;

const applyControls = () => {
  document.documentElement.style.setProperty('--k', CFG.size);
  document.body.classList.toggle('lefty', CFG.lefty);
};
$('size').value = CFG.size;
$('size').addEventListener('change', e => { CFG.size = e.target.value; saveCfg(); applyControls(); });
$('lefty').checked = CFG.lefty;
$('lefty').addEventListener('change', e => { CFG.lefty = e.target.checked; saveCfg(); applyControls(); });
$('music').checked = CFG.music;
$('music').addEventListener('change', e => { CFG.music = e.target.checked; saveCfg(); });
applyControls();

/* ganchos usados pelo app Android */
const inApp = /MareBravaApp/.test(navigator.userAgent);
if (inApp) $('fsBtn').hidden = true;
window.mareBack = () => {
  if (G.mode === 'play') { pauseGame(); return true; }
  if (G.mode === 'bag' || G.mode === 'pause') { closeOverlay(); return true; }
  return false;
};
window.marePause = () => { pauseGame(); save(); if (AC) AC.suspend().catch(() => {}); };

document.addEventListener('visibilitychange', () => {
  if (document.hidden) { pauseGame(); save(); if (AC) AC.suspend().catch(() => {}); }
  else if (AC) AC.resume().catch(() => {});
});
addEventListener('blur', resetInput);
addEventListener('pagehide', save);
