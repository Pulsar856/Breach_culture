#!/usr/bin/env python3
"""Construit les assets pixel art de la salle de départ (assets/pixel/).

Deux sources, toutes deux ramenées à la palette commune (tools/mockup/palette.py) :
  1. des packs gratuits CC0 (assets_src/packs/, licences à côté) : découpés puis recolorés
     « de nuit » (désaturation vers le violet, couleur de palette la plus proche) ;
  2. des sprites et textures générés par code, avec les primitives de la maquette
     (tools/mockup/lab_mockup.py) : hottes, incubateur, congélateur, étagères, etc.

Sorties : sprites/*.png (albédo RGBA) et *_emit.png (émission), tiles/*.png, manifest.json
(ancrages des sprites), CREDITS.md. Déterministe : relancer donne les mêmes fichiers.

Usage : python3 tools/assets/build_pixel_assets.py
"""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "mockup"))
import lab_mockup as M          # noqa: E402
from palette import PALETTE, rgb  # noqa: E402

SRC = os.path.join(ROOT, "assets_src", "packs")
OUT = os.path.join(ROOT, "assets", "pixel")
PAL = np.array([rgb(h) for h in PALETTE], float) / 255.0
PPU = 16


# --- palette ---------------------------------------------------------------------

def nearest(c):
    """Couleur de palette la plus proche (distance « redmean », proche de la perception)."""
    d = c[..., None, :] - PAL[None, :, :] if c.ndim == 2 else c[None, :] - PAL
    rm = (c[..., None, 0] + PAL[None, :, 0]) * 0.5 if c.ndim == 2 else (c[0] + PAL[:, 0]) * 0.5
    dist = (2 + rm) * d[..., 0] ** 2 + 4 * d[..., 1] ** 2 + (3 - rm) * d[..., 2] ** 2
    return PAL[np.argmin(dist, axis=-1)]


def night_grade(rgb_arr, strength=1.0):
    """Étalonnage « labo de nuit » : assombrit, tire les neutres vers le violet, garde les accents."""
    c = rgb_arr.copy()
    sat = c.max(axis=-1) - c.min(axis=-1)
    neutral = (sat < 0.25)[..., None]
    graded = c * np.array([0.78, 0.74, 0.95]) + np.array([0.02, 0.0, 0.06])
    accent = c * 0.92
    out = np.where(neutral, graded, accent)
    return c + (out - c) * strength


def to_palette(img, grade=1.0):
    a = np.asarray(img.convert("RGBA"), float) / 255.0
    rgbv = night_grade(a[..., :3], grade)
    flat = rgbv.reshape(-1, 3)
    q = nearest(flat).reshape(rgbv.shape)
    out = np.concatenate([q, (a[..., 3:] > 0.5).astype(float)], axis=-1)
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def save(img, rel):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    return rel


# --- sprites issus des packs -------------------------------------------------------

PACK_SPRITES = {
    # nom: (pack, fichier, boîte px, ancrage (x, y) = pied avant-gauche dans le sprite, source)
    "server_rack": ("warped_tech_lab", "tileset.png", (224, 16, 256, 48), (0, 32), "warped"),
    "console_teal": ("warped_tech_lab", "tileset.png", (272, 16, 304, 48), (0, 32), "warped"),
    "cabinet_display": ("scifi_interior_buch", "scifitiles-sheet.png", (32, 80, 64, 128), (0, 48), "buch"),
    "cabinet_screen": ("scifi_interior_buch", "scifitiles-sheet.png", (64, 80, 96, 128), (0, 48), "buch"),
    "extinguisher": ("scifi_facility", "doodads_spritesheet.png", (32, 48, 48, 64), (0, 16), "facility"),
    "warning_sign": ("scifi_facility", "doodads_spritesheet.png", (64, 16, 80, 32), (0, 16), "facility"),
    "papers_a": ("scifi_facility", "doodads_spritesheet.png", (16, 0, 32, 16), (0, 16), "facility"),
    "papers_b": ("scifi_facility", "doodads_spritesheet.png", (16, 16, 32, 32), (0, 16), "facility"),
    "wall_monitor": ("scifi_facility", "doodads_spritesheet.png", (80, 16, 96, 32), (0, 16), "facility"),
    "wall_vent": ("scifi_facility", "doodads_spritesheet.png", (0, 32, 48, 48), (0, 16), "facility"),
    "computer": ("scifi_facility", "computer_spritesheet.png", (0, 0, 16, 16), (0, 16), "facility"),
}

PACK_TILES = {
    # nom: (pack, fichier, boîte px, étalonnage)
    "floor_panels": ("warped_tech_lab", "tileset.png", (16, 128, 80, 144), 1.0),   # 4 variantes 16×16
    "floor_grate": ("scifi_interior_buch", "scifitiles-sheet.png", (192, 128, 208, 144), 1.0),
    "hazard": ("scifi_interior_buch", "scifitiles-sheet.png", (96, 80, 112, 96), 0.6),
}


