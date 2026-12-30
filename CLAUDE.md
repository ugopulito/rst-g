@README.md

- Commentaires de code en anglais. Godot 4.7 : vérifier la doc officielle avant d'ajouter une feature.
- Jamais de rendu GPU depuis WSL (voir README). Contrôle visuel : `GALLIUM_DRIVER=llvmpipe`, un seul processus, CPU et mémoire plafonnés.
- Lancer le jeu ou l'éditeur seulement avec l'accord d'Ugo.
- Commit et push sur `main` délégués : à chaque avancée testée, sans demander (accord d'Ugo du 30/12/2026). Il teste sur une autre machine après `git pull`.
