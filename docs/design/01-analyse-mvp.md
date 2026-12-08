# 01 — Rétro-ingénierie du MVP « Le Jardin vivant »

Source analysée : `Le Jardin vivant (5).html` (fichier unique, ~470 Ko, ~5 000 lignes, 11 blocs `<script>`).
Convention du document : **[Fait]** = constaté dans le code ; **[Hyp.]** = interprétation ou inférence.

---

## 1. Vue d'ensemble

| Aspect | Constat |
|---|---|
| Genre | Jeu de gestion/croissance contemplatif sur grille, à la frontière du *factory game* (logistique, recettes) et du *cozy builder* (pas d'échec, pas de mort). **[Fait]** |
| Plateforme | Navigateur, mobile d'abord (tactile, pincement, qualité adaptative). **[Fait]** |
| Rendu | Canvas 2D, **100 % procédural** : aucune image, tout est dessiné en code (feuilles, lianes, halos). **[Fait]** |
| Persistance | `localStorage` + code d'export `JARDIN1.<base64 deflate>`. **[Fait]** |
| Historique | Le code porte la trace d'un jeu antérieur, **« Le Jardin du Labo »** : tapis roulants, foreuses, distillerie, assembleur, four, raffinerie, planètes (Véria, Séléné), uranium, pétrole. Ces données sont encore présentes mais neutralisées. **[Fait]** → le jeu a pivoté d'un Factorio-like vers un jeu végétal. **[Hyp.]** |

### Découpage d'origine (déduit des commentaires « voir l'ordre de chargement dans index.html »)

Le HTML est un *bundle* d'un projet multi-fichiers (un dossier `tests/` est mentionné mais absent). **[Fait]**

| # | Module (nom déduit) | Rôle |
|---|---|---|
| 1 | `data.js` | Toutes les données : espèces, ressources, recettes, terrains, biomes, désirs, constantes d'équilibrage. « Aucune logique ici ». |
| 2 | `state.js` | Génération procédurale de la carte, brouillard, nouvelle partie, sauvegarde/chargement, export. |
| 3 | `audio.js` | Musique générative WebAudio (gamme pentatonique majeure le jour, mineure la nuit). |
| 4 | `icons.js` | Icônes des ressources dessinées en code et mises en cache. |
| 5 | `render.js` | Caméra, décor, plantes, faune, particules. |
| 6 | `render-arbre.js` | Extension du rendu pour la version « Arbre-monde ». |
| 7 | `sim.js` | Simulation : production, logistique (lianes = ex-tapis), météo, exploration, pathfinding des liaisons. |
| 8 | `sim-arbre.js` | Extension : racines, métamorphoses, désirs, mycélium, lumière, milieu, foyers. |
| 9 | `ui.js` | Entrées, barre d'outils, fenêtres. |
| 10 | `ui-arbre.js` | Dialogues de l'arbre, choix de forme, infobulles. |
| 11 | `main.js` | Boucle d'animation, qualité adaptative, démarrage. |

---

## 2. Boucle de jeu (core loop)

```
        ┌──────────────────────────────────────────────────────────┐
        │  L'Arbre exprime un DÉSIR (objectif narratif séquentiel)  │
        └──────────────┬───────────────────────────────────────────┘
                       ▼
  Étendre les RACINES (territoire, coût ∝ distance) ──► Explorer (escargot, lève le brouillard)
                       ▼
  Planter la POUSSE PRIMORDIALE (seule graine) dans les racines
                       ▼
  Elle se MÉTAMORPHOSE selon le terrain (2 formes au choix du joueur)
                       ▼
  Les formes PRODUISENT une ressource à intervalle fixe
                       ▼
  RELIER (lianes auto-tracées) ou laisser le MYCÉLIUM partager localement
                       ▼
  L'Arbre GOÛTE chaque nouvelle ressource ──► il RÊVE de recettes
                       ▼
  Une pousse nourrie des ingrédients d'un rêve devient une PLANTE QUI ASSEMBLE (= machine)
                       ▼
  Livrer le produit désiré ──► désir comblé ──► stade de l'arbre +1, CADEAU (tech, sève, portée)
                       └──────────────► désir suivant
```

Points de design remarquables **[Fait]** :
- **Une seule graine** (`prim`). La diversité vient du *contexte* (terrain) et de l'*expérience* (ce qu'elle a goûté), pas d'un catalogue d'achat. C'est le cœur élégant du jeu et ce qui se transpose le mieux.
- **Jamais bloquant** : un milieu défavorable ralentit (`ENV_SLOW = 0.25`) sans tuer ; une plante affamée assemble à 10 % (`FEED_FLOOR`) ; si l'arbre ne goûte pas une matière, ses racines la goûtent seules après 180 s (`CURIO_T`).
- **Découverte par l'expérience** : les recettes ne sont pas affichées ; elles deviennent « rêvables » quand tous leurs ingrédients ont été goûtés (`arbreDreams`).

