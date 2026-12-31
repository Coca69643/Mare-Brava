"""Gera todas as texturas e sons do jogo. Uso: python3 game/tools/gen_assets.py"""
import os, wave
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
TEX, SND = os.path.join(ROOT, "tex"), os.path.join(ROOT, "snd")
rng = np.random.default_rng(1027)

def vnoise(n, fx, fy=None):
    """Ruído de valor periódico (repete sem emenda)."""
    fy = fy or fx
    g = rng.random((fy, fx))
    y = np.arange(n) * fy / n; x = np.arange(n) * fx / n
    yi, xi = y.astype(int), x.astype(int)
    ty, tx = y - yi, x - xi
    ty, tx = ty * ty * (3 - 2 * ty), tx * tx * (3 - 2 * tx)
    a = g[yi % fy][:, xi % fx]; b = g[yi % fy][:, (xi + 1) % fx]
    c = g[(yi + 1) % fy][:, xi % fx]; d = g[(yi + 1) % fy][:, (xi + 1) % fx]
    return (a * (1 - tx) + b * tx) * (1 - ty[:, None]) + (c * (1 - tx) + d * tx) * ty[:, None]

def fbm(n, f=4, octs=5, gain=0.55):
    out, amp, tot = 0, 1.0, 0
    for i in range(octs):
        out = out + vnoise(n, f << i) * amp; tot += amp; amp *= gain
    return out / tot

def voronoi(n, cells):
    pts = (np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1) + rng.uniform(.12, .88, (cells, cells, 2))) / cells
    pts = pts.reshape(-1, 2)
    u = (np.arange(n) + .5) / n
    wx = (fbm(n, 8, 3) - .5) * .05; wy = (fbm(n, 8, 3) - .5) * .05
    X, Y = u[None, :] + wx, u[:, None] + wy
    d1 = np.full((n, n), 9.0); d2 = d1.copy(); ident = np.zeros((n, n), int)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(X - px); dx = np.minimum(dx, 1 - dx)
        dy = np.abs(Y - py); dy = np.minimum(dy, 1 - dy)
        d = np.hypot(dx, dy)
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d)); ident = np.where(closer, i, ident); d1 = np.minimum(d1, d)
    return d1, d2, ident

