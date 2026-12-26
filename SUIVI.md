# Jeu VR Tir — fichier de suivi

Mémoire du projet : ce qu'on a décidé, ce qui est fait, ce qui reste.
À mettre à jour à chaque étape.

## Le jeu en une phrase

Jeu de tir VR sombre, gore et flippant : on avance dans un couloir
sans fin, éclairé par des néons qui grésillent, et des morts-vivants
arrivent. Deux sorties : `.apk` pour Meta Quest 3, `.exe` pour PC
(i9 14e gen + RTX 4070).

## Décisions clés

| Sujet | Choix | Pourquoi |
|---|---|---|
| Moteur | Godot 4.7.2, GDScript | Gratuit, OpenXR intégré, exporte Quest et Windows |
| Rendu | **Mobile** (pas Forward+) | Le seul rendu qui tient 90 Hz sur Quest 3. Le même projet tourne sur PC |
| VR | OpenXR + plugin « Godot OpenXR Vendors » (pour le Quest) | Standard, marche avec Quest Link sur PC |
| Fréquence visée | 90 Hz sur Quest 3 (11,1 ms par image) | Bon compromis fluidité / marge |
| Tir | Hitscan (un rayon, pas de balle physique) | Quasi gratuit en calcul |
| Particules | CPUParticles3D (calculées par le processeur) | Le GPU n'a qu'à dessiner |
| Lumières | 1 lampe par morceau de couloir + lampe torche, sans ombres sur Quest | Les lumières dynamiques coûtent cher sur Quest |

## Comment le CPU soulage le GPU (architecture)

```
             ┌──────────────── Thread principal (chaque image) ───────────────┐
 Joueur ───► │ ChunkStreamer : quels morceaux de couloir faut-il ?             │
 avance      │      │                                                         │
             │      ▼                                                         │
             │ Streamer.run_in_thread ──► [cœurs du CPU] calcul du plan :      │
             │                             débris, sang, piliers, zombies,    │
             │                             tableaux MultiMesh déjà prêts      │
             │      ◄────────────── plan prêt ───────────────┘                │
             │ Streamer.queue_build : petites tâches de construction          │
             │   (sol+murs, piliers, lampe, débris, sang, zombies)            │
             │   exécutées seulement pendant Perf.build_budget_ms par image   │
             │                                                                │
             │ Perf : mesure chaque image ; si ça rame → budget réduit        │
             │ Pool : zombies, sang, impacts créés d'avance puis réutilisés    │
             └────────────────────────────────────────────────────────────────┘
```

1. **Streaming par morceaux** : seuls ~6 morceaux de 12 m existent à la fois
   (1 derrière, 4 devant). Ceux derrière sont détruits.
2. **Calcul en threads** : le plan d'un morceau est calculé sur un autre cœur
   (`WorkerThreadPool`). Le thread principal ne fait que copier le résultat.
3. **Construction étalée** : la file `Streamer` ne construit que pendant
   un budget de temps par image (0,5 à 4 ms, réglé tout seul par `Perf`).
4. **Réserve d'objets (pooling)** : zombies, giclées de sang, flaques et
   poussière sont créés à l'avance pendant les temps calmes. En combat,
   on ne crée rien.
5. **Moins d'appels de dessin** : débris et sang d'un morceau = 1 MultiMesh
   chacun (1 appel au lieu de 30). Corps des zombies fusionné en 1 forme à
   3 matériaux.
6. **Distance d'affichage** : petits objets cachés au-delà de 25-40 m
   (`visibility_range_end`) + brouillard qui masque le fond.
7. **IA répartie** : 4 zombies « réfléchissent » par image, à tour de rôle.
8. **Fovéation** (Quest) : moins de pixels calculés sur les bords de l'image.

## Structure du projet

```
jeu_vr_tir/
  project.godot            réglages (rendu Mobile, OpenXR, 90 Hz physique)
  assets/sons/            sons .wav et musique .ogg (fabriqués par outils/fabriquer_sons.py)
  scenes/main.tscn         scène de départ (tout le reste est construit en code)
  scripts/
    main.gd                démarrage : VR ou écran, ambiance, réserves, IA
    core/perf.gd           mesure la fluidité, règle le budget, journal CSV
    core/stream_loader.gd  chargement en threads + file de construction
    core/pool.gd           réserve d'objets réutilisables
    world/donjon_plan.gd     plan du donjon écrit à la main (3 niveaux)
    world/donjon.gd          donjon : chargement des salles, portes, sortie
    world/donjon_builder.gd  calcul d'une salle dans un thread (maillage, objets)
    world/enigmes.gd         énigmes : leviers, clés, pierres et dalles, symboles
    world/chunk_streamer.gd  ancien couloir sans fin (option --couloir)
    core/sons.gd           sons 3D (réserve de voix) et musique
    world/kit.gd           matériaux et formes partagés
    world/gore.gd          sang, flaques, impacts
    player/player.gd       joueur VR ou écran
    player/gun.gd          pistolet hitscan
    enemies/zombie.gd      monstres : zombie, faux cadavre, cracheur, colosse
    enemies/crachat.gd     boule d'acide du cracheur
```

## Comment tester sur le PC

Sans casque (mode écran) : ouvrir le projet dans Godot, F5.
ZQSD + souris, clic = tirer, F = lampe, F12 = capture, Échap = libérer la souris.

Test automatique (40 s, avance et tire tout seul, puis quitte) :

```
Godot_v4.7.2-stable_win64_console.exe --path C:\chemin\vers\jeu_vr_tir -- --bench
```

Capture automatique (prend une image après 8 s puis quitte) :

```
Godot_v4.7.2-stable_win64_console.exe --path C:\chemin\vers\jeu_vr_tir -- --capture
```