---

## 3. Systèmes, un par un

### 3.1 Économie : la sève comme *débit*, pas comme monnaie
- `state.ins` = sève stockée dans le tronc, plafonnée par `trunkCap() = 40 + 20 × stade`. L'excédent fuit (`SPILL_RATE = 3 %/s`). **[Fait]**
- Chaque geste (racine, prairie, graine, liane, bouture) crée une **croissance** `{k, i, need, got}` alimentée à **6 sève/s max** (`SAP_FLOW`), partagés équitablement entre croissances ouvertes. **[Fait]**
- Conséquence : le goulot est le *débit*, pas le *stock*. Le joueur ne « dépense » pas, il **met en file**. C'est une mécanique de rythme, très adaptée à une croissance organique. **[Hyp. de design, cohérente avec les commentaires « la sève comme rythme »]**

### 3.2 Territoire : racines
- Grille 160×160 ; l'arbre (2×2) au centre. Racines de départ : rayon 3.
- Coût d'une case : `2 + ⌊d/5⌋` (d = distance à l'arbre ou à la bouture la plus proche), ×0.5 au stade ≥ 4, ×0.6 sous la canopée. **[Fait]**
- Tout ce qui pousse doit être **dans les racines** → le territoire est l'enveloppe de l'action.

### 3.3 Différenciation : la métamorphose
- `FORMS` : terrain → 1 ou 2 espèces possibles (ex. `quartz → [Cristallière, Géode]`, `nappe → [Roseau-siphon, Nénuphar]`). **[Fait]**
- Deux temps (40 s + 50 s), accélérés par la chaleur, l'« accord » des voisines, la canopée ; ×0.35 si la forme est déjà connue sur ce terrain. Le joueur choisit la forme à la fin. **[Fait]**
- Chaque forme a un arbitrage : vitesse vs bonus secondaire (sève, chaleur rayonnée, lianes chauffantes, nocturne).

### 3.4 Production
- `MAKES[sp] = [ressource, période en s]`. Production gelée si la lumière est hors de la plage de croissance de l'espèce (`LUX.grow`), ralentie si un besoin du milieu manque (`NEEDS`). **[Fait]**

### 3.5 Recettes et « plantes qui assemblent »
- `MREC[produit] = {in:{ingr:n}, time}` ; graphe orienté de transformations (ex. `verre ← quartz×2 + lumière`, `cristal ← aurore + résine`). **[Fait]**
- Modèle d'alimentation **continu** (v1.12) : chaque ingrédient a un niveau 0–1 qui monte à l'arrivée (+0.5) et décroît (vide en 120 s) ; vitesse d'assemblage = `0.1 + 0.9 × min(niveaux)`. Pas de file d'attente, pas de blocage. **[Fait]**
  → C'est une **cinétique limitée par le substrat le plus rare** (loi du minimum de Liebig), très facile à habiller en métabolisme.

