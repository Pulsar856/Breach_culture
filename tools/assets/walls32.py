"""Murs du fond (toiles de fond) et textures de cases, dessinés en natif 32 px par case.

Murs : 24 cases de large (768 px). Le pied du mur (bas de la toile) est au ras du sol, derrière
la rangée 0 ; le décor posé sur la rangée 0 en masque le bas : le détail utile est en hauteur
(fenêtres, câbles, néons, tuyaux, tableau blanc).
"""
import random

import numpy as np

from art32 import (BLINK, BREATHE, C, Canvas, FLICKER, FRONT, SCREEN, STEADY, TOP, ramp, text)
from props32 import led, screen

WALL_W = 24 * 32


def _cables(cv, x0, x1, y, rng, colors=("1e8fb8", "ff4fb8", "e9cf72", "6c3fb0", "4dff9a", "272250")):
    """Chemin de câbles : goulotte grillagée + câbles qui pendent en chaînette."""
    cv.rect(x0, y, x1, y + 4, "343a62")
    cv.hline(x0, x1, y, "8d9cc8")
    for xx in range(x0, x1, 6):
        cv.vline(xx, y + 1, y + 4, "1c1636")
    for _ in range(14):
        a = rng.randint(x0, x1 - 40)
        b = a + rng.randint(30, 110)
        b = min(b, x1 - 1)
        sag = rng.randint(3, 12)
        col = rng.choice(colors)
        for xx in range(a, b):
            t = (xx - a) / max(b - a, 1)
            yy = y + 4 + int(sag * 4 * t * (1 - t))
            cv.px(xx, yy, col)
            if col in ("ff4fb8", "1e8fb8", "4dff9a") and rng.random() < 0.04:
                cv.px(xx, yy, col, e=C(col) * 1.2, ec=BLINK)   # fibres optiques : points lumineux


