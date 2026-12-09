#!/usr/bin/env python3
"""
SINAL ETERNO — prévia do HUD de toque (documentação, não vai para o APK).
Etapa 3: Sintonia com 8 marcas, contadores de fragmentos/eventos e linha de
depuração (fps/chunks/faces) no rodapé direito.

Este script NÃO é o jogo. Ele redesenha o layout de `TouchControls.layout()`
usando as MESMAS constantes, para que a documentação e o código não divirjam.
Se um número mudar em `TouchControls.java`, mude aqui também — e nunca o
contrário.

Uso:
    python3 tools/preview_layout.py
Requer Pillow. Sem internet.
"""

from __future__ import annotations

import math
import os
import random

from PIL import Image, ImageDraw, ImageFont

BREU = (5, 5, 6)
AZUL = (11, 27, 42)
AMBER = (201, 154, 75)
OSSO = (217, 211, 198)
FOSFORO = (127, 168, 154)

# --- Constantes espelhadas de TouchControls.java ---
UI_HEIGHT = 720.0
STICK_RADIUS = 118.0
STICK_KNOB = 46.0
BUTTON_RADIUS = 54.0
MARGIN = 26.0

W, H = 1600, 900


def layout():
    ui_w = 1600.0
    ui_h = UI_HEIGHT
    sx, sy = MARGIN + 40.0, MARGIN + 40.0
    sw, sh = ui_w * 0.34, ui_h * 0.52
    col_near = ui_w - MARGIN - BUTTON_RADIUS - 12.0
    col_far = col_near - BUTTON_RADIUS * 2.65
    btn_jump = (col_near, ui_h * 0.66)
    btn_break = (col_near, ui_h * 0.38)
    btn_lamp = (col_far, ui_h * 0.80)
    btn_place = (col_far, ui_h * 0.30)
    mid_x = sx + STICK_RADIUS * 2.55
    btn_run = (mid_x, sy + STICK_RADIUS * 0.85)
    btn_crouch = (mid_x, sy + STICK_RADIUS * 1.95)
    return ui_w, ui_h, (sx, sy, sw, sh), btn_jump, btn_place, btn_break, btn_lamp, btn_run, btn_crouch


def to_px(x, y, ui_w, ui_h):
    return x / ui_w * W, H - y / ui_h * H


