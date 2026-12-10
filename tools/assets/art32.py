"""Primitives de dessin pixel art natif à 32 px par case (vue plongeante 3/4, 45°).

Chaque toile porte quatre couches, exportées par build_pixel_assets.py :
  - col : albédo (couleurs de la palette commune) + masque alpha ;
  - n   : normale *monde* par pixel (dessus = +Y, façade = +Z vers la caméra, flancs ±X),
          pour que les lumières colorées 3D éclairent les sprites face par face ;
  - e   : émission (écrans, LED, néons) ;
  - ec  : classe d'animation de l'émission, lue par view/render/pixel_sprite.gdshader
          (STEADY fixe, BREATHE respire, BLINK clignote, FLICKER grésille, SCREEN défile).

Convention d'échelle (identique au rendu en jeu, PPU 32, plongée 45°) :
  U  = 32 px : largeur d'une case ;
  DZ = 23 px : profondeur d'une case vue de dessus (32 × cos 45°) ;
  HY = 23 px : une unité de hauteur vue de face (32 × sin 45°).
Tout est dessiné ici, primitive par primitive : aucun asset tiers.
"""
import numpy as np

from palette import PALETTE, rgb

U, DZ, HY = 32, 23, 23

TOP = (0.0, 1.0, 0.0)
FRONT = (0.0, 0.0, 1.0)
RIGHT = (0.7, 0.0, 0.7)
LEFT = (-0.7, 0.0, 0.7)

STEADY, BREATHE, BLINK, FLICKER, SCREEN = 255, 200, 150, 100, 50

BAYER4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0
PAL = np.array([rgb(h) for h in PALETTE], float) / 255.0


def C(h):
    """Couleur : '#rrggbb' / 'rrggbb' -> tableau RGB 0..1 (ou tableau tel quel)."""
    if isinstance(h, str):
        return np.array(rgb(h.lstrip("#")), float) / 255.0
    return np.asarray(h, float)


# Rampes sombre -> clair (toutes en couleurs de la palette).
R = {
    "steel": ["120d24", "1c1636", "272250", "343a62", "4b5585", "6f7fb0", "8d9cc8", "a9bde0", "d6e2f5"],
    "enamel": ["272250", "343a62", "4b5585", "5a5f96", "6f7fb0", "8d9cc8", "a9bde0", "d6e2f5", "f2f6ff"],
    "night": ["0b0814", "120d24", "1c1636", "272250", "2a1846", "3a3466", "443c72", "4b5585"],
    "violet": ["120d24", "1c1636", "2a1846", "3d2463", "4a2d80", "6c3fb0", "7a5cc0", "9a6ad8", "b49af0"],
    "wall": ["120d24", "1c1636", "272250", "2a1846", "3a3466", "443c72", "5b3a8e", "6f7fb0"],
    "cyan": ["0f2f3f", "16507a", "1e8fb8", "2cc4e0", "3ff0ff", "a8fbff"],
    "teal": ["0f2f3f", "174a5a", "1f6e78", "2fa0a0", "6fe0d0", "a8fbff"],
    "glass": ["120d24", "0f2f3f", "174a5a", "1f6e78", "2fa0a0", "6fe0d0", "a8fbff"],
    "moon": ["1c1636", "2b3f7a", "3f62a8", "7fb0e8", "c8d8ff", "f2f6ff"],
    "mag": ["2a1846", "5a1f5c", "8a2a7a", "c2459a", "ff4fb8", "ff9ad6"],
    "amber": ["2a1846", "5a3020", "8a4a28", "b8642e", "e8913e", "ffb35a", "ffd9a0"],
    "green": ["0f2f3f", "1f8a5a", "4dff9a", "c8ffd8"],
    "red": ["2a1846", "5a1f5c", "a3283a", "ff4a5a", "ffc2dc"],
    "card": ["1c1636", "3d2463", "5a3020", "8a4a28", "a69c8c", "ded6c4"],
    "paper": ["5b3a8e", "a69c8c", "ded6c4", "f2f6ff"],
    "yellow": ["5a3020", "b08f3a", "e9cf72", "fff1b0"],
}
OUT_C = C("0b0814")


def ramp(name_or_list):
    lst = R[name_or_list] if isinstance(name_or_list, str) else name_or_list
    return np.array([C(h) for h in lst])