def _window(cv, x0, y0, x1, y1, rng, moon=False):
    """Fenêtre de nuit : ciel bleu nuit, immeubles lointains éclairés, stores à lamelles."""
    cv.rect(x0 - 2, y0 - 2, x1 + 2, y1 + 3, "4b5585")
    cv.hline(x0 - 2, x1 + 2, y0 - 2, "a9bde0")
    cv.hline(x0 - 2, x1 + 2, y1 + 2, "8d9cc8", n=TOP)
    cv.grad(x0, y0, x1, y1, "moon", 0.42, 0.12, emit=0.35, ec=BREATHE)
    if moon:
        cx, cy = x0 + (x1 - x0) * 0.72, y0 + 8
        cv.ellipse(cx, cy, 5, 5, "c8d8ff", e=C("c8d8ff") * 1.2, ec=BREATHE)
        cv.ellipse(cx + 1.5, cy - 1, 4, 4, "7fb0e8", e=C("7fb0e8") * 0.6, ec=BREATHE)
    xx = x0
    while xx < x1:                                         # silhouettes d'immeubles
        bw = rng.randint(6, 14)
        bh = rng.randint(6, (y1 - y0) // 2 + 4)
        cv.rect(xx, y1 - bh, min(xx + bw, x1), y1, "1c1636")
        for wy in range(y1 - bh + 2, y1 - 1, 3):
            for wx in range(xx + 1, min(xx + bw, x1) - 1, 2):
                if rng.random() < 0.22:
                    cc = rng.choice(("ffb35a", "ffd9a0", "3ff0ff", "ff9ad6"))
                    cv.px(wx, wy, cc, e=C(cc) * 0.9, ec=BLINK if rng.random() < 0.08 else STEADY)
        xx += bw
    for yy in range(y0, y0 + (y1 - y0) // 3, 3):           # store à moitié baissé
        cv.hline(x0, x1, yy, "8d9cc8")
        cv.hline(x0, x1, yy + 1, "5a5f96")
    cv.vline((x0 + x1) // 2, y0, y1, "4b5585")             # meneau
    for t in range(14):                                     # reflet
        cv.px(x0 + 4 + t, y1 - 3 - t, "c8d8ff", e=C("c8d8ff") * 0.3, ec=BREATHE)


def _neon_fixture(cv, x0, x1, y, color, ec=STEADY):
    cv.rect(x0 - 2, y - 2, x1 + 2, y + 3, "272250")
    cv.hline(x0 - 2, x1 + 2, y - 2, "6f7fb0")
    cv.hline(x0, x1, y, "f2f6ff", e=C(color) * 2.2, ec=ec)
    cv.hline(x0, x1, y + 1, color, e=C(color) * 1.4, ec=ec)
    cv.hline(x0 + 2, x1 - 2, y + 3, color, e=C(color) * 0.35, ec=ec)    # halo sur le mur


def _pipe(cv, x0, x1, y, r=3, rmp="steel"):
    rr = ramp(rmp)
    for k in range(r * 2):
        t = 1 - abs(k - r * 0.6) / (r * 2)
        cv.hline(x0, x1, y + k, rr[int(np.clip(t, 0, 1) * (len(rr) - 1))])
    for xx in range(x0 + 20, x1, 96):                       # colliers
        cv.rect(xx, y - 1, xx + 3, y + r * 2 + 1, "272250")


def back_wall():
    h = 128
    cv = Canvas(WALL_W, h)
    rng = random.Random(31)
    yb = h
    # mur : panneaux, dégradé (plus sombre en bas, lumière des néons en haut)
    cv.grad(0, 0, WALL_W, yb, "wall", 0.62, 0.22)
    for xx in range(0, WALL_W, 64):
        cv.vline(xx, 22, yb - 6, "1c1636")
        cv.vline(xx + 1, 22, yb - 6, "443c72")
    cv.rect(0, yb - 6, WALL_W, yb, "120d24")                  # plinthe
    cv.hline(0, WALL_W, yb - 6, "443c72")
    # goulotte électrique + prises
    cv.rect(0, yb - 52, WALL_W, yb - 46, "4b5585")
    cv.hline(0, WALL_W, yb - 52, "a9bde0")
    for xx in range(24, WALL_W, 80):
        cv.rect(xx, yb - 51, xx + 7, yb - 47, "d6e2f5")
        led(cv, xx + 8, yb - 50, "ff4a5a" if (xx // 80) % 3 == 0 else "4dff9a", ec=BREATHE)
    # fenêtres hautes, tableau blanc, panneau de liège, horloge, sortie de secours
    _window(cv, 6 * 32 + 6, 30, 8 * 32 - 2, 62, rng, moon=True)
    _window(cv, 21 * 32 + 4, 30, 23 * 32 + 26, 62, rng)
    wx0, wx1, wy0, wy1 = 14 * 32 - 8, 16 * 32 - 2, 32, 66    # tableau blanc
    cv.rect(wx0 - 2, wy0 - 2, wx1 + 2, wy1 + 3, "6f7fb0")
    cv.grad(wx0, wy0, wx1, wy1, "enamel", 0.82, 0.62)
    for k in range(5):                                       # boîtes de Pétri griffonnées + flèches
        cx, cy = wx0 + 10 + k * 13, wy0 + 12 + (k % 2) * 8
        cv.ellipse(cx, cy, 5, 4, "1e8fb8")
        cv.ellipse(cx, cy, 4, 3, "d6e2f5")
        cv.px(cx - 1, cy, "c2459a")
        cv.px(cx + 1, cy + 1, "c2459a")
        if k < 4:
            cv.line(cx + 6, cy, cx + 8, cy + (4 if k % 2 == 0 else -4), "a3283a")
    for k in range(3):
        cv.hline(wx0 + 6, wx0 + 6 + rng.randint(20, 50), wy1 - 10 + k * 3, "3f62a8")
    cv.hline(wx0, wx1, wy1 + 2, "4b5585", n=TOP)
    cv.rect(wx0 + 8, wy1 + 1, wx0 + 14, wy1 + 2, "a3283a", n=TOP)   # feutres
    cv.rect(wx0 + 16, wy1 + 1, wx0 + 22, wy1 + 2, "1e8fb8", n=TOP)
    cx0, cy0 = 1 * 32 + 4, 34                                 # liège + post-it
    cv.rect(cx0, cy0, cx0 + 52, cy0 + 30, "8a4a28")
    cv.rect(cx0 + 1, cy0 + 1, cx0 + 51, cy0 + 29, "b8642e")
    for k in range(7):
        px_, py_ = cx0 + 3 + (k * 7) % 44, cy0 + 3 + (k * 11) % 20
        cc = rng.choice(("e9cf72", "ff9ad6", "a8fbff", "ded6c4"))
        cv.rect(px_, py_, px_ + 6, py_ + 6, cc)
        cv.hline(px_ + 1, px_ + 5, py_ + 2, "5b3a8e")
        cv.px(px_ + 3, py_, "a3283a")
    cv.ellipse(11 * 32 + 16, 44, 7, 7, "d6e2f5")               # horloge (3 h 17)
    cv.ellipse(11 * 32 + 16, 44, 6, 6, "f2f6ff")
    cv.line(11 * 32 + 16, 44, 11 * 32 + 20, 44, "120d24")
    cv.line(11 * 32 + 16, 44, 11 * 32 + 17, 39, "120d24")
    cv.px(11 * 32 + 16, 44, "a3283a")
    ex = 10 * 32 + 4                                         # sortie de secours
    cv.rect(ex, 8, ex + 22, 17, "1f8a5a", e=C("1f8a5a") * 1.4, ec=BREATHE)
    cv.rect(ex + 2, 10, ex + 20, 15, "4dff9a", e=C("4dff9a") * 1.6, ec=BREATHE)
    cv.rect(ex + 4, 11, ex + 7, 14, "f2f6ff", e=C("f2f6ff") * 1.4, ec=BREATHE)
    cv.line(ex + 10, 12, ex + 17, 12, "1f8a5a")
    # affiches : danger biologique, protocole
    for px_, kind in ((9 * 32 + 6, "bio"), (17 * 32 + 12, "doc"), (19 * 32 + 20, "doc")):
        cv.rect(px_, 34, px_ + 16, 56, "ded6c4")
        if kind == "bio":
            cv.rect(px_ + 2, 36, px_ + 14, 48, "e9cf72")
            cv.ellipse(px_ + 8, 42, 3, 3, "a3283a")
            cv.px(px_ + 8, 42, "e9cf72")
        else:
            for k in range(6):
                cv.hline(px_ + 2, px_ + 2 + rng.randint(6, 12), 37 + k * 3, "5b3a8e")
            cv.rect(px_ + 10, 50, px_ + 14, 54, "1e8fb8")
    # écran mural (moniteur de suivi) près de la baie
    cv.rect(12 * 32 + 6, 30, 13 * 32 + 22, 54, "272250")
    screen(cv, 12 * 32 + 8, 32, 13 * 32 + 20, 52, "teal", "graph", seed=13)
    # haut : chemin de câbles, tuyaux, réglettes néon
    _cables(cv, 0, WALL_W, 18, rng)
    _pipe(cv, 0, WALL_W, 6, 3, "steel")
    _pipe(cv, 0, WALL_W, 13, 2, "violet")
    cv.rect(0, 0, WALL_W, 5, "120d24")
    for (a, b, col, ec) in ((2 * 32, 4 * 32, "a8fbff", STEADY), (7 * 32 + 8, 9 * 32, "c8d8ff", STEADY),
                            (13 * 32, 15 * 32, "a8fbff", FLICKER), (18 * 32, 20 * 32, "ff9ad6", STEADY)):
        _neon_fixture(cv, a, b, 3, col, ec)
    # bandeau LED magenta bas (lueur au ras du sol côté gauche)
    cv.hline(0, 3 * 32, yb - 8, "ff4fb8", e=C("ff4fb8") * 1.2, ec=BREATHE)
    cv.outline()
    return cv, (0, h)


def cold_wall():
    h = 60
    cv = Canvas(WALL_W, h)
    rng = random.Random(41)
    yb = h
    cv.grad(0, 0, WALL_W, yb, "moon", 0.5, 0.22)
    for xx in range(0, WALL_W, 24):                          # panneaux isothermes
        cv.vline(xx, 6, yb, "1c1636")
        cv.vline(xx + 1, 6, yb, "7fb0e8")
    for yy in range(16, yb, 10):
        cv.hline(0, WALL_W, yy, "2b3f7a")
    cv.rect(0, 0, WALL_W, 6, "272250")
    cv.hline(0, WALL_W, 0, "a9bde0")
    # tuyau frigorifique givré
    _pipe(cv, 0, WALL_W, 8, 2, "enamel")
    for xx in range(0, WALL_W):
        if rng.random() < 0.35:
            cv.px(xx, 12, "f2f6ff")
        if rng.random() < 0.06:                              # stalactites de givre
            for k in range(rng.randint(1, 4)):
                cv.px(xx, 13 + k, "c8d8ff" if k else "f2f6ff")
    # porte à lanières (centre)
    dx = 10 * 32
    cv.rect(dx - 3, 14, dx + 68, yb, "4b5585")
    cv.hline(dx - 3, dx + 68, 14, "d6e2f5")
    cv.rect(dx, 17, dx + 65, yb, "0f2f3f")
    for x in range(dx + 1, dx + 65, 5):
        cv.grad(x, 18, x + 4, yb - 1, "glass", 0.7, 0.35, emit=0.25, ec=BREATHE)
        cv.vline(x, 18, yb - 1, "a8fbff", e=C("a8fbff") * 0.4, ec=BREATHE)
    # afficheur de température, voyants
    tx = 6 * 32
    cv.rect(tx, 22, tx + 26, 34, "0b0814")
    text(cv, tx + 2, 25, "-20", "3ff0ff", e=C("3ff0ff") * 1.6)
    led(cv, tx + 22, 24, "4dff9a", ec=BREATHE)
    led(cv, tx + 22, 29, "ffb35a", ec=BLINK)
    # évaporateur : ventilateurs, lueur cyan
    ex = 16 * 32
    cv.rect(ex, 18, ex + 90, 40, "343a62")
    cv.hline(ex, ex + 90, 18, "a9bde0")
    for k in range(3):
        cx = ex + 15 + k * 30
        cv.ellipse(cx, 29, 10, 9, "1c1636")
        cv.ellipse(cx, 29, 8, 7, "174a5a", e=C("174a5a") * 0.5, ec=SCREEN)
        cv.line(cx - 6, 29, cx + 6, 29, "6fe0d0")
        cv.line(cx, 23, cx, 35, "6fe0d0")
        cv.ellipse(cx, 29, 2, 2, "a9bde0")
    for xx in range(ex, ex + 90):
        if rng.random() < 0.5:
            cv.px(xx, 40 + rng.randint(0, 2), "f2f6ff")
    # néons froids
    for a in (2 * 32, 4 * 32 + 16, 21 * 32):
        _neon_fixture(cv, a, a + 40, 3, "a8fbff", FLICKER if a == 21 * 32 else STEADY)
    # givre irrégulier en pied de mur
    for xx in range(WALL_W):
        hh = 2 + int(3 * abs(np.sin(xx * 0.37)) + rng.random() * 3)
        for k in range(hh):
            cv.px(xx, yb - 1 - k, "f2f6ff" if k > hh - 2 or rng.random() < 0.3 else "c8d8ff", n=TOP)
    # panneau « chambre froide »
    cv.rect(2 * 32, 22, 3 * 32 + 20, 34, "1e8fb8")
    cv.rect(2 * 32 + 2, 24, 3 * 32 + 18, 32, "f2f6ff")
    text(cv, 2 * 32 + 6, 26, "-20C", "16507a")
    return cv, (0, h)


# =============================================================================================
#  Textures de cases (32 × 32 ; floor_panels = 4 variantes côte à côte)
# =============================================================================================

def _tile(w=32, h=32):
    return Canvas(w, h)


def floor_panels():
    cv = _tile(128, 32)
    rng = random.Random(5)
    for v in range(4):
        x0 = v * 32
        cv.grad(x0, 0, x0 + 32, 32, ["2a1846", "3a3466", "443c72", "4b5585", "5a5f96"], 0.6, 0.45, n=TOP)
        # dalle de vinyle 2×2 : joints sombres, biseau clair en haut à gauche
        for k in (0, 16):
            cv.hline(x0, x0 + 32, k, "272250", n=TOP)
            cv.vline(x0 + k, 0, 32, "272250", n=TOP)
            cv.hline(x0 + 1, x0 + 32, k + 1, "5a5f96", n=TOP)
            cv.vline(x0 + k + 1, 1, 32, "4b5585", n=TOP)
            cv.hline(x0 + 1, x0 + 32, (k + 15) % 32, "2a1846", n=TOP)
        for _ in range(26):                                   # mouchetis
            cv.px(x0 + rng.randint(0, 31), rng.randint(0, 31), rng.choice(("3a3466", "6f7fb0", "443c72")), n=TOP)
        if v == 1:                                            # rayure / trace de chariot
            for k in range(18):
                cv.px(x0 + 6 + k, 22 + k // 6, "6f7fb0", n=TOP)
        if v == 2:                                            # siphon de sol
            cv.ellipse(x0 + 24, 24, 5, 4, "272250", n=TOP)
            cv.ellipse(x0 + 24, 24, 4, 3, "4b5585", n=TOP)
            for k in range(-3, 4, 2):
                cv.hline(x0 + 21, x0 + 28, 24 + k // 2, "1c1636", n=TOP)
        if v == 3:                                            # couvre-câble au sol, LED de balisage
            cv.rect(x0, 9, x0 + 32, 12, "343a62", n=TOP)
            cv.hline(x0, x0 + 32, 9, "8d9cc8", n=TOP)
            cv.px(x0 + 10, 10, "3ff0ff", n=TOP)
    return cv


def bench_top():
    cv = _tile()
    rng = random.Random(6)
    cv.grad(0, 0, 32, 32, ["1c1636", "272250", "343a62", "3a3466", "4b5585"], 0.55, 0.42, n=TOP)
    for _ in range(40):
        cv.px(rng.randint(0, 31), rng.randint(0, 31), rng.choice(("4b5585", "1c1636", "443c72")), n=TOP)
    for t in range(10):                                       # reflet du néon sur la résine
        cv.px(4 + t * 2, 6 + t, "6f7fb0", n=TOP)
    return cv


def bench_front():
    cv = _tile()
    cv.rect(0, 0, 32, 32, "1c1636")
    cv.vline(0, 0, 32, "0b0814")
    cv.grad(3, 3, 30, 26, ["1c1636", "272250", "2a1846", "343a62"], 0.65, 0.35)
    cv.hline(3, 30, 3, "443c72")
    cv.vline(3, 3, 26, "443c72")
    cv.rect(12, 6, 20, 8, "8d9cc8")                            # poignée
    cv.hline(12, 20, 6, "d6e2f5")
    cv.rect(0, 0, 32, 2, "4b5585")
    cv.hline(0, 32, 0, "a9bde0")
    cv.rect(0, 27, 32, 32, "0b0814")                          # plinthe en retrait
    return cv


def agar():
    cv = _tile()
    rng = random.Random(7)
    cv.grad(0, 0, 32, 32, ["b08f3a", "e9cf72", "fff1b0"], 0.6, 0.45, n=TOP)
    for _ in range(9):                                        # colonies : point + halo
        x, y = rng.randint(2, 29), rng.randint(2, 29)
        cv.px(x, y, "b08f3a", n=TOP)
        cv.px(x + 1, y, "fff1b0", n=TOP)
    for t in range(8):                                        # reflet du gel
        cv.px(5 + t, 4 + t // 3, "fff1b0", n=TOP)
    cv.px(6, 5, "f2f6ff", n=TOP)
    return cv


def paper():
    cv = _tile()
    rng = random.Random(8)
    cv.rect(0, 0, 32, 32, "ded6c4", n=TOP)
    for y in range(3, 32, 4):
        cv.hline(0, 32, y, "a9bde0", n=TOP)
    cv.vline(6, 0, 32, "a3283a", n=TOP)
    for k in range(5):                                        # écriture
        cv.hline(9, 9 + rng.randint(8, 20), 2 + k * 4, "5b3a8e", n=TOP)
    for _ in range(10):
        cv.px(rng.randint(0, 31), rng.randint(0, 31), "a69c8c", n=TOP)
    return cv


def starch():
    cv = _tile()
    rng = random.Random(9)
    cv.grad(0, 0, 32, 32, ["a69c8c", "ded6c4", "f2f6ff"], 0.55, 0.5, n=TOP)
    for _ in range(70):
        cv.px(rng.randint(0, 31), rng.randint(0, 31), rng.choice(("f2f6ff", "a69c8c", "ded6c4")), n=TOP)
    return cv


def condensation():
    cv = _tile()
    rng = random.Random(10)
    cv.grad(0, 0, 32, 32, ["16507a", "1e8fb8", "2cc4e0"], 0.4, 0.25, n=TOP)
    for _ in range(9):                                        # gouttes
        x, y = rng.randint(1, 29), rng.randint(1, 29)
        cv.px(x, y, "a8fbff", n=TOP)
        cv.px(x + 1, y, "3ff0ff", n=TOP)
        cv.px(x, y + 1, "2cc4e0", n=TOP)
        cv.px(x + 1, y + 1, "16507a", n=TOP)
    for t in range(12):
        cv.px(18 + t // 2, 4 + t, "2cc4e0", n=TOP)
    return cv


def frost():
    cv = _tile()
    rng = random.Random(11)
    cv.grad(0, 0, 32, 32, ["6f7fb0", "8d9cc8", "a9bde0"], 0.4, 0.3, n=TOP)
    for _ in range(40):
        cv.px(rng.randint(0, 31), rng.randint(0, 31), rng.choice(("c8d8ff", "f2f6ff", "a9bde0")), n=TOP)
    for _ in range(4):                                        # cristaux en étoile
        x, y = rng.randint(3, 28), rng.randint(3, 28)
        for d in range(-2, 3):
            cv.px(x + d, y, "f2f6ff", n=TOP)
            cv.px(x, y + d, "f2f6ff", n=TOP)
        cv.px(x - 1, y - 1, "c8d8ff", n=TOP)
        cv.px(x + 1, y + 1, "c8d8ff", n=TOP)
    return cv


def cold_floor():
    cv = _tile()
    rng = random.Random(12)
    cv.grad(0, 0, 32, 32, ["272250", "343a62", "3f62a8"], 0.45, 0.35, n=TOP)
    for y in range(2, 32, 6):                                 # tôle larmée
        for x in range((y // 6) % 2 * 3 + 1, 32, 6):
            cv.px(x, y, "6f7fb0", n=TOP)
            cv.px(x + 1, y + 1, "6f7fb0", n=TOP)
            cv.px(x + 1, y, "1c1636", n=TOP)
    cv.hline(0, 32, 0, "1c1636", n=TOP)
    cv.vline(0, 0, 32, "1c1636", n=TOP)
    for _ in range(14):
        cv.px(rng.randint(0, 31), rng.randint(0, 31), rng.choice(("c8d8ff", "a9bde0")), n=TOP)
    return cv


def floor_grate():
    cv = _tile()
    cv.rect(0, 0, 32, 32, "6f7fb0", n=TOP)
    for y in range(0, 32, 4):
        for x in range(0, 32, 4):
            cv.rect(x + 1, y + 1, x + 3, y + 3, "1c1636", n=TOP)
            cv.px(x + 1, y + 1, "0b0814", n=TOP)
            cv.px(x + 3, y + 3, "a9bde0", n=TOP)
    cv.hline(0, 32, 0, "a9bde0", n=TOP)
    return cv


def hazard():
    cv = _tile()
    for y in range(32):
        for x in range(32):
            on = ((x + y) // 8) % 2 == 0
            cv.px(x, y, "e9cf72" if on else "1c1636", n=TOP)
    for y in range(0, 32, 4):
        cv.hline(0, 32, y, "b08f3a" if y % 8 == 0 else "272250", n=TOP)
    return cv


def wall():
    cv = _tile()
    cv.grad(0, 0, 32, 32, ["1c1636", "272250", "343a62"], 0.6, 0.4, n=TOP)
    cv.hline(0, 32, 0, "4b5585", n=TOP)
    cv.hline(0, 32, 31, "120d24", n=TOP)
    return cv


TILES = {
    "floor_panels": floor_panels, "bench_top": bench_top, "bench_front": bench_front, "agar": agar,
    "paper": paper, "starch": starch, "condensation": condensation, "frost": frost,
    "cold_floor": cold_floor, "floor_grate": floor_grate, "hazard": hazard, "wall": wall,
}
WALLS = {"back_wall": back_wall, "cold_wall": cold_wall}
