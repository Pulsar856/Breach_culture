#!/usr/bin/env python3
"""Validateur des données de jeu (data/).

Niveaux de contrôle :
  1. schéma : champs requis et types ;
  2. références : tout id cité existe ;
  3. atteignabilité : chaque objectif est réalisable dans au moins une salle,
     en tenant compte des mutations (points gagnés avant d'en avoir besoin).

Usage : python3 tools/validate_data.py [dossier_data]   (code 1 si erreur)
"""
from __future__ import annotations

import sys
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import simlib  # noqa: E402

REQUIRED = {
    "terrain": {"id": str, "name": str, "passable": bool, "env": dict, "color": str},
    "resource": {"id": str, "name": str, "kind": str},
    "strain": {"id": str, "name": str, "time": (int, float), "env": dict, "traits": list},
    "pathway": {"id": str, "inputs": dict, "output": str, "time": (int, float)},
    "mutation": {"id": str, "name": str, "cost": int, "requires": list, "effects": list},
    "objective": {"id": str, "type": str, "params": dict, "reward": dict},
    "room": {"id": str, "legend": dict, "tiles": list, "levels": list, "core": list},
}
OBJECTIVE_TYPES = {"have_form", "reach_terrain", "reach_level", "accumulate", "network_size"}
EFFECT_TYPES = {"unlock_strain", "multiply", "shift_range"}


def check_schema(kind: str, item: dict, errors: list) -> None:
    for key, typ in REQUIRED[kind].items():
        if key not in item:
            errors.append(f"{kind} {item.get('id', '?')}: champ '{key}' manquant")
        elif not isinstance(item[key], typ):
            errors.append(f"{kind} {item.get('id', '?')}: champ '{key}' de type inattendu")


def check_references(d: simlib.GameData, errors: list) -> None:
    axes = d.environment.get("axes", [])
    nlev = d.environment.get("levels", 4)
    for t in d.terrains.values():
        check_schema("terrain", t, errors)
        sub = t.get("substrate")
        if sub is not None and sub not in d.differentiation:
            errors.append(f"terrain {t['id']}: substrat '{sub}' absent de differentiation.json")
        for ax, v in t.get("env", {}).items():
            if ax not in axes or not 0 <= v < nlev:
                errors.append(f"terrain {t['id']}: axe/valeur invalide {ax}={v}")
    for r in d.resources.values():
        check_schema("resource", r, errors)
    for sub, forms in d.differentiation.items():
        for s in forms:
            if s not in d.strains:
                errors.append(f"differentiation[{sub}]: souche inconnue '{s}'")
    for s in d.strains.values():
        check_schema("strain", s, errors)
        p = s.get("produces")
        if p is not None:
            if p.get("resource") not in d.resources:
                errors.append(f"strain {s['id']}: ressource produite inconnue")
            if not p.get("period", 0) > 0:
                errors.append(f"strain {s['id']}: période de production ≤ 0")
        if "requires" in s and s["requires"] not in d.mutations:
            errors.append(f"strain {s['id']}: mutation requise inconnue")
        for ax, rng in s.get("env", {}).items():
            if ax not in axes or len(rng) != 2 or rng[0] > rng[1]:
                errors.append(f"strain {s['id']}: plage invalide pour '{ax}'")
    for p in d.pathways.values():
        check_schema("pathway", p, errors)
        for r in p.get("inputs", {}):
            if r not in d.resources:
                errors.append(f"pathway {p['id']}: intrant inconnu '{r}'")
        if p.get("output") not in d.resources:
            errors.append(f"pathway {p['id']}: produit inconnu")
    for m in d.mutations.values():
        check_schema("mutation", m, errors)
        for r in m.get("requires", []):
            if r not in d.mutations:
                errors.append(f"mutation {m['id']}: prérequis inconnu '{r}'")
        for e in m.get("effects", []):
            if e.get("type") not in EFFECT_TYPES:
                errors.append(f"mutation {m['id']}: effet inconnu '{e.get('type')}'")
            if e.get("type") == "unlock_strain" and e.get("strain") not in d.strains:
                errors.append(f"mutation {m['id']}: souche inconnue")
            if e.get("type") == "shift_range" and e.get("axis") not in axes:
                errors.append(f"mutation {m['id']}: axe inconnu")
    _check_mutation_cycles(d, errors)
    for o in d.objectives:
        check_schema("objective", o, errors)
        if o.get("type") not in OBJECTIVE_TYPES:
            errors.append(f"objective {o.get('id')}: type inconnu '{o.get('type')}'")
    for room in d.rooms.values():
        check_schema("room", room, errors)
        _check_room(d, room, errors)
    _check_locale(d, errors)


def _check_mutation_cycles(d: simlib.GameData, errors: list) -> None:
    state: dict[str, int] = {}

    def visit(m: str) -> bool:
        if state.get(m) == 1:
            return False
        if state.get(m) == 2:
            return True
        state[m] = 1
        ok = all(visit(r) for r in d.mutations[m].get("requires", []) if r in d.mutations)
        state[m] = 2
        return ok

    for m in d.mutations:
        if not visit(m):
            errors.append(f"mutations: cycle de prérequis via '{m}'")
            return