def mix(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t

def save(name, rgb):
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(os.path.join(TEX, name + ".png"), optimize=True)

def normal(name, h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    v = np.stack([-dx, dy, np.ones_like(h)], -1)
    v /= np.linalg.norm(v, axis=-1, keepdims=True)
    save(name + "_n", (v * .5 + .5) * 255)

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def textures():
    n = 512
    # parede: tijolo antigo com cal descascando
    rows, cols = 16, 6
    u = np.arange(n) / n
    warp = (fbm(n, 16, 3) - .5) * .012
    Y = u[:, None] + warp; X = u[None, :] + warp
    r = np.floor(Y * rows).astype(int) % rows
    Xo = X * cols + (r % 2) * .5
    c = np.floor(Xo).astype(int) % cols
    fy = (Y * rows) % 1; fx = Xo % 1
    edge = np.minimum(np.minimum(fx, 1 - fx) * (512 / cols), np.minimum(fy, 1 - fy) * (512 / rows))
    brick = smooth(1.2, 4.5, edge + (fbm(n, 32, 3) - .5) * 4)
    tone = rng.random((rows, cols))[r, c]
    col = mix([92, 44, 32], [150, 82, 55], tone) * (.75 + .5 * fbm(n, 24, 4))[..., None]
    mortar = mix([96, 90, 80], [130, 122, 108], fbm(n, 64, 3))
    col = mix(mortar, col, brick)
    paint = smooth(.47, .53, fbm(n, 3, 6, .6))
    white = mix([158, 152, 136], [205, 198, 180], fbm(n, 12, 4)) * (.9 + .12 * brick)[..., None]
    col = mix(col, white, paint * .96)
    grime = smooth(.45, .8, fbm(n, 5, 5)) * .5
    col = mix(col, [38, 42, 32], grime)
    save("wall", col)
    normal("wall", brick * 1.0 + paint * .18 + fbm(n, 64, 3) * .35, 2.2)
    # piso: lajes de pedra irregulares
    d1, d2, ident = voronoi(n, 4)
    gap = smooth(.004, .022, d2 - d1)
    tone = rng.random(16)[ident]
    stone = mix([62, 66, 66], [112, 108, 98], tone) * (.6 + .8 * fbm(n, 10, 6, .62))[..., None]
    moss = smooth(.52, .72, fbm(n, 6, 5)) * (1 - gap * .75)
    stone = mix([28, 28, 24], stone, gap)
    stone = mix(stone, [46, 66, 36], moss * .8)
    save("floor", stone)
    normal("floor", gap * 1.0 + fbm(n, 12, 5) * .9, 2.6)
    # madeira: tábuas velhas
    planks = 5
    x = u[None, :] * planks
    pi = np.floor(x).astype(int) % planks * np.ones((n, 1), int)
    fx = x % 1
    grain = vnoise(n, 96, 4) * .55 + vnoise(n, 192, 8) * .25 + fbm(n, 4, 4) * .2
    shift = (rng.random(planks) * n).astype(int)
    grain = np.stack([np.roll(grain[:, i], shift[pi[0, i]]) for i in range(n)], 1)
    seam = smooth(.0, .035, np.minimum(fx, 1 - fx))
    seam = seam * np.ones((n, 1))
    wood = mix([52, 34, 20], [134, 98, 62], smooth(.25, .75, grain)) * (.8 + .4 * rng.random(planks)[pi])[..., None]
    wood = mix(wood, [88, 84, 74], smooth(.55, .8, fbm(n, 5, 5)) * .6)
    wood = mix([14, 9, 5], wood, seam)
    save("wood", wood)
    normal("wood", seam + grain * .45, 2.0)
    # ferro enferrujado
    rust = smooth(.46, .62, fbm(n, 5, 6, .62))
    iron = mix([44, 47, 50], [78, 80, 80], fbm(n, 24, 4))
    iron = mix(iron, mix([92, 40, 16], [164, 88, 34], fbm(n, 32, 4)), rust)
    save("iron", iron)
    normal("iron", fbm(n, 16, 5) * .6 + rust * fbm(n, 64, 3), 2.0)
    # carapaça
    d1, d2, ident = voronoi(n, 14)
    bump = smooth(.042, .008, d1) * (rng.random(196)[ident] > .35)
    base = mix([96, 26, 14], [176, 70, 30], smooth(.3, .7, fbm(n, 5, 5)))
    base = mix(base, [40, 16, 10], smooth(.55, .75, fbm(n, 9, 4)) * .8)
    base = mix(base, [214, 150, 96], bump * .65)
    base = base * (.85 + .3 * fbm(n, 64, 3))[..., None]
    save("shell", base)
    normal("shell", bump * .9 + fbm(n, 12, 5) * .8, 3.0)
    # lona do escafandro
    m = 256
    a = np.arange(m)
    weave = (np.sin(a * np.pi / 2)[None, :] * np.sin(a * np.pi / 2)[:, None]) * .5 + .5
    cloth = mix([92, 86, 60], [140, 128, 92], fbm(m, 6, 5)) * (.82 + .3 * weave)[..., None]
    cloth = mix(cloth, [40, 44, 30], smooth(.5, .75, fbm(m, 4, 5)) * .7)
    save("canvas", cloth)
    normal("canvas", weave * .35 + fbm(m, 6, 4) * 1.6, 2.4)
    brass = mix([150, 108, 46], [214, 172, 88], fbm(m, 8, 5))
    brass = mix(brass, [58, 92, 72], smooth(.56, .74, fbm(m, 5, 6, .62)) * .85)
    save("brass", brass)
    normal("brass", fbm(m, 10, 5), 1.4)
    # ondas da água
    m = 256
    yy, xx = np.mgrid[0:m, 0:m] / m
    h = 0
    for kx, ky, amp in [(2, 1, 1.0), (-1, 3, .7), (4, -2, .4), (5, 5, .25), (-7, 3, .18)]:
        h = h + amp * np.sin(2 * np.pi * (kx * xx + ky * yy) + rng.random() * 6.28)
    h = h + fbm(m, 8, 4) * 1.6
    normal("water", h, 1.6)
    # papel das páginas do diário
    W, H = 384, 512
    base = fbm(512, 4, 7, .65)[:H, :W]
    paper = mix([172, 146, 102], [222, 202, 160], smooth(.25, .75, base))
    yy, xx = np.mgrid[0:H, 0:W]
    e = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy)) + (fbm(512, 24, 4)[:H, :W] - .5) * 22
    paper = mix([86, 58, 32], paper, smooth(0, 42, e))
    rgba = np.dstack([np.clip(paper, 0, 255), smooth(1, 6, e) * 255]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(os.path.join(TEX, "paper.png"), optimize=True)

R = 22050
def band(n, lo, hi, slope=0.0):
    f = np.fft.rfftfreq(n, 1 / R)
    s = np.fft.rfft(rng.standard_normal(n))
    m = smooth(lo * .6, lo, f) * (1 - smooth(hi, hi * 1.5, f))
    if slope: m = m * (np.maximum(f, 20) / 200.0) ** -slope
    out = np.fft.irfft(s * m, n)
    return out / (np.abs(out).max() + 1e-9)

def t(d): return np.arange(int(R * d)) / R
def env(x, a, d): return np.minimum(1, t(len(x) / R)[:len(x)] / max(a, 1e-4)) * np.exp(-t(len(x) / R)[:len(x)] / d)
def tone(f, d):
    f = np.broadcast_to(f, t(d).shape)
    return np.sin(2 * np.pi * np.cumsum(f) / R)

def wav(name, x, peak=.8):
    x = x / (np.abs(x).max() + 1e-9) * peak
    fade = min(200, len(x) // 8)
    if not name.startswith("loop"):
        x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(os.path.join(SND, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
        w.writeframes((x * 32767).astype("<i2").tobytes())

def sounds():
    d = 10.0; n = int(R * d); tt = t(d)
    lf = lambda k, p: .5 + .5 * np.sin(2 * np.pi * k * tt / d + p)
    storm = band(n, 90, 420, .6) * (.35 + .65 * lf(2, 0)) + band(n, 300, 900) * .3 * lf(3, 2) ** 2 + band(n, 2500, 8000) * .12 + band(n, 30, 120) * .7 * lf(4, 1) ** 3
    wav("loop_storm", storm, .6)
    d = 12.0; tt = t(d)
    drone = sum(np.sin(2 * np.pi * f * tt) * a * (.6 + .4 * np.sin(2 * np.pi * k * tt / d)) for f, a, k in [(55, 1, 1), (82.5, .5, 2), (110.0, .35, 3), (130.75, .2, 1), (65.5, .4, 2)])
    drum = np.zeros_like(tt)
    for i in range(12):
        s = int(i * R); hit = tone(np.linspace(90, 45, int(R * .35)), .35) * env(np.zeros(int(R * .35)), .004, .09)
        drum[s:s + len(hit)] += hit * (1.0 if i % 4 == 0 else .55)
    wav("loop_fight", drone * .5 + drum * 1.3, .55)
    L = lambda d: int(R * d)
    x = band(L(.34), 250, 2200) * np.sin(np.pi * t(.34) / .34) ** 2; wav("swing", x, .55)
    x = band(L(.5), 150, 1500) * np.sin(np.pi * t(.5) / .5) ** 3 + tone(np.linspace(200, 90, L(.5)), .5) * .25 * env(np.zeros(L(.5)), .1, .2); wav("heavy", x, .7)
    x = tone(np.linspace(160, 50, L(.28)), .28) * env(np.zeros(L(.28)), .002, .08) + band(L(.28), 600, 3500) * env(np.zeros(L(.28)), .001, .03) * .8; wav("hit", x, .9)
    x = np.zeros(L(.5))
    for i in range(9):
        s = int(rng.uniform(0, .4) * R); c = band(L(.03), 1200, 5000) * env(np.zeros(L(.03)), .001, .006); x[s:s + len(c)] += c * rng.uniform(.4, 1)
    wav("crab", x, .6)
    x = band(L(.7), 2200, 7000) * env(np.zeros(L(.7)), .15, .22); wav("eel", x, .45)
    x = np.zeros(L(1.3))
    for i in range(16):
        s = int(rng.uniform(.05, 1.0) * R); f = rng.uniform(140, 420); b = tone(np.linspace(f, f * 1.8, L(.09)), .09) * env(np.zeros(L(.09)), .01, .03); x[s:s + len(b)] += b * rng.uniform(.3, 1)
    wav("diver", x + band(L(1.3), 200, 700) * env(x, .2, .5) * .5, .6)
    tt = t(1.6); x = (np.sign(np.sin(2 * np.pi * np.cumsum(70 + 18 * np.sin(2 * np.pi * 3.2 * tt)) / R)) * .4 + band(len(tt), 80, 500)) * np.sin(np.pi * tt / 1.6) ** .7
    f = np.fft.rfft(x); f[np.fft.rfftfreq(len(x), 1 / R) > 900] *= .12; wav("boss", np.fft.irfft(f, len(x)), .95)
    x = band(L(.8), 300, 5000, .4) * env(np.zeros(L(.8)), .01, .18); wav("splash", x, .65)
    x = tone(np.linspace(240, 110, L(.3)), .3) * env(np.zeros(L(.3)), .005, .1) + band(L(.3), 100, 800) * env(np.zeros(L(.3)), .002, .08); wav("hurt", x, .85)
    x = band(L(.25), 800, 4000) * np.sin(np.pi * t(.25) / .25) ** 2; wav("dodge", x, .4)
    x = tone(np.linspace(330, 90, L(.6)), .6) * env(np.zeros(L(.6)), .002, .09) + band(L(.6), 1500, 6000) * np.sin(np.pi * t(.6) / .6) ** 2 * .6; wav("harpoon", x, .8)
    x = (tone(1320, .45) + tone(1980, .45) * .5) * env(np.zeros(L(.45)), .002, .1); wav("shell", x, .4)
    tt = t(1.4); x = np.sign(np.sin(2 * np.pi * np.cumsum(38 + 22 * fbm(1024, 8, 3)[0][(tt * 700).astype(int) % 1024]) / R)) * np.sin(np.pi * tt / 1.4) ** 2
    f = np.fft.rfft(x); f[np.fft.rfftfreq(len(x), 1 / R) > 1400] *= .1; wav("door", np.fft.irfft(f, len(x)) + band(len(tt), 60, 200) * .2, .7)
    x = tone(720, .06) * env(np.zeros(L(.06)), .001, .012); wav("click", x, .4)
    x = band(L(3.5), 25, 260, .8) * env(np.zeros(L(3.5)), .03, 1.0) * (.6 + .4 * np.sin(2 * np.pi * 5 * t(3.5)) ** 2) + band(L(3.5), 500, 3000) * env(np.zeros(L(3.5)), .005, .12) * .6; wav("thunder", x, .9)

def textures_torre():
    """Materiais da torre contínua (acrescentados no fim para não mudar os anteriores)."""
    n = 512
    u = np.arange(n) / n
    # cantaria: blocos grandes de pedra, úmidos, com limo e sal
    rows, cols = 9, 5
    warp = (fbm(n, 12, 4) - .5) * .018
    Y = u[:, None] + warp; X = u[None, :] + warp
    r = np.floor(Y * rows).astype(int) % rows
    off = rng.random(rows)
    Xo = X * cols + off[r]
    c = np.floor(Xo).astype(int) % cols
    fy = (Y * rows) % 1; fx = Xo % 1
    edge = np.minimum(np.minimum(fx, 1 - fx) * (n / cols), np.minimum(fy, 1 - fy) * (n / rows))
    face = smooth(1.5, 7.0, edge + (fbm(n, 24, 4) - .5) * 9)
    tone = rng.random((rows, cols))[r, c]
    col = mix([74, 72, 68], [132, 124, 108], tone) * (.55 + .9 * fbm(n, 18, 6, .66))[..., None]
    col = mix([34, 32, 28], col, face)
    col = mix(col, [30, 34, 30], smooth(.5, .72, fbm(n, 4, 6)) * .7)                 # manchas de umidade
    col = mix(col, [54, 70, 34], smooth(.56, .76, fbm(n, 7, 5)) * (1 - face * .6))   # limo
    col = mix(col, [178, 174, 160], smooth(.62, .8, fbm(n, 9, 6, .7)) * .45 * face)  # sal
    save("stone", col)
    normal("stone", face * 1.3 + fbm(n, 20, 6, .65) * .9, 2.4)
    # assoalho: tábuas grossas com pregos
    planks = 6
    pi = np.floor(u * planks).astype(int) % planks
    fx = (u * planks) % 1
    grain = vnoise(n, 128, 6) * .5 + vnoise(n, 256, 12) * .2 + fbm(n, 5, 4) * .3
    wood = mix([44, 30, 19], [112, 84, 56], smooth(.25, .75, grain)) * (.7 + .5 * rng.random(planks)[pi])[None, :, None]
    seam = smooth(0, .03, np.minimum(fx, 1 - fx))[None, :] * np.ones((n, 1))
    cut = rng.random(planks)
    butt = np.stack([smooth(0, .006, np.abs(((u - cut[k]) % 1.0))) for k in range(planks)], 0)[pi].T
    seam = seam * butt
    wood = mix(wood, [96, 96, 88], smooth(.56, .8, fbm(n, 6, 5)) * .45)
    wood = mix([10, 7, 4], wood, seam)
    yy, xx = np.mgrid[0:n, 0:n] / n
    nails = np.zeros((n, n))
    for k in range(planks):
        for dy in (-.025, .025):
            for dx in (.25, .75):
                nails = np.maximum(nails, smooth(.009, .005, np.hypot(xx - (k + dx) / planks, ((yy - cut[k] - dy + .5) % 1) - .5)))
    wood = mix(wood, [70, 44, 28], nails)
    save("plank", wood)
    normal("plank", seam + grain * .35 + nails * .6, 2.2)
    # ferro pintado, descascando em ferrugem
    chips = smooth(.5, .56, fbm(n, 7, 6, .65))
    paint = mix([34, 52, 48], [58, 80, 70], fbm(n, 12, 5))
    rustc = mix([80, 34, 14], [158, 82, 30], fbm(n, 40, 4))
    col = mix(paint, rustc, chips)
    col = mix(col, [120, 60, 24], smooth(.6, .8, vnoise(n, 60, 3)) * .5)   # escorridos
    save("rust", col)
    normal("rust", (1 - chips) * .5 + fbm(n, 64, 3) * chips * .6, 2.0)
    # grade de ferro (com transparência)
    m = 256
    yy, xx = np.mgrid[0:m, 0:m] / m
    k = 6
    bar = np.maximum(smooth(.16, .12, np.abs((xx * k) % 1 - .5) * -1 + .5), smooth(.16, .12, np.abs((yy * k) % 1 - .5) * -1 + .5))
    col = mix([50, 46, 42], [120, 66, 34], smooth(.45, .65, fbm(m, 6, 5)))
    rgba = np.dstack([np.clip(col, 0, 255), bar * 255]).astype(np.uint8)
    Image.fromarray(rgba, "RGBA").save(os.path.join(TEX, "grate.png"), optimize=True)
    # rocha do mar
    d1, d2, ident = voronoi(n, 6)
    ridge = smooth(.0, .05, d2 - d1)
    col = mix([30, 34, 36], [86, 84, 76], fbm(n, 8, 6, .65)) * (.7 + .5 * rng.random(36)[ident])[..., None]
    col = mix([14, 16, 18], col, ridge * .7 + .3)
    save("rock", col)
    normal("rock", ridge + fbm(n, 16, 6) * 1.2, 2.5)

def sons_torre():
    L = lambda d: int(R * d)
    Z = lambda d: np.zeros(L(d))
    x = tone(np.linspace(140, 55, L(.22)), .22) * env(Z(.22), .002, .07) + band(L(.22), 200, 1500) * env(Z(.22), .001, .04); wav("kick", x, .95)
    x = sum(tone(f, 2.6) * env(Z(2.6), .002, d) * a for f, a, d in [(392, 1, .9), (523.3, .5, .7), (932, .35, .35), (1244, .2, .2), (196, .6, 1.2)]); wav("bell", x, .75)
    x = band(L(.09), 120, 900) * env(Z(.09), .002, .025) + tone(95, .09) * env(Z(.09), .002, .02) * .5; wav("step", x, .5)
    x = np.zeros(L(.9))
    for i in range(14):
        s = L(i * .06); c = (band(L(.03), 700, 4000) + tone(420 + 30 * (i % 3), .03)) * env(Z(.03), .001, .008); x[s:s + len(c)] += c
    wav("ratchet", x, .6)
    x = band(L(1.1), 60, 500) * env(Z(1.1), .02, .4) + tone(np.linspace(130, 70, L(1.1)), 1.1) * env(Z(1.1), .05, .5); wav("pump", x, .7)
    x = band(L(.5), 500, 5000) * env(Z(.5), .001, .09) + band(L(.5), 80, 400) * env(Z(.5), .001, .15); wav("crack", x, .9)
    tt = t(2.2); x = np.sign(np.sin(2 * np.pi * np.cumsum(52 + 9 * np.sin(2 * np.pi * 1.7 * tt)) / R)) * np.sin(np.pi * tt / 2.2) ** 2
    f = np.fft.rfft(x); f[np.fft.rfftfreq(len(x), 1 / R) > 700] *= .08; wav("groan", np.fft.irfft(f, len(x)) + band(len(tt), 100, 600) * np.sin(np.pi * tt / 2.2) ** 2 * .5, .7)
    tt = t(3.0); x = tone(110, 3.0) * .6 + tone(164.8, 3.0) * .4 + tone(220, 3.0) * .25
    wav("horn", x * np.minimum(1, tt / .25) * np.minimum(1, (3.0 - tt) / .6), .7)

if __name__ == "__main__":
    os.makedirs(TEX, exist_ok=True); os.makedirs(SND, exist_ok=True)
    textures(); sounds(); textures_torre(); sons_torre()
    print("ok")

def icons():
    from PIL import ImageDraw
    S = 432
    bg = Image.new("RGB", (S, S)); d = ImageDraw.Draw(bg)
    for y in range(S):
        k = y / S; d.line([(0, y), (S, y)], fill=(int(8 + 14 * k), int(18 + 36 * k), int(34 + 48 * k)))
    fg = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(fg)
    d.polygon([(222, 150), (400, 96), (400, 188)], fill=(255, 214, 130, 120))
    d.polygon([(186, 170), (246, 170), (264, 316), (168, 316)], fill=(226, 220, 204, 255))
    for a, b in [(196, 222), (254, 284)]:
        d.polygon([(186 - (a - 170) * .125, a), (246 + (a - 170) * .125, a), (246 + (b - 170) * .125, b), (186 - (b - 170) * .125, b)], fill=(160, 52, 40, 255))
    d.rectangle([180, 160, 252, 172], fill=(30, 30, 32, 255))
    d.rectangle([196, 128, 236, 160], fill=(255, 208, 110, 255))
    d.polygon([(188, 128), (244, 128), (216, 102)], fill=(30, 30, 32, 255))
    for y, c in [(306, (30, 70, 84, 255)), (330, (18, 48, 62, 255))]:
        pts = [(x, y + 10 * np.sin(x / 22 + y)) for x in range(60, 380, 8)]
        d.polygon(pts + [(372, 372), (60, 372)], fill=c)
    bg.save(os.path.join(ROOT, "icon_bg.png")); fg.save(os.path.join(ROOT, "icon_fg.png"))
    full = bg.convert("RGBA"); full.alpha_composite(fg)
    full.crop((48, 48, 384, 384)).resize((192, 192), Image.LANCZOS).save(os.path.join(ROOT, "icon.png"))

def import_hints():
    """Texturas 3D: compressão de GPU e mipmaps."""
    for f in os.listdir(TEX):
        if not f.endswith(".png"): continue
        normal_map = 1 if f.endswith("_n.png") else 0
        mode = 0 if f == "paper.png" else 2
        with open(os.path.join(TEX, f + ".import"), "w") as o:
            o.write(f'[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\ncompress/mode={mode}\ncompress/normal_map={normal_map}\nmipmaps/generate={"true" if mode == 2 else "false"}\ndetect_3d/compress_to=0\n')

if __name__ == "__main__":
    icons(); import_hints()
