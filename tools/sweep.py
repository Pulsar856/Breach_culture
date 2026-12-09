#!/usr/bin/env python3
"""Balayage d'un paramètre d'équilibrage et graphiques de progression.

Lance tools/balance_report.gd (joueur scripté, Godot headless) pour chaque valeur,
agrège les temps d'objectifs et produit :
  - <out>.csv : une ligne par (valeur, graine) ;
  - <out>.png : fin du chapitre en fonction du paramètre + carte de chaleur
    objectif × valeur (temps de complétion, en minutes).

Exemples :
  python3 tools/sweep.py --param network.throughput_per_s --values 1,1.5,2,3 --out /tmp/debit
  python3 tools/sweep.py --param strains.glycolytic.produces.period --values 4,6,8,12
  python3 tools/sweep.py --timeline --out /tmp/base          # chronologie du réglage actuel

Godot : --godot CHEMIN, sinon $GODOT, sinon « godot » dans le PATH.
"""
from __future__ import annotations

import argparse
import csv
import os
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Palette de référence (dataviz) : fond, encres, une teinte séquentielle.
SURFACE = "#ffffff"
TEXT = "#191919"
TEXT_2 = "#666666"
GRID = "#e6e6e6"
SERIES_1 = "#257de0"
SEQ_CMAP = ["#e3effc", "#b5d3f6", "#7fb2ef", "#4a92e7", "#257de0", "#1a5fae", "#10427c"]


def run_report(godot: str, seeds: int, sets: list[str]) -> list[dict]:
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "r.csv"
        cmd = [godot, "--headless", "--path", str(ROOT), "-s", "res://tools/balance_report.gd",
               "--", f"--seeds={seeds}", f"--csv={out}"]
        for s in sets:
            cmd += ["--set", s]
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=1800)
        if proc.returncode != 0 or not out.exists():
            sys.exit(f"échec de balance_report ({' '.join(sets)}) :\n{proc.stdout[-2000:]}\n{proc.stderr[-2000:]}")
        with out.open() as f:
            return list(csv.DictReader(f))


def objective_ids(rows: list[dict]) -> list[str]:
    return [k for k in rows[0] if k not in ("seed", "reseau", "D_max")]


def chapter_end(row: dict, ids: list[str]) -> float:
    vals = [float(row[i]) for i in ids]
    return float("nan") if min(vals) < 0 else max(vals)


def _style(ax) -> None:
    ax.set_facecolor(SURFACE)
    for side in ("top", "right"):
        ax.spines[side].set_visible(False)
    for side in ("left", "bottom"):
        ax.spines[side].set_color(GRID)
    ax.tick_params(colors=TEXT_2, labelsize=9)
    ax.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)


def plot_sweep(param: str, values: list[float], per_value: dict, ids: list[str], png: Path) -> None:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.colors import LinearSegmentedColormap

    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(13, 5), gridspec_kw={"width_ratios": [1, 1.4]})
    fig.patch.set_facecolor(SURFACE)
    ends = [statistics.median(chapter_end(r, ids) for r in per_value[v]) / 60 for v in values]
    _style(ax1)
    ax1.plot(values, ends, color=SERIES_1, linewidth=2, marker="o", markersize=8,
             markeredgecolor=SURFACE, markeredgewidth=2)
    for v, e in zip(values, ends):
        ax1.annotate(f"{e:.1f}", (v, e), textcoords="offset points", xytext=(0, 9),
                     ha="center", fontsize=9, color=TEXT)
    ax1.set_xlabel(param, color=TEXT_2)
    ax1.set_ylabel("fin du chapitre (min de jeu, médiane)", color=TEXT_2)
    ax1.set_ylim(bottom=0)
    ax1.set_title("Durée du chapitre 1", color=TEXT, loc="left", fontsize=11)

    grid = [[statistics.median(float(r[i]) for r in per_value[v]) / 60 for v in values] for i in ids]
    cmap = LinearSegmentedColormap.from_list("seq", SEQ_CMAP)
    im = ax2.imshow(grid, aspect="auto", cmap=cmap)
    ax2.set_xticks(range(len(values)), [f"{v:g}" for v in values])
    ax2.set_yticks(range(len(ids)), ids)
    ax2.tick_params(colors=TEXT_2, labelsize=9, length=0)
    for s in ax2.spines.values():
        s.set_visible(False)
    vmax = max(max(row) for row in grid)
    for y, row in enumerate(grid):
        for x, val in enumerate(row):
            ax2.text(x, y, f"{val:.1f}", ha="center", va="center", fontsize=8,
                     color=SURFACE if val > 0.55 * vmax else TEXT)
    ax2.set_xlabel(param, color=TEXT_2)
    ax2.set_title("Objectif atteint à (min de jeu)", color=TEXT, loc="left", fontsize=11)
    fig.colorbar(im, ax=ax2, fraction=0.03).ax.tick_params(colors=TEXT_2, labelsize=8)
    fig.tight_layout()
    fig.savefig(png, dpi=150, facecolor=SURFACE)


