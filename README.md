# Savane

Savane africaine, canyon de grès rouge (Canyon de Chelly, Arizona) et forêt de pins et de sapins, à explorer à pied ou à moto. Godot 4.7 (GDScript, renderer Forward+).
Référence visuelle : « AFRICAN SAVANNA - Procedural Environment », Sylvain Lebeau (galerie Poly Haven).

## Lancer

**Ne pas lancer sur le GPU depuis WSL** (`GALLIUM_DRIVER=d3d12`) : le jeu tourne, mais sa fermeture bloque le pilote `dxgkrnl` (processus en état `D`, WSL à redémarrer). Constaté le 30/12/2026.

Jouer sous Windows : `jouer.bat` (importe d'abord les nouveautés, environ 5 s), dans la copie `C:\Users\UGP\Savane` (Godot attendu dans `%USERPROFILE%\GDEngine`). Mettre la copie à jour après une modification :

```bash
tar -C ~/repos/rst-g --exclude=.git --exclude=.godot/shader_cache --exclude=.godot/editor -cf - . | tar -C /mnt/c/Users/UGP/Savane --no-same-permissions -xf -
```


Mesures et captures : `tools/bench.gd`, lancé avec le Godot Windows sur cette copie. Au démarrage, l'écran reste noir environ 5 s : `main.gd` compile les shaders en visitant `WARM_VIEWS`, sinon la première apparition d'un objet bloque le jeu 1 à 7 s.

## Commandes

| Action | Entrée |
|---|---|
| Marcher / courir | ZQSD (touches physiques) / Maj |
| Sauter | Espace |
| Monter sur la moto / en descendre | E (à moins de 3 m / presque à l'arrêt) |
| Conduire | Z gaz, S frein puis marche arrière, Q / D tourner, Espace frein fort, Maj wheelie (tenu avec les gaz), S + Ctrl stoppie |
| En l'air | Espace + Q / D whip (contre-braquer pour le ramener : à plat à la réception, c'est la chute), A salto arrière, S + A salto avant |
| Déraper | Espace en virage ; Z + Espace + Q / D à l'arrêt : rond sur place |
| Après une chute | E, ou attendre 3,6 s |
| Vue poursuite / vue pilote | C (sur la moto) |
| Vol libre (monter / descendre) | F (Espace / Ctrl) |
| Avancer l'heure | T : aube, midi, fin d'après-midi, coucher, nuit |
| Qualité d'image | G : Fluide (FSR 1 à 59 %), Haute (FSR 2 à 77 %, par défaut), Ultra (FSR 2 à 100 %) ; choix conservé |
| Course chronométrée | R : départ (ou recommencer). Passer les portes dans l'ordre, la prochaine a des fanions jaunes ; le meilleur tour est rejoué par une moto fantôme |
| Garage : circuit, moto, couleurs de la moto et du pilote | Tab (flèches pour choisir, Échap pour sortir) ; choix conservés |
| Aide / libérer la souris | H / Échap |

Manette (libellés Xbox) :

| Action | Entrée |
|---|---|
| Moto | RT gaz, LT frein, stick gauche tourner, vers le bas wheelie (avec RT), vers le haut stoppie (avec LT), B déraper, en l'air A + stick whip, X salto (avec LT : avant) |
| À pied | stick gauche marcher, RB courir, A sauter ; en vol libre A monter, B descendre |
| Regard / vue | stick droit / LB |
| Monter, descendre, se relever | Y |
| Heure, qualité, vol libre, course, aide | croix haut, bas, droite, gauche ; Start |
| Garage | Back |

## Structure

- `scenes/main.tscn` : scène principale (environnement, soleil, terrain, décor, herbe, joueur, HUD).
- `scripts/` : `terrain.gd` (relief et collision), `scatter.gd` (arbres, buissons, rochers), `grass_field.gd` (herbe autour de la caméra), `daylight.gd` (cycle jour/nuit, 24 min réelles par jour, réglable sur le nœud `Sun`), `waterhole.gd` (mare et reflets), `campfire.gd` (feu, allumé la nuit), `soundscape.gd` (ambiance et pas), `player.gd`, `ground_deform.gd` (ornières : carte de 5 cm par point autour de la caméra, conservée pour la partie), `motorcycle.gd` (conduite, sauts, glisse, caméras ; scène `scenes/motorcycle.tscn`), `ride_sound.gd` (régime, boîte 5 rapports, bruits de la moto), `graphics.gd` (niveaux de qualité, `LEVELS`), `time_trial.gd` (course : portes, chrono, fantôme ; un record par circuit et par moto dans `user://`), `minimap.gd` (portion de piste autour de la moto seulement), `garage.gd` (menu de choix), `bikes.gd` (caractère de chaque moto, `LIST`), `pad.gd` (manette utilisée, vibrations), `rider.gd` (postures du pilote : assis, debout, virage jambe sortie, réception, pied à terre), `gear.gd` (couleurs de la moto et du pilote), `world_data.gd` (format des données générées).
- `shaders/` : terrain, herbe, feuillage, objets, ciel ; `lod.gdshaderinc` gère les niveaux de détail.
- Trois cartes (`MAPS` dans `world_data.gd`) : la carte chargée suit le circuit choisi au garage ; changer de carte recharge la scène.
- `shaders/sandstone.gdshaderinc` : grès stratifié, commun aux falaises (`cliff.gdshader`) et aux pentes du sol (`terrain_canyon.gdshader`).
- Forêt : `bark.gdshader` (pied scanné fondu dans l'écorce), `needles.gdshader` (rameaux photographiés), `tree_far.gdshader` (arbre entier en une image, au-delà de 100 m), `undergrowth.gdshader` (herbe et fougères).
- `assets/generated/` : monde et végétation produits par `tools/bake_world.gd`. Ne pas éditer à la main.

## Outils

```bash
python3 tools/fetch_assets.py                               # télécharge les assets de assets/manifest.json
python3 tools/fetch_sounds.py                               # télécharge et prépare les sons (boucles)
godot --headless --audio-driver Dummy --path . -s tools/build_ride_sounds.gd  # sons de la moto, après fetch_sounds.py
godot --headless --audio-driver Dummy --path . -s tools/build_earth_sounds.gd # bruits de la terre (roulement, glisse), calculés
godot --headless --path . --import                          # importe les assets
godot --headless --path . -s tools/bake_world.gd            # régénère le monde (10 s)
python3 tools/bake_canyon.py <dem.tif> <dossier>             # canyon, étape 1 (30 s) : relief, falaises, emplacements
godot --headless --path . -s tools/bake_canyon.gd -- <dossier> # canyon, étape 2 : fichiers du jeu et arbres
blender --background --factory-startup --disable-autoexec --python tools/forest_extract.py  # forêt, étape 1 (1 min) ; arguments en tête de chaque script
blender --background --factory-startup --python tools/forest_cards.py -- <dossier> sprays|trees # forêt, étape 2 : photographie les rameaux et les arbres
python3 tools/forest_meshes.py <dossier> <textures>          # forêt, étape 3 (40 s) : niveaux de détail, textures
python3 tools/forest_world.py <dossier>                      # forêt, étape 4 (7 s) : relief, ruisseau, emplacements
godot --headless --path . -s tools/bake_forest.gd -- <dossier> [world] # forêt, étape 5 (15 s) ; world : relief et emplacements seuls
blender --background --python tools/build_bike.py -- assets/vehicles/enduro.glb    # modélise la moto
blender --background --python tools/build_rider.py -- assets/characters/rider.glb  # modélise le pilote et son squelette
blender --background --python tools/fit_twin.py -- <source.glb> assets/vehicles/local/twin.glb  # prépare l'Africa Twin (voir Crédits)
blender --background --python tools/build_gates.py -- assets/props/gates.glb    # modélise les portes de la course
godot --path . -s tools/capture.gd -- <dossier> nom:x,z,hauteur,lacet,tangage[,heure]
```

## Tests

Conduite, sans affichage (moins d'une minute chacun ; ils affichent des mesures à relire, sans verdict automatique) :

```bash
godot --headless --audio-driver Dummy --path . -s tools/tests/ride.gd          # monter, rouler, freiner, tronc, mare
godot --headless --audio-driver Dummy --path . -s tools/tests/jump_slide.gd    # saut, glisse
godot --headless --audio-driver Dummy --path . -s tools/tests/wheelie.gd       # accélération, cabrage, pointe
godot --headless --audio-driver Dummy --path . -s tools/tests/falls_tricks.gd  # chutes, figures, dérapages
godot --headless --audio-driver Dummy --path . -s tools/tests/air_shift.gd     # sauts penchés : aucun décalage latéral
godot --headless --audio-driver Dummy --path . -s tools/tests/free_ride.gd -- 1  # fréquence des chutes (graine)
```

`tools/tests/pad.gd` (manette simulée, régime moteur, qualité) et `tools/tests/time_trial.gd -- <circuit> <moto>` (deux tours en pilote automatique), `tools/tests/garage.gd` (menu et minimap) et `tools/tests/sound_mix.gd` (niveaux des sons) se lancent de la même façon.

Performances, avec affichage (Godot Windows, jamais depuis WSL) : `-s tools/tests/perf_compare.gd -- <dossier>` (coût de chaque effet) et `-s tools/tests/perf_hitches.gd -- <dossier>` (cause des images lentes). Résultats en `.txt` dans le dossier.

## Conventions

- Touches et boutons : actions de `project.godot` (`[input]`), jamais de touche lue en dur.
- Un maillage qui suit la caméra appelle `RenderingServer.instance_teleport()` à chaque saut, sinon FSR 2 laisse des traînées.
- Quatre circuits de 700 à 1360 m dans la savane, deux de 620 et 1990 m dans le canyon, deux de 870 et 1460 m dans la forêt (`CIRCUITS` dans `world_data.gd`), creusés dans leur carte : relancer `bake_world.gd`, `bake_canyon` ou `forest_world.py` puis `bake_forest.gd` après une modification ; `WorldData.mud` donne la mollesse du sol, lue par le rendu, les ornières et la conduite.
- Le terrain est sur la couche de collision 2 : la moto lit la carte de hauteur et ne heurte que la couche 1 (arbres, rochers).
- Carte de 1024 m, 1 échantillon par mètre, centrée sur l'origine ; joueur limité à ±488 m.
- Un `MultiMesh` = une allocation GPU : garder de grandes tuiles, sinon le chargement explose.
- Blender 5.2 portable (`~/opt`), sans affichage ; un `.png` en dernier argument produit des aperçus calculés sur le processeur.
- Modèles scannés : toujours simplifiés via `MODELS` dans `bake_world.gd` (60 à 110 k triangles à l'origine).

## Crédits

Relief du canyon : USGS 3DEP, modèle à 1 m, tuile `USGS_1M_12_x64y400_AZ_NavajoNation_D22` (domaine public, 285 Mo, hors du dépôt). Référence visuelle du canyon : [scène de Seunghee Seo](https://www.artstation.com/artwork/68Zdxn).

Forêt : scène [Pine Forest](https://polyhaven.com) de Poly Haven, licence CC0 (source hors du dépôt).

Modèles et textures : [Poly Haven](https://polyhaven.com), licence CC0. Sons : [OpenGameArt](https://opengameart.org), licence CC0 (Thimras, PagDev, Wolfgang_). Moto : [Freesound](https://freesound.org), licence CC0 (Singular_Estudio, kyles et autres, voir le manifeste). Moto et pilote : modélisés par le projet. Liste dans `assets/manifest.json`. Africa Twin : « [2023 Honda CRF1100L Africa Twin](https://sketchfab.com/3d-models/2023-honda-crf1100l-africa-twin-9486b2638448488ea7e86a753aec0b80) » de VTX_car, CC BY-NC-SA (pas d'usage commercial), provenance incertaine : le fichier reste hors du dépôt, dans `assets/vehicles/local/`, et la moto n'apparaît au garage que s'il est présent. Acacias, buissons, herbe et termitières : générés par le projet.