def nearest(c):
    """Couleur de palette la plus proche (distance « redmean »)."""
    flat = c.reshape(-1, 3)
    d = flat[:, None, :] - PAL[None, :, :]
    rm = (flat[:, None, 0] + PAL[None, :, 0]) * 0.5
    dist = (2 + rm) * d[..., 0] ** 2 + 4 * d[..., 1] ** 2 + (3 - rm) * d[..., 2] ** 2
    return PAL[np.argmin(dist, axis=-1)].reshape(c.shape)


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.col = np.zeros((h, w, 3))
        self.a = np.zeros((h, w), bool)
        self.n = np.tile(np.array(FRONT), (h, w, 1))
        self.e = np.zeros((h, w, 3))
        self.ec = np.zeros((h, w), np.uint8)
        yy, xx = np.mgrid[0:h, 0:w]
        self.yy, self.xx = yy, xx
        self.bayer = BAYER4[yy % 4, xx % 4]

    # --- écriture de base -----------------------------------------------------------
    def _set(self, mask, col, n=FRONT, e=None, ec=STEADY):
        mask = mask & True
        if not mask.any():
            return
        col = np.asarray(col, float)
        self.col[mask] = col[mask] if col.ndim == 3 else col
        self.a[mask] = True
        if n is not None:
            nn = np.asarray(n, float)
            self.n[mask] = nn[mask] if nn.ndim == 3 else nn
        if e is None:
            self.e[mask] = 0
            self.ec[mask] = 0
        else:
            ee = np.asarray(e, float)
            self.e[mask] = ee[mask] if ee.ndim == 3 else ee
            self.ec[mask] = ec

    def box_mask(self, x0, y0, x1, y1):
        return (self.xx >= x0) & (self.xx < x1) & (self.yy >= y0) & (self.yy < y1)

    def px(self, x, y, c, n=FRONT, e=None, ec=STEADY):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.col[y, x] = C(c)
            self.a[y, x] = True
            if n is not None:
                self.n[y, x] = n
            if e is None:
                self.e[y, x] = 0
                self.ec[y, x] = 0
            else:
                self.e[y, x] = C(e)
                self.ec[y, x] = ec

    def rect(self, x0, y0, x1, y1, c, n=FRONT, e=None, ec=STEADY):
        self._set(self.box_mask(x0, y0, x1, y1), C(c), n, None if e is None else C(e), ec)

    def hline(self, x0, x1, y, c, **k):
        self.rect(x0, y, x1, y + 1, c, **k)

    def vline(self, x, y0, y1, c, **k):
        self.rect(x, y0, x + 1, y1, c, **k)

    def line(self, x0, y0, x1, y1, c, **k):
        x0, y0, x1, y1 = int(x0), int(y0), int(x1), int(y1)
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.px(x0, y0, c, **k)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy

    def ellipse_mask(self, cx, cy, rx, ry):
        return ((self.xx + 0.5 - cx) / max(rx, 0.5)) ** 2 + ((self.yy + 0.5 - cy) / max(ry, 0.5)) ** 2 <= 1.0

    def ellipse(self, cx, cy, rx, ry, c, **k):
        self._set(self.ellipse_mask(cx, cy, rx, ry), C(c), k.get("n", FRONT),
                  None if k.get("e") is None else C(k["e"]), k.get("ec", STEADY))

    # --- dégradés tramés ---------------------------------------------------------------
    def shade(self, mask, t, rmp, n=FRONT, emit=0.0, ec=STEADY, dither=0.55):
        """Remplit `mask` en choisissant dans la rampe selon t (0 sombre .. 1 clair), tramé Bayer.
        emit > 0 : la couleur choisie émet aussi (× emit)."""
        rr = ramp(rmp)
        t = np.broadcast_to(np.asarray(t, float), mask.shape)
        idx = np.clip(np.floor(t * (len(rr) - 1) + 0.5 + (self.bayer - 0.47) * dither), 0, len(rr) - 1).astype(int)
        col = rr[idx]
        self._set(mask, col, n, col * emit if emit > 0 else None, ec)

    def grad(self, x0, y0, x1, y1, rmp, t0, t1, axis="y", n=FRONT, emit=0.0, ec=STEADY, dither=0.55):
        m = self.box_mask(x0, y0, x1, y1)
        if axis == "y":
            t = t0 + (t1 - t0) * (self.yy - y0) / max(y1 - y0 - 1, 1)
        else:
            t = t0 + (t1 - t0) * (self.xx - x0) / max(x1 - x0 - 1, 1)
        self.shade(m, t, rmp, n, emit, ec, dither)

    # --- volumes -------------------------------------------------------------------------
    def block(self, x, yb, w, h, d, rmp, top_rmp=None, t_front=(0.62, 0.36), t_top=(0.78, 0.9),
              edge=True, rim_left=True):
        """Parallélépipède vu en 3/4 : façade w×h (pied en yb), dessus de profondeur d au-dessus.
        Renvoie (y du haut de la façade, y du haut du dessus)."""
        yf = yb - h
        if h > 0:
            self.grad(x, yf, x + w, yb, rmp, t_front[0], t_front[1], n=FRONT)
        if d > 0:
            self.grad(x, yf - d, x + w, yf, top_rmp or rmp, t_top[1], t_top[0], n=TOP)
        rr = ramp(rmp)
        if edge and h > 0 and d > 0:
            self.hline(x, x + w, yf, rr[-1] if len(rr) > 6 else rr[-1], n=TOP)   # arête éclairée
            self.hline(x, x + w, yf + 1, rr[int(len(rr) * 0.6)])
        if rim_left and h > 0:
            self.vline(x, yf, yb, rr[int(len(rr) * 0.7)], n=LEFT)
            self.vline(x + w - 1, yf, yb, rr[max(int(len(rr) * 0.25), 0)], n=RIGHT)
        return yf, yf - d

    def cylinder(self, x, yb, w, h, rmp, cap_rmp=None, cap_h=None, t_lo=0.15, t_hi=0.95):
        """Cylindre vertical : ombré en travers (reflet à 30 % de la gauche), ellipse du dessus."""
        r = w / 2.0
        ry = max(1, int(round(r * 0.7)))
        m = self.box_mask(x, yb - h, x + w, yb)
        u = (self.xx + 0.5 - x) / w * 2 - 1                  # -1..1 en travers
        prof = np.sqrt(np.clip(1 - u ** 2, 0, 1))
        t = t_lo + (t_hi - t_lo) * np.clip(prof * (1 - 0.35 * u), 0, 1)
        t = np.where(np.abs(u + 0.4) < 0.12, 1.0, t)          # reflet spéculaire vertical
        nrm = np.stack([u * 0.9, np.zeros_like(u), np.sqrt(np.clip(1 - (u * 0.9) ** 2, 0, 1))], -1)
        # base arrondie
        base = self.ellipse_mask(x + r, yb - 1, r, ry) & (self.yy >= yb - 1)
        self.shade(m | base, t, rmp, nrm)
        top = self.ellipse_mask(x + r, yb - h, r, ry)
        self.shade(top, 0.85 - 0.25 * (self.yy - (yb - h - ry)) / (2 * ry), cap_rmp or rmp, TOP)
        return yb - h

    def outline(self, c=OUT_C, inner_dark=False):
        """Contour extérieur de 1 px (sombre) : détache l'objet du sol."""
        a = self.a
        n = np.zeros_like(a)
        n[1:] |= a[:-1]
        n[:-1] |= a[1:]
        n[:, 1:] |= a[:, :-1]
        n[:, :-1] |= a[:, 1:]
        edge = n & ~a
        self._set(edge, C(c), FRONT)

    def ao_floor(self, yb, x0, x1, depth=3):
        """Assombrit le pied de l'objet (occlusion au contact du sol)."""
        for k in range(depth):
            m = self.box_mask(x0, yb - 1 - k, x1, yb - k) & self.a
            self.col[m] *= 0.72 + 0.09 * k

    def glow_pixels(self, mask, color, ec=STEADY, strength=1.0):
        self.e[mask] = C(color) * strength
        self.ec[mask] = ec


