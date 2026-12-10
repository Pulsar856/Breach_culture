"""Palette commune du rendu pixel art (maquette, assets recolorés, présentation en jeu)."""
PALETTE = [
    # nuit : violets et bleus acier, du noir au blanc froid
    "0b0814", "120d24", "1c1636", "272250", "343a62", "3a3466", "443c72", "4b5585",
    "5a5f96", "6f7fb0", "8d9cc8", "a9bde0", "d6e2f5", "f2f6ff",
    # cyan (hottes, néons, froid)
    "16507a", "1e8fb8", "2cc4e0", "3ff0ff", "a8fbff",
    # magenta / violet (LED, organisme)
    "5a1f5c", "8a2a7a", "c2459a", "ff4fb8", "ff9ad6", "4a2d80", "6c3fb0", "9a6ad8",
    # ambre (incubateur, lampes, cœur de l'organisme)
    "5a3020", "b8642e", "e8913e", "ffb35a", "ffd9a0",
    # gélose, vert de veille, rouge d'alarme, papier, chair claire
    "b08f3a", "e9cf72", "fff1b0", "1f8a5a", "4dff9a", "a3283a", "ff4a5a", "a69c8c", "ded6c4",
    "e8407f", "ffc2dc",
    # ajouts du redessin 32 px : verre/teal, violets profonds, lavande, bleu lune, carton
    "0f2f3f", "174a5a", "1f6e78", "2fa0a0", "6fe0d0",
    "2a1846", "3d2463", "5b3a8e", "7a5cc0", "b49af0",
    "2b3f7a", "3f62a8", "7fb0e8", "c8d8ff", "8a4a28",
]


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