def main():
    ui_w, ui_h, stick, jump, place, brk, lamp, run, crouch = layout()

    # Fundo: o estúdio visto pelo breu (sugestão, não render real).
    img = Image.new("RGB", (W, H), BREU)
    d = ImageDraw.Draw(img, "RGBA")
    rng = random.Random(1181)

    # Chão com perspectiva mínima e blocos sugeridos.
    horizon = int(H * 0.46)
    d.rectangle([0, horizon, W, H], fill=(16, 15, 14))
    for depth in range(14):
        y = horizon + int((H - horizon) * (depth / 14.0) ** 1.7)
        alpha = int(60 - depth * 3)
        d.line([(0, y), (W, y)], fill=(30, 34, 34, max(alpha, 6)), width=1)
    for i in range(-8, 22):
        x = int(W * 0.5 + (i - 6) * 108 * 0.55)
        d.line([(x, horizon), (int(W * 0.5 + (x - W * 0.5) * 3.2), H)],
               fill=(26, 40, 44, 40), width=1)

    # Pilha de ensaio no centro (24,1..3,27), sugerida em isométrico simples.
    cx, cy = W * 0.5, horizon + 60
    def cube(x, y, s, top, left, right_):
        d.polygon([(x, y - s * 0.5), (x + s, y), (x, y + s * 0.5), (x - s, y)], fill=top)
        d.polygon([(x - s, y), (x, y + s * 0.5), (x, y + s * 1.5), (x - s, y + s)], fill=left)
        d.polygon([(x + s, y), (x, y + s * 0.5), (x, y + s * 1.5), (x + s, y + s)], fill=right_)
    cube(cx, cy, 46, (40, 44, 44), (18, 20, 20), (28, 32, 34))
    cube(cx, cy - 46, 46, (48, 52, 50), (20, 22, 22), (32, 36, 38))
    cube(cx, cy - 92, 46, (58, 52, 44), (22, 20, 18), (36, 32, 28))

    # Grão + vinheta (o "sinal" já caiu um pouco).
    px = img.load()
    for y in range(0, H, 1):
        for x in range(0, W, 1):
            r, g, b = px[x, y]
            n = rng.randint(-9, 9)
            ex, ey = (x / W - 0.5) * 2, (y / H - 0.5) * 2
            vig = max(0.0, min(1.0, 1.25 - math.sqrt(ex * ex * 0.9 + ey * ey)))
            k = 0.35 + 0.65 * vig
            px[x, y] = (max(0, min(255, int((r + n) * k))),
                        max(0, min(255, int((g + n) * k))),
                        max(0, min(255, int((b + n) * k))))

    overlay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    doc = ImageDraw.Draw(overlay)

    def circle(center, radius, color, width=1):
        x, y = to_px(center[0], center[1], ui_w, ui_h)
        r = radius / ui_h * H
        doc.ellipse([x - r, y - r, x + r, y + r], outline=color, width=width)

    def label(text, center, dy=-1.0, color=OSSO, size=15):
        x, y = to_px(center[0], center[1], ui_w, ui_h)
        try:
            f = ImageFont.truetype(
                "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
        except Exception:
            f = ImageFont.load_default()
        w = doc.textlength(text, font=f)
        doc.text((x - w / 2, y + dy * (BUTTON_RADIUS / ui_h * H)), text, font=f, fill=color)

    # Zona do analógico (tracejada) e zona da câmera.
    sx, sy, sw, sh = stick
    x0, y0 = to_px(sx, sy + sh, ui_w, ui_h)
    x1, y1 = to_px(sx + sw, sy, ui_w, ui_h)
    for i in range(int(x0), int(x1), 14):
        doc.line([(i, y0), (min(i + 7, x1), y0)], fill=(127, 168, 154, 70), width=1)
    doc.text((x0 + 4, y0 + 6), "zona do analógico", font=ImageFont.load_default(),
             fill=(127, 168, 154, 130))

    cam_x0, cam_y0 = to_px(ui_w * 0.42, ui_h * 0.30, ui_w, ui_h)
    cam_x1, cam_y1 = to_px(ui_w, ui_h, ui_w, ui_h)
    for j in range(int(cam_y0), int(cam_y1), 16):
        doc.line([(cam_x0, j), (cam_x0, min(j + 8, cam_y1))], fill=(127, 168, 154, 70), width=1)
    doc.text((cam_x0 + 8, cam_y0 + 8), "arraste para girar a câmera",
             font=ImageFont.load_default(), fill=(127, 168, 154, 130))

    # Analógico em repouso (mesma posição que o código usa).
    rest = (sx + STICK_RADIUS * 0.62, sy + STICK_RADIUS * 0.95)
    circle(rest, STICK_RADIUS, (217, 211, 198, 110))
    circle(rest, STICK_RADIUS * 0.55, (217, 211, 198, 55))
    rx, ry = to_px(rest[0], rest[1], ui_w, ui_h)
    doc.line([(rx - 6, ry), (rx + 6, ry)], fill=(217, 211, 198, 150))
    doc.line([(rx, ry - 6), (rx, ry + 6)], fill=(217, 211, 198, 150))
    label("andar", rest, dy=1.9, size=13, color=(217, 211, 198, 150))

    # Botões.
    for center, text in ((jump, "pular"), (brk, "quebrar"), (place, "colocar")):
        circle(center, BUTTON_RADIUS, (217, 211, 198, 110))
        circle(center, BUTTON_RADIUS * 0.84, (217, 211, 198, 48))
        label(text, center, dy=1.85, size=13, color=(217, 211, 198, 170))

    circle(lamp, BUTTON_RADIUS, (201, 154, 75, 120))
    label("lâmpada", lamp, dy=1.85, size=13, color=(201, 154, 75, 200))

    circle(run, BUTTON_RADIUS * 0.72, (217, 211, 198, 90))
    label("correr", run, dy=1.6, size=13, color=(217, 211, 198, 150))

    circle(crouch, BUTTON_RADIUS * 0.78, (217, 211, 198, 80))
    label("agachar", crouch, dy=1.6, size=13, color=(217, 211, 198, 150))

    # Mira.
    mx, my = W * 0.5, H * 0.5
    for dx, dy in ((-12, 0), (12, 0), (0, -12), (0, 12)):
        doc.line([(mx + dx * 0.45, my + dy * 0.45), (mx + dx, my + dy)],
                 fill=(217, 211, 198, 190), width=2)
    f = ImageFont.load_default()
    doc.text((mx + 26, my - 6), "matéria: pedra de gesso", font=f, fill=(217, 211, 198, 200))

    # Fôlego e Sintonia (8 marcas na Etapa 3).
    doc.line([(34, 96), (34 + 132, 96)], fill=(127, 168, 154, 90), width=2)
    doc.line([(34, 96), (34 + 132 * 0.72, 96)], fill=(127, 168, 154, 220), width=3)
    doc.text((34, 108), "fôlego", font=f, fill=(127, 168, 154, 160))
    for i in range(8):
        on = i < 3
        doc.line([(W - 34, 92 + i * 8), (W - 54, 92 + i * 8)],
                 fill=(201, 154, 75, 220 if on else 50), width=2)
    doc.text((W - 118, 168), "sintonia", font=f, fill=(201, 154, 75, 170))
    doc.text((34, 132), "fragmentos 1/3   ·   o mundo mexeu 2x", font=f,
             fill=(127, 168, 154, 90))
    doc.text((W - 372, H - 22), "58 fps · chunks 9/64 · faces 21k · sintonia 0.34",
             font=f, fill=(127, 168, 154, 110))

    # Lâmpada no HUD.
    doc.line([(34, H - 138), (34, H - 110)], fill=(201, 154, 75, 220), width=3)
    doc.line([(44, H - 126), (44 + 46 * 0.62, H - 126)], fill=(201, 154, 75, 130), width=2)
    doc.text((34, H - 24), "ESTÚDIO SEM SINAL · 118:1", font=f, fill=(127, 168, 154, 120))

    img = Image.alpha_composite(img.convert("RGBA"), overlay).convert("RGB")

    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.normpath(os.path.join(here, "..", "docs", "hud-etapa3.png"))
    img.save(out, optimize=True)
    print("gerado:", out)


if __name__ == "__main__":
    main()
