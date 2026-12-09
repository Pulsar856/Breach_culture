#!/usr/bin/env python3
"""Maquette statique « rendu final » de la salle de départ, en pixel art généré par code.

But : valider une cible visuelle (pixel art dense, vue plongeante 3/4, palette nuit saturée,
lumière volumétrique) avant de l'intégrer au jeu. Rien n'est repris d'une œuvre existante :
tout est dessiné ici, primitive par primitive, sur la disposition réelle de bench_room.json.

Usage : python3 tools/mockup/lab_mockup.py sortie.png [--scale 4]
"""
import math
import random
import sys

import numpy as np
from PIL import Image, ImageFilter

W, H = 480, 270            # résolution native du pixel art (×4 = 1920×1080)
CW, CD = 17, 12            # case : largeur et profondeur à l'écran (vue 3/4)
LV = 15                    # hauteur d'un niveau (paillasse) en pixels
OX, OY = 36, 86            # origine écran de la case (0, 0) au sol
WALL_H = 62                # hauteur du mur du fond
rng = random.Random(7)

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


def hx(s):
    s = s.lstrip("#")
    return np.array([int(s[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])


# Palette : nuit violette, néons cyan/magenta, organisme chaud (ambre -> rose chair).
P = {
    "void": hx("0b0814"), "ink": hx("120d24"), "deep": hx("1c1636"), "indigo": hx("272250"),
    "slate": hx("343a62"), "steel": hx("4b5585"), "steel_hi": hx("6f7fb0"), "pale": hx("a9bde0"),
    "floor": hx("3a3466"), "floor_b": hx("443c72"), "grout": hx("1c1636"),
    "cyan": hx("3ff0ff"), "cyan_d": hx("1e8fb8"), "cyan_dd": hx("16507a"),
    "mag": hx("ff4fb8"), "mag_d": hx("a3307f"), "violet": hx("6c3fb0"),
    "amber": hx("ffb35a"), "amber_d": hx("b8642e"), "red": hx("ff4a5a"), "green": hx("4dff9a"),
    "green_d": hx("1f8a5a"), "white": hx("f2f6ff"),
    "agar": hx("e9cf72"), "agar_d": hx("b08f3a"), "paper": hx("ded6c4"), "paper_d": hx("a69c8c"),
    "org_core": hx("ffb84f"), "org_flesh": hx("e8407f"), "org_rim": hx("ffc2dc"), "org_deep": hx("7a1f5c"),
    "wood": hx("6b4a5a"),
}

alb = np.zeros((H, W, 3))           # albédo
emi = np.zeros((H, W, 3))           # émission (néons, écrans, organisme)
unlit = np.zeros((H, W), bool)      # pixels non éclairés (émissifs purs)


# --- primitives --------------------------------------------------------------

def put(x, y, c, e=None):
    if 0 <= x < W and 0 <= y < H:
        alb[y, x] = c
        if e is not None:
            emi[y, x] = e


def rect(x0, y0, x1, y1, c, e=None):
    x0, x1 = max(0, int(x0)), min(W, int(x1))
    y0, y1 = max(0, int(y0)), min(H, int(y1))
    if x0 >= x1 or y0 >= y1:
        return
    alb[y0:y1, x0:x1] = c
    if e is not None:
        emi[y0:y1, x0:x1] = e


def dith(x0, y0, x1, y1, c, t):
    """Mélange tramé (Bayer) de la couleur c à proportion t sur un rectangle."""
    for y in range(max(0, int(y0)), min(H, int(y1))):
        for x in range(max(0, int(x0)), min(W, int(x1))):
            if BAYER[y % 4, x % 4] < t:
                alb[y, x] = c


def hline(x0, x1, y, c, e=None):
    rect(x0, y, x1, y + 1, c, e)


def vline(x, y0, y1, c, e=None):
    rect(x, y0, x + 1, y1, c, e)


def line(x0, y0, x1, y1, c, e=None, w=1):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
    for i in range(n + 1):
        t = i / max(n, 1)
        x, y = round(x0 + (x1 - x0) * t), round(y0 + (y1 - y0) * t)
        rect(x, y, x + w, y + w, c, e)


def cell(gx, gy):
    return OX + gx * CW, OY + gy * CD


def noise_fill(x0, y0, x1, y1, base, var, amt=0.06, p=0.25):
    for y in range(max(0, int(y0)), min(H, int(y1))):
        for x in range(max(0, int(x0)), min(W, int(x1))):
            if rng.random() < p:
                alb[y, x] = base + (var - base) * rng.random() * amt * 10 * (0.5 if rng.random() < 0.5 else 1)


# --- matériaux de boîtes -------------------------------------------------------

def box(x0, y0, w, d, h, top, front, hi=None, lo=None, texture=None):
    """Boîte en vue 3/4 : (x0, y0) = coin arrière-gauche au sol, en pixels ; d = profondeur écran."""
    ty = y0 - h
    rect(x0, ty, x0 + w, ty + d, top)
    rect(x0, ty + d, x0 + w, ty + d + h, front)
    if hi is not None:
        hline(x0, x0 + w, ty + d, hi)          # arête avant éclairée
        hline(x0, x0 + w, ty, top * 0.75)       # arête arrière
    if lo is not None:
        hline(x0, x0 + w, ty + d + h - 1, lo)  # pied
        vline(x0 + w - 1, ty + d, ty + d + h, lo)
    if texture:
        texture(x0, ty, w, d, h)
    return ty


def ao_floor(x0, y1, w, k=3):
    """Ombre portée douce au pied d'un objet (vers le spectateur et la droite)."""
    for i in range(k):
        for x in range(int(x0) + i, int(x0 + w) + i + 1):
            y = int(y1) + i
            if 0 <= x < W and 0 <= y < H and BAYER[y % 4, x % 4] < 0.75 - i * 0.22:
                alb[y, x] = alb[y, x] * 0.55


# --- décor ---------------------------------------------------------------------

def floor():
    for gy in range(0, 14):
        for gx in range(0, 24):
            x, y = cell(gx, gy)
            base = P["floor"] if (gx + gy) % 2 == 0 else P["floor"] * 0.6 + P["floor_b"] * 0.4
            rect(x, y, x + CW, y + CD, base)
            # mouchetis vinyle
            for _ in range(5):
                put(x + rng.randrange(CW), y + rng.randrange(CD), base * 1.25)
            hline(x, x + CW, y, base * 0.78)
            vline(x, y, y + CD, base * 0.78)
            put(x + 1, y + 1, base * 1.3)    # reflet du coin
    # plinthe lumineuse le long du mur du fond (reflet néon)
    x0, y0 = cell(1, 1)
    hline(x0, x0 + 22 * CW, y0, P["steel"])
    # bouche d'évacuation et câbles au sol
    dx, dy = cell(18, 11)
    rect(dx + 3, dy + 3, dx + 13, dy + 9, P["ink"])
    for i in range(4):
        hline(dx + 4, dx + 12, dy + 4 + i, P["slate"] if i % 2 == 0 else P["ink"])
    cable([(cell(9, 6)[0], cell(9, 6)[1] + 6), (cell(10, 6)[0] + 6, cell(10, 7)[1] - 2),
           (cell(10, 9)[0] + 4, cell(10, 9)[1] + 8), (cell(10, 12)[0], cell(10, 12)[1] + 4)], P["indigo"], P["steel"])
    cable([(cell(17, 6)[0] + 8, cell(17, 6)[1]), (cell(19, 7)[0], cell(19, 7)[1] + 5),
           (cell(21, 6)[0], cell(21, 6)[1] + 3), (cell(23, 5)[0], cell(23, 5)[1])], P["mag_d"], P["mag"])


def cable(pts, c, hi):
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
        for i in range(n):
            t = i / n
            x = x0 + (x1 - x0) * t
            y = y0 + (y1 - y0) * t + math.sin(t * math.pi) * 2
            rect(round(x), round(y) + 1, round(x) + 1, round(y) + 2, P["void"])
            put(round(x), round(y), c)
            if i % 7 == 0:
                put(round(x), round(y), hi)


def back_wall():
    x0, y0 = cell(0, 0)
    x1 = x0 + 24 * CW
    top = y0 - WALL_H + CD
    rect(x0, top, x1, y0 + CD, P["deep"])
    # panneaux muraux
    for x in range(x0, x1, 34):
        vline(x, top + 6, y0 + CD, P["ink"])
        vline(x + 1, top + 6, y0 + CD, P["indigo"])
    hline(x0, x1, top + 5, P["indigo"])
    hline(x0, x1, top, P["slate"])
    # grandes fenêtres : nuit, lune, pluie
    for wx in (cell(6, 0)[0], cell(13, 0)[0]):
        rect(wx, top + 9, wx + 44, top + 36, P["ink"])
        for yy in range(top + 9, top + 36):
            t = (yy - top - 9) / 27
            hline(wx + 1, wx + 43, yy, P["indigo"] * (1 - t) + P["violet"] * t * 0.6)
        for _ in range(28):
            rx, ry = wx + rng.randrange(2, 42), top + rng.randrange(10, 33)
            line(rx, ry, rx - 1, ry + 2, P["steel"])
        # silhouettes d'immeubles et lune
        for bx in range(wx + 2, wx + 42, 6):
            bh = rng.randrange(4, 12)
            rect(bx, top + 36 - bh, bx + 5, top + 36, P["ink"])
            if rng.random() < 0.6:
                put(bx + 2, top + 36 - bh + 2, P["amber"], P["amber"] * 0.6)
        vline(wx + 22, top + 9, top + 36, P["slate"])
        hline(wx, wx + 44, top + 22, P["slate"])
        rect(wx - 1, top + 8, wx + 45, top + 9, P["steel"])
        rect(wx - 1, top + 36, wx + 45, top + 38, P["steel_hi"])
    mx = cell(14, 0)[0] + 30
    for yy in range(-3, 4):
        for xx in range(-3, 4):
            if xx * xx + yy * yy <= 9:
                put(mx + xx, top + 15 + yy, P["pale"], P["pale"] * 0.8)
    # tableau blanc avec schémas
    bx = cell(1, 0)[0] + 2
    rect(bx, top + 12, bx + 34, top + 34, P["steel_hi"])
    rect(bx + 1, top + 13, bx + 33, top + 33, P["pale"])
    for i in range(5):
        hline(bx + 4, bx + 4 + rng.randrange(8, 22), top + 16 + i * 3, P["cyan_dd"])
    line(bx + 20, top + 28, bx + 30, top + 18, P["mag_d"])
    for cx in (bx + 24, bx + 28):
        put(cx, top + 24, P["red"])
    rect(bx + 26, top + 27, bx + 31, top + 31, P["amber"])   # post-it
    # tuyauterie le long du mur
    hline(x0, x1, top + 42, P["steel"])
    hline(x0, x1, top + 43, P["slate"])
    hline(x0, x1, top + 46, P["mag_d"])
    for x in range(x0 + 10, x1, 40):
        rect(x, top + 41, x + 3, top + 48, P["steel_hi"])
    # panneau sortie de secours (vert) et horloge
    sx = cell(11, 0)[0] + 4
    rect(sx, top + 2, sx + 14, top + 8, P["green_d"])
    rect(sx + 1, top + 3, sx + 13, top + 7, P["green"], P["green"] * 1.2)
    rect(sx + 3, top + 4, sx + 6, top + 6, P["white"], P["white"])
    cx = cell(20, 0)[0] + 8
    rect(cx - 4, top + 12, cx + 5, top + 21, P["pale"])
    put(cx, top + 16, P["ink"]); line(cx, top + 16, cx, top + 13, P["ink"]); line(cx, top + 16, cx + 3, top + 16, P["ink"])
    return top


def side_walls():
    # murs latéraux : épaisseur visible en vue 3/4
    for gx in (0, 23):
        x, y = cell(gx, 0)
        rect(x, y - WALL_H + CD, x + CW, cell(gx, 13)[1] + CD, P["ink"])
        rect(x + (CW - 4 if gx == 0 else 0), y - WALL_H + CD, x + (CW if gx == 0 else 4), cell(gx, 13)[1] + CD, P["indigo"])
    # mur avant : juste une arête basse (coupe de maquette)
    x, y = cell(0, 13)
    rect(x, y, x + 24 * CW, y + CD + 20, P["void"])
    hline(x, x + 24 * CW, y, P["slate"])
    hline(x, x + 24 * CW, y + 1, P["indigo"])


def fume_hood(gx, w):
    """Hotte à flux laminaire contre le mur du fond : vitre, intérieur éclairé cyan."""
    x, y = cell(gx, 1)
    ty = box(x, y, w * CW, CD, 46, P["slate"], P["indigo"], P["steel_hi"], P["ink"])
    wx0, wy0 = x + 3, ty + CD + 4
    rect(wx0, wy0, x + w * CW - 3, wy0 + 24, P["cyan_dd"], P["cyan_d"] * 0.5)
    for yy in range(wy0, wy0 + 24):
        t = (yy - wy0) / 24
        hline(wx0, x + w * CW - 3, yy, P["cyan_dd"] * (1 - t) + P["cyan_d"] * t, P["cyan_d"] * (0.25 + 0.45 * t))
    # flacons dans la hotte
    for i in range(4):
        fx = wx0 + 4 + i * 8
        flask(fx, wy0 + 23, [P["mag"], P["green"], P["amber"], P["cyan"]][i], h=7)
    hline(wx0, x + w * CW - 3, wy0, P["pale"], P["cyan"] * 0.6)        # néon interne
    hline(x + 1, x + w * CW - 1, wy0 + 24, P["steel_hi"])
    rect(x + 2, wy0 + 25, x + w * CW - 2, wy0 + 28, P["slate"])
    # voyants
    put(x + w * CW - 5, ty + CD + 1, P["green"], P["green"])
    put(x + w * CW - 8, ty + CD + 1, P["amber"], P["amber"])
    ao_floor(x, y + CD, w * CW)


def incubator(gx):
    x, y = cell(gx, 1)
    ty = box(x, y, 2 * CW, CD, 40, P["steel"], P["slate"], P["pale"], P["ink"])
    rect(x + 4, ty + CD + 4, x + 2 * CW - 4, ty + CD + 30, P["amber_d"], P["amber"] * 0.35)
    for k in range(3):
        hline(x + 5, x + 2 * CW - 5, ty + CD + 11 + k * 7, P["amber"], P["amber"] * 0.8)
        for j in range(4):
            rect(x + 7 + j * 6, ty + CD + 8 + k * 7, x + 11 + j * 6, ty + CD + 11 + k * 7, P["agar"], P["amber"] * 0.3)
    rect(x + 2 * CW - 9, ty + CD + 1, x + 2 * CW - 3, ty + CD + 3, P["red"], P["red"])
    hline(x + 4, x + 12, ty + CD + 1, P["cyan"], P["cyan"] * 0.7)
    ao_floor(x, y + CD, 2 * CW)


def freezer(gx, gy):
    x, y = cell(gx, gy)
    ty = box(x, y, CW, 2 * CD, 44, P["pale"] * 0.8, P["steel"], P["white"], P["slate"])
    rect(x + 3, ty + 2 * CD + 4, x + CW - 3, ty + 2 * CD + 9, P["ink"])
    for i, ch in enumerate([1, 0, 1, 1]):
        rect(x + 4 + i * 2, ty + 2 * CD + 5, x + 5 + i * 2, ty + 2 * CD + 8, P["cyan"] if ch else P["cyan_dd"], P["cyan"] * 0.8)
    vline(x + CW - 4, ty + 2 * CD + 14, ty + 2 * CD + 30, P["slate"])
    dith(x + 1, ty + 2 * CD + 34, x + CW - 1, ty + 2 * CD + 44, P["pale"], 0.4)   # givre
    ao_floor(x, y + 2 * CD, CW)


def shelf_unit(gx, w):
    """Étagère murale de flacons et cartons."""
    x, y = cell(gx, 1)
    ty = box(x, y, w * CW, 7, 52, P["indigo"], P["deep"], P["steel"], P["ink"])
    for k in range(4):
        sy = ty + 7 + 10 + k * 11
        hline(x + 1, x + w * CW - 1, sy, P["steel_hi"])
        hline(x + 1, x + w * CW - 1, sy + 1, P["ink"])
        cx = x + 3
        while cx < x + w * CW - 5:
            kind = rng.random()
            if kind < 0.55:
                flask(cx + 2, sy, rng.choice([P["mag"], P["cyan"], P["green"], P["amber"], P["pale"], P["violet"]]), h=rng.randrange(5, 9))
                cx += 5
            elif kind < 0.8:
                bw = rng.randrange(5, 9)
                col = rng.choice([P["paper_d"], P["wood"], P["slate"]])
                rect(cx, sy - 7, cx + bw, sy, col)
                hline(cx, cx + bw, sy - 7, col * 1.3)
                put(cx + 1, sy - 4, P["pale"])
                cx += bw + 1
            else:
                cx += 3
    ao_floor(x, y + 7, w * CW)


def flask(x, ybase, liquid, h=7):
    """Petit erlenmeyer/flacon : verre clair, liquide luminescent, reflet."""
    for i in range(h):
        yy = ybase - 1 - i
        half = 2 if i < h * 0.5 else 1
        if i >= h - 2:
            half = 0
        for xx in range(x - half, x + half + 1):
            glass = P["pale"] * 0.55
            if i < h * 0.45:
                put(xx, yy, liquid * 0.85, liquid * 0.35)
            else:
                put(xx, yy, glass)
    put(x - 1, ybase - 2, P["white"], P["white"] * 0.2)


def bench(gx0, gy0, gx1, gy1, level=1):
    x0, y0 = cell(gx0, gy0)
    w, d = (gx1 - gx0 + 1) * CW, (gy1 - gy0 + 1) * CD
    h = LV * level

    def tex(x, ty, w, d, h):
        # plateau en résine noire mouchetée + chant cyan, façade de placards
        for _ in range(w * d // 9):
            put(x + rng.randrange(w), ty + rng.randrange(d), P["slate"] * 1.15)
        hline(x, x + w, ty + d - 1, P["cyan_d"], P["cyan_d"] * 0.35)
        hline(x, x + w, ty, P["steel"])
        for cx in range(x, x + w, CW * 2):
            vline(cx, ty + d + 1, ty + d + h, P["ink"])
            rect(cx + CW - 2, ty + d + 4, cx + CW + 2, ty + d + 5, P["steel_hi"])
        hline(x, x + w, ty + d + h - 2, P["ink"])
    box(x0, y0, w, d, h, P["slate"], P["deep"], P["steel_hi"], P["ink"], tex)
    ao_floor(x0, y0 + d, w, 4)
    return y0 + d - h  # y écran du plateau (arrière)


def bench_top(gx, gy, level=1):
    x, y = cell(gx, gy)
    return x, y - LV * level


def petri(px, py, r=13):
    """Boîte de Petri (vue de dessus inclinée) avec gélose."""
    for yy in range(-r // 2 - 1, r // 2 + 2):
        for xx in range(-r - 1, r + 2):
            e = (xx / r) ** 2 + (yy / (r * 0.55)) ** 2
            if e <= 1.0:
                put(px + xx, py + yy, P["agar"] * (0.85 + 0.15 * (yy < 0)), P["amber"] * 0.12)
            elif e <= 1.25:
                put(px + xx, py + yy, P["pale"], P["cyan"] * 0.15)
    for _ in range(12):
        a, rr = rng.random() * 6.28, rng.random() * 0.8
        put(px + int(math.cos(a) * rr * r), py + int(math.sin(a) * rr * r * 0.55), P["white"])
    hline(px - r // 2, px + r // 2, py - int(r * 0.55) - 1, P["white"], P["cyan"] * 0.3)


def microscope(x, y):
    rect(x, y - 2, x + 8, y, P["ink"])
    rect(x + 2, y - 12, x + 4, y - 2, P["slate"])
    line(x + 3, y - 12, x + 7, y - 16, P["steel_hi"], w=2)
    rect(x + 4, y - 7, x + 8, y - 6, P["steel"])
    put(x + 7, y - 17, P["cyan"], P["cyan"])


def monitor(x, y, graph=P["green"]):
    rect(x, y - 13, x + 16, y - 2, P["ink"])
    rect(x + 1, y - 12, x + 15, y - 3, P["cyan_dd"] * 0.5, P["cyan_dd"] * 0.6)
    pts = [(x + 2 + i * 2, y - 6 - int(3 * math.sin(i * 1.3) * (i % 3 == 0))) for i in range(7)]
    for a, b in zip(pts, pts[1:]):
        line(a[0], a[1], b[0], b[1], graph, graph)
    for yy in range(y - 12, y - 3, 2):
        hline(x + 1, x + 15, yy, alb[yy, x + 2] * 0.85)
    rect(x + 7, y - 2, x + 9, y, P["slate"])
    rect(x + 4, y, x + 12, y + 1, P["slate"])


def tube_rack(x, y, n=5):
    rect(x, y - 3, x + n * 3 + 1, y, P["pale"] * 0.8)
    hline(x, x + n * 3 + 1, y - 3, P["white"])
    for i in range(n):
        c = rng.choice([P["mag"], P["cyan"], P["amber"], P["green"]])
        rect(x + 1 + i * 3, y - 8, x + 3 + i * 3, y - 3, P["pale"] * 0.6)
        rect(x + 1 + i * 3, y - 6, x + 3 + i * 3, y - 3, c * 0.9, c * 0.4)
        put(x + 1 + i * 3, y - 9, P["red"] if i % 2 else P["cyan_d"])


def centrifuge(x, y):
    rect(x, y - 8, x + 13, y, P["pale"] * 0.85)
    rect(x + 1, y - 10, x + 12, y - 8, P["white"])
    rect(x + 3, y - 6, x + 9, y - 3, P["ink"])
    put(x + 4, y - 5, P["green"], P["green"]); put(x + 6, y - 5, P["green"], P["green"])
    hline(x, x + 13, y - 1, P["steel"])


def notebook(x, y):
    rect(x, y - 1, x + 14, y + 7, P["paper"])
    vline(x + 7, y - 1, y + 7, P["paper_d"])
    for k in range(3):
        hline(x + 1, x + 6, y + 1 + k * 2, P["cyan_dd"])
        hline(x + 8, x + 8 + rng.randrange(3, 6), y + 1 + k * 2, P["cyan_dd"])
    line(x + 10, y + 5, x + 16, y + 2, P["mag"])   # stylo
    rect(x + 15, y - 4, x + 19, y, P["amber"])       # post-it


def gas_cylinder(x, y, cap):
    rect(x, y - 22, x + 6, y, P["steel"])
    vline(x + 1, y - 21, y - 1, P["pale"])
    vline(x + 5, y - 22, y, P["slate"])
    rect(x + 1, y - 25, x + 5, y - 22, cap, cap * 0.4)
    rect(x + 2, y - 27, x + 4, y - 25, P["steel_hi"])
    rect(x, y - 12, x + 6, y - 10, cap * 0.7)
    ao_floor(x, y, 6, 2)


def boxes(x, y):
    for (dx, dy, w, h, c) in ((0, 0, 14, 9, P["wood"]), (2, -8, 10, 8, P["paper_d"] * 0.8), (15, 0, 9, 6, P["wood"] * 0.8)):
        rect(x + dx, y + dy - h, x + dx + w, y + dy, c)
        hline(x + dx, x + dx + w, y + dy - h, c * 1.35)
        vline(x + dx + w // 2, y + dy - h, y + dy - h + 3, P["paper"])   # adhésif
    rect(x + 3, y - 6, x + 8, y - 3, P["pale"])                          # étiquette
    ao_floor(x, y, 24, 3)


def cart(x, y):
    rect(x, y - 14, x + 22, y - 12, P["steel_hi"])
    rect(x, y - 5, x + 22, y - 3, P["steel"])
    vline(x + 1, y - 14, y, P["steel"]); vline(x + 20, y - 14, y, P["steel"])
    for i in range(4):
        flask(x + 4 + i * 5, y - 14, [P["mag"], P["amber"], P["cyan"], P["green"]][i], 7)
    tube_rack(x + 3, y - 5, 5)
    put(x + 1, y, P["ink"]); put(x + 20, y, P["ink"])
    ao_floor(x, y + 1, 22, 2)


def bin_(x, y):
    rect(x, y - 10, x + 8, y, P["amber_d"])
    rect(x - 1, y - 12, x + 9, y - 10, P["amber"])
    vline(x + 2, y - 9, y - 1, P["amber"] * 1.1)
    ao_floor(x, y, 8, 2)


def led_strip(x0, x1, y, c):
    hline(x0, x1, y, c, c * 1.4)
    unlit[y, max(0, x0):min(W, x1)] = True
    LIGHTS.append(((x0 + x1) / 2, y + 6, (x1 - x0) * 0.7, c, 0.55))


def reflections():
    """Sol légèrement lustré : reflet vertical, tramé, des sources émissives au-dessus."""
    src = emi.copy()
    floor_y0 = cell(0, 1)[1]
    for y in range(floor_y0, H):
        for k in range(1, 18):
            yy = y - 2 * k
            if yy < 0:
                break
            m = src[yy].max(axis=1) > 0.35
            if m.any():
                xs = np.where(m)[0]
                for x in xs:
                    if BAYER[y % 4, x % 4] < 0.55 - k * 0.03 and alb[y, x].sum() < 0.9:
                        emi[y, x] = np.maximum(emi[y, x], src[yy, x] * (0.16 - k * 0.008))
                break


def stool(x, y):
    for yy in range(-2, 2):
        hline(x - 4 + abs(yy), x + 5 - abs(yy), y - 11 + yy, P["mag_d"] if yy < 0 else P["violet"])
    vline(x, y - 9, y, P["steel"])
    line(x - 4, y, x + 4, y, P["slate"])
    ao_floor(x - 4, y + 1, 9, 2)


# --- organisme -------------------------------------------------------------------

def organism(blobs, cords, front):
    """Champ de métaballes : masse continue, bord clair, cœur sombre, veinures lumineuses."""
    field = np.zeros((H, W))
    yy, xx = np.mgrid[0:H, 0:W]
    for (bx, by, r) in blobs:
        d2 = ((xx - bx) ** 2 + ((yy - by) * 1.6) ** 2) + 1e-3
        field += r * r / d2
    for pts, r0, r1 in cords:
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = int(max(abs(x1 - x0), abs(y1 - y0)))
            for i in range(0, n + 1):
                t = i / max(n, 1)
                cx = x0 + (x1 - x0) * t + math.sin(i * 0.7) * 0.6
                cy = y0 + (y1 - y0) * t + math.cos(i * 0.5) * 0.4
                r = r0 + (r1 - r0) * t
                sl = (slice(max(0, int(cy) - 8), min(H, int(cy) + 9)), slice(max(0, int(cx) - 8), min(W, int(cx) + 9)))
                d2 = (xx[sl] - cx) ** 2 + ((yy[sl] - cy) * 1.4) ** 2 + 1e-3
                field[sl] += (r * r / d2) * 0.11
    inside = field > 1.0
    edge = inside & (field < 1.18)
    core = field > 4.0
    # ombre portée sous la masse
    sh = np.roll(np.roll(inside, 2, 0), 1, 1) & ~inside
    alb[sh] *= 0.45
    t = np.clip((field - 1.0) / 10.0, 0, 1) ** 0.7
    col = P["org_flesh"][None, None, :] * (1 - t[..., None]) + P["org_core"][None, None, :] * t[..., None]
    alb[inside] = col[inside]
    unlit[inside] = True                        # l'organisme porte sa propre lumière
    emi[inside] = col[inside] * 0.35
    alb[edge] = P["org_rim"]
    emi[edge] = P["org_rim"] * 0.25
    # noyaux sombres et veinures
    for (bx, by, r) in blobs:
        for _ in range(int(r)):
            a, rr = rng.random() * 6.28, rng.random() * r * 0.7
            nx, ny = int(bx + math.cos(a) * rr), int(by + math.sin(a) * rr * 0.6)
            if 0 <= nx < W and 0 <= ny < H and core[ny, nx]:
                rect(nx, ny, nx + 2, ny + 1, P["org_deep"], P["mag_d"] * 0.4)
    vein = inside & (field > 3.0) & (((xx * 3 + yy * 5) % 17 == 0) | ((xx * 5 - yy * 3) % 19 == 0)) & ~edge
    alb[vein] = P["org_core"] * 1.1
    emi[vein] = P["amber"] * 0.45
    # impulsions le long des cordons (perles lumineuses)
    for pts, _, _ in cords:
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for t in (0.5,):
                px, py = int(x0 + (x1 - x0) * t), int(y0 + (y1 - y0) * t)
                rect(px - 1, py - 1, px + 2, py + 1, P["white"], P["amber"] * 1.6)
    # front de croissance : pseudopodes fins et translucides
    for (fx, fy, ang, ln) in front:
        x, y = fx, fy
        for i in range(ln):
            x += math.cos(ang) * 1.0
            y += math.sin(ang) * 0.6
            ang += rng.uniform(-0.35, 0.35)
            c = P["org_rim"] if i < ln - 2 else P["mag"]
            put(int(x), int(y), c, c * 0.5)
    return inside


def target_bracket(gx, gy, level=0):
    """Case visée : coins cyan nets (lecture de la grille par-dessus le pixel art)."""
    x, y = cell(gx, gy)
    y -= LV * level
    c, e = P["cyan"], P["cyan"] * 1.2
    for (cx, cy, sx, sy) in ((x, y, 1, 1), (x + CW - 1, y, -1, 1), (x, y + CD - 1, 1, -1), (x + CW - 1, y + CD - 1, -1, -1)):
        for k in range(4):
            put(cx + sx * k, cy, c, e)
            put(cx, cy + sy * k, c, e)
    dith(x + 2, y + 2, x + CW - 2, y + CD - 2, P["cyan_dd"], 0.25)


# --- lumière -----------------------------------------------------------------------

LIGHTS = []   # (x, y, rayon, couleur, intensité)


def lighting():
    yy, xx = np.mgrid[0:H, 0:W]
    L = np.zeros((H, W, 3)) + np.array([0.46, 0.36, 0.66])   # ambiance nuit violette
    for (lx, ly, r, c, k) in LIGHTS:
        d = np.sqrt((xx - lx) ** 2 + ((yy - ly) * 1.5) ** 2)
        f = np.clip(1 - d / r, 0, 1) ** 1.6 * k
        L += f[..., None] * c[None, None, :]
    # quantification de la lumière en paliers tramés : signature « pixel art »
    lum = L.max(axis=2, keepdims=True) + 1e-4
    steps = 6
    q = np.floor(lum * steps + BAYER[yy % 4, xx % 4][..., None] * 0.9) / steps
    L = L / lum * np.maximum(q, 0.12)
    out = alb * L
    out[unlit] = alb[unlit]
    return out


def shafts(top):
    """Rayons volumétriques : clair de lune par les fenêtres, cônes sous les néons."""
    ov = np.zeros((H, W, 3))
    yy, xx = np.mgrid[0:H, 0:W]
    for wx in (cell(6, 0)[0], cell(13, 0)[0]):
        # bande diagonale partant de la fenêtre vers le sol, vers la droite
        x0, y0 = wx, top + 12
        u = (xx - x0) - (yy - y0) * 0.55
        band = (u > 0) & (u < 44) & (yy > y0) & (yy < y0 + 120)
        fall = np.clip(1 - (yy - y0) / 120, 0, 1)
        stripes = ((u.astype(int) // 3) % 5 != 0)
        a = band * fall * stripes * 0.06
        ov += a[..., None] * P["pale"][None, None, :]
    for (nx, ny, nw) in NEONS:
        h = 90
        spread = (yy - ny) * 0.45
        inside = (yy > ny) & (yy < ny + h) & (xx > nx - spread) & (xx < nx + nw + spread)
        fall = np.clip(1 - (yy - ny) / h, 0, 1)
        a = inside * fall * 0.09
        ov += a[..., None] * P["cyan"][None, None, :]
    # tramage des rayons (pas de dégradé lisse)
    keep = BAYER[yy % 4, xx % 4] < 0.7
    return ov * keep[..., None]


NEONS = []


def neon(gx, gy, w_cells, ycell_off=-58):
    x, y = cell(gx, gy)
    y += ycell_off
    w = w_cells * CW
    # le tube est hors champ (plafond) : seuls son cône et sa flaque de lumière sont visibles
    NEONS.append((x, y + 2, w))
    LIGHTS.append((x + w / 2, y + 70, 120, P["cyan"] * 0.85, 1.0))


# --- composition ---------------------------------------------------------------------

def compose():
    floor()
    top = back_wall()
    side_walls()
    # contre le mur du fond (rangée 1)
    shelf_unit(1, 3)
    fume_hood(4, 3)
    incubator(10)
    shelf_unit(12, 1)
    fume_hood(18, 3)
    freezer(22, 3)
    # paillasse 1 (2..9, 2..5) avec la boîte de Petri du noyau
    bench(2, 2, 9, 5)
    tx, ty = bench_top(2, 2)
    microscope(tx + 6, ty + 14)
    monitor(tx + 100, ty + 16)
    tube_rack(tx + 112, ty + 30)
    centrifuge(tx + 116, ty + 46)
    petri(cell(4, 3)[0] + CW, cell(4, 3)[1] - LV + CD - 1, r=15)
    notebook(tx + 6, ty + 36)
    # étagère basse (14..17, 2..4) niveau 2, avec papier
    bench(14, 2, 17, 4, level=2)
    sx, sy = bench_top(14, 2, 2)
    rect(sx + 18, sy + 12, sx + 50, sy + 30, P["paper"])
    for k in range(5):
        hline(sx + 20, sx + 48, sy + 15 + k * 3, P["cyan_dd"])
    vline(sx + 24, sy + 12, sy + 30, P["red"] * 0.8)
    flask(sx + 6, sy + 20, P["mag"], 9); flask(sx + 60, sy + 26, P["cyan"], 8)
    # paillasse 2 (11..16, 7..10) avec gélose et papier
    bench(11, 7, 16, 10)
    bx, by = bench_top(11, 7)
    petri(cell(12, 8)[0] + CW, cell(12, 8)[1] - LV + CD - 1, r=13)
    rect(cell(15, 9)[0] + 1, cell(15, 9)[1] - LV + 1, cell(15, 9)[0] + CW, cell(15, 9)[1] - LV + CD, P["paper"])
    monitor(bx + 4, by + 16, P["mag"])
    tube_rack(bx + 70, by + 46, 4)
    microscope(bx + 86, by + 22)
    # condensation au sol (flaque) et sous la gaine
    for (gx, gy, w, d) in ((3, 8, 2, 2), (20, 3, 1, 1)):
        x, y = cell(gx, gy)
        for yy in range(y + 2, y + d * CD - 1):
            for xx in range(x + 2, x + w * CW - 2):
                if ((xx - x - w * CW / 2) / (w * CW / 2)) ** 2 + ((yy - y - d * CD / 2) / (d * CD / 2)) ** 2 < 0.9:
                    alb[yy, xx] = P["cyan_dd"] * 1.1
                    if BAYER[yy % 4, xx % 4] < 0.12:
                        alb[yy, xx] = P["cyan"]; emi[yy, xx] = P["cyan"] * 0.3
    # bouche de ventilation (gaine) au fond à droite
    vx, vy = cell(22, 2)
    rect(vx + 1, vy - 22, vx + CW - 1, vy - 6, P["ink"])
    for k in range(6):
        hline(vx + 2, vx + CW - 2, vy - 21 + k * 3, P["steel"])
    put(vx + 8, vy - 24, P["red"], P["red"])
    stool(cell(7, 6)[0] + 8, cell(7, 6)[1] + 8)
    gas_cylinder(cell(1, 4)[0] + 3, cell(1, 4)[1] + 6, P["mag"])
    gas_cylinder(cell(1, 5)[0] + 6, cell(1, 5)[1] + 8, P["cyan"])
    gas_cylinder(cell(22, 9)[0] + 4, cell(22, 9)[1] + 4, P["green"])
    boxes(cell(20, 11)[0], cell(20, 11)[1] + 10)
    cart(cell(18, 6)[0] + 2, cell(18, 6)[1] + 10)
    bin_(cell(10, 3)[0] + 6, cell(10, 3)[1] + 8)
    bin_(cell(1, 11)[0] + 4, cell(1, 11)[1] + 8)
    # bandeaux LED magenta sous les étagères murales, lampe de bureau chaude
    led_strip(cell(1, 1)[0] + 1, cell(4, 1)[0] - 1, cell(1, 1)[1] + 1, P["mag"])
    led_strip(cell(12, 1)[0] + 1, cell(13, 1)[0] - 1, cell(12, 1)[1] + 1, P["mag"])
    lx, ly = cell(15, 8)[0] + 10, cell(15, 8)[1] - LV
    line(lx, ly, lx - 3, ly - 9, P["steel"]); line(lx - 3, ly - 9, lx + 3, ly - 13, P["steel"])
    rect(lx + 2, ly - 15, lx + 7, ly - 12, P["amber"], P["amber"] * 1.5)
    LIGHTS.append((lx + 6, ly - 4, 40, P["amber"], 0.9))
    stool(cell(17, 9)[0] + 6, cell(17, 9)[1] + 8)
    # organisme : noyau sur la boîte de Petri, cordons qui descendent la paillasse vers la flaque
    pcx, pcy = cell(4, 3)[0] + CW, cell(4, 3)[1] - LV + CD - 2
    e1 = (cell(4, 5)[0] + 8, cell(4, 5)[1] - LV + CD - 1)       # bord avant de la paillasse
    e2 = (e1[0], e1[1] + LV + 4)                                 # descente sur la façade
    e3 = (cell(4, 8)[0] + 6, cell(4, 8)[1] + 6)                  # flaque
    side = (cell(8, 3)[0] + 8, cell(8, 3)[1] - LV + 6)
    organism(
        blobs=[(pcx - 2, pcy, 5.0), (pcx + 4, pcy + 1, 3.6), (pcx - 6, pcy + 2, 3.0), (e3[0], e3[1], 3.0)],
        cords=[([(pcx, pcy + 3), (pcx - 2, e1[1]), e1, e2, (e2[0] + 2, e2[1] + 10), e3], 2.2, 1.7),
               ([(pcx + 6, pcy), (pcx + 22, pcy - 2), side], 1.9, 1.2),
               ([(e3[0], e3[1]), (e3[0] + 30, e3[1] + 4), (cell(7, 9)[0] + 4, cell(7, 9)[1] + 4)], 1.6, 1.0)],
        front=[(side[0], side[1], 0.2, 9), (cell(7, 9)[0] + 4, cell(7, 9)[1] + 4, 0.1, 8),
               (pcx - 10, pcy - 2, 3.3, 6)],
    )
    target_bracket(8, 9)
    reflections()
    # lumières motivées
    neon(4, 4, 4)
    neon(12, 9, 4)
    neon(15, 4, 3)
    LIGHTS.append((pcx, pcy, 80, P["mag"] * 0.7 + P["amber"] * 0.4, 1.1))      # organisme
    LIGHTS.append((e3[0], e3[1] - 6, 50, P["mag"], 0.7))
    LIGHTS.append((cell(11, 1)[0], cell(11, 1)[1] - 20, 50, P["amber"], 0.8))     # incubateur
    LIGHTS.append((cell(5, 1)[0] + 20, cell(5, 1)[1] - 15, 55, P["cyan"], 0.6))   # hotte 1
    LIGHTS.append((cell(19, 1)[0] + 20, cell(19, 1)[1] - 15, 55, P["cyan"], 0.6)) # hotte 2
    LIGHTS.append((cell(11, 0)[0] + 10, top + 6, 40, P["green"], 0.5))            # sortie de secours
    LIGHTS.append((e3[0], e3[1], 45, P["mag"], 0.5))                              # reflet magenta flaque
    LIGHTS.append((cell(12, 8)[0], cell(12, 8)[1] - 20, 50, P["mag"] * 0.8, 0.4))  # écran magenta
    return top


def foreground():
    """Silhouettes d'avant-plan (étagère et chariot très proches de la caméra) : profondeur."""
    for (x0, x1, h, rim) in ((0, 70, 64, P["cyan_d"]), (W - 86, W, 52, P["mag_d"])):
        y1 = H
        rect(x0, y1 - h, x1, y1, P["void"])
        for k in range(3):
            hline(x0, x1, y1 - h + 14 + k * 16, P["ink"])
        hline(x0, x1, y1 - h, rim, rim * 0.8)
        vline(x1 - 1 if x0 == 0 else x0, y1 - h, y1, rim * 0.7)
        for k in range(6):
            fx = x0 + 6 + k * 10
            if fx < x1 - 4:
                rect(fx, y1 - h - 6 + (k % 2) * 2, fx + 4, y1 - h, P["ink"])
                put(fx + 1, y1 - h - 5 + (k % 2) * 2, rim, rim * 0.6)
        unlit[y1 - h - 8:y1, x0:x1] = True


def render(out_path, scale=4):
    top = compose()
    foreground()
    lit = lighting()
    lit += shafts(top)
    # bloom : flou de l'émission, ajouté et légèrement quantifié
    e = Image.fromarray((np.clip(emi, 0, 1) * 255).astype(np.uint8))
    glow = np.asarray(e.filter(ImageFilter.GaussianBlur(4)), float) / 255.0
    glow2 = np.asarray(e.filter(ImageFilter.GaussianBlur(12)), float) / 255.0
    lit = lit + emi * 0.3 + glow * 0.6 + glow2 * 0.7
    # vignettage + étalonnage (ombres vers le violet, hautes lumières vers le cyan)
    yy, xx = np.mgrid[0:H, 0:W]
    r2 = ((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2
    lit *= (1 - 0.35 * np.clip(r2 - 0.3, 0, 1))[..., None]
    lum = lit.mean(axis=2, keepdims=True)
    lit = lit + (1 - np.clip(lum * 3, 0, 1)) * np.array([0.02, 0.0, 0.05])
    img = Image.fromarray((np.clip(lit, 0, 1) ** (1 / 1.1) * 255).astype(np.uint8))
    # palette restreinte commune : cohérence « pixel art »
    img = img.quantize(colors=160, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE).convert("RGB")
    img.save(out_path.replace(".png", "_native.png"))
    img.resize((W * scale, H * scale), Image.NEAREST).save(out_path)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "mockup.png"
    sc = int(sys.argv[sys.argv.index("--scale") + 1]) if "--scale" in sys.argv else 4
    render(out, sc)
    print("ok", out)
