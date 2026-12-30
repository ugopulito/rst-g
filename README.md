# Savane

Savane africaine explorable à pied, vue à la première personne. Godot 4.7 (GDScript, renderer GL Compatibility).
Référence visuelle : « AFRICAN SAVANNA - Procedural Environment », Sylvain Lebeau (galerie Poly Haven).

## Lancer

**Ne pas lancer sur le GPU depuis WSL** (`GALLIUM_DRIVER=d3d12`) : le jeu tourne, mais sa fermeture bloque le pilote `dxgkrnl` (processus en état `D`, WSL à redémarrer). Constaté le 30/12/2026.

Jouer sous Windows : `jouer.bat`, dans la copie `C:\Users\UGP\Savane` (Godot attendu dans `%USERPROFILE%\GDEngine`). Mettre la copie à jour après une modification :

```bash
tar -C ~/repos/rst-g --exclude=.git --exclude=.godot/shader_cache --exclude=.godot/editor -cf - . | tar -C /mnt/c/Users/UGP/Savane --no-same-permissions -xf -
```

 Rendu CPU possible sous WSL, pour des captures seulement (2 à 5 s par image).

## Commandes

| Action | Entrée |
|---|---|
| Marcher / courir | ZQSD (touches physiques) / Maj |
| Sauter | Espace |
| Monter sur la moto / en descendre | E (à moins de 3 m / presque à l'arrêt) |
| Conduire | Z gaz, S frein puis marche arrière, Q / D tourner, Espace frein fort |
| Vol libre (monter / descendre) | F (Espace / Ctrl) |
| Avancer l'heure | T : aube, midi, fin d'après-midi, coucher, nuit |
| Aide / libérer la souris | H / Échap |

## Structure

- `scenes/main.tscn` : scène principale (environnement, soleil, terrain, décor, herbe, joueur, HUD).
- `scripts/` : `terrain.gd` (relief et collision), `scatter.gd` (arbres, buissons, rochers), `grass_field.gd` (herbe autour de la caméra), `daylight.gd` (cycle jour/nuit, 24 min réelles par jour, réglable sur le nœud `Sun`), `waterhole.gd` (mare et reflets), `campfire.gd` (feu, allumé la nuit), `soundscape.gd` (ambiance et pas), `player.gd`, `motorcycle.gd` (conduite ; scène `scenes/motorcycle.tscn`), `world_data.gd` (format des données générées).
- `shaders/` : terrain, herbe, feuillage, objets, ciel ; `lod.gdshaderinc` gère les niveaux de détail.
- `assets/generated/` : monde et végétation produits par `tools/bake_world.gd`. Ne pas éditer à la main.

## Outils

```bash
python3 tools/fetch_assets.py                               # télécharge les assets de assets/manifest.json
python3 tools/fetch_sounds.py                               # télécharge et prépare les sons (boucles)
godot --headless --path . --import                          # importe les assets
godot --headless --path . -s tools/bake_world.gd            # régénère le monde (10 s)
godot --headless --path . -s tools/bake_motorcycle.gd       # redécoupe la moto (châssis, fourche, roues)
godot --path . -s tools/capture.gd -- <dossier> nom:x,z,hauteur,lacet,tangage[,heure]
```

## Conventions

- Carte de 1024 m, 1 échantillon par mètre, centrée sur l'origine ; joueur limité à ±488 m.
- Un `MultiMesh` = une allocation GPU : garder de grandes tuiles, sinon le chargement explose.
- Modèles scannés : toujours simplifiés via `MODELS` dans `bake_world.gd` (60 à 110 k triangles à l'origine).

## Crédits

Modèles et textures : [Poly Haven](https://polyhaven.com), licence CC0. Sons : [OpenGameArt](https://opengameart.org), licence CC0 (Thimras, PagDev, Wolfgang_, domasx2). Moto : [Custom Harley Davidson FLH 1972](https://opengameart.org/content/custom-harley-davidson-flh-1972) par elopez7, licence CC0, fichiers versionnés dans `assets/vehicles/` (archive source de 86 Mo). Liste dans `assets/manifest.json`. Acacias, buissons, herbe et termitières : générés par le projet.
