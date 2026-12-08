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


def load(data_dir: Path = DATA_DIR) -> GameData:
    errors: list[str] = []
    rooms = {}
    for p in sorted((data_dir / "rooms").glob("*.json")):
        r = _read(p, errors)
        if isinstance(r, dict) and "id" in r:
            rooms[r["id"]] = r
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
        locale=_read(data_dir / "locale" / "fr.json", errors) or {},
        errors=errors,
    )
