"""Bibliothèque Python partagée par les outils (validation, équilibrage).

Lecture seule des données de data/ ; ne réimplémente pas la simulation, sauf le
générateur pseudo-aléatoire, dont la séquence doit rester identique à sim/core/rng.gd.
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path

MASK = 0xFFFFFFFF
DEFAULT_STATE = 0x9E3779B9
ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"


class SimRng:
    """xorshift32, identique à sim/core/rng.gd."""

    def __init__(self, seed: int = 1) -> None:
        self.state = seed & MASK or DEFAULT_STATE

    def next_u32(self) -> int:
        x = self.state
        x ^= (x << 13) & MASK
        x ^= x >> 17
        x ^= (x << 5) & MASK
        self.state = x & MASK
        return self.state

    def randf(self) -> float:
        return self.next_u32() / 4294967296.0


@dataclass
class GameData:
    balance: dict
    environment: dict
    resources: dict
    strains: dict
    differentiation: dict
    pathways: dict
    mutations: dict
    objectives: list
    rooms: dict
    buildings: dict
    locale: dict
    errors: list = field(default_factory=list)

    @property
    def terrains(self) -> dict:
        return {t["id"]: t for t in self.environment.get("terrains", [])}


def _read(path: Path, errors: list):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        errors.append(f"{path.name}: fichier introuvable")
    except json.JSONDecodeError as e:
        errors.append(f"{path.name}:{e.lineno}: {e.msg}")
    return None


def _index(items, label: str, errors: list) -> dict:
    out = {}
    for it in items or []:
        if not isinstance(it, dict) or "id" not in it:
            errors.append(f"{label}: entrée sans id")
            continue
        if it["id"] in out:
            errors.append(f"{label}: id dupliqué '{it['id']}'")
        out[it["id"]] = it
    return out


def _read_dir(path: Path, errors: list) -> dict:
    out = {}
    for p in sorted(path.glob("*.json")):
        r = _read(p, errors)
        if isinstance(r, dict) and "id" in r:
            out[r["id"]] = r
    return out


def load(data_dir: Path = DATA_DIR) -> GameData:
    errors: list[str] = []
    rooms = _read_dir(data_dir / "rooms", errors)
    buildings = _read_dir(data_dir / "buildings", errors)
    return GameData(
        balance=_read(data_dir / "balance.json", errors) or {},
        environment=_read(data_dir / "environment.json", errors) or {},
        resources=_index(_read(data_dir / "resources.json", errors), "resources", errors),
        strains=_index(_read(data_dir / "strains.json", errors), "strains", errors),
        differentiation=_read(data_dir / "differentiation.json", errors) or {},
        pathways=_index(_read(data_dir / "pathways.json", errors), "pathways", errors),
        mutations=_index(_read(data_dir / "mutations.json", errors), "mutations", errors),
        objectives=_read(data_dir / "objectives.json", errors) or [],
        rooms=rooms,
        buildings=buildings,
        locale=_read(data_dir / "locale" / "fr.json", errors) or {},
        errors=errors,
    )


class Building:
    """Grille globale d'un bâtiment, identique à SimWorld._build() : salles décalées,
    gaines = liens explicites entre deux cases."""

    def __init__(self, d: GameData, b: dict) -> None:
        self.id = b["id"]
        self.cells: dict[tuple[int, int], dict] = {}
        self.overlaps: list[tuple[int, int]] = []
        for e in b["rooms"]:
            room = d.rooms[e["room"]]
            ox, oy = e["offset"]
            for y, row in enumerate(room["tiles"]):
                for x, ch in enumerate(row):
                    key = (x + ox, y + oy)
                    if key in self.cells:
                        self.overlaps.append(key)
                    t = room["legend"][ch]
                    self.cells[key] = {"terrain": t, "level": int(room["levels"][y][x]),
                                       "room": e["room"], "passable": d.terrains[t]["passable"]}
        self.links: dict[tuple[int, int], list[tuple[int, int]]] = {}
        for l in b.get("links", []):
            a = self.global_cell(d, b, l["a"]["room"], l["a"]["cell"])
            c = self.global_cell(d, b, l["b"]["room"], l["b"]["cell"])
            self.links.setdefault(a, []).append(c)
            self.links.setdefault(c, []).append(a)
        core_room = d.rooms[b["core_room"]]
        self.core = self.global_cell(d, b, b["core_room"], core_room["core"])

    @staticmethod
    def global_cell(d: GameData, b: dict, room: str, local) -> tuple[int, int]:
        for e in b["rooms"]:
            if e["room"] == room:
                return (e["offset"][0] + local[0], e["offset"][1] + local[1])
        raise KeyError(room)

    def neighbors(self, c: tuple[int, int]) -> list[tuple[int, int]]:
        x, y = c
        return [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] + self.links.get(c, [])

    def reachable(self, climb_up: bool = True) -> set[tuple[int, int]]:
        """Cases franchissables reliées au noyau. Sans `climb_up`, on ne monte jamais."""
        seen, q = {self.core}, [self.core]
        while q:
            c = q.pop()
            for n in self.neighbors(c):
                cell = self.cells.get(n)
                if n in seen or cell is None or not cell["passable"]:
                    continue
                if not climb_up and cell["level"] > self.cells[c]["level"]:
                    continue
                seen.add(n)
                q.append(n)
        return seen