def plot_timeline(rows: list[dict], ids: list[str], png: Path) -> None:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, ax = plt.subplots(figsize=(9, 0.45 * len(ids) + 1.2))
    fig.patch.set_facecolor(SURFACE)
    _style(ax)
    ax.grid(True, axis="x", color=GRID)
    ax.grid(False, axis="y")
    ys = list(range(len(ids)))[::-1]
    for y, i in zip(ys, ids):
        ts = [float(r[i]) / 60 for r in rows]
        lo, med, hi = min(ts), statistics.median(ts), max(ts)
        ax.plot([lo, hi], [y, y], color=SERIES_1, linewidth=2, alpha=0.5)
        ax.plot([med], [y], "o", color=SERIES_1, markersize=8, markeredgecolor=SURFACE, markeredgewidth=2)
        ax.annotate(f"{med:.1f}", (med, y), textcoords="offset points", xytext=(8, -3), fontsize=9, color=TEXT)
    ax.set_yticks(ys, ids)
    ax.set_xlim(left=0)
    ax.set_xlabel("temps de jeu (min) — point : médiane, trait : min–max sur les graines", color=TEXT_2)
    ax.set_title("Chronologie du chapitre 1 (joueur scripté)", color=TEXT, loc="left", fontsize=11)
    fig.tight_layout()
    fig.savefig(png, dpi=150, facecolor=SURFACE)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--param", help="chemin de la donnée à faire varier (ex. network.base_cost)")
    ap.add_argument("--values", help="valeurs séparées par des virgules")
    ap.add_argument("--set", action="append", default=[], help="surcharge fixe supplémentaire (répétable)")
    ap.add_argument("--seeds", type=int, default=3)
    ap.add_argument("--timeline", action="store_true", help="chronologie du réglage actuel seulement")
    ap.add_argument("--out", default="sweep", help="préfixe des fichiers produits")
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    args = ap.parse_args()
    out = Path(args.out)

    if args.timeline:
        rows = run_report(args.godot, args.seeds, args.set)
        ids = objective_ids(rows)
        plot_timeline(rows, ids, out.with_suffix(".png"))
        print(f"{out.with_suffix('.png')} : fin du chapitre "
              f"{statistics.median(chapter_end(r, ids) for r in rows) / 60:.1f} min (médiane)")
        return 0

    if not (args.param and args.values):
        ap.error("--param et --values sont requis (ou --timeline)")
    values = [float(v) for v in args.values.split(",")]
    per_value: dict[float, list[dict]] = {}
    for v in values:
        per_value[v] = run_report(args.godot, args.seeds, args.set + [f"{args.param}={v:g}"])
        print(f"{args.param}={v:g} : fin du chapitre "
              f"{statistics.median(chapter_end(r, objective_ids(per_value[v])) for r in per_value[v]) / 60:.1f} min")
    ids = objective_ids(per_value[values[0]])
    with out.with_suffix(".csv").open("w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow([args.param, "seed"] + ids)
        for v in values:
            for r in per_value[v]:
                wr.writerow([v, r["seed"]] + [r[i] for i in ids])
    plot_sweep(args.param, values, per_value, ids, out.with_suffix(".png"))
    print(f"écrit : {out.with_suffix('.csv')}, {out.with_suffix('.png')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
