# 03 — Pistes de gameplay pour Breach Culture

Statut : **propositions**, à arbitrer. Chaque piste indique la mécanique du MVP dont elle découle.

---

## 1. Prémisse et cadrage

Un labo de recherche, **fermé pour la nuit / à l'abandon** **[Hyp. de cadrage]**. Une culture oubliée déborde de sa boîte de Petri. Le joueur *est* cet organisme : il s'étend, se différencie, apprend à exploiter de nouveaux substrats, et colonise le bâtiment pièce par pièce.

**Garde-fous de ton, recommandés** :
- L'organisme est **fictif** : une chimère inspirée des myxomycètes (type *Physarum*) et des biofilms, **non pathogène**, sans hôte humain. Le jeu parle d'écologie microbienne, pas d'infection.
- Les « compétences » sont **métaboliques et morphologiques** (digérer, stocker, migrer, émettre de la lumière), pas des capacités de nuisance.
- Le labo est un **paysage** (gradients de température, humidité, lumière, nutriments), pas un adversaire à déjouer. On garde la philosophie du MVP : **rien ne tue, tout ralentit**.

Ce cadrage conserve le fantasme « ça grandit et ça s'échappe » tout en restant contemplatif, comme le MVP, et donne une identité distincte d'un *Carrion* (dont on reprend l'esthétique, pas la violence).

---

## 2. Table de transposition

| MVP (Jardin vivant) | Breach Culture | Inspiration biologique (simplifiée) |
|---|---|---|
| Arbre-monde (cœur, stades) | **Noyau** : la colonie mère, masse qui grossit par stades | Plasmode central d'un myxomycète |
| Sève, tronc plafonné, débit 6/s | **ATP / énergie** : réserve plafonnée, débit limité vers les croissances | Budget énergétique ; le transport, pas le stock, est limitant |
| Racines (territoire, coût ∝ distance) | **Réseau** de cordons : front de colonisation, coût ∝ distance au noyau | Coût de transport cytoplasmique |
| Pousse primordiale (graine unique) | **Cellule pionnière** : seule unité posée par le joueur | Cellule indifférenciée |
| Métamorphose selon le terrain | **Différenciation selon le substrat** (papier → cellulolytique, gélose → glycolytique, condensation → hydrophile…) | Expression génique dépendante du milieu |
| Goûter → rêver → plante qui assemble | **Exposition → induction → voie métabolique** : la colonie expose une pionnière à des métabolites ; quand tous les intrants d'une voie ont été rencontrés, la voie s'induit | Induction d'opéron (modèle *lac*) |
| Cinétique `0.1 + 0.9 × min(niveaux)` | Identique | Loi du minimum de Liebig / Monod simplifié |
| Lianes auto-tracées | **Cordons qui se renforcent à l'usage**, s'amincissent puis se résorbent s'ils ne servent plus | Réseau adaptatif de *Physarum* (cf. expérience du réseau ferré de Tokyo, Tero et al., *Science* 2010) |
| Mycélium (partage local) | **Diffusion** de métabolites entre unités voisines | Diffusion / *cross-feeding* |
| Bulbe (tampon) | **Granules de réserve** | Glycogène, PHB |
| Accord de 3 notes voisines | **Consortium** : 3 formes distinctes adjacentes ⇒ bonus mutuel | Coopération métabolique en biofilm |
| Désirs de l'arbre | **Objectifs** + **arbre de mutations** (voir §4) | — |
| Escargot + brouillard | **Pseudopode éclaireur** : un lobe part explorer, révèle, puis se rétracte | Chimiotactisme / exploration du plasmode |
| Biomes | **Salles** (paillasse, chambre froide, incubateur, serre de culture végétale, réserve de consommables, local à déchets organiques, gaines techniques) | Gradients physico-chimiques |
| Milieu 4 axes en mots | **Température, humidité, lumière, nutriments** (+ pH en chapitre 2) | Niches |
| Jour/nuit 240 s | **Cycle d'éclairage** du bâtiment (minuteries, veille) | Photopériode |
| Météo non pénalisante | **Événements de bâtiment** : climatisation qui cycle, condensation, coupure de courant (le froid baisse, l'incubateur refroidit) | — |
| Boutures / foyers | **Colonies satellites** : nouveaux noyaux secondaires | Fragmentation du plasmode |
| Musique : une note par espèce | **Chaque forme a une note** ; le réseau entier « joue » | — |

---

## 3. Boucle cible

```
Explorer (pseudopode) → repérer un substrat
   → étendre le réseau jusqu'à lui (coût énergétique, débit limité)
   → poser une pionnière → elle se différencie (choix entre 2 formes)
   → production de métabolites → transport (cordons) ou diffusion (voisinage)
   → exposition de pionnières aux métabolites → induction de nouvelles voies
   → produits complexes → objectifs → stade du noyau + points de mutation
   → mutations → nouveaux substrats accessibles / nouvelles salles
```

Ce qui change vraiment par rapport au MVP : **le choix**. Le MVP est un couloir narratif (désirs séquentiels). Ici, les objectifs donnent des points ; le joueur oriente sa lignée.

---

## 4. Arbre de mutations (compétences)

Trois branches, chacune ouvre de nouveaux **substrats** ou **salles**. Exemples (données, pas code) :

| Branche | Mutation | Effet de jeu | Ouvre |
|---|---|---|---|
| **Métabolisme** | Cellulases | Papier, carton, coton deviennent des substrats | Bureaux, réserve |
| | Amylases | Amidon (milieux de culture végétale, restes) | Serre de culture |
| | Phototrophie partielle | Production sous lumière, au prix d'une faible vitesse | Zones éclairées |
| **Physiologie** | Psychrotolérance | La plage « froid » devient « tient » au lieu de « ne vit pas » | Chambre froide |
| | Granules de réserve | Stockage local (≈ bulbe) | Traversée de zones pauvres |
| | Matrice EPS | Le réseau tient sur les surfaces sèches (plus lent) | Paillasses sèches, sols |
| **Morphologie** | Cordons épais | Débit de transport ×1.5 | Longues distances |
| | Sclérote | Le réseau peut se mettre en dormance et reprendre plus tard | Salles à cycle hostile |
| | Bioluminescence | Lumière propre (aura) : utile aux formes phototrophes la nuit | Gaines, sous-sols |

Règles proposées :
- Les mutations **déplacent les plages de milieu** (comme `LUX.live/grow/best` du MVP) plutôt que d'ajouter des bonus chiffrés : effet visible sur la carte, lisible en mots.
- **Coût d'opportunité** : une mutation de physiologie élargit une plage et en rétrécit une autre (compromis biologiquement défendable, ex. psychrotolérance ↔ croissance plus lente à chaud). **[Hyp. d'équilibrage]**

---

## 5. Nouvelles mécaniques proposées

### 5.1 Réseau adaptatif (remplace le pathfinding des lianes)
Le MVP a dépensé beaucoup de code pour tracer des lianes (ponts, tunnels, jonctions). Proposition : le joueur dessine grossièrement ou désigne source → puits ; **le réseau s'auto-optimise** : un cordon qui transporte s'épaissit (débit ↑), un cordon inutilisé s'amincit et se résorbe (énergie récupérée). Avantages : moins d'UI, comportement émergent, spectaculaire à rendre, scientifiquement fondé.

### 5.2 Verticalité
Le HD-2D offre une vraie hauteur : paillasses, étagères, gaines au plafond. L'organisme grimpe (coût ×2), et certaines salles ne sont accessibles que par les gaines. Une grille 2D avec un attribut `level` suffit côté simulation. **[Hyp. : à valider en tranche verticale]**

### 5.3 Lumière comme ressource ET contrainte
Reprend le système le plus riche du MVP (zones de lumière par espèce). Dans un labo : éclairage sur minuterie, hottes éclairées, lampes de serre, armoires noires. Les formes phototrophes et nocturnes créent un contrepoint jour/nuit.

### 5.4 Le labo raconte
Narration environnementale à la place de l'arbre qui parle : cahiers de manip, étiquettes de tubes, post-it, messages sur un tableau blanc, révélés quand le réseau atteint un objet. Ton : sobre, avec l'humour de labo (protocoles abandonnés, frigo commun). **[Hyp. : à choisir entre narration environnementale seule, ou voix intérieure de l'organisme]**

### 5.5 Rejouabilité
Graine de carte (bâtiments générés à partir de modules de salles) + lignée différente selon les mutations choisies.

---

## 6. Décisions validées (Renaud, 2026-12-08)

| # | Sujet | Décision |
|---|---|---|
| 1 | Tension | Contemplatif au chapitre 1 ; pression douce et optionnelle ensuite (cycle du bâtiment, échéance du « matin ») |
| 2 | Contrôle | Gestion avec caméra proche + pseudopode pilotable pour l'exploration |
| 3 | Échelle | Un étage pour la tranche verticale, puis plusieurs étages reliés par les gaines |
| 4 | Réalisme | Biologie plausible et simplifiée, présentée comme fiction, sans souche réelle nommée |
| 5 | Plateforme | Desktop d'abord, Godot 4 Forward+, HD-2D complet (cf. 02-architecture) |
| 6 | Narration | Narration environnementale seule (cahiers, étiquettes, post-it, tableau blanc), pas de voix intérieure |
| 7 | Verticalité | L'organisme grimpe (paillasses, étagères, gaines ; coût ×2), à valider sur la tranche verticale |

Les marqueurs **[Hyp.]** correspondants ci-dessus (§1 cadrage, §5.2, §5.4) sont donc tranchés.