def trim(img):
    bb = img.getbbox()
    return img.crop(bb) if bb else img, bb


def build_pack_assets(manifest):
    for name, (pack, fn, box, anchor, src) in PACK_SPRITES.items():
        im = Image.open(os.path.join(SRC, pack, fn)).convert("RGBA").crop(box)
        t, bb = trim(im)
        t = to_palette(t)
        save(t, f"sprites/{name}.png")
        manifest[name] = {"w": t.width, "h": t.height, "ax": anchor[0] - bb[0], "ay": anchor[1] - bb[1],
                          "emit": False, "source": src}
    for name, (pack, fn, box, grade) in PACK_TILES.items():
        im = Image.open(os.path.join(SRC, pack, fn)).convert("RGBA").crop(box)
        save(to_palette(im, grade), f"tiles/{name}.png")


# --- sprites générés (primitives de la maquette) ----------------------------------------

def capture(draw, anchor_xy, name, manifest):
    """Dessine un objet seul sur une toile vide et l'exporte (albédo + émission)."""
    M.alb = np.zeros((M.H, M.W, 3))
    M.emi = np.zeros((M.H, M.W, 3))
    M.unlit = np.zeros((M.H, M.W), bool)
    M.LIGHTS.clear()
    draw()
    mask = M.alb.any(axis=2) | M.emi.any(axis=2)
    ys, xs = np.where(mask)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    alb = nearest(M.alb[y0:y1, x0:x1].reshape(-1, 3)).reshape(y1 - y0, x1 - x0, 3)
    a = mask[y0:y1, x0:x1, None].astype(float)
    Image.fromarray((np.concatenate([alb, a], -1) * 255).astype(np.uint8), "RGBA").save(
        os.path.join(OUT, "sprites", f"{name}.png"))
    e = np.clip(M.emi[y0:y1, x0:x1], 0, 1)
    has_emit = bool(e.max() > 0.02)
    if has_emit:
        Image.fromarray((e * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "sprites", f"{name}_emit.png"))
    manifest[name] = {"w": int(x1 - x0), "h": int(y1 - y0), "ax": int(anchor_xy[0] - x0),
                      "ay": int(anchor_xy[1] - y0), "emit": has_emit, "source": "generated"}


def build_generated(manifest):
    # Échelle du jeu : 16 px par case, profondeur 11 px (plongée 45°), paillasse 11 px de façade.
    M.CW, M.CD, M.LV = 16, 11, 11
    M.OX, M.OY = 40, 120
    c = M.cell
    gx = 2
    capture(lambda: M.fume_hood(gx, 3), (c(gx, 1)[0], c(gx, 1)[1] + M.CD), "fume_hood", manifest)
    capture(lambda: M.incubator(gx), (c(gx, 1)[0], c(gx, 1)[1] + M.CD), "incubator", manifest)
    capture(lambda: M.freezer(gx, 1), (c(gx, 1)[0], c(gx, 1)[1] + 2 * M.CD), "freezer", manifest)
    for w in (1, 2, 3):
        capture(lambda w=w: M.shelf_unit(gx, w), (c(gx, 1)[0], c(gx, 1)[1] + 7), f"shelf_{w}", manifest)
    x, y = 60, 150
    for cap, nm in ((M.P["mag"], "gas_mag"), (M.P["cyan"], "gas_cyan"), (M.P["green"], "gas_green")):
        capture(lambda cap=cap: M.gas_cylinder(x, y, cap), (x, y), nm, manifest)
    capture(lambda: M.boxes(x, y), (x, y), "boxes", manifest)
    capture(lambda: M.cart(x, y), (x, y + 1), "cart", manifest)
    capture(lambda: M.bin_(x, y), (x, y), "bin", manifest)
    capture(lambda: M.stool(x, y), (x - 4, y), "stool", manifest)
    capture(lambda: M.microscope(x, y), (x, y), "microscope", manifest)
    capture(lambda: M.monitor(x, y), (x, y + 1), "monitor", manifest)
    capture(lambda: M.monitor(x, y, M.P["mag"]), (x, y + 1), "monitor_mag", manifest)
    capture(lambda: M.tube_rack(x, y), (x, y), "tube_rack", manifest)
    capture(lambda: M.centrifuge(x, y), (x, y), "centrifuge", manifest)
    capture(lambda: M.notebook(x, y), (x, y + 7), "notebook", manifest)

    def lamp():
        M.line(x, y, x - 3, y - 9, M.P["steel"]); M.line(x - 3, y - 9, x + 3, y - 13, M.P["steel"])
        M.rect(x + 2, y - 15, x + 7, y - 12, M.P["amber"], M.P["amber"] * 1.5)
        M.rect(x - 3, y - 1, x + 4, y + 1, M.P["slate"])
    capture(lamp, (x - 3, y + 1), "desk_lamp", manifest)

    # Mur du fond (toile de fond) : fenêtres, tableau blanc, tuyaux, sortie de secours, horloge.
    M.CW, M.CD = 16, 11
    M.OX, M.OY = 0, 80
    capture(lambda: M.back_wall(), (0, M.cell(0, 0)[1] + M.CD), "back_wall", manifest)