Les captures et le journal de perf (`perf_*.csv`) sont dans
`%APPDATA%\Godot\app_userdata\Jeu VR Tir\`.

Avec casque sur PC : Quest Link ou Air Link actif, Meta comme runtime
OpenXR, puis F5.

## Export

- **PC (.exe)** : Projet > Exporter > Windows Desktop (installer les modèles
  d'export la première fois).
- **Quest 3 (.apk)** : installer le plugin « Godot OpenXR Vendors » (AssetLib),
  le SDK Android + OpenJDK 17, activer « Use Gradle Build », XR Mode = OpenXR,
  cocher « Enable Meta Plugin ». Mode développeur activé sur le casque.
  (Étape 2 du plan : on le fera ensemble.)

## Journal

### 2026-12-04 — Étape 1 : prototype minimal
- Architecture posée (ci-dessus).
- Couloir infini en flux, zombies en réserve, pistolet, sang, lampe torche,
  néons qui grésillent, brouillard.
- Mode écran + mode test `--bench` + captures pour tester sans casque.
- **Pas encore testé dans Godot** : à lancer sur le PC.

### 2026-12-04 — Construction automatique sur GitHub
- Dépôt GitHub : `janintibo-art/jeu-vr-tir` (dossier local Termux `~/jeu_vr_tir`).
- Workflow `.github/workflows/build.yml` : à chaque push sur `main`, GitHub
  télécharge Godot 4.7.2 + le plugin OpenXR Vendors 5.2.0, fait tourner le
  jeu 40 s en mode test (échoue s'il y a une erreur de script), puis
  exporte `jeu_vr_tir.exe` (PC) et `jeu_vr_tir_quest3.apk` (Quest 3,
  signé avec une clé de debug). Les fichiers sont dans l'onglet Actions,
  en bas de la page du run, rubrique « Artifacts ».
- `export_presets.cfg` : préréglages « Windows » et « Quest 3 ».

### 2026-12-04 — Premier test sur le PC (Godot 4.7.2, RTX 4070)
- Installé dans `Bureau\Jeu_VR_Tir_controle` (.bat comme Mondes de Travers).
- Import, bench 40 s et photos : code 0, **aucune erreur de script**.
- Bench sans V-Sync : 0,3 ms par image en moyenne (~3 800 fps), 58 à 65 appels
  de dessin, 183 tâches de construction, 1 seul pic à 54 ms au démarrage.
- À corriger : flaques de sang carrées, giclées trop claires, et Perf baisse
  le budget à tort quand la V-Sync est active (il mesure le temps d'image au
  lieu du temps CPU).

### 2026-12-04 — Construction GitHub n°1 bloquée (40 min)
- Le run a dépassé la limite de 40 min sans rien produire.
- Correction (v4) : deux travaux séparés (PC et Quest, le .exe sort même si
  l'.apk échoue), une limite de temps sur chaque étape et chaque commande
  Godot, entrée clavier coupée (`< /dev/null`) pour qu'aucune question
  (licences Android, Gradle) ne bloque, licences du SDK acceptées d'avance,
  actions mises à jour (Node 24, setup-java v5).

### 2026-12-04 — Construction GitHub n°2
- Travail PC réussi : `jeu_vr_tir.exe` produit.
- Travail Quest raté : « Android build template not installed ». La commande
  `--install-android-build-template` ne rend pas la main sans écran (coupée
  au bout de 2 min 30 sans rien installer). Correction (v5) : le modèle est
  décompressé à la main depuis `android_source.zip` des modèles d'export,
  avec `android/.build_version`. SDK minimum Android passé à 29 (Quest).
- « cannot connect to daemon at tcp:5037 » (adb absent) et l'avertissement
  `hand_tracking` sont sans gravité.

### 2026-12-04 — Sons et musique (v5)
- 16 sons + 1 musique fabriqués par synthèse (`outils/fabriquer_sons.py`,
  aucun fichier extérieur, aucun droit d'auteur) : tir, 3 impacts de chair,
  ricochet, 4 grognements, cri de mort, coup reçu, 4 pas, néon qui grésille,
  musique d'ambiance de 61 s en boucle (bourdon, vent, cloches lointaines,
  métal raclé, battement sourd).
- `scripts/core/sons.gd` (autoload `Sons`) : chargement en threads, 16 voix 3D
  réutilisées, grognements espacés de 0,6 s mini, une seule réverbération,
  musique .ogg lue en flux avec montée douce.

### 2026-12-04 — Réalisme, étape 1 (v6)
- Choix de Tibo : commencer par de vrais zombies animés.
- Zombie : modèle « Zombie » de Quaternius (CC0, poly.pizza), 3 550 triangles,
  animations marche, attaque, touché, mort. Animation calculée à chaque image
  de près, 1 sur 3 au-delà de 10 m, plus du tout au-delà de 40 m. Le corps
  reste 4 s au sol après la mort. Le coup porte au milieu de l'animation.
- Murs, sol, plafond : textures ambientCG CC0 (Plaster007, Tiles141,
  Concrete034) avec relief et rugosité ; faces en rectangles pour des UV
  propres ; collisions séparées. Fichiers .import écrits pour forcer
  mipmaps + compression (et normal map sur normal.jpg).
- Perf : le budget de construction se règle maintenant sur les images en
  retard (la mesure CPU incluait l'attente de la V-Sync).
- Limite : le zombie Quaternius est en style « blocs », pas réaliste.

### 2026-12-04 — Le zombie de Tibo (v7)
- Zombie créé par Tibo avec Meshy (image → modèle 3D, squelette Mixamo, ~4 200 triangles,
  textures 2048 couleur/normal/rugosité/métal).
- 7 mouvements : marche lente (Slow Orc Walk), course (Running, ~15 % des zombies courent),
  attaque (Charged Upward Slash), touché (Face Punch Reaction), repos (Idle 02),
  2 morts (Knock Down, Shot and Fall Forward). Le bassin est bloqué sur place : c'est le code
  qui déplace le zombie.
- **Cuisson** : chaque FBX Meshy pèse 10 Mo et contient 4 textures 2048 (≈ 70 Mo et
  28 textures en double pour 7 fichiers). `outils/cuire_zombie.gd` (lancé par
  `6_cuire_zombie.bat` sur le PC) garde seulement maillage + squelette + mouvements dans
  `zombie.scn` (450 Ko). Les FBX restent sur le PC (.gitignore), le casque ne charge
  qu'un petit fichier → pas d'à-coup ni de mémoire gâchée.
- Éclair du canon : texture ronde à rayons, mélange additif (avant : carré jaune).
- Test PC : aucune erreur, 60 fps, 60–74 draw calls, GPU 1,3–1,7 ms.

## Plan des prochaines étapes

But final (validé par Tibo le 2026-12-04) : **un vrai donjon** avec quelques
énigmes, des monstres qui changent au fil de la progression et un **boss final**.

1. ✅ Prototype minimal (couloir en flux, zombie, arme).
2. ✅ Premier test sur PC (aucune erreur, photos).
3. ✱ Finitions du prototype : flaques rondes, giclées plus sombres, pistolet
   visible (points de visée), mesure de perf CPU/GPU juste même avec V-Sync.
4. ⬜ Test dans le casque via Quest Link (`4_vr.bat`), puis premier `.apk`
   installé sur le Quest 3.
5. ✅ **Le donjon** (v8, validé par Tibo le 2026-12-07) : salles reliées par des couloirs et des portes, plan fixe
   écrit à la main (3 niveaux). Chaque salle se charge quand on approche de
   sa porte et se décharge derrière nous ; les portes cachent ce qui suit
   (occlusion gratuite).
6. ✱ **Énigmes** (v9, à valider) : leviers, clés à porter dans la main, symboles à aligner,
   plaques de pression. Portes verrouillées tant que l'énigme n'est pas résolue.
   Saisie d'objets à la main en VR.
7. ✓ **Monstres variés** (v10 : faux cadavre, cracheur, colosse ; v14 : chien zombie ; v38 : rampant).
   lent et résistant, cracheur à distance, faux cadavre qui se relève.
   Vrais modèles 3D animés, avec des versions simplifiées (LOD) au loin.
8. ✱ **Boss final** (v11 : le Gardien) : arène dédiée, plusieurs phases, points faibles à viser.
8b. ✱ **Dehors après le boss** (v12-v13 : niveau 4, ruines, cimetière, village, tour).
8c. ✱ **Armes** (v14 : hache au corps à corps, changer d'arme).
9. ⬜ Sons (grognements, tirs, ambiance), munitions et rechargement à deux
   mains, menu, sauvegarde entre les niveaux.
10. ⬜ Optimisation finale Quest 3 et `.apk` / `.exe` de sortie.

### 2026-12-04 — Finitions du prototype (v3)
- Flaques et traînées de sang rondes (texture de tache dessinée en code,
  alpha scissor pour rester léger sur Quest).
- Giclées rouge sombre, poussière d'impact plus sombre.
- Pistolet plus clair avec 3 points de visée lumineux.
- `Perf` mesure maintenant la charge réelle (CPU : scripts + physique +
  préparation du rendu ; GPU : temps de rendu) au lieu du temps d'image.
- Projet et construction GitHub passés en Godot 4.7.2 (version du PC).
- Dossier de test sur le PC : `Bureau\Jeu_VR_Tir_controle` (.bat numérotés).

### 2026-12-04 — Le donjon (v8)
- Plan fixe écrit à la main (`donjon_plan.gd`) : 3 niveaux, 29 salles et couloirs,
  27 portes. Niveau 1 « les caves » (8 zones), niveau 2 « les catacombes »
  (12 zones, deux chemins qui se rejoignent dans la grande nef), niveau 3
  « le sanctuaire » (9 zones, finit dans l'arène du futur boss).
- Chargement : seule la zone du joueur existe, plus celle derrière une porte
  dont il approche (< 9 m). La porte ne s'ouvre (< 3,2 m) que quand la salle
  derrière est construite. Une salle derrière une porte fermée, à plus de
  13 m, est détruite (ses zombies vivants y reviendront).
- CPU : le plan d'une salle est calculé dans un thread (`DonjonBuilder.plan`) :
  sommets du sol/murs/plafond avec UV en mètres et tangentes, boîtes de
  collision, piliers, objets, lampes, débris, sang, places des zombies.
  Le thread principal construit en 9 petites tâches sous budget.
- GPU : 1 salle = 1 maillage à 3 matériaux + 1 MultiMesh par sorte d'objet.
  16 à 73 appels de dessin mesurés. Portes fermées = rien derrière.
- Portes : cadre en métal, battant qui monte, voyant rouge (scellée) ou vert.
  Une porte peut être scellée tant qu'une salle n'est pas nettoyée (« vider ») :
  c'est le point d'accroche des futures énigmes (étape 6).
- Sortie de niveau : trappe lumineuse rouge puis verte quand la salle est vide,
  fondu au noir, niveau suivant. Après le niveau 3 : message puis retour au 1.
- Zombies : ils dorment dans leur salle (animation repos) et se réveillent
  quand ils nous voient, qu'on tire près d'eux ou qu'on les touche. Ils passent
  par les portes (chemins calculés une fois par niveau), ouvrent une porte en
  s'en approchant, contournent un pilier quand ils sont coincés. Plus de
  coureurs à chaque niveau (10 %, 20 %, 30 %).
- Correction : un tir à bout portant (canon dans le zombie) ne touchait rien.
- Mode test `--bench` : le joueur suit le chemin vers la sortie et ne tire
  que sur les zombies qu'il voit. Testé dans le cloud : les 3 niveaux
  traversés en ~3 min, aucune erreur.
- Nouvelles options : `--niveau=N`, `--duree=S`, `--photos=N`, `--couloir`.

### 2026-12-07 — Les énigmes (v9)
- Tibo a validé le donjon v8 sur son PC.
- `enigmes.gd` : 4 sortes d'énigmes, déclarées dans le plan (`"enigmes"` du
  niveau) et branchées sur les portes (`"verrous"` + `"indice"` affiché quand
  on s'approche de la porte fermée) :
  - levier sur un mur (se baisse, voyant rouge → vert) ;
  - clé dorée à prendre en main ; elle ouvre sa porte (serrure dorée sur le
    cadre) quand on s'en approche avec ;
  - pierre à porter sur une dalle de pression (le joueur debout dessus
    l'enfonce aussi, mais seulement tant qu'il y reste) ;
  - 3 symboles à aligner (lune, croix renversée, triangle, œil), avec une
    fresque rouge qui donne l'ordre dans une autre salle.
- Prendre / utiliser : VR = approcher la main et serrer la gâchette de saisie
  (grip), relâcher pour poser ; écran = viser + E (E encore pour poser).
  La valeur du grip est lue directement (pas de nom de bouton).
- Léger : l'état des énigmes est gardé à part (quelques nombres) ; une salle
  détruite puis reconstruite retrouve leviers, pierres et symboles à leur
  place. Pas de physique sur les objets : un seul rayon pour les poser au sol.
- Placement : niveau 1 = 2 leviers (salle des piliers + réserve) pour la grille
  du couloir est, clé dans la morgue ; niveau 2 = 2 pierres de l'ossuaire à
  poser sur les dalles des cryptes ouest et est pour ouvrir l'escalier ;
  niveau 3 = fresque de la chapelle + symboles de la salle des chaînes, clé
  noire dans l'antichambre.
- Mode test : le joueur résout les énigmes tout seul (va au levier, prend la
  clé, porte les pierres, tourne les symboles). Testé dans le cloud : les 3
  niveaux sont traversés sans erreur (3 essais).

### 2026-12-07 — Monstres variés (v10)
- Une seule réserve de monstres, un seul modèle (le zombie Meshy de Tibo),
  une seule bibliothèque d'animations : la sorte change la taille, la couleur,
  la force et le comportement (`Zombie.KINDS`). Pas de nouveau shader, pas de
  mémoire en plus.
  - **faux cadavre** : couché dans la pose de fin de sa chute, il ne réagit
    pas aux tirs au loin ; il se relève (chute jouée à l'envers) quand on
    passe à moins de 3 m, ou quand on lui tire dessus ;
  - **cracheur** (verdâtre) : s'arrête entre 4,5 et 12 m quand il nous voit et
    crache une boule d'acide en cloche (8 PV). La boule est déplacée par le
    CPU avec un seul rayon par image, et vient d'une réserve de 8 ;
  - **colosse** (1,4 fois plus grand, rougeâtre) : lent, 14 PV, un tir dans
    la tête n'enlève que 4 PV, recule rarement, frappe à 25 PV.
- Répartition (plan) : niveau 1 zombies + faux cadavres ; niveau 2 + cracheurs ;
  niveau 3 + colosses ; l'arène du boss est pleine de colosses et de cracheurs.
  La sorte de chaque place est tirée une fois pour toutes (même salle = mêmes
  monstres si on revient).
- Le **rampant** demande une animation de reptation (Mixamo, par ex.
  « Zombie Crawl ») : à télécharger par Tibo comme les autres, puis à cuire.
- Testé dans le cloud : les 3 niveaux traversés 2 fois sans erreur, photos
  des 4 sortes vérifiées.

### 2026-12-07 — Boss final : le Gardien (v11)
- `scripts/enemies/boss.gd` : un géant (3,1 fois la taille d'un zombie) fait
  avec le même modèle et les mêmes animations. Il attend au fond de l'arène du
  niveau 3 et rugit quand on entre.
- **Phase 1** : le corps ne craint rien. 3 pustules jaunes (poitrine, deux
  avant-bras) suivent ses os : 5 PV chacune, il faut les crever.
- **Phase 2** (pustules crevées) : il devient rouge, court, crache des volées
  de 3 boules d'acide quand on est loin, appelle 2 zombies toutes les 14 s.
  Sa tête s'ouvre : c'est le seul point faible (20 PV).
- Partout : coup au sol à moins de 3,2 m (20 PV au joueur). Barre de vie
  « LE GARDIEN » au-dessus de lui.
- La sortie du donjon ne s'ouvre qu'à sa mort (et celle de ses gardes). Son
  état est gardé si la salle est déchargée.
- Mode test : le joueur vise les pustules puis la tête, garde ses distances
  sans sortir de l'arène. Testé dans le cloud : boss tué 3 fois sur 3, aucune
  erreur.

### 2026-12-07 — Dehors : les ruines (v12)
- Après le Gardien, un escalier remonte à la surface : **niveau 4, les
  ruines** (cour effondrée, cloître, allée des tombes, chapelle sans toit).
  Un levier dans le cloître ouvre le portail ; la chapelle doit être
  nettoyée pour quitter le donjon. Puis le jeu recommence au niveau 1.
- Nouveau style de zone `"ruines"` (donjon_builder.gd) : pas de plafond, murs
  en blocs épais à hauteurs cassées (plus hauts autour des portes pour cacher
  le battant levé), colonnes brisées, blocs de pierre tombés (`"blocs"`).
- Verdure (`scripts/world/nature.gd`, tout fabriqué en code) : sol d'herbe
  avec relief, arbres (tronc + feuillage bosselé), buissons, touffes d'herbe
  en vrais brins (des centaines en 1 seul appel de dessin, cachées au-delà de
  18 m), lierre sur les murs (alpha scissor, pas de transparence chère).
- Ciel gris-vert brumeux (même couleur que la brume : rien à calculer),
  soleil pâle (ombres sur PC seulement), une forêt de 150 grands arbres
  autour des ruines en 2 MultiMesh. Les caves retrouvent leur noir ensuite.
- Champs de niveau nouveaux : `dehors`, `ciel`, `brume`, `fin` (message en
  sortant). Testé dans le cloud : niveau 3 → boss → ruines → retour au
  niveau 1 sans erreur ; photos vérifiées.

### 2026-12-07 — Le dehors s'agrandit (v13)
- Après la chapelle (qu'il faut nettoyer), le niveau 4 continue : chemin
  creux, **cimetière** (rangées de stèles et de croix penchées, tertres de
  terre ; beaucoup de faux cadavres qui sortent quand on passe), **village
  abandonné** (maisons sans toit, murs cassés, une porte chacune), puis la
  **tour en ruine** (murs de 9 m) où se trouve la dernière sortie.
- La porte de la tour est fermée à clé : la clé est sur une tombe du cimetière.
- **Vent** : l'herbe et le feuillage se balancent. Calcul fait par le GPU dans
  le shader des sommets ; le CPU ne fait rien de plus.
- **Chemin de terre** piétiné entre les portes (moins d'herbe, taches brunes).
- Nouvelles décos de zone : `"tombes"`, `"maisons"`. Les objets en plus (croix,
  tertres) passent par `data["extra"]` (un MultiMesh chacun).
- Testé dans le cloud : tout le niveau 4 traversé par le mode test (levier,
  clé, tour), sans erreur.

### 2026-12-07 — Chiens zombies et hache (v14)
- **Chien zombie** (`scripts/enemies/chien.gd`) : un gros chien maigre, côtes
  à nu, yeux rouges. Corps et galop entièrement faits en code (pas de modèle,
  pas d'animation à charger). C'est une sorte de la réserve de zombies
  (`"chien"` dans `Zombie.KINDS`) : même IA, mêmes portes. Très rapide, 2 PV,
  il **bondit** pour mordre quand il est à moins de 3,2 m.
  Présent partout un peu, en meute dans le village du niveau 4.
- **Hache** (`scripts/player/hache.gd`), silencieuse (ne réveille personne) :
  - en VR, on frappe pour de vrai : le tranchant est suivi d'une image à
    l'autre (2 petits rayons seulement quand la main va vite) ; coup normal
    = 2 balles, coup très rapide (> 4,5 m/s) = 3 balles ; vibration au contact ;
  - à l'écran : clic = coup de hache animé.
- **Changer d'arme** : bouton B (main droite) en VR ; 1 / 2, A (clavier
  français) ou molette à l'écran. L'arme tenue s'affiche sur la montre.
- `hit(pos, dir, power)` : les zombies et le boss acceptent un coup plus fort.
- Nouveaux sons (fabriquer_sons.py) : `hache` (souffle), `chien_1/2`.
- Mode test : il prend la hache quand un monstre est à moins de 1,9 m.
  Testé dans le cloud : 4 niveaux et le boss sans erreur, chiens tués à la
  hache et au pistolet. Le geste VR reste à essayer dans le casque.

### 2026-12-07 — Sang sur le visage (v15)
- `scripts/player/sang_visage.gd` : taches et gouttes de sang collées devant
  les yeux (à 30 cm), qui coulent vers le bas, foncent en séchant et
  s'effacent en 2,5 à 4,5 s. Elles arrivent du côté d'où vient le sang.
- Déclencheurs : coup de hache (grosse giclée), tir à moins de 2,5 m
  (7 fois sur 10, plus fort de près), coup reçu.
- Léger : 16 petits carrés créés une fois pour toutes, cachés quand ils ne
  servent pas ; le script ne tourne que quand il y a du sang à l'écran.
  Effacé à chaque changement de niveau.

### 2026-12-07 — Page du jeu (GitHub Pages) et option --propre (v16-v17)
- Option `--propre` : cache la montre de mesure (fps, PV...) pour de belles
  photos et vidéos. Vidéo tournée avec le Movie Maker de Godot :
  `--write-movie video.avi --fixed-fps 30 --quit-after N -- --bench --propre`.
- Le dépôt est **public**. La page du jeu est dans `docs/` (GitHub Pages :
  branche main, dossier /docs) : https://janintibo-art.github.io/jeu-vr-tir/
  Vidéo, photos, boutons de téléchargement Quest 3 / PC, commandes, Sponsor.
- Téléchargements automatiques : le travail `publier` de build.yml met le
  .exe et le .apk de chaque construction réussie dans la version (release)
  `derniere-version`, toujours la même adresse. Modifier seulement `docs/`
  ne relance pas la construction du jeu.

## Points d'attention

- Le corps du joueur suit la tête mais ne bloque pas la marche réelle
  dans la pièce (prototype).
- La destruction d'un morceau se fait en une fois : à étaler si saccade.
- Compilation des shaders : Godot 4.4+ les prépare d'avance, mais un premier
  tir peut encore saccader ; à surveiller dans le journal de perf.

## v18 (2026-12-07) : corrections après le test sur le PC

- À-coup de 441 ms en arrivant dehors (niveau 3 → 4) : les textures du dehors (Nature.init) sont maintenant préparées au lancement du jeu, plus à l'arrivée au niveau 4.
- Clé trop grosse en main : au sol elle reste grossie (×1,8, facile à voir), en main elle reprend ×0,9 en VR et ×0,6 à l'écran.
- Sang sur le visage trop présent : moins de taches (1 à 5), plus petites, plus transparentes, toujours sur les bords de la vue (jamais au centre). Tir de près : 35 % de chances au lieu de 70 %. Hache : force réduite.
- Porte vue « à mi-hauteur » : c'était le battant encore en train de monter quand le joueur passe dessous. La porte s'ouvre maintenant plus tôt (4,2 m au lieu de 3,2) et plus vite (0,5 s au lieu de 0,9) ; elle est en haut avant qu'on arrive. Vérifié par photos devant les 8 portes du niveau 4.
- Testé dans le cloud : niveau 1 et niveau 4 (jusqu'à la sortie de la tour) sans erreur.

## v19 (2026-12-07) : niveau 5, l'asile (demande de Tibo)

- Après la tour du niveau 4 (« Au bout du chemin, derrière la tour, un vieil asile t'attend... »), niveau 5 : l'asile psychiatrique. 18 zones : perron, hall d'accueil, couloir des cellules (6 cellules avec un patient enfermé dans chacune), réfectoire, infirmerie (faux cadavres sur les lits), couloir des bains, hydrothérapie, couloir du bloc, bloc opératoire, couloir et pavillon des agités (sortie finale).
- scripts/world/asile.gd (class Asile, préparé au lancement comme Nature) : faïence blanche sale (carreaux tombés, coulures de rouille), damier noir et blanc, plâtre taché, néons froids. Meubles en code (un ArrayMesh, une surface par matière, dessinés en MultiMesh) : lits en fer avec sangle, fauteuils roulants (parfois renversés), tables de réfectoire avec bancs, baignoires d'eau rouge avec sangles, brancards.
- Nouveaux champs de niveau : "asile", "lumiere" (couleur des lampes), "pannes" (part des lampes qui clignotent, 55 % ici). Nouvelles déco : "lits", "baignoires", "tables", "fauteuils", "brancards" (DonjonBuilder._furniture).
- Nouvelle « énigme » "ecrit" : des mots écrits au sang sur les murs (ILS NE SONT PAS MORTS, AIDEZ-MOI, NE MANGEZ PAS...). Les écrits et fresques ne réservent plus de passage dans la salle (keep_points).
- Énigmes : la clé de l'infirmière (infirmerie) ouvre les bains ; la fresque des bains donne l'ordre des 3 signes du réfectoire, qui ouvrent le bloc opératoire. Le bloc doit être vidé pour continuer.
- docs/.gdignore : Godot ignore la page du jeu (plus de .import dans docs).
- Testé dans le cloud : niveau 4 → 5 et niveau 5 jusqu'à la sortie (66 s en bench), sans erreur ; photos vérifiées.

## v20 (2026-12-07) : graphismes poussés (demande de Tibo : « le plus réaliste possible sur Quest 3 »)

- scripts/core/qualite.gd (class Qualite) : 4 niveaux (0 basse, 1 moyenne, 2 haute, 3 ultra). Par défaut : haute sur le Quest (.apk), ultra sur PC. Option `--qualite=N` (ou basse/moyenne/haute/ultra).
- PC : rendu **Forward+** (project.godot : rendering_method="forward_plus", .mobile="mobile" reste pour le Quest). En ultra : occlusion ambiante (SSAO), lumière indirecte (SSIL), reflets (SSR), brouillard volumétrique (halos autour des lampes ; plus léger dehors), MSAA 8x à l'écran. Vaut aussi pour le casque branché par Link / Air Link.
- Quest (haute) : ombres de la lampe torche, ombre de la lampe du décor la plus proche (Donjon._update_lamp_shadows, toutes les 0,3 s, ombres "dual paraboloid"), ombres du soleil dehors (une carte, 18 m), éclat (glow) des lampes, tonemap AgX + exposition 1,3, contraste léger, filtrage anisotrope sur sols et murs.
- Résolution dynamique dans le casque (Perf.enable_dynamic_scale) : Quest haute de 0,9 à 1,3 (départ 1,1) ; monte de 0,025/s si le GPU a de la marge (< 65 % du budget, aucune image en retard), descend de 0,05 dès qu'il y a des retards. La valeur est affichée dans les lignes [Perf] (« résolution »).
- Asile : relief (normal map) sur la faïence et le damier, carrelage brillant là où il est propre (carte de rugosité).
- À MESURER DANS LE CASQUE : rien n'a pu être mesuré sur un vrai Quest 3. Journal de perf sur le Quest : /sdcard/Android/data/org.jeuvrtir.prototype/files/logs/ (adb pull). Si ça rame : `--qualite=1` ou baisser Qualite.lamp_shadows().

## v21 (2026-12-07) : vraies textures photo (ambientCG, CC0)

- Téléchargées sur le PC de Tibo (avec son accord) et poussées dans la branche `textures-photo` (commit ac69120), reprises ici avec leurs fichiers .import (compression VRAM ETC2/S3TC, mipmaps, normal maps marquées comme telles, 1024 max) : asile_mur (Tiles141), asile_sol (Tiles012), asile_plafond (PaintedPlaster017), herbe (Ground037), pierre (Rock030), ecorce (Bark014), rouille (Metal041B), bois (Planks037A). Crédits dans assets/textures/CREDITS.txt.
- Kit.photo(nom, répétitions, teinte) : charge couleur/normal/rugosité, ou null si absent (le jeu garde alors les textures fabriquées en code).
- Utilisées pour : murs, sol et plafond de l'asile ; sol d'herbe et murs/colonnes en pierre dehors ; écorce des arbres ; portes en fer rouillé (tous les niveaux) ; caisses et tables en bois.
- La branche textures-photo peut être supprimée une fois la v21 poussée sur main.

## v22 (2026-12-07) : niveau 6, le laboratoire secret (choix de Tibo)

- Après l'asile (« Sous le pavillon, un escalier de service descend vers un laboratoire secret... ») : niveau 6, 11 zones. Escalier de service, sas de décontamination (lumière orange), hall avec paillasses, salle des serveurs (lumière bleue, disjoncteur), animalerie (cages, chiens), salle des cuves (lumière verte, cuves avec des corps), couloir et salle de confinement (lumière rouge, boss).
- scripts/world/labo.gd (class Labo, préparé au lancement) : murs en béton (texture photo), dalles techniques en métal avec rivets (fabriquées en code, avec relief), piliers en acier rouillé. Meubles : "cuves" (liquide vert transparent et lumineux, corps dedans), "cages", "paillasses", "serveurs" (voyants).
- Lumière par zone : champ de zone "lumiere".
- Boss paramétrable par niveau (boss_nom, boss_peau, boss_lueur, boss_rage) : niveau 3 = le Gardien, niveau 6 = le Patient zéro (peau verdâtre, lueur verte).
- Énigmes : levier lev6 (courant de l'aile ouest) dans la salle des serveurs ; badge cle6 à l'animalerie pour le couloir des cuves ; la salle des cuves doit être vidée.
- Bench plus malin : il résout les énigmes en chaîne (le badge est derrière la porte du levier) et va chercher les derniers monstres d'une salle à vider.
- Testé : niveau 6 en entier (boss tué, sortie), sans erreur ; photos vérifiées en réglage Quest.

## v23 (2026-12-07) : niveau 7, le grand huit de l'horreur (idée de Tibo)

- Après le labo (« Au fond du labo, un vieux wagon de mine attend sur ses rails... ») : niveau 7, champ de niveau "rail": true. Le Donjon ne charge pas de salles : il lance scripts/world/grand8.gd (class Grand8) et passe au niveau suivant quand le trajet est fini.
- Trajet écrit à la main (Grand8.SCENES : morceaux "droit" / "virage" avec montée ou descente), transformé en un point par mètre (position, cap, décor, vitesse). 1730 m, environ 3 min 12 s. 7 décors (THEMES) : gare (labo), mine (étais en bois), gouffre (pont sur tréteaux au-dessus d'un vide de 28 m, braises au fond, brume orange), souterrains de l'asile (lits, mots au sang), forêt des pendus (dehors, nuit bleue, arbres, stèles), égouts du labo (cuves vertes), gorge rouge (roche rouge, chaînes et corps pendus), puis retour en gare.
- Vitesse : croisière par décor, la pente accélère / freine (4 à 17 m/s), lissée (2,5 m/s² en accélération, 3,5 en freinage), démarrage et arrêt doux.
- Décor construit par morceaux de 24 m (un par image au plus), 110 m devant, 30 m gardés derrière. Sol avec collision (ConcavePolygonShape, double face) pour que les monstres marchent dessus.
- Monstres : 91 groupes (1 à 4) placés à l'avance, qui apparaissent 75 m devant : sur le rail, sur les côtés, ou qui tombent du plafond (mine, asile, labo). Sans "guide" (Zombie.guide = null) ils foncent droit sur le joueur. Le wagon fauche ceux qui sont sur le rail. Max 14 à la fois, ceux restés derrière retournent dans la réserve.
- Wagon : caisse en fer rouillé avec rebords, roues, phare, compteur « MONSTRES VAINCUS » sur l'avant, bruit de roulement fabriqué en code (plus aigu avec la vitesse). Fin : « Monstres vaincus : N sur M ».
- Confort VR : le joueur reste droit (seul le wagon penche), suit les virages du wagon en gardant son regard, vignette (bords de la vue assombris) selon la vitesse de virage et les changements de vitesse.
- Player.rail : on ne marche pas, on vise et on tire (le bench tire tout seul).
- Testé : trajet complet en bench, sans erreur (109 monstres vaincus sur 186), photos de chaque décor.

## v24 (2026-12-07) : un vrai grand huit (demande de Tibo : « c'est plat »)

- Nouveau tracé (Grand8.SCENES), 2 km, environ 3 min 26 s : 6 montées à la chaîne (nouveau morceau "chaine" : pente constante, 3,5 m/s, clac clac de la chaîne, chaîne visible entre les rails), suivies chacune d'une grosse chute (-26 à -36 m, jusqu'à 60° au plus raide), bosses à la suite, spirales qui descendent (gouffre -180°, gorge rouge 160°), virages serrés (rayon 10 à 16 m) pris à pleine vitesse. Nouveau décor "la grotte" (étroite, noire, sans lampe, stalactites) juste après la dernière chute de la forêt : entrée dans une falaise d'un coup, et le noir tombe très vite.
- Vitesse physique : l'énergie se garde (on accélère en descendant, on ralentit en montant, gravité utile 8,3 m/s²), frottement vers la vitesse de croisière sur le plat, relance douce si trop lent, freins avant les chaînes et à l'arrivée. Maxi 24 m/s (86 km/h). Le wagon avance selon la longueur réelle des segments en pente.
- Le wagon se couche dans les virages (selon la vitesse) et penche dans les pentes ; le joueur reste droit (confort VR), vignette selon les virages et l'accélération réelle.
- Objets qui frôlent la tête (Grand8._near_miss) : poutres de mine, gros tuyaux (asile, labo), roches qui pendent (grotte), pendus juste à côté du wagon (enfer). Le bas reste à 2,5 m au-dessus du rail (tête vers 2 m) : rien ne traverse la tête. Plus serrés là où ça va vite.
- Décors ouverts (forêt, gouffre, champ "ouvert") : sol plat sous le point le plus bas, rail sur pylônes (métal dehors, bois dans le gouffre). Les monstres de la forêt apparaissent en bas, sur l'herbe, quand le rail est en l'air ; pas de monstre dans les pentes trop raides.
- Options de test : --rail_depart=M (partir à M mètres), --rail_fige (wagon immobile, sans monstres, pour les photos). En bench : vitesse maxi, altitudes, et tronçons qui se croisent.
- Testé : trajet complet en bench, sans erreur (80 monstres vaincus sur 192), photos du haut des chutes, spirale du gouffre, pylônes de la forêt, bouche de la grotte, poutres, pendus.

## v25 (2026-12-07) : étape 9 (menu, mort, munitions, sauvegarde) et le titre CHARNIER

- Titre choisi par Tibo : CHARNIER. Logo (lettres en chair, sang qui coule) et icône (crâne sanglant sur un tas d'os) faits dans Blender sur le PC (branche logo-charnier, sources dans assets/logo/source/, dossier ignoré par Godot). outils/installeur/preparer_images.py en tire tout le reste : assets/interface/ (logo du menu et de l'écran de démarrage, icône de la fenêtre et de l'exe, icônes de l'APK dont l'icône adaptative), images de l'installeur, docs/logo.png et docs/icone.png. Nom du projet, de l'exe et de l'APK : CHARNIER (l'identifiant Android org.jeuvrtir.prototype ne change pas).
- Menu (scripts/ui/menu.gd, class Menu) : panneau qui flotte devant les yeux, visé avec la manette droite (rayon rouge, gâchette) ou la souris. Au lancement : Continuer (niveau sauvegardé), Nouvelle partie, Choisir un niveau (ceux déjà atteints), Qualité (prise au lancement suivant), Quitter. Pause (Échap ; bouton menu de la manette gauche) : Reprendre, Recommencer le niveau, Menu principal, Quitter ; le jeu est figé (les manettes et le casque continuent à suivre). Pas de menu avec --bench, --capture ou --niveau=N ; --menu (avec --capture) pour le photographier.
- Vie : barre « VIE |||||||||| » sur le dos de la main gauche en VR (en bas à gauche à l'écran), revient doucement (4 PV/s) après 6 s sans coup, bord rouge qui bat sous 30 PV. Mort : « Tu es mort... », fondu, on recommence le niveau en pleine forme. En mode test le joueur ne meurt pas, sauf avec --mortel.
- Munitions : chargeur de 12, compteur lumineux à l'arrière du pistolet (rouge sous 4). Recharger : en VR, la main gauche vient toucher le pistolet (vibration) ; à l'écran, R. Tir à vide : clic et rappel de la commande. Chargeur plein à chaque niveau. Le bench recharge tout seul.
- Sauvegarde (scripts/core/sauvegarde.gd, user://sauvegarde.cfg) : niveau en cours, plus loin atteint, qualité choisie, monstres tués, morts. Écrite au début de chaque niveau.
- Installeur Windows (outils/installeur/charnier.nsi, NSIS, fabriqué par GitHub dans le travail PC) : Installer_CHARNIER.exe, en français, logo sur le côté, page « Comment jouer » (presentation.txt), raccourcis Bureau et menu Démarrer (dont « CHARNIER (sans casque) » = --xr-mode off), « Lancer CHARNIER » à la fin, désinstalleur dans les Paramètres de Windows. Installé pour l'utilisateur seul (pas besoin d'être administrateur). Non signé : Windows affiche un avertissement au premier lancement.
- Page du jeu : logo, icône, bouton « Installer pour PC », lignes Recharger et Pause dans les commandes.
- Grand huit (retour du test PC de la v24) : lampes plus fortes, phare du wagon plus puissant, ambiance un peu plus claire, réserve de 32 zombies et départ seulement quand la réserve est prête (fini les créations en urgence).
- Testé : niveaux 1, 3, 5 et 7 en bench sans erreur de script ; mort et reprise du niveau (test forcé) ; photo du menu ; installeur compilé avec makensis.

## v26 (2026-12-07) : des cris dans le menu et l'installeur (demande de Tibo)

- Nouveaux sons fabriqués à partir de ceux du jeu (ffmpeg : plus aigus, écho) : cri_1 et cri_2 (Sons "cri"), hurlement (Sons "hurlement").
- Menu : un cri à l'ouverture du jeu ; des grognements, aboiements et cris autour du joueur, dans le noir, toutes les 5 à 12 s ; petit bruit en survolant une ligne, bruit de chair au clic, hurlement quand on lance une partie. Les sons marchent aussi en pause (Sons tourne jeu figé).
- Installeur : cri à l'ouverture, grognements sourds en boucle pendant l'installation, hurlement sur la page de fin (et à l'ouverture du désinstalleur). Case « Couper les cris et les bruits » sur la page d'accueil. Fichiers : assets/logo/installeur/accueil.wav, ambiance.wav, fin.wav (joués par Windows avec PlaySound).

## v27 (2026-12-07) : de vrais cris (Tibo trouvait les cris de la v26 peu crédibles)

- 15 sons CC0 d'OpenGameArt téléchargés sur le PC de Tibo (avec son accord), branche sons-horreur, dossier assets/sons/horreur/ avec CREDITS.txt : 4 cris humains, 4 hurlements de monstre, 3 grognements de zombie, 2 os et chair, 2 ambiances bouclables. Les cris fabriqués de la v26 sont retirés.
- Sons : "cri" = cris humains, "hurlement" = monstres, les 3 zombies s'ajoutent aux grognements du jeu, chair_os_2 aux bruits de chair, "os" = craquement d'os.
- Menu : ambiance sombre en boucle (ambiance_menu_1, -14 dB, s'éteint en fondu en lançant la partie), rugissement à l'ouverture, cris / hurlements / grognements au hasard autour du joueur, cri en lançant la partie.
- Installeur : cri humain à l'ouverture, ambiance_menu_2 en boucle (plus basse) pendant l'installation, rugissement à la fin.

## v28 (2026-12-08) : page du jeu corrigée et nouveaux médias

- Bug vu sur le téléphone de Tibo : gros logo rouge « S barré » avec « <MEDIA>@janintibo-art.github.io » par-dessus l'en-tête. C'est le panneau de NoScript (Tor Browser / Firefox + NoScript) qui bloque la vidéo de fond en lecture automatique. Correction : la vidéo de fond n'est plus dans le HTML ; un petit script l'ajoute seulement si le navigateur la lance (sinon, sans script, ou en mode économie de données : image fixe affiche.jpg).
- Textes : 7 niveaux, grand huit, asile et labo, deux boss, menu/vie/sauvegarde. Lien direct vers la vidéo sous le lecteur.
- 13 photos (menu, caves, Gardien, ruines, cimetière, asile, labo, grand huit), nouvelle affiche (asile), nouvel aperçu de fond (12 s), nouvelle bande-annonce de 75 s avec le son du jeu (menu, caves, asile, labo, grand huit, logo final), 12 Mo.
- Tournées dans le cloud : Godot 4.7.2 + lavapipe sous xvfb, `--capture --propre --photos=N --niveau=N` et Movie Maker `--write-movie x.avi --fixed-fps 30 --quit-after 450 -- --bench --propre --niveau=N` (grand huit : `--rail_depart=70`). Attention : `--rail_fige` avec `--capture` donne des photos noires (vue pas sur le wagon) ; la forêt du grand huit est très sombre en vidéo.

## v29 (2026-12-08) : fluidité (demande de Tibo : « ne construire que ce qui se voit »)

- Cause des à-coups mesurée dans le cloud (compteur Godot PIPELINE_COMPILATIONS_DRAW) : la première fois qu'une matière apparaît (cercueils de la Morgue, clé, chien, sang...), la carte graphique prépare son shader en plein jeu. Côté processeur, rien de lourd (aucune tâche de construction au-dessus de 8 ms, sauf la toute première création de zombie, faite pendant le noir).
- Vitrine (scripts/core/vitrine.gd, class Vitrine) : au début de chaque niveau, écran noir jusqu'à ce que la première salle soit construite ; puis tout ce que le niveau peut dessiner (matières du niveau, décor de toutes ses zones, nature dehors, portes, énigmes, réserve : sang/poussière/taches/crachats, armes et hache, vrai modèle de zombie animé, chien, boss) est posé en miniature devant la caméra pendant 6 images, en objet seul + en MultiMesh, avec une lampe et une torche qui font de l'ombre ; puis fondu d'ouverture (0,6 s). Donjon._preparer_niveau. Mesuré au niveau 1 : shaders préparés en plein jeu passés de 6 à 1. Le noir du début dure un peu plus la toute première fois (le temps de préparer les shaders, ce qui causait les à-coups) ; ensuite Godot les garde en cache sur le disque.
- Portails (Donjon._update_portals, chaque image) : une salle voisine n'est dessinée que si sa porte est ouverte ET dans un cône de 80° autour du regard (ou si on est à moins de 2,5 m de la porte) ; jusqu'à 3 portes de suite. Dehors (style ruines) tout reste dessiné. Les monstres d'une salle cachée sont cachés aussi et ne sont plus animés. Les lampes vont dans un nœud à part (« Lumieres_X ») : allumées tant que la porte de leur salle est ouverte, éteintes derrière une porte fermée (finie la lumière qui traversait les murs) ; les ombres de lampes ne choisissent que des lampes allumées. Option `--sans_portails` pour comparer. Le journal du bench affiche « zones chargées N, dessinées M ».
- Au loin : un monstre à plus de 12 m ne fait plus d'ombre (retour sous 12 m, écart de 2 m pour ne pas clignoter) ; au-delà de 20 m, son animation n'est calculée qu'une image sur 6. Le zombie de Tibo a déjà 2 niveaux de détail (LOD) dans zombie.scn ; sur le Quest on passe plus tôt au modèle simplifié (mesh_lod_threshold 2 au lieu de 1). Les décors faits en code sont déjà légers (600 triangles au plus) : pas besoin de LOD.
- Fondu : c'est maintenant Donjon qui rouvre l'écran (plus _next_level ni la mort) ; le grand huit rouvre tout de suite.
- Journal : « [Perf] à-coup de N ms » (image de plus de 25 ms) et « [Perf] shader préparé en plein jeu » pour repérer ce qui reste.
- Testé dans le cloud : niveaux 1 à 7 en bench sans erreur de script, Gardien tué, photo à travers une porte ouverte (couloir et zombie bien dessinés), dos tourné : salle voisine cachée.

## v30 (2026-12-08) : armes et sang réalistes (choix de Tibo sur carte)

- scripts/world/armes3d.gd (class Armes3D) : modèles fabriqués en code, un maillage par arme (environ 1 000 triangles, 2-3 matières : moins d'appels de dessin qu'avant avec les boîtes séparées). Textures faites en code (grain d'acier, polymère, veines du bois, fer taché de sang séché).
- Pistolet : carcasse et rail, canon qui dépasse avec son trou noir, pontet, détente courbe, crosse inclinée grenue, talon de chargeur, chien, sûreté, arrêtoir. Culasse à part (rainures de prise, fenêtre d'éjection, mires à points lumineux) : elle recule à chaque tir et reste ouverte quand le chargeur est vide, jusqu'au rechargement. Léger éclat de l'acier pour rester lisible dans le noir. Compteur de balles déplacé au-dessus de la mire arrière.
- Hache : manche en bois un peu plus épais en haut, poignée en cuir (5 bandes), pommeau en fer, fer « à barbe » plus mince vers le tranchant, œil autour du manche. Point de coup (_edge) recalé sur le nouveau tranchant.
- Sang (gore.gd) : gouttes allongées alignées sur leur vitesse (au lieu des petits cubes), qui rétrécissent en tombant ; petit nuage de sang fin (5 à 9 quads) ; éclaboussure sur le mur derrière le monstre touché si un mur est à moins de 2,6 m (réserve « splat », 30 au plus, les plus anciennes réutilisées) ; gouttes au sol à côté ; flaque sous un corps qui s'étale en 4 s ; 4 formes de taches. Tout le sang partage le même shader et passe par la vitrine (copie qui émet pour les particules).
- Testé dans le cloud : niveaux 1 et 3 à 7 en bench sans erreur ; photos en studio des deux armes et en jeu (gouttes, flaque). Shaders préparés en plein jeu au niveau 1 : 2 (6 avant la v29).

## v31 (2026-12-08) : corrections après le test PC et le premier test au casque

- Test v30 sur le PC (RTX 4070) : aucune erreur, environ 1 ms par image, plus d'à-coup en jeu aux niveaux 1, 3, 5, 6. Premier test au casque (Quest Link) : « impeccable » d'après Tibo, mais la clé impossible à ramasser.
- Fluidité au casque : Perf ne lit plus le temps GPU qu'une image sur 15 (GPU_EVERY). La lecture à chaque image faisait attendre la carte graphique avec --render-thread separate (lanceurs VR) : 5,5 ms par image et des à-coups de 42-52 ms ; après : 1,7 ms, plus d'à-coup (mesuré sur le PC).
- Clé et pierres en VR : saisie à 45 cm au lieu de 32 ; et si rien n'est sous la main, on vise l'objet avec la manette (jusqu'à 3 m, sans mur entre les deux) et on serre : il vole jusqu'à la main en 0,2 s (vibration). Relâcher pendant le vol : l'objet est posé à l'arrivée. Saisie ratée : ligne « [Enigmes] saisie ratée ... » dans le journal.
- Mode testeur : dans le menu principal et dans la pause (« Mode testeur ») : vie illimitée OUI/NON, puis le niveau (tous, même pas encore atteints), puis la salle de départ. On part 1,2 m à l'intérieur de la première porte de la salle, tourné vers le milieu (Donjon._zone_start). Rien n'est sauvegardé. Revenir à « Continuer » / « Nouvelle partie » remet le jeu normal. Options en ligne de commande (lanceurs du PC) : --testeur, --zone=X (avec --niveau=N, lettre du plan ou début du nom), --journal (position du joueur toutes les 5 s, comme en bench).
- Compte rendu (scripts/core/rapport.gd, option --rapport=CHEMIN) : résumé, tableau par niveau/salle (temps, ms moyen et pire, retard, GPU), à-coups et shaders avec l'endroit, tous les messages du jeu. Écrit toutes les 30 s et à la fermeture. Sur le PC, les lanceurs 6_vr_compte_rendu.bat et 7_vr_testeur.bat (dossier Bureau\Jeu_VR_Tir_github, hors dépôt) font aussi une analyse du journal (analyser_vr.ps1). Garder les débuts de ligne qu'elle lit : « [Perf] image ... », « [Perf] à-coup de », « [Perf] shader préparé en plein jeu », « [Donjon] ... joueur dans « » », « [Message] », « [Enigmes] », « Mode testeur ».
- Pistolet plus lisible dans le noir : petite lumière douce (45 cm, sans ombre) au-dessus de l'arme.
- Sang : gicle vers l'arrière du monstre (sens de la balle) au lieu de vers le tireur : plus de grosse goutte collée devant la caméra.
- Grand huit : vitrine au départ (Donjon._preparer_rail, Grand8.vitrine), réserve de 40 zombies, pas de monstre avant le départ (c'étaient les « réserve vide » du début), attente de la réserve jusqu'à 15 s.
- Branche claude/testeur-vr (faite sur le PC, commit f97eab9) fusionnée dans cette version.
- Testé dans le cloud : niveaux 1, 3, 5, 7 en bench sans erreur ; départ testeur dans la Morgue (vie illimitée, sauvegarde coupée) ; clé visée à 2,3 m qui vole jusqu'à la main.

## v32 (2026-12-08) : grand huit fluide, wagon sans bordures, mode assis / debout

- Cause des saccades du grand huit au casque (journal VR de Tibo, 206 à-coups de 50-68 ms toutes les 2 s environ) : chaque boîte du décor (rails, traverses, poutres, étais) était un BoxMesh lu par SurfaceTool.append_from. Avec --render-thread separate, chaque lecture fait attendre la carte graphique (7 738 fois en une partie). Correction : Grand8._prim ajoute directement les sommets d'une boîte / d'un cylindre de taille 1, lus une seule fois au début (_init_prims).
- Les morceaux de 24 m sont maintenant calculés dans un fil à part (WorkerThreadPool, Grand8._plan_chunk : aucun noeud, aucun appel au rendu) ; le jeu n'ajoute que le résultat par petits bouts dans le budget de chaque image (Streamer.queue_build : un maillage par matière, la collision, les objets par paquets de 12). Deux morceaux en calcul au plus. Les 6 premiers sont faits tout de suite (écran noir). Mesuré dans le cloud : 6 ms par morceau dans le fil, 0 à 1,6 ms dans l'image ; trajet complet en bench sans à-coup.
- Les « 33 shaders à 2 s » vus sur le PC au niveau 7 : c'est la vitrine elle-même (temps compté depuis le lancement du jeu, --niveau=7), donc derrière le noir.
- Wagon sans bordures : plancher, rebord de 12 cm, petit pupitre bas et incliné qui porte le compteur ; phare descendu.
- Mode assis / debout : ligne « Je joue : ASSIS / DEBOUT » dans le menu principal et la pause, gardée dans la sauvegarde (reglages/assis). Assis, en VR : la vue est remontée de 1,65 m moins la hauteur des yeux mesurée par le casque (2 s après le lancement, ou au changement dans le menu ; 0,45 m tant que le casque ne donne pas la tête). Journal : « [Joueur] Mode assis : vue remontée de X m ».
- Dans le wagon : le pistolet se recharge tout seul quand il est vide (Tibo est mort 2 fois faute de balles).
- Conseil : régler Quest Link sur 90 Hz dans l'appli Meta Quest (le casque était à 72 Hz).

## v33 (2026-12-24) : le wagon de la mort, modélisé dans Blender (demande de Tibo)

- Le wagon du grand huit est maintenant un vrai modèle : un cercueil de fer et de planches, crâne cornu à l'avant (yeux rouges, phare entre les mâchoires), côtes et vertèbres sur les flancs, mains coupées agrippées au rebord, bougies sur des crânes, lames à l'avant, chaînes, sang. Le compteur est posé sur une pierre tombale basse (« MONSTRES VAINCUS » est dans le modèle, le Label3D n'affiche que le nombre).
- Toujours bas, pour jouer assis : flancs sous 0,6 m, pointe des cornes et flammes sous 0,76 m au-dessus du rail. Le siège ne change pas.
- Fabriqué par outils/blender/wagon_mort.py (Blender 5.x en ligne de commande, ou module Python bpy ; demande scikit-image et Pillow). Le script fait la forme, puis cuit toutes les matières dans 4 images : assets/modeles/wagon/ couleur, normal, orm (R = ombre, V = rugosité, B = métal), lueur. Méthode réutilisable pour d'autres objets : `python outils/blender/wagon_mort.py -- <dossier> <taille>` (512 pour un essai rapide, 2048 pour le jeu).
- Fluidité : environ 19 500 triangles, une seule matière, 3 objets à dessiner (caisse + 2 essieux). Les roues tournent selon la vitesse. Une petite lampe de bougies qui vacille (2,3 m, sans ombre) ; le phare est descendu dans la gueule du crâne. Tout passe par la vitrine du début de niveau.
- Pistes suivantes pour Blender : le chien zombie (corps en boîtes dans chien.gd), les corps des cuves (labo.gd) et les pendus de la gorge rouge (grand8.gd) qui sont aussi des boîtes, les arbres de la forêt (nature.gd), puis les meubles de l'asile.

## v34 (2026-12-24) : chien, morts et arbres faits dans Blender (« C'est parti pour blender »)

- Outils communs : outils/blender/atelier.py (matières, formes lissées, cuisson en 4 images, export). wagon_mort.py l'utilise aussi. Dans le jeu : Kit.cuit(nom) fait la matière d'un modèle cuit, Kit.maillages(chemin) donne ses maillages par nom.
- Chien zombie (outils/blender/chien.py, assets/modeles/chien/) : dogue décharné, flanc droit ouvert sur les côtes, moitié gauche du crâne à nu, crocs, yeux rouges. 5 400 triangles, 19 os, un seul objet à dessiner par chien (9 avant). chien.gd ne fait plus que l'animation des os : galop avec pattes qui plient, dos qui se creuse, il renifle le sol au repos, ouvre la gueule en mordant, tombe sur le flanc. Même interface (reset, play, animate) et même taille : l'IA et les zones de tir ne changent pas.
- Morts (outils/blender/corps.py, assets/modeles/corps/) : « Noye » dans les cuves (niveau 6 et grand huit), « Pendu » dans la gorge rouge, à la place des boîtes. Labo.corps.
- Forêt du grand huit : arbres morts (outils/blender/arbre.py, Nature.arbres, écorce photo) à la place des troncs de 1 m avec un feuillage qui flottait à 5 m ; près du rail, des pendus aux branches. Brume plus claire (sans lampe en plus). Sol corrigé (Grand8._open_floor) : dans les virages serrés, la bande de 40 m se retournait et laissait des trous. Les arbres verts des ruines (niveau 4) ne changent pas.
- Testé dans le cloud : grand huit en entier, niveaux 1, 4 et 6, sans erreur de script ; photos vérifiées. À mesurer au casque : la forêt et les cuves (plus de triangles qu'avant).
- Reste pour Blender : meubles de l'asile (lits, fauteuils, baignoires, brancards), arbres des ruines.

## v35 (2026-12-25) : la Bête, boss du grand huit (demande de Tibo : « Oui je veux bien »)

- Test au casque de la v34 (journal du 25/12, Quest Link à 72 Hz) : « tout est plutôt fluide », 1,26 % d'images en retard. Deux défauts : 36 images/s pendant 4 à 5 s au départ, à-coups juste avant la forêt.
- La Bête de la gorge rouge (scripts/enemies/bete.gd, outils/blender/bete.py, assets/modeles/bete/) : géante à six bras, crâne cornu, 14 560 triangles, un seul maillage, une seule matière 2048. Elle double le wagon au plafond, se laisse tomber devant et galope à reculons face au joueur (il joue assis : jamais à se retourner).
  - Phase 1 : six yeux, 3 balles chacun. Phase 2 : coeur dans la gueule, 14 balles. Signal (bras levé, rugissement) puis griffe, 15 dégâts ; 3 touches pendant le signal la font reculer.
  - Elle bloque la chaîne de la dernière montée, 12 m avant le sommet, tant qu'elle vit : le combat n'est pas limité en temps.
  - Morte, elle dévale la pente et s'écrase au fond de la gare (52 m, nouveau mur du fond, le wagon s'arrête 17 m avant : BUTOIR).
  - Mort du joueur face à elle : on repart 20 m avant son antre (Grand8.reprise), pas du début.
  - Pas de collision physique : le pistolet interroge Gun.cible (Bete.tir), calcul exact dans le même repère que l'image.
- Gorge rouge : plus de petits monstres (dens 0), pendus écartés du milieu, dernière descente plus raide (-18 m).
- Netteté dans le casque (Perf._update_scale) : départ à 1,10 au lieu de 1,40 (ultra PC), baisse rapide si une image sur deux est en retard, images ignorées juste après un changement, baisse seulement si la carte graphique est chargée, remontée au plus toutes les 15 s. Cause supposée des à-coups avant la forêt : chaque changement de netteté coûtait un à-coup, qui la faisait baisser encore une seconde après. À confirmer au casque : lignes « [Perf] netteté a -> b ».
- Vitrine : la Bête et les mots au sang de l'asile sont préparés derrière le noir. squelette.gd : rotation des os, commune au chien et à la Bête.
- Essais : `--rail_depart=1640` (juste avant la Bête), `--bete_essai` (les balles ne lui font rien), `--mortel`.
- Testé dans le cloud : grand huit en entier, combat complet, blocage de la chaîne, mort et reprise, niveaux 1, 3, 4 et 6, sans erreur de script ; images vérifiées. Pas encore testé sur le PC ni au casque.

## v36 (2026-12-25) : meubles de l'asile et arbres des ruines dans Blender (« Impecable on peut continuer »)

- Meubles (outils/blender/meubles.py, assets/modeles/meubles/) : lit de contention (barreau tordu, sangles, menotte), fauteuil roulant (rayons cassés, dossier déchiré), table du réfectoire avec bancs, assiettes et couteau planté, baignoire d'hydrothérapie (toile sanglée, un bras qui pend), brancard avec un mort sous le drap. Mêmes noms, mêmes tailles au sol (Asile.SIZES) : plan et collisions inchangés. Les cinq partagent une seule matière : 1 appel de dessin par sorte et par salle (3 ou 4 avant), 1 900 à 5 600 triangles. Le lit sert aussi au grand huit.
- Arbres feuillus et buisson (outils/blender/arbre_vert.py, assets/modeles/arbres/verts.glb et feuilles.png) à la place des boules vertes : tronc à racines, vraies branches, feuillage en cartes découpées net. Chene1, Chene2 (874 triangles) dans les salles, une seule sorte par salle ; CheneLoin (226) pour les 150 arbres autour ; Buisson (104). Nature.mat_leaves : normales en boule, coeur plus sombre, vent. `meshes/generate_lods=false` pour verts.glb, sinon Godot enlève des feuilles.
- Saccades de la v35 : la vraie Bête (yeux, barre de vie, lampe) est montrée derrière le noir au départ (Bete.vitrine), et toutes les lettres des messages sont préparées (Player.vitrine_lettres). À confirmer sur le PC : à-coup de 32 ms juste après son arrivée en v35.
- Testé dans le cloud : niveaux 1, 3, 4, 5, 6 et le combat du niveau 7 (45 s), sans erreur de script ; images vérifiées. Pas testé sur le PC ni au casque. À surveiller : ruines sur Quest seul (feuillage découpé, plus coûteux que les boules).

## v37 (2026-12-25) : le Gardien et le Patient zéro refaits dans Blender (« C'est parti »)

- Avant, les deux boss étaient le zombie de base agrandi 3 fois. Ils ont maintenant leur propre corps, leurs os et leurs images (2048), un seul maillage et une seule matière chacun.
- Le Gardien (outils/blender/gardien.py, assets/modeles/gardien/) : geôlier bossu de 5,2 m, cage de fer rivée sur la tête, oeil unique, masse de fer à la place de la main droite, ventre ouvert, chaînes, clés, têtes coupées à la ceinture.
- Le Patient zéro (outils/blender/patient.py, assets/modeles/patient/) : cobaye étiré, crâne scié sur un cerveau qui luit, mâchoire fendue, deux bras de trop dans le dos, scalpels au bout des doigts, camisole déchirée, bonbonnes de sérum reliées au crâne.
- outils/blender/geant.py : squelette, poids, pustule et export, communs aux deux.
- scripts/enemies/boss.gd : même combat, mêmes points de vie, mêmes durées de geste. Animation en code (_pose) : marche et course calées sur la vitesse, coup (le Patient alterne les bras), crachat, blessure, mort (à genoux puis face contre terre). Une pustule crevée laisse voir une plaie. Phase 2 : l'oeil ou le cerveau bat et une petite lampe sans ombre éclaire le visage. Le tronc a sa propre zone de tir (Tronc) : les balles ricochent là où on voit le corps.
- donjon_plan.gd : champ "boss_modele" (gardien ou patient) à la place des couleurs boss_peau / boss_lueur / boss_rage.

- Testé dans le cloud : les deux combats jusqu'à la mort du boss et au niveau suivant, sans erreur de script ; images vérifiées. Pas testé sur le PC ni au casque.

### 2026-12-26 — Le rampant (v38)
- Nouveau monstre : un mort coupé à la taille, cheveux devant le visage, dos
  ouvert sur les côtes, colonne et boyaux qui traînent. Fait dans Blender
  (`outils/blender/rampant.py`, 7 615 triangles, 13 os, une matière).
- `scripts/enemies/rampant.gd` : animé en code. Chaque main se plante au sol et
  y reste pendant que le corps avance (calcul épaule-coude-main), l'allure va
  par à-coups. À moins de 1,15 m il se dresse, griffe et mord.
- Il dort à plat ventre, comme un cadavre, et ne se réveille qu'à 6,5 m (ou au
  bruit). 3 PV, un tir dans la tête le tue, 9 PV par coup, 1,15 à 1,7 m/s.
- Même réserve et même IA que les autres (`Zombie.KINDS`), montré par la
  vitrine. À plat ventre et immobile, il ne coûte aucun calcul d'animation.
- Répartition : niveaux 2 (15 %), 3 (15 %), 4 (10 %), 5 (25 %), 6 (20 %). Pas dans
  le grand huit : il serait caché par le bord du wagon.
- Réserve d'effets de sang « blood_big » passée de 6 à 10 (elle était vide à la
  mort du Gardien, vu à l'essai de la v37 sur le PC).
- Testé dans le cloud : niveaux 2 à 6 (40 à 50 s chacun), plus les niveaux 2
  et 5 remplis de rampants, sans erreur de script ; images vérifiées. Pas testé
  sur le PC ni au casque.
