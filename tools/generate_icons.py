#!/usr/bin/env python3
"""
SINAL ETERNO — gerador de ícones raster (legado, API 24..25).

O ícone adaptativo (Android 8+) é 100% XML vetorial em
    android/src/main/res/mipmap-anydpi-v26/
    android/src/main/res/drawable/ic_launcher_background.xml
    android/src/main/res/drawable/ic_launcher_foreground.xml
    android/src/main/res/drawable/ic_launcher_monochrome.xml

Este script reproduz A MESMA GEOMETRIA em PNG para os mipmaps legados
(mipmap-mdpi .. mipmap-xxxhdpi), para que o símbolo não mude de forma
entre um aparelho antigo e um novo.

Regras de composição (importantes para o ícone não parecer "pequeno"):
  · o ícone legado mostra a arte ocupando todo o quadrado, sem margem extra:
    é o launcher quem desenha o PNG como está;
  · a prévia de documentação simula um launcher moderno, que recorta a
    viewport de 108dp em um círculo de 72dp — por isso a prévia é composta
    com escala 1.5x e máscara, exatamente como o Android faria.

Uso:
    python3 tools/generate_icons.py        (requer Pillow; sem internet)
"""

from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

# --- Geometria canônica: viewport 108x108 do vetor (x, y) ---
VIEWPORT = 108.0

BREU = (5, 5, 6, 255)
AMBER = (201, 154, 75, 255)
AMBER_DIM = (201, 154, 75, 179)
BONE = (232, 223, 201, 255)
COLD_LINE = (60, 96, 104, 128)
COLD_EDGE = (62, 96, 104, 179)
HALO = (20, 34, 46, 255)

# Bloco isométrico — MESMOS vértices de ic_launcher_foreground.xml
BLOCK_TOP = [(43, 46.5), (54, 41), (65, 46.5), (54, 52)]
BLOCK_LEFT = [(43, 46.5), (54, 52), (54, 64), (43, 58.5)]
BLOCK_RIGHT = [(54, 52), (65, 46.5), (65, 58.5), (54, 64)]
SLIT = [(53.1, 52.2), (54.9, 52.2), (54.9, 63.9), (53.1, 63.9)]
SLIT_GLOW = [(53.1, 52.2), (54.9, 52.2), (54.9, 55.4), (53.1, 55.4)]


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def _background(canvas_px: int) -> Image.Image:
    """Breu + halo frio do tubo + vinheta. Desenhado em coords de canvas."""
    img = Image.new("RGBA", (canvas_px, canvas_px), BREU)
    px = img.load()
    cx, cy = canvas_px * 0.52, canvas_px * 0.46
    max_r = canvas_px * 0.62
    for y in range(canvas_px):
        for x in range(canvas_px):
            d = min(1.0, math.hypot(x - cx, y - cy) / max_r)
            if d < 0.55:
                col = lerp(HALO, (10, 16, 22, 255), d / 0.55)
            else:
                col = lerp((10, 16, 22, 255), BREU, (d - 0.55) / 0.45)
            vx = (x - canvas_px / 2) / (canvas_px / 2)
            vy = (y - canvas_px / 2) / (canvas_px / 2)
            vig = min(1.0, (vx * vx + vy * vy) ** 0.85)
            px[x, y] = lerp(col, BREU, vig * 0.5)
    return img


