# Breach Culture

Jeu de colonisation microbienne dans un laboratoire, de nuit. Design : [docs/design](docs/design/README.md).

## État

Squelette de la tranche verticale (jalon 1 de `02-architecture.md` §8 + première carte jouable « blockout ») :

- `sim/` : simulation pure et déterministe (pas fixe 10 ticks/s, xorshift32 à graine, commandes sérialisables, événements, sauvegarde versionnée, empreinte d'état).
- `data/` : tout le contenu et l'équilibrage en JSON (1 salle, 7 terrains, 3 ressources, 5 formes, 1 voie, 4 mutations, 6 objectifs).
- `view/` : une salle jouable (Godot 4.7.2, Forward+), rendu provisoire en boîtes + lumières.
- `tests/` : tests headless GDScript, dont une partie scriptée du chapitre 1 (déterminisme, replay, sauvegarde).
- `tools/` : validateur Python des données (schéma, références, atteignabilité des objectifs, y compris la contrainte d'escalade) ; `balance_report.gd` (temps de chaque objectif pour un joueur scripté optimal).

Incrément 3 : bâtiment multi-salles (`data/buildings/`), chambre froide à l'étage reliée par une gaine technique, 7 mutations sur 3 branches (métabolisme, physiologie, morphologie), forme amylolytique, 3 objectifs de plus ; outils d'équilibrage (`tools/sweep.py`) et enregistrement de la démo (`tools/record_demo.sh`).

![démo](docs/media/demo-increment3.gif)

Incrément 2 : les ressources circulent réellement dans les cordons (latence ∝ distance, débit ∝ épaisseur), les cordons s'adaptent à l'usage (dD/dt = g·flux − k·(D − D_min)), les stocks du noyau sont plafonnés avec rétro-inhibition des productrices, monter d'un niveau consomme 1 EPS. Chapitre 1 : ~7,5 min pour le joueur scripté (cible humaine ~15 min).

## Lancer

Godot **4.7.2** (figé ; ne monter de version qu'entre deux jalons).

```sh
godot --path .                          # jouer
godot --path . -- --autoplay            # démo : un joueur scripté termine le chapitre 1
godot --headless --path . --import      # une fois : génère le cache des classes
godot --headless --path . -s res://tests/run_tests.gd   # tests de simulation
python3 tools/validate_data.py          # validation des données
godot --headless --path . -s res://tools/balance_report.gd -- --seeds=5   # rapport d'équilibrage
GODOT=godot python3 tools/sweep.py --param network.cost_per_distance --values 0.3,0.6,0.9 --out balayage
GODOT=godot python3 tools/sweep.py --timeline --out chronologie
GODOT=godot tools/record_demo.sh export/demo   # vidéo, GIF et planche de la démo (ffmpeg)
python3 -m unittest discover -s tools/tests             # tests des outils
```

Commandes : clic gauche = étendre le réseau ; Maj + clic = rétracter une branche ; E = faire passer le pseudopode par une gaine (50 % de l'énergie rendue) ; clic droit sur un substrat = poser une pionnière (choix de la forme) ; ZQSD / WASD / flèches = pseudopode ; molette = zoom ; Espace = pause ; +/- = vitesse.

Export : inclure les JSON (`Filters to export non-resource files` : `data/*.json, data/rooms/*.json, data/buildings/*.json, data/locale/*.json`).

## Règles du code

- `sim/` ne référence aucun nœud, sprite ou son. La vue lit l'état et envoie des commandes ; elle n'écrit jamais l'état.
- Aucun nombre de gameplay dans le code : tout passe par `data/balance.json` ou les autres JSON.
- Un seul générateur aléatoire (`SimRng`), passé par le monde. Sa séquence est dupliquée dans `tools/simlib.py` et vérifiée des deux côtés.