def _check_room(d: simlib.GameData, room: dict, errors: list) -> None:
    tiles, levels = room.get("tiles", []), room.get("levels", [])
    if not tiles or len(tiles) != len(levels):
        errors.append(f"room {room['id']}: tiles/levels de tailles différentes")
        return
    w = len(tiles[0])
    for y, (row, lrow) in enumerate(zip(tiles, levels)):
        if len(row) != w or len(lrow) != w:
            errors.append(f"room {room['id']}: ligne {y} de largeur incohérente")
            return
        for ch in row:
            if room["legend"].get(ch) not in d.terrains:
                errors.append(f"room {room['id']}: symbole '{ch}' sans terrain")
        if not lrow.isdigit():
            errors.append(f"room {room['id']}: niveaux non numériques ligne {y}")
    x, y = room.get("core", [-1, -1])
    if not (0 <= x < w and 0 <= y < len(tiles)):
        errors.append(f"room {room['id']}: noyau hors grille")
    elif not d.terrains.get(room["legend"].get(tiles[y][x]), {}).get("passable"):
        errors.append(f"room {room['id']}: noyau sur une case infranchissable")


def _check_locale(d: simlib.GameData, errors: list) -> None:
    keys = []
    for group in (d.terrains, d.resources, d.strains, d.mutations, d.rooms):
        keys += [v.get("name", "") for v in group.values()]
    for o in d.objectives:
        keys.append("obj." + o.get("id", ""))
        keys += o.get("hints", [])
    for k in keys:
        if k and k.removeprefix("loc:") not in d.locale:
            errors.append(f"locale: clé absente '{k}'")


# --- Atteignabilité --------------------------------------------------------------

def reachable_cells(d: simlib.GameData, room: dict, climb_up: bool = True) -> set[tuple[int, int]]:
    """Cases franchissables connectées au noyau (4-voisinage). Sans `climb_up`, on ne peut
    que rester au même niveau ou descendre (monter exige la ressource d'escalade)."""
    tiles, levels = room["tiles"], room["levels"]
    h, w = len(tiles), len(tiles[0])

    def passable(x: int, y: int) -> bool:
        return 0 <= x < w and 0 <= y < h and d.terrains[room["legend"][tiles[y][x]]]["passable"]

    start = tuple(room["core"])
    seen, q = {start}, deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if n not in seen and passable(*n) and (climb_up or int(levels[n[1]][n[0]]) <= int(levels[y][x])):
                seen.add(n)
                q.append(n)
    return seen


def check_reachability(d: simlib.GameData, errors: list) -> dict:
    """Pour chaque salle, simule l'ouverture progressive : objectifs atteints -> points ->
    mutations -> nouvelles souches -> nouvelles ressources -> nouveaux objectifs.
    Renvoie {room: [objectifs atteignables dans l'ordre]} pour le rapport."""
    report = {}
    climb_res = d.balance.get("network", {}).get("climb_up_resource")
    for room in d.rooms.values():
        unlocked: set[str] = set()
        bought: set[str] = set()
        done: list[str] = []
        points = 0
        progress = True
        res: set[str] = set()
        n_cells = 0
        while progress:
            progress = False
            cells = reachable_cells(d, room, climb_up=climb_res is None or climb_res in res)
            if len(cells) > n_cells:
                n_cells = len(cells)
                progress = True
            terrains = {room["legend"][room["tiles"][y][x]] for x, y in cells}
            levels = {int(room["levels"][y][x]) for x, y in cells}
            substrates = {d.terrains[t].get("substrate") for t in terrains} - {None}
            strains = {
                s for sub in substrates for s in d.differentiation.get(sub, [])
                if "requires" not in d.strains[s] or s in unlocked
            }
            res = res | {d.strains[s]["produces"]["resource"] for s in strains if d.strains[s].get("produces")}
            grew = True
            while grew:
                grew = False
                for p in d.pathways.values():
                    if set(p["inputs"]) <= res and p["output"] not in res:
                        res.add(p["output"])
                        grew = True
            for o in d.objectives:
                if o["id"] in done:
                    continue
                prm, t = o["params"], o["type"]
                ok = (
                    (t == "have_form" and prm.get("strain") in strains)
                    or (t == "reach_terrain" and prm.get("terrain") in terrains)
                    or (t == "reach_level" and prm.get("level") in levels)
                    or (t == "accumulate" and prm.get("resource") in res)
                    or (t == "network_size" and prm.get("size", 0) <= len(cells))
                )
                if ok:
                    done.append(o["id"])
                    points += o["reward"].get("mutation_points", 0)
                    progress = True
            # Achat glouton : seulement les mutations qui débloquent une souche utile.
            for m in sorted(d.mutations.values(), key=lambda m: m["cost"]):
                if m["id"] in bought or m["cost"] > points:
                    continue
                if not set(m.get("requires", [])) <= bought:
                    continue
                gives = {e["strain"] for e in m["effects"] if e["type"] == "unlock_strain"}
                if gives - unlocked:
                    bought.add(m["id"])
                    unlocked |= gives
                    points -= m["cost"]
                    progress = True
        missing = [o["id"] for o in d.objectives if o["id"] not in done]
        for oid in missing:
            errors.append(f"room {room['id']}: objectif inatteignable '{oid}'")
        report[room["id"]] = done
    return report


def validate(data_dir: Path = simlib.DATA_DIR) -> tuple[list[str], dict]:
    d = simlib.load(data_dir)
    errors = list(d.errors)
    if errors:
        return errors, {}
    check_references(d, errors)
    if errors:
        return errors, {}
    report = check_reachability(d, errors)
    return errors, report


def main(argv: list[str]) -> int:
    data_dir = Path(argv[1]) if len(argv) > 1 else simlib.DATA_DIR
    errors, report = validate(data_dir)
    for room, order in report.items():
        print(f"{room}: objectifs atteignables dans l'ordre {order}")
    if errors:
        print(f"\n{len(errors)} erreur(s) :")
        for e in errors:
            print("  -", e)
        return 1
    print("Données valides.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
