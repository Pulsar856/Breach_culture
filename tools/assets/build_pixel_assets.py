#!/usr/bin/env python3
"""Construit les assets pixel art des deux premières salles (assets/pixel/), natif 32 px par case.

Tout est dessiné par code pour ce projet (tools/assets/props32.py, walls32.py, primitives dans
art32.py) : aucun asset tiers. Sorties, pour chaque sprite <nom> :
  sprites/<nom>.png       albédo RGBA (couleurs de la palette commune) ;
  sprites/<nom>_n.png     normales monde par pixel (RGB = n × 0,5 + 0,5) : dessus / façade / flancs ;
  sprites/<nom>_emit.png  émission RGB + classe d'animation en alpha (cf. art32, pixel_sprite.gdshader).
Plus tiles/*.png (32 × 32), palette.png, manifest.json (ancrages) et CREDITS.md.
Déterministe : relancer donne les mêmes fichiers.

Usage : python3 tools/assets/build_pixel_assets.py
"""
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "tools", "mockup"))
from art32 import nearest              # noqa: E402
from palette import PALETTE, rgb       # noqa: E402
import props32                          # noqa: E402
import walls32                          # noqa: E402

OUT = os.path.join(ROOT, "assets", "pixel")


def _u8(a):
    return (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)


def export_sprite(name, cv, anchor, manifest, trim=True):
    a = cv.a
    if trim:
        ys, xs = np.where(a)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    else:
        x0, x1, y0, y1 = 0, cv.w, 0, cv.h
    sl = (slice(y0, y1), slice(x0, x1))
    col = nearest(cv.col[sl])
    al = a[sl]
    Image.fromarray(np.dstack([_u8(col), (al * 255).astype(np.uint8)]), "RGBA").save(
        os.path.join(OUT, "sprites", f"{name}.png"))
    n = cv.n[sl] / np.maximum(np.linalg.norm(cv.n[sl], axis=-1, keepdims=True), 1e-6)
    Image.fromarray(_u8(n * 0.5 + 0.5), "RGB").save(os.path.join(OUT, "sprites", f"{name}_n.png"))
    e = cv.e[sl]
    ec = np.where(al & (e.max(axis=-1) > 0.01), cv.ec[sl], 0).astype(np.uint8)
    has_emit = bool(ec.any())
    if has_emit:
        Image.fromarray(np.dstack([_u8(e), ec]), "RGBA").save(os.path.join(OUT, "sprites", f"{name}_emit.png"))
    manifest[name] = {"w": int(x1 - x0), "h": int(y1 - y0), "ax": int(anchor[0] - x0), "ay": int(anchor[1] - y0),
                      "emit": has_emit, "normal": True, "scale": 1, "source": "drawn"}


def export_tile(name, cv):
    Image.fromarray(_u8(nearest(cv.col)), "RGB").save(os.path.join(OUT, "tiles", f"{name}.png"))


CREDITS = """# Crédits et licences des assets pixel art

Tous les fichiers de `assets/pixel/` sont **dessinés par code pour Breach Culture**
(`tools/assets/build_pixel_assets.py`, dessins dans `props32.py` et `walls32.py`, primitives dans
`art32.py`), en natif 32 px par case, sous la licence du dépôt. Aucun sprite, tuile ou texture tiers.

Inspiration d'ambiance (labo de nuit, palette violet / cyan / magenta, éclairage coloré dense) : aucune
image d'une œuvre existante n'est reprise ni décalquée.

Historique : jusqu'à la PR #9, une partie des sprites venait de packs CC0 d'OpenGameArt (Warped Top-Down
Tech Lab 2 — ansimuz ; Sci-fi Interior Tiles — Buch ; Sci-Fi Facility Asset Pack — Murphy's Dad).
Ils ne sont plus utilisés depuis le redessin 32 px.
"""


def main():
    for sub in ("sprites", "tiles"):
        d = os.path.join(OUT, sub)
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d)
    pal = np.array([rgb(h) for h in PALETTE], np.uint8)[None]
    Image.fromarray(pal, "RGB").save(os.path.join(OUT, "palette.png"))
    manifest = {}
    for name, fn in props32.ALL.items():
        cv, anchor = fn()
        export_sprite(name, cv, anchor, manifest)
    for name, fn in walls32.WALLS.items():
        cv, anchor = fn()
        export_sprite(name, cv, anchor, manifest, trim=False)
    for name, fn in walls32.TILES.items():
        export_tile(name, fn())
    with open(os.path.join(OUT, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
    with open(os.path.join(OUT, "CREDITS.md"), "w") as f:
        f.write(CREDITS)
    print(f"{len(manifest)} sprites, {len(walls32.TILES)} textures -> {OUT}")


if __name__ == "__main__":
    main()
