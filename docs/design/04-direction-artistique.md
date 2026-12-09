# 04 — Direction artistique et pipeline de rendu

Références citées : **Octopath Traveler** (HD-2D : sprites pixel art dans des décors 3D, éclairage dynamique, profondeur de champ, bloom) et **Carrion** (pixel art 2D, créature amorphe procédurale, éclairage dynamique sombre). Elles servent de références de **technique et d'ambiance**, pas de modèles à copier.

---

## 1. Intention

> Un labo de nuit vu comme un diorama. Du métal froid, des néons qui grésillent, la lueur des incubateurs. Au milieu, une masse vivante chaude, translucide, qui pulse et luit.

- **Contraste thermique** : environnement froid (bleus, cyans, gris acier) / organisme chaud (ambre, jaune-vert, rose chair translucide).
- **Échelle** : vue d'une souris. Une paillasse est un plateau ; une boîte de Petri, une arène.
- **Lisibilité d'abord** : le flou et le volumétrique servent la hiérarchie visuelle, jamais au détriment de la lecture de la grille.

---

## 2. Technique HD-2D sous Godot 4 (Forward+)

| Élément | Mise en œuvre |
|---|---|
| Décor | Géométrie 3D simple (low-poly, *blockout*), textures pixel art en filtrage *nearest*, résolution de texel constante (ex. 16 px / unité) |
| Objets (verrerie, appareils) | Mélange : modèles 3D low-poly texturés pixel, ou `Sprite3D` en *billboard* pour les petits objets |
| Organisme | Voir §3 |
| Caméra | Perspective à focale longue (FOV faible, ~20–30°), inclinaison ~30–45°, pour l'effet « maquette » |
| Profondeur de champ | `CameraAttributesPractical` : flou de premier plan et d'arrière-plan, mise au point sur le front de croissance |
| Volumétrique | `WorldEnvironment` + brouillard volumétrique ; `FogVolume` locaux (hottes, chambre froide, vapeur d'incubateur) ; rayons sous les néons |
| Lumières | Peu de lumières, très motivées : néons (OmniLight/SpotLight avec scintillement), voyants LED, écrans, bioluminescence de l'organisme |
| Post-process | Glow/bloom ciblé sur les émissifs, légère aberration chromatique et grain (shader), étalonnage par LUT par salle |
| Pixel-perfect | Rendu dans un `SubViewport` à basse résolution (ex. 640×360) puis mise à l'échelle entière ; ou rendu natif avec texels nets. À tester : le premier est plus « pixel », le second garde un DOF plus doux |

**Contraintes connues** :
- Le brouillard volumétrique n'est pas disponible avec le renderer *Compatibility* (web/mobile bas de gamme) → la cible desktop est cohérente avec ce choix.
- Le DOF sur sprites pixel produit du flou « baveux » : le réserver aux plans éloignés, et garder le plan de jeu net.

---

## 3. Rendu de l'organisme (la pièce maîtresse)

Approche hybride, procédurale comme le MVP (dont le rendu 100 % code est une force à conserver) :

1. **Simulation → champ scalaire** : chaque case du réseau dépose une densité (épaisseur du cordon, activité).
2. **Métaballes / SDF** sur ce champ, dans un shader, pour une masse continue et organique plutôt que des tuiles.
3. **Quantification pixel** : le résultat est rendu à la résolution du texel (pas de lissage sous-pixel), palette restreinte.
4. **Matériau** : translucide, *subsurface* simulé (bord clair, cœur sombre), veinures animées qui montrent les **flux** (une impulsion qui court le long d'un cordon = une ressource transportée — reprend les « pulses » du mycélium du MVP).
5. **Émissif** : les formes bioluminescentes et les flux d'énergie émettent ; ils éclairent réellement le décor (lumières dynamiques en nombre limité, regroupées).
6. **Front de croissance** : petits pseudopodes procéduraux (chaînes de points avec inertie, à la *Carrion*) qui sondent l'environnement.

Chaque forme différenciée a une **signature visuelle** (couleur, texture de surface, rythme de pulsation) déclarée en données (`strains.json → visual`).

---

## 4. Palette indicative

| Rôle | Teintes |
|---|---|
| Labo (base) | gris acier `#2b3038`, bleu nuit `#141a26`, carrelage `#cfd6dc` désaturé |
| Lumières froides | néon `#bfe9ff`, LED veille `#38f0c0`, écran `#6aa8ff` |
| Lumières chaudes | incubateur `#ffb35a`, voyant `#ff5a4a` |
| Organisme | cœur `#ffd27a`, chair `#f6a4a0`, bord translucide `#fff3d6`, bioluminescence `#a8ff6a` |
| Substrats | gélose `#e8d690`, cellulose `#efe6d2`, condensation `#9fd8ff` |

---

## 5. Audio (rappel)
Garder l'idée forte du MVP : **musique générative** où chaque forme a une note. Ici, sur un lit d'ambiance de labo (ronronnement de hotte, compresseurs, bips lointains), avec une gamme qui change selon l'éclairage du bâtiment.

---

## 6. Production des assets

- **Pixel art** : Aseprite (sprites, textures), palette commune versionnée dans `assets_src/palette.gpl`.
- **3D** : Blender, modèles low-poly, UV alignées sur la grille de texels.
- **Règle** : aucun asset du MVP n'est repris (il n'en contient d'ailleurs pas : tout y est dessiné en code). Les icônes emoji du MVP ne sont pas une base visuelle.

## 7. Premier livrable visuel proposé
Une **seule salle** (paillasse + étagère + incubateur, ~12×8 cases), un cycle d'éclairage, l'organisme sur 3 formes. Objectif : valider la lisibilité du HD-2D sur une grille de jeu avant toute production de contenu.

## 8. Look dev v1 — salle de départ (état au 2026-12-09)

Passe de validation du style, pas de production d'assets. Tout est procédural (`view/render/`), la simulation n'est pas touchée.

| Point | Choix retenu | Reste à faire |
|---|---|---|
| Surfaces | Un shader unique `lab_surface.gdshader`, un motif par terrain (dalles, résine mouchetée, tôle perforée, gel, papier réglé, gouttes), texels nets à 16 px/case, chants soulignés là où le voisin change de terrain ou de niveau | Textures Aseprite si le procédural plafonne |
| Brouillard de guerre | Case inconnue = teinte sombre uniforme, sans motif ni éclat (pas de fuite d'information) ; apparition en fondu 0,5 s | — |
| Lumière | Nuit : ambiance bleue faible + lune ; 3 néons (SpotLight, 2 avec ombres, 1 qui grésille), veilleuse de sortie verte, incubateur ambre, écran d'analyseur bleu, voyants qui clignotent ; brouillard volumétrique | Cycle d'éclairage (extinction, minuterie) |
| Organisme | `organism.gdshader` : membrane en alpha prémultiplié (lueur propre + fond partiellement visible), bord clair (fresnel), veinures, péristaltisme le long des cordons proportionnel au flux transporté ; noyau qui respire avec nucléole ; pseudopode bioluminescent vert | Métaballes / SDF (§3.2), pseudopodes à la Carrion (§3.6) |
| Lisibilité | Substrats légèrement auto-éclairés ; case visée = cadre cyan net en texels ; flou de profondeur réglé sur la distance caméra (plan de jeu net) | Tester en jeu réel (Renaud) |
| Post | Vignettage, grain, aberration chromatique limitée aux coins (calque sous le HUD) | LUT par salle |
| Web (Compatibility) | Pas de volumétrie / SSAO / DOF : cônes de lumière additifs à la place ; aucun `instance uniform` (plafond ≈ 256 objets en GLES3) → cases et cordons en `MultiMesh`, état passé par `INSTANCE_CUSTOM` | Rendu plus clair que Forward+, à étalonner |

Le pixel art « vrai » (rendu basse résolution dans un `SubViewport` puis agrandi, §2) n'est pas encore tranché : les texels nets des surfaces donnent déjà l'effet, sans dégrader le flou de profondeur ni le picking.