def render_symbol(canvas_px: int, scale: float, round_mask: bool) -> Image.Image:
    """
    Desenha o símbolo em um canvas quadrado.

    :param canvas_px: lado em pixels
    :param scale: quantas vezes a viewport 108 cabe no canvas
                  (1.0 = arte de borda a borda; 1.5 = arte recortada como
                   um launcher adaptativo de 72dp em 108dp faria)
    :param round_mask: aplicar máscara circular (ícone redondo / prévia)
    """
    ss = 4  # supersampling
    w = canvas_px * ss
    img = _background(w)
    d = ImageDraw.Draw(img)

    def S(v: float) -> float:
        # viewport 108 -> canvas, centralizado, multiplicado pela escala
        return (v - VIEWPORT / 2) * (w / VIEWPORT) * scale + w / 2

    cx = cy = w / 2
    unit = (w / VIEWPORT) * scale          # 1 unidade do vetor em pixels
    r_ring = 21.5 * unit                   # raio do aro

    # --- Halo quente atrás do aro ---
    glow = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse(
        [cx - r_ring * 1.18, cy - r_ring * 1.18, cx + r_ring * 1.18, cy + r_ring * 1.18],
        fill=(201, 154, 75, 40),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(radius=max(2.0, w * 0.018)))
    img = Image.alpha_composite(img, glow)
    d = ImageDraw.Draw(img)

    def arc(radius_viewport: float, start: float, end: float, color, width_px: float):
        r = radius_viewport * unit
        d.arc(
            [cx - r, cy - r, cx + r, cy + r],
            start=start, end=end, fill=color,
            width=max(1, int(round(width_px * (w / VIEWPORT) * scale))),
        )

    # --- Coroa de transmissão (arcos frios parciais) ---
    arc(30.5, 175, 345, (168, 182, 180, 90), 0.5)
    arc(26.5, 185, 330, (168, 182, 180, 64), 0.5)

    # --- O aro do receptor, com falha proposital entre 76° e 84° ---
    # (O vetor gira no sentido anti-horário a partir de 3h; o Pillow gira no
    #  sentido horário. Espelhamos o arco para obter o mesmo desenho.)
    arc(21.5, 84, 360 + 76, AMBER, 2.4)

    # --- Segundo aro interno, frio e fino ---
    arc(17.9, 82, 352, (232, 223, 201, 102), 0.7)

    # --- Os três talhos ---
    for (x1, y1, x2, y2, wt, col) in [
        (32.6, 36.4, 29.9, 33.7, 1.5, AMBER),
        (75.7, 73.3, 78.1, 75.7, 1.5, AMBER),
        (77.9, 34.6, 80.4, 37.1, 1.1, AMBER_DIM),
    ]:
        d.line([S(x1), S(y1), S(x2), S(y2)], fill=col,
               width=max(1, int(round(wt * (w / VIEWPORT) * scale))))

    # --- O bloco ---
    d.polygon([(S(x), S(y)) for x, y in BLOCK_TOP], fill=(24, 40, 48, 255))
    d.polygon([(S(x), S(y)) for x, y in BLOCK_LEFT], fill=(10, 19, 24, 255))
    d.polygon([(S(x), S(y)) for x, y in BLOCK_RIGHT], fill=(17, 31, 38, 255))

    edge_w = max(1, int(round(0.7 * unit)))
    # arestas do topo e da base
    d.line([S(43), S(46.5), S(54), S(41), S(65), S(46.5), S(54), S(52)],
           fill=COLD_LINE, width=edge_w, joint="curve")
    d.line([S(43), S(58.5), S(54), S(64), S(65), S(58.5)],
           fill=(62, 96, 104, 77), width=edge_w, joint="curve")

    # --- A fenda (pupila fria), centrada na costura do bloco ---
    d.polygon([(S(x), S(y)) for x, y in SLIT], fill=BONE)
    d.polygon([(S(x), S(y)) for x, y in SLIT_GLOW], fill=(255, 255, 255, 255))

    # --- Sombra sob o bloco ---
    sh = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse(
        [S(42.4), S(64.6), S(65.6), S(69.0)], fill=(0, 0, 0, 90))
    sh = sh.filter(ImageFilter.GaussianBlur(radius=max(1.0, w * 0.006)))
    img = Image.alpha_composite(img, sh)
    d = ImageDraw.Draw(img)

    # --- Grão de estática (determinístico) ---
    rng = random.Random(1181)
    grains = max(4, int(canvas_px * 0.22))
    for _ in range(grains):
        gx, gy = S(rng.uniform(24, 84)), S(rng.uniform(20, 84))
        rr = max(1.0, rng.uniform(0.14, 0.34) * unit)
        d.ellipse([gx, gy, gx + rr, gy + rr],
                  fill=(232, 223, 201, rng.randint(30, 80)))

    out = img.resize((canvas_px, canvas_px), Image.LANCZOS)

    if round_mask:
        mask = Image.new("L", (canvas_px, canvas_px), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, canvas_px - 1, canvas_px - 1], fill=255)
        masked = Image.new("RGBA", (canvas_px, canvas_px), (0, 0, 0, 0))
        masked.paste(out, (0, 0), mask)
        return masked
    return out


# Densidades legadas (ícone de launcher clássico)
DENSITIES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}


def main() -> None:
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.normpath(os.path.join(here, ".."))
    res = os.path.join(root, "android", "src", "main", "res")

    # Arte de borda a borda: o launcher clássico não aplica margem.
    for density, px in DENSITIES.items():
        target = os.path.join(res, f"mipmap-{density}")
        os.makedirs(target, exist_ok=True)

        render_symbol(px, scale=1.0, round_mask=False).save(
            os.path.join(target, "ic_launcher.png"), optimize=True)
        render_symbol(px, scale=0.92, round_mask=True).save(
            os.path.join(target, "ic_launcher_round.png"), optimize=True)

        print(f"mipmap-{density}: {px}x{px}")

    docs = os.path.join(root, "docs")
    os.makedirs(docs, exist_ok=True)

    # Prévia 1: como o ícone adaptativo aparece de fato (72dp visíveis em 108dp).
    render_symbol(512, scale=1.5, round_mask=True).save(
        os.path.join(docs, "icone-adaptativo-previa.png"), optimize=True)
    # Prévia 2: o ícone legado, sem máscara.
    render_symbol(512, scale=1.0, round_mask=False).save(
        os.path.join(docs, "icone-sinal-eterno.png"), optimize=True)

    print("docs/icone-adaptativo-previa.png, docs/icone-sinal-eterno.png: 512x512")


if __name__ == "__main__":
    main()