### 3.6 Logistique : lianes et mycélium
- **Lianes** : héritées des tapis roulants. Le joueur désigne source → destination ; un planificateur (recherche dans un rectangle de marge 24, ponts, tunnels, jonctions, bifurcations, réutilisation de lignes portant la même ressource) trace le chemin. **[Fait]** C'est le morceau de code le plus complexe (~200 lignes, `planLink`).
- **Mycélium** : partage passif local entre plantes enracinées (portée 2→4 cases, 1 matière / 4→1.5 s), qui sert d'abord la voisine la plus affamée. **[Fait]**
- **Bulbe** : tampon (capacité 16) qui absorbe les surplus et les rend à la demande. **[Fait]**
- Les lianes très utilisées laissent une **trace** qui s'efface en ~10 min (`c.tr`). **[Fait]**

### 3.7 Milieu (environnement par case)
- 4 axes discrets 0–3 : lumière, chaleur, eau du sol, vie du sol, **affichés en mots, jamais en chiffres**. Base = biome + terrain ; modifiés par les plantes (chaleur rayonnée, eau). **[Fait]**
- Lumière : 3 plages par espèce (`live` / `grow` / `best`) → 4 zones (ne vit pas / tient / croît / s'épanouit). Ombres fixes (falaises, grottes), puits de lumière, auras (lanternes, photophores). **[Fait]**

### 3.8 Progression : les désirs
- `DESIRES` : liste ordonnée de ~18 objectifs en 3 chapitres. Types (`k`) : `meadow`, `reach` (atteindre un terrain), `explore`, `deliver` (flux d'une matière), `share` (liane ramifiée), `chord` (3 notes voisines distinctes), `have` (posséder une espèce), `armure` (cumul de fer), `keep`, `gather` (panier), `glow`. **[Fait]**
- Chaque désir comblé : `stage`, `gift` (tech, sève, niveau de mycélium), texte. Les indices (`hints`) se dévoilent progressivement ; le besoin exact n'apparaît qu'après 240 s ou un conseil demandé. **[Fait]**
- Les livraisons sont des **flux** : chaque arrivée fait couler 12 s de progression (`FLOW_UNIT`) — il faut une production soutenue, pas un stock. **[Fait]**

### 3.9 Exploration et monde
- Brouillard ; l'escargot part vers une case, révèle un disque de rayon 4 et le chemin ; vitesse accrue par brume/lanternes. Petites poches de brouillard enclavées révélées automatiquement. **[Fait]**
- Génération : graines de biomes (Voronoï bruité par sinusoïdes), taches de terrain par croissance aléatoire, filtre de majorité (automate cellulaire 3 passes), suppression des régions < 6 cases, garanties de proximité pour les ressources de départ, grottes/canyons procéduraux. **[Fait]**
- Cycle jour/nuit 240 s ; météo épisodique **jamais pénalisante**. **[Fait]**

### 3.10 Présentation
- Musique générative : chaque espèce a une **note** ; les plantes mûres chantent ; gamme qui bascule majeur/mineur la nuit. **[Fait]**
- Narration : l'arbre parle à la 1re personne, ton poétique et humoristique ; beaucoup de texte d'infobulle. **[Fait]**
- Qualité adaptative (DPR, niveau de détail, halos) pilotée par la durée moyenne des images. **[Fait]**

---

## 4. Modèle de données (état de partie)

```js
state = {
  v: 9,                         // version du format
  terrain: [COLS*ROWS] string|null, fog: [bool], root: [0|1],
  grid: [COLS*ROWS] Cell|null,  // Cell polymorphe par champ t :
  //  "h" cœur, "p" plante {sp,g,meta,taste,...}, "m" plante qui assemble {rec,feed,prog,out},
  //  "b" liane/tapis {d,item,pipe}, "r" répartiteur, "u"/"v" tunnel, "x" pont, "t" bouture/foyer,
  //  "tb" bulbe {q}, "ln" lanterne {oil}
  ins, tech:{}, wish:{n,f,fl,...}, tree:{stage}, dreams:[], tasted:{}, forms:{}, grow:[], links:{},
  got:{}, made:{}, used:{}, ...
}
```
Sauvegarde compacte : terrain/brouillard/racines sérialisés en chaînes d'un caractère par case, grille en liste creuse `[index, cellule]`. **[Fait]**

---

## 5. Diagnostic technique

### Forces
1. **Séparation données / logique déjà amorcée** (`data.js` sans logique). Bonne base pour un portage data-driven.
2. **Principe de non-blocage systématique** : rare et précieux dans un jeu de systèmes.
3. **Économie de débit** et **cinétique par le substrat limitant** : élégantes et lisibles.
4. Génération de carte robuste (garanties de jouabilité au départ).
5. Commentaires abondants et versionnés (« 1.12 », « 1.20 »…), qui documentent l'intention.

### Dettes (à ne pas reproduire)
| # | Problème | Preuve | Impact |
|---|---|---|---|
| D1 | **Variables globales partagées**, scripts classiques dont l'ordre de chargement fait foi | commentaires d'en-tête de chaque bloc | Couplage fort, refactorisation risquée |
| D2 | **Simulation couplée à l'image** : `simulate(dt)` appelé dans `requestAnimationFrame`, `dt` variable plafonné à 50 ms, `timeScale` = n appels par image | `frameBody` | Non déterministe, dépend du matériel ; ×10 multiplie le coût CPU |
| D3 | **Aléa non graine** : 29 appels `Math.random` | grep | Cartes et bugs non reproductibles |
| D4 | **Cellules polymorphes non typées** (`t:"p"|"m"|"b"…`, champs ad hoc) | `simulate` | Branches `if/else` en cascade, erreurs silencieuses |
| D5 | **Balayage complet** des 25 600 cases à chaque pas | `for(i<G.length)` | Coût O(N) même si 95 % sont vides |
| D6 | **Code mort hérité** (machines, planètes, uranium, pétrole, fioles) | `MACH`, `ITEMS`, `TERRAIN` | Bruit cognitif, sauvegarde gonflée |
| D7 | **Règles encodées en code** malgré les données (ex. `if(sp==="lan")`, `if(type==="argile")`, `"aurore" ne peint que la nuit`) | `chooseForm`, `taste`, `tickAsm` | La donnée ne suffit pas à ajouter une espèce |
| D8 | Migrations de sauvegarde par rapiéçage (`ensureClay`, `ensureShadows`, `normalizeState`) | `state.js` | Acceptable en MVP, à formaliser |
| D9 | Rendu procédural immédiat en Canvas 2D | `render.js` | Incompatible avec la cible HD-2D (lumière, profondeur) |

---

## 6. Ce qu'on garde, ce qu'on transforme, ce qu'on jette

| Mécanique MVP | Verdict | Raison |
|---|---|---|
| Graine unique + différenciation par contexte | **Garder (cœur)** | Transposition directe en différenciation cellulaire |
| Goûter → rêver → assembler | **Garder, renommer** | Analogue d'une induction métabolique |
| Économie de débit (sève/s) | **Garder** | Rythme organique |
| Racines = enveloppe d'action | **Garder** | Front de colonisation |
| Lianes auto-tracées (pathfinding complexe) | **Transformer** | Remplacer par un réseau qui se renforce à l'usage (voir 03) |
| Mycélium local + bulbe | **Garder** | Diffusion locale + réserves |
| Désirs linéaires de l'arbre | **Transformer** | Plus de choix : arbre de mutations + objectifs |
| Milieu à 4 axes en mots | **Garder, adapter** | Axes de labo (T°, humidité, lumière, nutriments) |
| Escargot + brouillard | **Transformer** | Exploration incarnée par l'organisme |
| Musique générative par espèce | **Garder l'idée** | Signature sonore forte |
| Code mort factory | **Jeter** | — |
| Assets et textes du collègue | **Ne pas réutiliser** | Seules les mécaniques sont transposées |
