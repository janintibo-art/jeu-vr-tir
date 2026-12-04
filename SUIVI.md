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
| Moteur | Godot 4.6 (ou plus récent), GDScript | Gratuit, OpenXR intégré, exporte Quest et Windows |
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
  scenes/main.tscn         scène de départ (tout le reste est construit en code)
  scripts/
    main.gd                démarrage : VR ou écran, ambiance, réserves, IA
    core/perf.gd           mesure la fluidité, règle le budget, journal CSV
    core/stream_loader.gd  chargement en threads + file de construction
    core/pool.gd           réserve d'objets réutilisables
    world/chunk_streamer.gd  couloir construit en flux
    world/kit.gd           matériaux et formes partagés
    world/gore.gd          sang, flaques, impacts
    player/player.gd       joueur VR ou écran
    player/gun.gd          pistolet hitscan
    enemies/zombie.gd      mort-vivant
```

## Comment tester sur le PC

Sans casque (mode écran) : ouvrir le projet dans Godot, F5.
ZQSD + souris, clic = tirer, F = lampe, F12 = capture, Échap = libérer la souris.

Test automatique (40 s, avance et tire tout seul, puis quitte) :

```
Godot_v4.6.3-stable_win64.exe --path C:\chemin\vers\jeu_vr_tir -- --bench
```

Capture automatique (prend une image après 8 s puis quitte) :

```
Godot_v4.6.3-stable_win64.exe --path C:\chemin\vers\jeu_vr_tir -- --capture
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
  télécharge Godot 4.6.3 + le plugin OpenXR Vendors 5.2.0, fait tourner le
  jeu 40 s en mode test (échoue s'il y a une erreur de script), puis
  exporte `jeu_vr_tir.exe` (PC) et `jeu_vr_tir_quest3.apk` (Quest 3,
  signé avec une clé de debug). Les fichiers sont dans l'onglet Actions,
  en bas de la page du run, rubrique « Artifacts ».
- `export_presets.cfg` : préréglages « Windows » et « Quest 3 ».

## Plan des prochaines étapes

1. ✅ Prototype minimal (couloir en flux, zombie, arme).
2. ⬜ Premier test sur PC (mode écran + `--bench`), corriger les erreurs,
   première capture.
3. ⬜ Test avec le casque via Quest Link, puis premier `.apk` sur le Quest 3.
4. ⬜ Vrais modèles 3D (zombies animés, arme), sons (grognements, tirs, ambiance).
5. ⬜ Salles variées (morgue, hôpital, égouts) + occlusion culling.
6. ⬜ Gameplay : munitions, rechargement à deux mains, vagues, score.
7. ⬜ Profils de qualité Quest / PC (ombres, résolution, distance de vue).

## Points d'attention

- Le corps du joueur suit la tête mais ne bloque pas la marche réelle
  dans la pièce (prototype).
- La destruction d'un morceau se fait en une fois : à étaler si saccade.
- Compilation des shaders : Godot 4.4+ les prépare d'avance, mais un premier
  tir peut encore saccader ; à surveiller dans le journal de perf.
