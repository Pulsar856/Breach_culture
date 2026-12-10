"""Objets du labo dessinés à la main (par code) en natif 32 px par case.

Chaque fonction renvoie (toile, (ax, ay)) : (ax, ay) = pied avant-gauche de l'objet dans la toile.
Les tailles suivent les échelles de art32 (U = 32 px de large par case, DZ/HY = 23 px).
Dessin original pour Breach Culture : rien n'est repris d'un jeu ou d'un pack existant.
"""
import random

import numpy as np

from art32 import (BLINK, BREATHE, C, Canvas, FLICKER, FRONT, LEFT, RIGHT, SCREEN, STEADY, TOP, R,
                   ramp, text)

M = 4   # marge autour de l'objet (contour, débords)


def mk(w, h):
    cv = Canvas(w + 2 * M, h + 2 * M)
    return cv, M, h + M


def finish(cv, x, yb, w):
    cv.ao_floor(yb, x, x + w)
    cv.outline()
    return cv, (x, yb)


def screen(cv, x0, y0, x1, y1, base="cyan", kind="graph", seed=1, ec=SCREEN, energy=1.0):
    """Écran allumé : fond tramé, courbe ou lignes de texte, liseré sombre."""
    rng = random.Random(seed)
    rr = ramp(base)
    cv.rect(x0 - 1, y0 - 1, x1 + 1, y1 + 1, "0b0814")
    cv.grad(x0, y0, x1, y1, base, 0.38, 0.2, emit=0.55 * energy, ec=ec, dither=0.0)
    w, h = x1 - x0, y1 - y0
    if kind == "graph":
        yv = y0 + h // 2
        for x in range(x0 + 1, x1 - 1):
            yv = int(np.clip(yv + rng.choice((-1, 0, 0, 1)), y0 + 1, y1 - 2))
            cv.px(x, yv, rr[-1], e=rr[-1] * energy, ec=ec)
            if yv + 1 < y1:
                cv.px(x, yv + 1, rr[-2], e=rr[-2] * 0.8 * energy, ec=ec)
    elif kind == "text":
        for yy in range(y0 + 1, y1 - 1, 2):
            ln = rng.randint(w // 3, w - 2)
            cv.hline(x0 + 1, x0 + 1 + ln, yy, rr[-2], e=rr[-2] * energy, ec=ec)
    elif kind == "bars":
        for xx in range(x0 + 1, x1 - 1, 2):
            hh = rng.randint(1, h - 2)
            cv.vline(xx, y1 - 1 - hh, y1 - 1, rr[-2], e=rr[-2] * energy, ec=ec)
    elif kind == "dna":
        for xx in range(x0 + 1, x1 - 1, 1):
            if xx % 3 == 0:
                continue
            a = int(round((np.sin(xx * 0.7) * 0.5 + 0.5) * (h - 3)))
            b = int(round((np.sin(xx * 0.7 + 3.1) * 0.5 + 0.5) * (h - 3)))
            cv.px(xx, y0 + 1 + a, rr[-1], e=rr[-1] * energy, ec=ec)
            cv.px(xx, y0 + 1 + b, "ff4fb8", e=C("ff4fb8") * energy, ec=ec)
    cv.hline(x0, x1, y0, rr[-1], e=rr[-1] * 0.6 * energy, ec=ec)   # reflet de dalle


def led(cv, x, y, color, ec=BLINK, big=False):
    cv.px(x, y, color, e=C(color) * 1.6, ec=ec)
    if big:
        cv.px(x + 1, y, color, e=C(color) * 1.6, ec=ec)


def bottle(cv, x, yb, w, h, liquid, glow=0.0, neck=2, cap=None):
    """Flacon de réactif : verre sombre, liquide coloré (éventuellement luminescent), bouchon."""
    lr = ramp(liquid)
    cv.cylinder(x, yb, w, h, "glass", t_lo=0.1, t_hi=0.6)
    lv = yb - max(2, int(h * 0.65))
    m = cv.box_mask(x + 1, lv, x + w - 1, yb - 1)
    u = (cv.xx + 0.5 - x) / w
    cv.shade(m, 0.45 + 0.35 * (1 - np.abs(u - 0.4) * 2), liquid, FRONT, emit=glow, ec=BREATHE)
    cv.hline(x + 1, x + w - 1, lv, lr[-1], e=lr[-1] * glow if glow else None, ec=BREATHE)
    nx = x + (w - neck) // 2
    cv.rect(nx, yb - h - 3, nx + neck, yb - h, "1f6e78")
    cv.rect(nx - 1, yb - h - 5, nx + neck + 1, yb - h - 3, cap or "4b5585")
    cv.vline(x + 1, yb - h + 1, lv, "a8fbff")   # reflet du verre


def erlen(cv, x, yb, w, liquid, glow=0.0):
    """Erlenmeyer : base large, col étroit."""
    h = int(w * 1.3)
    for k in range(h):
        y = yb - 1 - k
        half = max(1, int(w / 2 * (1 - k / h) + 0.5)) if k < h - 3 else 1
        cx = x + w // 2
        filled = k < h * 0.45
        for xx in range(cx - half, cx + half):
            if filled:
                t = 0.5 + 0.4 * (1 - abs(xx - cx + 1) / max(half, 1))
                rr = ramp(liquid)
                cc = rr[int(t * (len(rr) - 1))]
                cv.px(xx, y, cc, e=cc * glow if glow else None, ec=BREATHE)
            else:
                cv.px(xx, y, "174a5a" if xx != cx - half else "6fe0d0")
    cv.rect(x + w // 2 - 1, yb - h - 2, x + w // 2 + 1, yb - h, "8d9cc8")


# =============================================================================================
#  Grands appareils
# =============================================================================================

def fume_hood():
    w, h = 96, 118
    cv, x, yb = mk(w, h)
    rng = random.Random(11)
    # meuble bas : deux portes, plinthe
    cv.block(x, yb, w, 30, 0, "steel", t_front=(0.5, 0.32))
    cv.rect(x + 2, yb - 3, x + w - 2, yb, "120d24")
    for dx in (0, w // 2):
        cv.grad(x + dx + 4, yb - 26, x + dx + w // 2 - 3, yb - 6, "steel", 0.42, 0.3)
        cv.hline(x + dx + 4, x + dx + w // 2 - 3, yb - 27, "6f7fb0")
        cv.rect(x + dx + w // 2 - 10, yb - 23, x + dx + w // 2 - 6, yb - 22, "a9bde0")
    cv.vline(x + w // 2, yb - 28, yb - 3, "120d24")
    # plan de travail (débord)
    cv.block(x - 1, yb - 30, w + 2, 4, 3, "steel", t_front=(0.75, 0.6), t_top=(0.8, 0.9))
    # corps de la hotte : montants, verre, bandeau
    top_glass, bot_glass = yb - 92, yb - 37
    cv.block(x, yb - 34, w, 66, 14, "enamel", t_front=(0.5, 0.35), t_top=(0.62, 0.75))
    # intérieur éclairé (paroi du fond cyan, plus claire en haut)
    ix0, ix1 = x + 7, x + w - 7
    cv.grad(ix0, top_glass, ix1, bot_glass, "teal", 0.85, 0.35, emit=0.45, ec=BREATHE)
    for yy in range(top_glass + 4, bot_glass, 6):        # fentes du déflecteur
        cv.hline(ix0 + 3, ix1 - 3, yy, "1f6e78", e=C("1f6e78") * 0.3, ec=BREATHE)
    cv.hline(ix0, ix1, top_glass, "a8fbff", e=C("a8fbff") * 1.4, ec=FLICKER)   # réglette
    cv.hline(ix0, ix1, top_glass + 1, "6fe0d0", e=C("6fe0d0") * 0.9, ec=FLICKER)
    # matériel dans la hotte (silhouettes à contre-jour)
    bottle(cv, ix0 + 6, bot_glass, 6, 12, "amber", glow=0.4)
    bottle(cv, ix0 + 14, bot_glass, 5, 9, "mag", glow=0.6)
    erlen(cv, ix0 + 24, bot_glass, 9, "green", glow=0.7)
    cv.rect(ix0 + 40, bot_glass - 6, ix0 + 60, bot_glass, "272250")      # portoir
    for k in range(5):
        cc = ["3ff0ff", "ff4fb8", "e9cf72", "4dff9a", "ff4fb8"][k]
        cv.rect(ix0 + 41 + k * 4, bot_glass - 11, ix0 + 43 + k * 4, bot_glass - 5, "6fe0d0")
        cv.rect(ix0 + 41 + k * 4, bot_glass - 12, ix0 + 43 + k * 4, bot_glass - 10, cc, e=C(cc) * 0.6, ec=BREATHE)
    cv.hline(ix0 + 40, ix0 + 60, bot_glass - 6, "4b5585")
    bottle(cv, ix1 - 12, bot_glass, 7, 16, "cyan", glow=0.5, cap="ff4fb8")
    # vitre : reflets diagonaux
    for k, off in enumerate((8, 13, 46, 50)):
        for t in range(0, 40 - k * 6):
            xx, yy = ix0 + off + t // 2, top_glass + 3 + t
            if ix0 < xx < ix1 and yy < bot_glass - 2:
                cv.px(xx, yy, "a8fbff", e=C("a8fbff") * 0.35, ec=BREATHE)
    # cadre et guillotine
    cv.rect(x, top_glass - 1, x + 7, bot_glass + 3, "5a5f96")
    cv.rect(x + w - 7, top_glass - 1, x + w, bot_glass + 3, "4b5585")
    cv.vline(x, top_glass - 1, bot_glass + 3, "8d9cc8", n=LEFT)
    cv.vline(x + 6, top_glass, bot_glass + 3, "343a62")
    cv.vline(x + w - 7, top_glass, bot_glass + 3, "6f7fb0")
    cv.rect(ix0, bot_glass - 1, ix1, bot_glass + 3, "4b5585")
    cv.hline(ix0, ix1, bot_glass - 1, "a9bde0")
    cv.rect(ix0 + 20, bot_glass + 1, ix1 - 20, bot_glass + 2, "d6e2f5")   # poignée
    # bandeau : afficheur de débit + voyants
    by = top_glass - 18
    cv.rect(x + 1, by, x + w - 1, top_glass - 1, "343a62")
    cv.hline(x + 1, x + w - 1, by, "8d9cc8")
    cv.rect(x + 8, by + 4, x + 30, by + 13, "0b0814")
    text(cv, x + 10, by + 6, "0.48", "4dff9a", e=C("4dff9a") * 1.3, ec=STEADY)
    led(cv, x + 36, by + 6, "4dff9a", ec=BREATHE)
    led(cv, x + 36, by + 10, "ff4a5a", ec=BLINK)
    for k in range(6):                                       # grille d'extraction
        cv.hline(x + 50, x + w - 8, by + 4 + k * 2, "1c1636")
    cv.rect(x + w - 6, by + 3, x + w - 3, by + 6, "e9cf72")  # pictogramme
    # gaine d'extraction sur le dessus
    cv.cylinder(x + w // 2 - 8, yb - 100 - 14, 16, 8, "steel")
    rng.random()
    return finish(cv, x, yb, w)


def incubator():
    w, h = 64, 104
    cv, x, yb = mk(w, h)
    cv.rect(x + 3, yb - 4, x + 8, yb, "120d24")
    cv.rect(x + w - 8, yb - 4, x + w - 3, yb, "120d24")
    yf, _ = cv.block(x, yb - 4, w, 80, 18, "enamel", t_front=(0.62, 0.42), t_top=(0.66, 0.8))
    # panneau de commande
    cv.rect(x + 3, yf + 3, x + w - 3, yf + 15, "343a62")
    cv.rect(x + 5, yf + 5, x + 24, yf + 13, "0b0814")
    text(cv, x + 6, yf + 6, "37.0", "ff4a5a", e=C("ff4a5a") * 1.4)
    cv.rect(x + 28, yf + 5, x + 41, yf + 13, "0b0814")
    text(cv, x + 29, yf + 6, "5%", "ffb35a", e=C("ffb35a") * 1.3)
    led(cv, x + 46, yf + 6, "4dff9a", ec=BREATHE)
    led(cv, x + 50, yf + 6, "ffb35a", ec=BLINK)
    for k in range(3):
        cv.rect(x + 46 + k * 4, yf + 10, x + 48 + k * 4, yf + 12, "8d9cc8")
    # porte : hublot ambre, étagères, flasques de culture
    dx0, dy0, dx1, dy1 = x + 6, yf + 19, x + w - 6, yb - 10
    cv.rect(dx0 - 2, dy0 - 2, dx1 + 2, dy1 + 2, "4b5585")
    cv.hline(dx0 - 2, dx1 + 2, dy0 - 2, "a9bde0")
    cv.grad(dx0, dy0, dx1, dy1, "amber", 0.95, 0.45, emit=0.7, ec=BREATHE)
    for k in range(3):
        sy = dy0 + 14 + k * 16
        cv.hline(dx0, dx1, sy, "5a3020")
        cv.hline(dx0, dx1, sy + 1, "8a4a28")
        # flasques de culture couchées (T-flasks) et piles de boîtes
        for j in range(3):
            fx = dx0 + 3 + j * 15 + (k % 2) * 3
            if fx + 10 < dx1:
                cv.rect(fx, sy - 5, fx + 9, sy, "ffd9a0", e=C("ffd9a0") * 0.5, ec=BREATHE)
                cv.rect(fx + 1, sy - 3, fx + 8, sy, "ff9ad6" if (j + k) % 2 else "e8913e",
                        e=C("ff9ad6" if (j + k) % 2 else "e8913e") * 0.5, ec=BREATHE)
                cv.rect(fx + 9, sy - 4, fx + 11, sy - 1, "b8642e")
    for t in range(0, 26):                                   # reflet de vitre
        cv.px(dx0 + 4 + t // 2, dy0 + 2 + t, "fff1b0", e=C("fff1b0") * 0.4, ec=BREATHE)
    # poignée verticale, charnières
    cv.rect(x + w - 5, dy0 + 10, x + w - 3, dy0 + 34, "d6e2f5", n=RIGHT)
    cv.rect(x + 2, dy0, x + 4, dy0 + 4, "272250")
    cv.rect(x + 2, dy1 - 4, x + 4, dy1, "272250")
    # grille d'aération
    for k in range(4):
        cv.hline(x + 8, x + w - 8, yb - 8 + k, "272250" if k % 2 else "4b5585")
    return finish(cv, x, yb, w)


def freezer():
    """Congélateur −80 °C vertical : compresseur, afficheur, joint givré."""
    w, h = 32, 134
    cv, x, yb = mk(w, h)
    cv.rect(x + 2, yb - 3, x + 6, yb, "120d24")
    cv.rect(x + w - 6, yb - 3, x + w - 2, yb, "120d24")
    yf, _ = cv.block(x, yb - 3, w, 100, 28, "enamel", t_front=(0.7, 0.5), t_top=(0.7, 0.82))
    # bloc compresseur (grille) en bas
    cv.rect(x + 2, yb - 17, x + w - 2, yb - 4, "343a62")
    for k in range(5):
        cv.hline(x + 3, x + w - 3, yb - 15 + k * 2, "1c1636")
    # porte : afficheur, poignée, givre au joint
    cv.rect(x + 2, yf + 4, x + w - 2, yb - 19, "8d9cc8")
    cv.vline(x + 2, yf + 4, yb - 19, "d6e2f5", n=LEFT)
    cv.rect(x + 5, yf + 8, x + 27, yf + 17, "0b0814")
    text(cv, x + 7, yf + 10, "-80", "3ff0ff", e=C("3ff0ff") * 1.5)
    led(cv, x + 25, yf + 10, "4dff9a", ec=BREATHE)
    cv.rect(x + w - 6, yf + 26, x + w - 3, yf + 56, "4b5585", n=RIGHT)
    cv.vline(x + w - 6, yf + 26, yf + 56, "d6e2f5")
    rng = random.Random(4)
    for yy in range(yf + 4, yb - 19):                         # givre le long du joint
        if rng.random() < 0.6:
            cv.px(x + 3 + rng.randint(0, 1), yy, "f2f6ff" if rng.random() < 0.5 else "c8d8ff")
    for xx in range(x + 2, x + w - 2):
        for k in range(rng.randint(1, 3)):
            cv.px(xx, yb - 20 - k, "f2f6ff" if rng.random() < 0.6 else "c8d8ff")
    # étiquette « danger biologique » + inventaire
    cv.rect(x + 8, yf + 26, x + 18, yf + 34, "e9cf72")
    cv.rect(x + 12, yf + 28, x + 14, yf + 32, "5a3020")
    cv.rect(x + 7, yf + 40, x + 22, yf + 52, "ded6c4")
    for k in range(4):
        cv.hline(x + 8, x + 8 + random.Random(k).randint(6, 12), yf + 42 + k * 3, "6f7fb0")
    return finish(cv, x, yb, w)


def shelf(cells, seed=2):
    """Étagère métallique murale chargée de flacons (certains luminescents), boîtes, cartons."""
    w, h = 32 * cells, 120
    cv, x, yb = mk(w, h)
    rng = random.Random(seed + cells * 7)
    top = yb - h + 6
    cv.rect(x + 2, top, x + w - 2, yb, "1c1636")              # fond (mur derrière)
    levels = [yb - 4, yb - 32, yb - 60, yb - 88, top + 2]
    liquids = ["cyan", "mag", "amber", "green", "violet", "teal"]
    for i, sy in enumerate(levels[:-1]):
        nxt = levels[i + 1]
        cv.grad(x + 2, nxt + 3, x + w - 2, sy - 3, "night", 0.45, 0.2)   # ombre intérieure
        xx = x + 4
        while xx < x + w - 6:
            kind = rng.random()
            space = x + w - 4 - xx
            if kind < 0.42 and space >= 6:
                bw = rng.choice((4, 5, 6))
                bh = rng.randint(8, 16)
                liq = rng.choice(liquids)
                bottle(cv, xx, sy - 3, bw, bh, liq, glow=0.6 if rng.random() < 0.45 else 0.0,
                       cap=rng.choice(("4b5585", "a3283a", "1e8fb8", "ded6c4")))
                xx += bw + rng.randint(1, 2)
            elif kind < 0.6 and space >= 9:
                erlen(cv, xx, sy - 3, rng.choice((7, 8, 9)), rng.choice(liquids), glow=0.5 if rng.random() < 0.5 else 0)
                xx += 10
            elif kind < 0.82 and space >= 12:
                bw, bh = rng.randint(10, min(16, space)), rng.randint(8, 15)
                cv.block(xx, sy - 3, bw, bh, 3, "card", t_front=(0.55, 0.4), t_top=(0.7, 0.8))
                cv.rect(xx + 2, sy - 3 - bh + 3, xx + bw - 3, sy - 3 - bh + 7, "ded6c4")
                cv.hline(xx + 3, xx + bw - 4, sy - 3 - bh + 5, "5b3a8e")
                xx += bw + 1
            elif space >= 10:
                # boîte de pointes / portoir de tubes
                cv.block(xx, sy - 3, 10, 5, 3, "violet", t_front=(0.55, 0.4))
                for k in range(4):
                    cc = rng.choice(("3ff0ff", "ff4fb8", "4dff9a", "ffb35a"))
                    cv.vline(xx + 1 + k * 2, sy - 12, sy - 8, "a9bde0")
                    cv.px(xx + 1 + k * 2, sy - 13, cc, e=C(cc) * 0.8, ec=BREATHE)
                xx += 12
            else:
                xx += 3
        # tablette : tôle avec chant éclairé
        cv.rect(x, sy - 3, x + w, sy, "4b5585", n=TOP)
        cv.hline(x, x + w, sy - 3, "a9bde0", n=TOP)
        cv.hline(x, x + w, sy - 1, "272250")
        # étiquettes de tablette
        for lx in range(x + 6, x + w - 6, 14):
            cv.rect(lx, sy - 2, lx + 4, sy - 1, "ded6c4")
    # montants
    for ux in (x, x + w - 3):
        cv.rect(ux, top - 2, ux + 3, yb, "6f7fb0", n=LEFT if ux == x else RIGHT)
        cv.vline(ux, top - 2, yb, "a9bde0")
        for yy in range(top, yb, 4):
            cv.px(ux + 1, yy, "1c1636")
    cv.rect(x, top - 4, x + w, top - 1, "5a5f96", n=TOP)
    cv.hline(x, x + w, top - 4, "a9bde0", n=TOP)
    # néon LED sous la tablette haute (lueur magenta / cyan)
    neon = "3ff0ff" if cells % 2 else "ff4fb8"
    cv.hline(x + 4, x + w - 4, levels[3] + 1, neon, e=C(neon) * 1.2, ec=FLICKER)
    return finish(cv, x, yb, w)


def server_rack():
    w, h = 64, 66
    cv, x, yb = mk(w, h)
    yf, _ = cv.block(x, yb, w, 50, 14, "steel", t_front=(0.4, 0.25), t_top=(0.55, 0.65))
    rng = random.Random(5)
    for k in range(5):
        uy = yf + 3 + k * 9
        cv.rect(x + 3, uy, x + w - 3, uy + 7, "1c1636")
        cv.hline(x + 3, x + w - 3, uy, "4b5585")
        for j in range(8):
            cc = rng.choice(("4dff9a", "4dff9a", "3ff0ff", "ffb35a", "ff4fb8"))
            led(cv, x + 6 + j * 3, uy + 3, cc, ec=BLINK if rng.random() < 0.7 else STEADY)
        for j in range(6):                                    # baies de disques
            cv.rect(x + 32 + j * 4, uy + 2, x + 35 + j * 4, uy + 6, "343a62")
            cv.px(x + 33 + j * 4, uy + 3, "6f7fb0")
    cv.rect(x + 3, yb - 4, x + w - 3, yb - 1, "0b0814")
    return finish(cv, x, yb, w)


def console():
    """Analyseur de paillasse (séquenceur) : capot incliné, grand écran teal, clavier."""
    w, h = 64, 66
    cv, x, yb = mk(w, h)
    yf, _ = cv.block(x, yb, w, 34, 20, "enamel", t_front=(0.55, 0.38), t_top=(0.6, 0.75))
    screen(cv, x + 6, yf - 17, x + w - 20, yf - 3, "teal", "dna", seed=3, energy=1.1)
    cv.rect(x + w - 16, yf - 17, x + w - 5, yf - 3, "343a62", n=TOP)
    for k in range(3):
        for j in range(3):
            cv.rect(x + w - 15 + j * 3, yf - 15 + k * 4, x + w - 13 + j * 3, yf - 13 + k * 4, "8d9cc8", n=TOP)
    # tiroir à échantillons, voyants
    cv.rect(x + 6, yf + 6, x + 40, yf + 16, "343a62")
    cv.hline(x + 6, x + 40, yf + 6, "a9bde0")
    cv.rect(x + 16, yf + 10, x + 30, yf + 11, "d6e2f5")
    led(cv, x + 46, yf + 8, "4dff9a", ec=BREATHE)
    led(cv, x + 50, yf + 8, "3ff0ff", ec=BLINK)
    cv.grad(x + 44, yf + 14, x + w - 4, yf + 28, "teal", 0.6, 0.3, emit=0.3, ec=BREATHE)
    return finish(cv, x, yb, w)


def cabinet(kind):
    """Armoire haute : vitrine à réactifs (display) ou armoire à écran de contrôle (screen)."""
    w, h = 64, 98
    cv, x, yb = mk(w, h)
    yf, _ = cv.block(x, yb, w, 84, 12, "steel", t_front=(0.55, 0.35), t_top=(0.6, 0.72))
    rng = random.Random(9 if kind == "display" else 10)
    if kind == "display":
        for dx in (3, w // 2 + 1):
            gx0, gx1 = x + dx, x + dx + w // 2 - 4
            cv.grad(gx0, yf + 4, gx1, yb - 18, "glass", 0.35, 0.15)
            for sy in (yf + 24, yf + 46, yb - 18):
                cv.hline(gx0, gx1, sy, "6f7fb0", n=TOP)
                xx = gx0 + 2
                while xx < gx1 - 5:
                    bw = rng.choice((4, 5))
                    bottle(cv, xx, sy, bw, rng.randint(7, 12), rng.choice(("amber", "violet", "cyan", "paper")),
                           glow=0.35 if rng.random() < 0.3 else 0.0)
                    xx += bw + 2
            for t in range(18):
                cv.px(gx0 + 2 + t // 2, yf + 6 + t, "6fe0d0", e=C("6fe0d0") * 0.25, ec=BREATHE)
            cv.rect(gx0 - 1, yf + 3, gx0, yb - 17, "8d9cc8")
        cv.vline(x + w // 2, yf + 3, yb - 17, "1c1636")
        cv.rect(x + w // 2 - 4, yf + 34, x + w // 2 - 2, yf + 44, "d6e2f5")
        cv.rect(x + w // 2 + 2, yf + 34, x + w // 2 + 4, yf + 44, "d6e2f5")
        # bandeau inflammables
        cv.rect(x + 8, yb - 14, x + w - 8, yb - 6, "e9cf72")
        for k in range(0, w - 16, 4):
            cv.line(x + 8 + k, yb - 7, x + 11 + k, yb - 14, "5a3020")
    else:
        screen(cv, x + 8, yf + 6, x + w - 8, yf + 26, "cyan", "graph", seed=8)
        screen(cv, x + 8, yf + 30, x + w // 2 - 2, yf + 40, "green", "bars", seed=2, energy=0.9)
        screen(cv, x + w // 2 + 2, yf + 30, x + w - 8, yf + 40, "mag", "text", seed=4, energy=0.8)
        for k in range(4):
            for j in range(6):
                cv.rect(x + 8 + j * 8, yf + 46 + k * 6, x + 14 + j * 8, yf + 50 + k * 6, "343a62")
                cv.hline(x + 8 + j * 8, x + 14 + j * 8, yf + 46 + k * 6, "8d9cc8")
        led(cv, x + 10, yb - 8, "4dff9a", ec=BREATHE)
        led(cv, x + 14, yb - 8, "ffb35a", ec=BLINK)
        led(cv, x + 18, yb - 8, "ff4a5a", ec=BLINK)
        for k in range(3):
            cv.hline(x + 26, x + w - 6, yb - 10 + k * 2, "1c1636")
    return finish(cv, x, yb, w)


# =============================================================================================
#  Petit matériel (sol et paillasse)
# =============================================================================================

def gas_cylinder(cap):
    w, h = 14, 58
    cv, x, yb = mk(w, h)
    cv.cylinder(x, yb, w, h - 8, "steel", t_lo=0.2, t_hi=0.85)
    cv.grad(x + 1, yb - h + 14, x + w - 1, yb - h + 22, cap, 0.6, 0.45)   # bande d'identification
    cv.hline(x, x + w, yb - h + 14, ramp(cap)[-1])
    cv.cylinder(x + 3, yb - h + 8, 8, 6, cap)                 # ogive
    cv.rect(x + 5, yb - h - 1, x + 9, yb - h + 3, "8d9cc8")   # robinet
    cv.rect(x + 3, yb - h, x + 11, yb - h + 2, "4b5585")
    cv.rect(x + 9, yb - h + 1, x + 13, yb - h + 2, "6f7fb0")
    led(cv, x + 6, yb - h + 3, ramp(cap)[-1], ec=BREATHE)
    cv.hline(x - 1, x + w + 1, yb - 26, "343a62")              # sangle murale
    cv.rect(x + 3, yb - 40, x + 10, yb - 34, "ded6c4")         # étiquette
    cv.hline(x + 4, x + 9, yb - 38, "5b3a8e")
    return finish(cv, x, yb, w)


def boxes():
    w, h = 50, 36
    cv, x, yb = mk(w, h)
    cv.block(x, yb, 28, 18, 8, "card", t_front=(0.55, 0.4), t_top=(0.72, 0.82))
    cv.block(x + 27, yb, 22, 12, 7, "violet", t_front=(0.5, 0.35), t_top=(0.62, 0.75))
    cv.block(x + 4, yb - 18, 20, 10, 6, "card", t_front=(0.6, 0.45), t_top=(0.75, 0.85))
    for bx, by, bw in ((x, yb - 18 - 8, 28), (x + 4, yb - 28 - 6, 20)):
        cv.vline(bx + bw // 2, by, by + 6, "a69c8c", n=TOP)    # adhésif
    cv.rect(x + 4, yb - 12, x + 14, yb - 6, "ded6c4")
    cv.rect(x + 6, yb - 10, x + 8, yb - 8, "a3283a")
    cv.rect(x + 31, yb - 9, x + 44, yb - 6, "3ff0ff", e=C("3ff0ff") * 0.5, ec=BREATHE)   # étiquette carboglace
    return finish(cv, x, yb, w)


def cart():
    w, h = 46, 48
    cv, x, yb = mk(w, h)
    for wx in (x + 3, x + w - 8):                              # roulettes
        cv.ellipse(wx + 2.5, yb - 2.5, 2.5, 2.5, "1c1636")
        cv.px(wx + 2, yb - 3, "6f7fb0")
    for ux in (x + 1, x + w - 3):
        cv.rect(ux, yb - 44, ux + 2, yb - 4, "8d9cc8", n=LEFT if ux == x + 1 else RIGHT)
    for sy in (yb - 8, yb - 26):
        cv.block(x, sy, w, 3, 10, "steel", t_front=(0.7, 0.55), t_top=(0.55, 0.7))
    # charge : bac de flacons et boîtes
    bottle(cv, x + 4, yb - 26 - 10, 5, 9, "cyan", glow=0.7)
    bottle(cv, x + 10, yb - 26 - 10, 5, 11, "mag", glow=0.5)
    erlen(cv, x + 17, yb - 26 - 10, 8, "green", glow=0.6)
    cv.block(x + 28, yb - 26 - 10, 14, 7, 4, "violet", t_front=(0.55, 0.4))
    cv.block(x + 4, yb - 8 - 10, 18, 8, 4, "card")
    cv.block(x + 24, yb - 8 - 10, 16, 6, 4, "steel", t_front=(0.45, 0.3))
    cv.rect(x - 2, yb - 46, x + 3, yb - 44, "a9bde0")         # poignée
    return finish(cv, x, yb, w)


def bin_():
    w, h = 20, 26
    cv, x, yb = mk(w, h)
    cv.block(x + 1, yb, w - 2, 20, 0, "red", t_front=(0.55, 0.35))
    cv.block(x, yb - 20, w, 3, 5, "red", t_front=(0.7, 0.6), t_top=(0.7, 0.85))
    cv.rect(x + 6, yb - 14, x + 14, yb - 7, "e9cf72")          # pictogramme
    cv.rect(x + 9, yb - 12, x + 11, yb - 9, "5a3020")
    cv.rect(x + 7, yb - 2, x + 13, yb, "1c1636")              # pédale
    return finish(cv, x, yb, w)


def stool():
    w, h = 22, 32
    cv, x, yb = mk(w, h)
    for dx in (-1, 6, 13, 20):                                 # piètement en étoile
        cv.line(x + 10, yb - 5, x + dx, yb - 1, "4b5585")
        cv.px(x + dx, yb - 1, "1c1636")
    cv.rect(x + 9, yb - 22, x + 12, yb - 4, "8d9cc8", n=LEFT)
    cv.vline(x + 11, yb - 22, yb - 4, "4b5585")
    cv.ellipse(x + 10.5, yb - 11, 6, 2, "6f7fb0")              # repose-pied
    cv.ellipse(x + 10.5, yb - 11, 4.5, 1.2, "1c1636")
    cv.cylinder(x + 2, yb - 22, 17, 4, "violet", t_lo=0.35, t_hi=0.85)
    return finish(cv, x, yb, w)


def microscope():
    w, h = 22, 38
    cv, x, yb = mk(w, h)
    cv.block(x, yb, 20, 4, 6, "enamel", t_front=(0.55, 0.4))  # socle
    cv.rect(x + 13, yb - 30, x + 18, yb - 4, "d6e2f5", n=RIGHT)  # bras
    cv.vline(x + 13, yb - 30, yb - 4, "f2f6ff")
    cv.rect(x + 4, yb - 14, x + 16, yb - 12, "343a62", n=TOP)  # platine
    cv.rect(x + 7, yb - 12, x + 11, yb - 10, "3ff0ff", e=C("a8fbff") * 1.6, ec=BREATHE)   # lumière
    cv.rect(x + 7, yb - 13, x + 12, yb - 12, "a8fbff", e=C("a8fbff") * 0.8, ec=BREATHE)    # lame
    cv.line(x + 8, yb - 16, x + 12, yb - 28, "8d9cc8")         # tube
    cv.line(x + 9, yb - 16, x + 13, yb - 28, "a9bde0")
    cv.rect(x + 7, yb - 18, x + 11, yb - 15, "4b5585")         # objectifs
    cv.rect(x + 9, yb - 34, x + 14, yb - 28, "6f7fb0")         # tête binoculaire
    cv.rect(x + 5, yb - 37, x + 8, yb - 33, "343a62")
    cv.rect(x + 10, yb - 38, x + 13, yb - 34, "343a62")
    cv.ellipse(x + 17, yb - 8, 2.2, 2.2, "4b5585", n=RIGHT)    # mise au point
    return finish(cv, x, yb, w)


def monitor(color="cyan", kind="graph", seed=1):
    w, h = 34, 30
    cv, x, yb = mk(w, h)
    cv.block(x + 9, yb, 16, 2, 4, "steel")
    cv.rect(x + 15, yb - 8, x + 19, yb - 2, "4b5585")
    cv.rect(x, yb - 29, x + w, yb - 8, "272250")
    cv.hline(x, x + w, yb - 29, "6f7fb0")
    screen(cv, x + 2, yb - 27, x + w - 2, yb - 10, color, kind, seed=seed)
    led(cv, x + w - 3, yb - 9, "4dff9a", ec=BREATHE)
    return finish(cv, x, yb, w)


def computer():
    """Poste : unité centrale, écran, clavier."""
    w, h = 34, 34
    cv, x, yb = mk(w, h)
    cv.block(x, yb, 9, 22, 8, "steel", t_front=(0.45, 0.3))
    led(cv, x + 3, yb - 18, "3ff0ff", ec=BLINK)
    cv.hline(x + 2, x + 7, yb - 14, "1c1636")
    cv.rect(x + 11, yb - 31, x + w, yb - 12, "272250")
    screen(cv, x + 13, yb - 29, x + w - 2, yb - 14, "violet", "text", seed=6)
    cv.rect(x + 20, yb - 12, x + 25, yb - 8, "4b5585")
    cv.block(x + 12, yb, 20, 2, 5, "steel", t_top=(0.5, 0.6))
    for k in range(9):
        cv.px(x + 13 + k * 2, yb - 4, "a9bde0", n=TOP)
    return finish(cv, x, yb, w)


def tube_rack():
    w, h = 34, 20
    cv, x, yb = mk(w, h)
    rng = random.Random(7)
    cv.block(x, yb, w, 5, 5, "violet", t_front=(0.6, 0.45), t_top=(0.7, 0.8))
    for k in range(8):
        tx = x + 2 + k * 4
        cc = rng.choice(("3ff0ff", "ff4fb8", "4dff9a", "ffb35a", "e9cf72", "9a6ad8"))
        cv.rect(tx, yb - 15, tx + 2, yb - 5, "6fe0d0")
        cv.vline(tx, yb - 15, yb - 5, "a8fbff")
        lv = rng.randint(8, 12)
        cv.rect(tx, yb - lv, tx + 2, yb - 5, cc, e=C(cc) * 0.5, ec=BREATHE)
        cv.rect(tx, yb - 17, tx + 2, yb - 15, rng.choice(("ff4fb8", "3ff0ff", "e9cf72", "4dff9a")))
    cv.hline(x, x + w, yb - 10, "4b5585")
    return finish(cv, x, yb, w)


def centrifuge():
    w, h = 28, 22
    cv, x, yb = mk(w, h)
    cv.block(x, yb, w, 10, 9, "enamel", t_front=(0.6, 0.4), t_top=(0.7, 0.82))
    cv.ellipse(x + 14, yb - 14.5, 9, 3.5, "8d9cc8", n=TOP)     # couvercle
    cv.ellipse(x + 14, yb - 14.5, 6, 2.2, "174a5a", n=TOP)
    cv.ellipse(x + 13, yb - 15, 2, 1, "6fe0d0", n=TOP, e=C("6fe0d0") * 0.4, ec=BREATHE)
    cv.rect(x + 3, yb - 8, x + 13, yb - 3, "0b0814")
    text(cv, x + 4, yb - 8, "4K", "4dff9a", e=C("4dff9a") * 1.2)
    led(cv, x + 18, yb - 6, "ffb35a", ec=BLINK)
    led(cv, x + 22, yb - 6, "4dff9a", ec=BREATHE)
    return finish(cv, x, yb, w)


def notebook():
    w, h = 40, 24
    cv, x, yb = mk(w, h)
    cv.rect(x, yb - 16, x + w, yb, "3d2463", n=TOP)
    cv.rect(x + 1, yb - 15, x + w // 2 - 1, yb - 1, "ded6c4", n=TOP)
    cv.rect(x + w // 2 + 1, yb - 15, x + w - 1, yb - 1, "ded6c4", n=TOP)
    rng = random.Random(3)
    for k in range(6):
        for side in (0, w // 2):
            cv.hline(x + 3 + side, x + 3 + side + rng.randint(8, 15), yb - 13 + k * 2, "5b3a8e", n=TOP)
    cv.vline(x + w // 2, yb - 16, yb, "1c1636")
    return finish(cv, x, yb, w)


def desk_lamp():
    w, h = 22, 34
    cv, x, yb = mk(w, h)
    cv.block(x, yb, 10, 2, 4, "steel")
    cv.line(x + 4, yb - 3, x + 2, yb - 18, "8d9cc8")
    cv.line(x + 2, yb - 18, x + 12, yb - 27, "8d9cc8")
    cv.px(x + 2, yb - 18, "d6e2f5")
    cv.rect(x + 11, yb - 31, x + 20, yb - 26, "4b5585", n=TOP)
    cv.hline(x + 11, x + 20, yb - 31, "a9bde0")
    cv.rect(x + 12, yb - 26, x + 19, yb - 24, "ffd9a0", e=C("ffd9a0") * 2.0, ec=BREATHE)
    return finish(cv, x, yb, w)


def extinguisher():
    w, h = 12, 24
    cv, x, yb = mk(w, h)
    cv.cylinder(x + 1, yb, 9, 18, "red", t_lo=0.3, t_hi=0.9)
    cv.rect(x + 3, yb - 22, x + 7, yb - 18, "1c1636")
    cv.line(x + 7, yb - 21, x + 11, yb - 14, "1c1636")
    cv.rect(x + 2, yb - 13, x + 8, yb - 8, "ded6c4")
    return finish(cv, x, yb, w)


def warning_sign():
    w, h = 18, 16
    cv, x, yb = mk(w, h)
    for k in range(h):
        half = int(k * 0.58)
        cv.hline(x + 9 - half, x + 9 + half + 1, yb - h + k, "e9cf72" if k < h - 1 else "b08f3a")
    cv.vline(x + 9, yb - 11, yb - 5, "120d24")
    cv.px(x + 9, yb - 3, "120d24")
    return finish(cv, x, yb, w)


def papers(seed):
    w, h = 20, 12
    cv, x, yb = mk(w, h)
    rng = random.Random(seed)
    for k in range(3):
        ox, oy = rng.randint(0, 5), -k * 2
        cv.rect(x + ox, yb - 8 + oy, x + ox + 13, yb + oy, "ded6c4" if k % 2 == 0 else "f2f6ff", n=TOP)
        for j in range(3):
            cv.hline(x + ox + 2, x + ox + 2 + rng.randint(4, 9), yb - 6 + oy + j * 2, "6f7fb0", n=TOP)
    if seed % 2:
        cv.rect(x + 12, yb - 12, x + 17, yb - 8, "ff9ad6", n=TOP)   # post-it
    return finish(cv, x, yb, w)


def wall_monitor():
    w, h = 26, 18
    cv, x, yb = mk(w, h)
    cv.rect(x, yb - h, x + w, yb, "272250")
    screen(cv, x + 2, yb - h + 2, x + w - 2, yb - 2, "cyan", "bars", seed=11)
    return finish(cv, x, yb, w)


def wall_vent():
    w, h = 56, 14
    cv, x, yb = mk(w, h)
    cv.rect(x, yb - h, x + w, yb, "4b5585")
    cv.hline(x, x + w, yb - h, "8d9cc8")
    for k in range(5):
        cv.hline(x + 3, x + w - 3, yb - h + 3 + k * 2, "1c1636")
        cv.hline(x + 3, x + w - 3, yb - h + 4 + k * 2, "6f7fb0")
    return finish(cv, x, yb, w)


# --- ajouts : densité du décor ---------------------------------------------------------------

def dewar():
    """Réservoir d'azote liquide sur roulettes : brume froide au col."""
    w, h = 24, 44
    cv, x, yb = mk(w, h)
    cv.rect(x, yb - 3, x + w, yb, "1c1636")
    cv.cylinder(x + 1, yb - 3, w - 2, 34, "enamel", t_lo=0.3, t_hi=0.95)
    cv.cylinder(x + 7, yb - 37, 10, 4, "steel")
    cv.rect(x + 3, yb - 18, x + w - 3, yb - 12, "3ff0ff", e=C("3ff0ff") * 0.4, ec=BREATHE)
    text(cv, x + 4, yb - 18, "LN", "0b0814") if False else None
    for k in range(10):                                        # vapeur froide
        cv.px(x + 8 + (k * 3) % 9, yb - 40 - (k % 4), "c8d8ff", e=C("c8d8ff") * 0.5, ec=BREATHE)
    cv.ellipse(x + 4, yb - 1, 2, 2, "6f7fb0")
    cv.ellipse(x + w - 4, yb - 1, 2, 2, "6f7fb0")
    return finish(cv, x, yb, w)


def water_bath():
    """Bain-marie : cuve éclairée bleu, portoirs de tubes immergés."""
    w, h = 40, 20
    cv, x, yb = mk(w, h)
    cv.block(x, yb, w, 9, 10, "enamel", t_front=(0.55, 0.4), t_top=(0.7, 0.8))
    cv.grad(x + 3, yb - 18, x + w - 3, yb - 10, "cyan", 0.75, 0.45, n=TOP, emit=0.6, ec=BREATHE)
    for k in range(6):
        cv.rect(x + 5 + k * 5, yb - 18, x + 7 + k * 5, yb - 13, "f2f6ff", n=TOP)
        cv.px(x + 5 + k * 5, yb - 18, ["ff4fb8", "e9cf72", "4dff9a"][k % 3])
    cv.rect(x + 4, yb - 7, x + 14, yb - 3, "0b0814")
    text(cv, x + 5, yb - 7, "37", "3ff0ff", e=C("3ff0ff") * 1.3)
    led(cv, x + 18, yb - 5, "4dff9a", ec=BREATHE)
    return finish(cv, x, yb, w)


def bottles():
    """Groupe de flacons de milieu de culture sur paillasse."""
    w, h = 30, 22
    cv, x, yb = mk(w, h)
    bottle(cv, x, yb, 8, 14, "amber", glow=0.3, cap="1e8fb8")
    bottle(cv, x + 9, yb, 7, 11, "mag", glow=0.6, cap="ded6c4")
    erlen(cv, x + 17, yb, 10, "cyan", glow=0.6)
    return finish(cv, x, yb, w)


def pipettes():
    """Support de micropipettes."""
    w, h = 22, 30
    cv, x, yb = mk(w, h)
    cv.block(x, yb, w, 3, 5, "steel")
    cv.rect(x + 9, yb - 26, x + 12, yb - 3, "6f7fb0")
    for k, cc in enumerate(("ff4fb8", "e9cf72", "3ff0ff", "4dff9a")):
        px_ = x + 2 + k * 5
        cv.rect(px_, yb - 24, px_ + 3, yb - 10, "d6e2f5")
        cv.vline(px_, yb - 24, yb - 10, "f2f6ff")
        cv.rect(px_, yb - 27, px_ + 3, yb - 24, cc)
        cv.vline(px_ + 1, yb - 10, yb - 5, "a9bde0")
    return finish(cv, x, yb, w)


def cable_coil():
    """Câbles et rallonge au sol."""
    w, h = 36, 10
    cv, x, yb = mk(w, h)
    for k, cc in enumerate(("1c1636", "272250", "3d2463")):
        cv.ellipse(x + 10 + k * 3, yb - 4, 9 - k, 3.5 - k * 0.5, cc, n=TOP)
    cv.ellipse(x + 12, yb - 4, 4, 1.4, "0b0814", n=TOP)
    cv.line(x + 18, yb - 2, x + 34, yb - 1, "272250", n=TOP)
    cv.rect(x + 28, yb - 5, x + 35, yb - 1, "4b5585", n=TOP)    # multiprise
    led(cv, x + 33, yb - 4, "ff4a5a", ec=BREATHE)
    return finish(cv, x, yb, w)


def cold_rack():
    """Rayonnage de chambre froide : caisses givrées, flacons, portoirs."""
    w, h = 64, 72
    cv, x, yb = mk(w, h)
    rng = random.Random(21)
    top = yb - h + 4
    cv.rect(x + 2, top, x + w - 2, yb, "1c1636")
    for sy in (yb - 3, yb - 26, yb - 49):
        cv.grad(x + 2, sy - 22, x + w - 2, sy - 2, "moon", 0.3, 0.12)
        xx = x + 4
        while xx < x + w - 14:
            if rng.random() < 0.55:
                bw = rng.randint(12, 18)
                cv.block(xx, sy - 2, bw, 12, 4, "moon", t_front=(0.45, 0.3), t_top=(0.7, 0.85))
                for k in range(bw):
                    if rng.random() < 0.5:
                        cv.px(xx + k, sy - 15, "f2f6ff", n=TOP)
                cv.rect(xx + 2, sy - 10, xx + 7, sy - 7, "ded6c4")
                xx += bw + 2
            else:
                bottle(cv, xx, sy - 2, 5, 10, rng.choice(("cyan", "teal", "violet")), glow=0.4)
                xx += 7
        cv.rect(x, sy - 2, x + w, sy + 1, "6f7fb0", n=TOP)
        cv.hline(x, x + w, sy - 2, "d6e2f5", n=TOP)
    for ux in (x, x + w - 3):
        cv.rect(ux, top - 2, ux + 3, yb, "8d9cc8")
        cv.vline(ux, top - 2, yb, "f2f6ff")
    cv.hline(x + 4, x + w - 4, top + 1, "a8fbff", e=C("a8fbff") * 1.0, ec=FLICKER)
    return finish(cv, x, yb, w)


def ice_crate():
    """Caisse isotherme (polystyrène) entrouverte, vapeur de carboglace."""
    w, h = 30, 24
    cv, x, yb = mk(w, h)
    cv.block(x, yb, w, 12, 8, "enamel", t_front=(0.75, 0.6), t_top=(0.85, 0.95))
    cv.rect(x + 3, yb - 19, x + w - 3, yb - 14, "3f62a8", n=TOP)
    for k in range(12):
        cv.px(x + 4 + (k * 5) % (w - 8), yb - 20 - (k % 3), "c8d8ff", e=C("c8d8ff") * 0.6, ec=BREATHE)
    cv.rect(x + 4, yb - 9, x + 16, yb - 4, "3ff0ff", e=C("3ff0ff") * 0.4, ec=BREATHE)
    return finish(cv, x, yb, w)


ALL = {
    "fume_hood": fume_hood, "incubator": incubator, "freezer": freezer,
    "shelf_1": lambda: shelf(1), "shelf_2": lambda: shelf(2), "shelf_3": lambda: shelf(3),
    "server_rack": server_rack, "console_teal": console,
    "cabinet_display": lambda: cabinet("display"), "cabinet_screen": lambda: cabinet("screen"),
    "gas_mag": lambda: gas_cylinder("mag"), "gas_cyan": lambda: gas_cylinder("cyan"),
    "gas_green": lambda: gas_cylinder("green"),
    "boxes": boxes, "cart": cart, "bin": bin_, "stool": stool, "microscope": microscope,
    "monitor": lambda: monitor("cyan", "graph", 1), "monitor_mag": lambda: monitor("mag", "dna", 2),
    "computer": computer, "tube_rack": tube_rack, "centrifuge": centrifuge, "notebook": notebook,
    "desk_lamp": desk_lamp, "extinguisher": extinguisher, "warning_sign": warning_sign,
    "papers_a": lambda: papers(2), "papers_b": lambda: papers(3),
    "wall_monitor": wall_monitor, "wall_vent": wall_vent,
    "dewar": dewar, "water_bath": water_bath, "bottles": bottles, "pipettes": pipettes,
    "cable_coil": cable_coil, "cold_rack": cold_rack, "ice_crate": ice_crate,
}
