# 02 — Architecture proposée

Objectif : un jeu **data-driven** où ajouter une souche, une ressource, une recette ou une salle ne demande **aucune ligne de code**, avec une simulation **déterministe et testable** indépendante du rendu.

---

## 1. Choix du moteur

La cible visuelle (pixel art + éclairage volumétrique + profondeur de champ + objets 3D, façon HD-2D) impose de fait une **scène 3D** où les éléments pixel art sont des sprites/plans éclairés. Un moteur 2D pur ne le fait qu'au prix d'un pipeline maison.

| Option | Pour | Contre | Verdict |
|---|---|---|---|
| **Godot 4.x (Forward+)** | Gratuit, MIT ; brouillard volumétrique natif (`FogVolume`), DOF/flou (`CameraAttributes`), glow, `Sprite3D` filtrés *nearest*, éclairage GI ; GDScript proche de Python ; export web/desktop ; tests headless | Export web limité au renderer Compatibility (pas de brouillard volumétrique) ; écosystème plus petit qu'Unity | **Recommandé** |
| Unity (URP/HDRP) | Écosystème, outils HD-2D éprouvés, C# | Licence/politique tarifaire historiquement instable ; plus lourd pour un petit projet | Alternative crédible |
| Web (Three.js / Babylon.js) | Continuité avec le MVP, partage par URL | Tout le pipeline lumière/DOF/pixel à écrire ; perfs mobiles | Seulement si le web est prioritaire |
| Unreal 5 | Rendu au sommet (HD-2D d'Octopath a été fait sous Unreal) | Surdimensionné, C++/Blueprints, itération lente pour 1–2 personnes | Non |

**Arbitrage** : Godot 4 en renderer **Forward+**, cible **desktop d'abord**. Le web passe au second plan : c'est la contrepartie directe de l'ambition graphique. **[Hyp. à valider]** : si la diffusion web/mobile est essentielle, il faut accepter un rendu dégradé (Compatibility) ou rester sur une 2D éclairée (Godot 2D + `PointLight2D` + normal maps) plutôt que du HD-2D.

> Version : la branche 4.x est maintenue activement (4.6.x et 4.7.x publiées en 2026). Figer la dernière stable au démarrage et ne monter de version qu'entre deux jalons.

---

## 2. Principes

1. **Simulation pure, rendu en observateur.** La simulation ne connaît ni nœud, ni sprite, ni son ; elle émet des **événements**. Corrige D2/D9.
2. **Pas fixe** (ex. 10 ticks/s) découplé de l'image ; l'accélération change le nombre de ticks, pas la durée du tick. Rendu interpolé.
3. **Déterminisme** : un seul générateur pseudo-aléatoire à graine (PCG/xorshift), passé explicitement. Même graine + mêmes commandes ⇒ même partie. Corrige D3.
4. **Données déclaratives** (JSON ou ressources `.tres`), validées par un schéma au chargement. Corrige D7.
5. **Comportements composables** : une entité = un type de données + une liste de *traits* (`produit`, `stocke`, `rayonne_chaleur`, `nocturne`…). Plus de `if(sp==="lan")`. Corrige D4.
6. **Commandes du joueur sérialisables** (`ExtendNetwork(cell)`, `Differentiate(cell, form)`…) : rejouables, testables, base possible d'un *undo*.
7. **Grille creuse** : on ne met à jour que les entités actives (listes par système), pas 25 600 cases. Corrige D5.

---

## 3. Arborescence

```
breach_culture/
├── data/                       # ← tout le contenu du jeu, sans code
│   ├── resources.json          # métabolites, substrats, produits
│   ├── strains.json            # formes différenciées (≈ SPECIES)
│   ├── differentiation.json    # substrat → formes possibles (≈ FORMS)
│   ├── pathways.json           # voies métaboliques (≈ MREC + ASM_PLANT)
│   ├── mutations.json          # arbre de mutations / compétences
│   ├── objectives.json         # objectifs & chapitres (≈ DESIRES)
│   ├── rooms/                  # salles du labo (≈ biomes), une par fichier
│   ├── environment.json        # axes du milieu, seuils, libellés
│   ├── balance.json            # toutes les constantes d'équilibrage
│   └── locale/fr.json          # tous les textes (clé → chaîne)
├── sim/                        # logique pure, testable sans moteur graphique
│   ├── core/  (world.gd, rng.gd, scheduler.gd, events.gd, commands.gd)
│   ├── systems/ (metabolism.gd, network.gd, diffusion.gd, differentiation.gd,
│   │             environment.gd, exploration.gd, objectives.gd, mutations.gd)
│   ├── traits/  (un script par trait)
│   └── save/    (serializer.gd, migrations/)
├── view/                       # présentation (Godot)
│   ├── world3d/   (caméra HD-2D, tilemap 3D, éclairage, fog volumes)
│   ├── organism/  (rendu du réseau, tentacules procéduraux, shaders)
│   ├── fx/        (particules, post-process)
│   ├── audio/     (musique générative, SFX)
│   └── ui/
├── assets/                     # sprites, modèles, sons (sources dans assets_src/)
├── tests/                      # tests de simulation headless (GUT ou gdUnit4)
└── tools/                      # validateur de schémas, éditeur d'équilibrage
```

Option si l'équilibrage devient un sujet en soi : écrire `tools/` en **Python** (validation des JSON, simulation de courbes de progression, graphe des recettes), domaine où tu es plus efficace qu'en GDScript.

---

## 4. Modèle de données (exemples)

### Ressource
```json
{ "id": "glucose", "name": "loc:res.glucose", "kind": "solute",
  "color": "#f2e6a0", "value": 1, "note": 2 }
```

### Forme différenciée (souche)
```json
{ "id": "cellulolytic", "name": "loc:strain.cellulolytic",
  "from": "pioneer", "substrate": "cellulose",
  "produces": { "resource": "glucose", "period": 6 },
  "env": { "temperature": [1,3], "humidity": [2,3], "light": [0,3] },
  "traits": [ { "id": "secretes", "resource": "glucose", "radius": 1 } ],
  "audio": { "note": 4 } }
```

### Voie métabolique (≈ plante qui assemble)
```json
{ "id": "biofilm_matrix", "inputs": { "glucose": 2, "nitrogen": 1 },
  "output": "eps", "time": 5, "unlock": "induction" }
```
`unlock: "induction"` = la voie devient disponible quand l'organisme a été exposé à tous ses intrants (transposition de « goûter → rêver »).

### Objectif
```json
{ "id": "reach_water", "chapter": 1, "type": "reach",
  "params": { "terrain": "condensation" },
  "reward": { "mutation_points": 1, "unlock": ["network.wet_strand"] },
  "hints": ["loc:obj.reach_water.h1", "loc:obj.reach_water.h2"] }
```
Les **types** d'objectif (`reach`, `deliver_flow`, `have`, `accumulate`, `adjacency`…) sont du code ; les **instances** sont des données. Idem pour les traits.

---

## 5. Simulation

```
Scheduler (tick fixe, Δt = 0.1 s)
  ├─ EnvironmentSystem    1 Hz   recalcule le milieu des cases « sales »
  ├─ NetworkSystem        10 Hz  extension du réseau, flux d'énergie
  ├─ MetabolismSystem     10 Hz  production, voies (cinétique substrat limitant)
  ├─ DiffusionSystem      4 Hz   échange local (≈ mycélium), réserves (≈ bulbe)
  ├─ DifferentiationSystem 2 Hz  progression des différenciations
  ├─ ObjectivesSystem     1 Hz   + sur événement
  └─ EventBus → la vue s'abonne (spawn, produced, differentiated, objective_done…)
```
- Chaque système ne parcourt que **ses** entités.
- Le milieu est mis en cache par case et invalidé localement (une source de chaleur posée ne recalcule que son rayon).
- Grille 2D logique ; la 3D n'est qu'une projection de la vue.

---

## 6. Sauvegarde

- Format : JSON versionné (`{"v": 1, "seed": …, "tick": …, "world": …}`), compressé.
- **Migrations explicites** `save/migrations/v1_to_v2.gd`, testées. Remplace le rapiéçage `ensureX()`.
- Option de *replay* : graine + journal de commandes, très utile au débogage.

---

## 7. Tests

| Niveau | Exemple |
|---|---|
| Données | Toute ressource référencée existe ; tout objectif est atteignable (graphe des recettes sans cycle bloquant ; chaque intrant a une source) |
| Systèmes | Une voie à intrants 50 % produit à la vitesse attendue ; un milieu hors plage ralentit d'un facteur `env_slow` |
| Intégration | Partie scriptée (graine fixe + commandes) atteint l'objectif 3 en < N ticks |
| Non-régression | Comparaison d'empreinte d'état après 10 000 ticks |

Le test d'atteignabilité des objectifs est le plus rentable : dans le MVP, la garantie « on n'est jamais bloqué » reposait sur des rustines (curiosité auto, placement forcé d'argile).

---

## 8. Jalons techniques proposés

1. **Prototype de simulation headless** (aucun graphisme) : réseau, différenciation, 3 ressources, 1 voie, 2 objectifs. Tests verts.
2. **Tranche verticale visuelle** : une salle en HD-2D, caméra, lumière, organisme rendu, 15 minutes de jeu.
3. Chapitre 1 complet, équilibrage via outils Python.
4. Contenu, audio génératif, polish.