# --- textures de cases générées -----------------------------------------------------------

def tile_from(fn, w=16, h=16):
    a = np.zeros((h, w, 3))
    fn(a)
    q = nearest(a.reshape(-1, 3)).reshape(h, w, 3)
    return Image.fromarray((q * 255).astype(np.uint8), "RGB")


def build_tiles():
    P = M.P
    rs = np.random.RandomState(3)

    def bench_top(a):          # résine sombre mouchetée
        a[:] = P["slate"]
        for _ in range(26):
            a[rs.randint(16), rs.randint(16)] = P["steel"] if rs.rand() < 0.7 else P["deep"]
    save(tile_from(bench_top), "tiles/bench_top.png")

    def bench_front(a):        # porte de placard : joint, poignée, plinthe
        a[:] = P["deep"]
        a[:, 0] = P["ink"]
        a[3, 6:10] = P["steel_hi"]
        a[14:, :] = P["ink"]
        a[0, :] = P["indigo"]
    save(tile_from(bench_front), "tiles/bench_front.png")

    def agar(a):               # gel brillant, colonies
        a[:] = P["agar"]
        for _ in range(10):
            a[rs.randint(16), rs.randint(16)] = P["agar_d"]
        for _ in range(5):
            a[rs.randint(16), rs.randint(16)] = P["white"]
    save(tile_from(agar), "tiles/agar.png")

    def paper(a):              # papier réglé, marge rouge
        a[:] = P["paper"]
        a[::4, :] = P["pale"]
        a[:, 3] = P["red"] * 0.8
        for _ in range(8):
            a[rs.randint(16), rs.randint(16)] = P["paper_d"]
    save(tile_from(paper), "tiles/paper.png")

    def water(a):              # condensation : film bleu, gouttes
        a[:] = P["cyan_dd"]
        for _ in range(5):
            y, x = rs.randint(1, 14), rs.randint(1, 14)
            a[y, x] = P["cyan"]
            a[y + 1, x] = P["cyan_d"]
    save(tile_from(water), "tiles/condensation.png")

    def wall_top(a):           # plinthe / arase de mur
        a[:] = P["indigo"]
        a[0, :] = P["slate"]
        a[15, :] = P["ink"]
    save(tile_from(wall_top), "tiles/wall.png")


CREDITS = """# Crédits et licences des assets pixel art

Tous les fichiers de `assets/pixel/` sont produits par `tools/assets/build_pixel_assets.py`.
Les sprites tirés de packs sont **recolorés** (étalonnage de nuit, palette commune) et découpés ;
les originaux sont conservés dans `assets_src/packs/` avec leur licence.

| Pack | Auteur | Licence | Source | Utilisé pour |
|---|---|---|---|---|
| Warped Top-Down Tech Lab 2 | Luis Zuno (ansimuz) | CC0 sur OpenGameArt ; le fichier de licence du pack autorise usage commercial, modification et redistribution, crédit non requis | https://opengameart.org/content/warped-top-down-tech-lab-2 | dalles de sol, baie serveur, console |
| Sci-fi Interior Tiles | Buch | CC0 | https://opengameart.org/content/sci-fi-interior-tiles | caillebotis, bande de danger, armoires à écran |
| Sci-Fi Facility Asset Pack | Murphy's Dad | CC0 (crédit apprécié, non requis) | https://opengameart.org/content/sci-fi-facility-asset-pack | extincteur, panneau, papiers, écran mural, grille, ordinateur |

Le reste (hottes, incubateur, congélateur, étagères de flacons, bouteilles de gaz, chariot, mobilier
de paillasse, mur du fond, textures de paillasse, gélose, papier, condensation) est dessiné par code
pour ce projet (`tools/mockup/lab_mockup.py`), sous la licence du dépôt.
"""


def main():
    os.makedirs(os.path.join(OUT, "sprites"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "tiles"), exist_ok=True)
    manifest = {}
    build_pack_assets(manifest)
    build_generated(manifest)
    build_tiles()
    with open(os.path.join(OUT, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
    with open(os.path.join(OUT, "CREDITS.md"), "w") as f:
        f.write(CREDITS)
    print(f"{len(manifest)} sprites -> {OUT}")


if __name__ == "__main__":
    main()