# --- petite police 3×5 (afficheurs) ---------------------------------------------------------
FONT = {
    "0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
    "2": ["111", "001", "111", "100", "111"], "3": ["111", "001", "011", "001", "111"],
    "4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "111", "001", "111"],
    "6": ["111", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "111"],
    "-": ["000", "000", "111", "000", "000"], ".": ["000", "000", "000", "000", "010"],
    "C": ["111", "100", "100", "100", "111"], "%": ["101", "001", "010", "100", "101"],
    "O": ["111", "101", "101", "101", "111"], "K": ["101", "110", "100", "110", "101"],
    " ": ["000", "000", "000", "000", "000"], "X": ["101", "101", "010", "101", "101"],
    "I": ["111", "010", "010", "010", "111"], "T": ["111", "010", "010", "010", "010"],
    "E": ["111", "100", "110", "100", "111"],
}


def text(cv, x, y, s, c, e=None, ec=STEADY, glyph_w=4):
    for i, ch in enumerate(s):
        g = FONT.get(ch, FONT[" "])
        w = 2 if ch == "." else 3
        for gy, row in enumerate(g):
            for gx, b in enumerate(row[-w:] if ch == "." else row):
                if b == "1":
                    cv.px(x + gx, y + gy, c, e=e if e is not None else None, ec=ec)
        x += (2 if ch == "." else glyph_w)
    return x
