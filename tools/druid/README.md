# Druide : sources Blender

Les deux formes du héros Druide, l'homme et l'ours, sont entièrement produites par script : maillage,
texture, et pour l'ours squelette et animations. Pour les changer, on modifie les scripts et on reconstruit.

Testé avec Blender 5.3.

## Reconstruire

```sh
blender -b --python tools/druid/build_druid.py     # écrit Druid.blend et Druid.glb ici
blender -b --python tools/druid/build_bear.py      # écrit Bear.blend et Bear.glb ici
cp tools/druid/Druid.glb tools/druid/Bear.glb assets/characters/druid/
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Options (après `--`) : `--out dossier`, `--no-export`, `--render` (vues dans `renders/`) ; pour l'ours,
`--sheets` (une planche d'images par animation) et `--only Idle,Run` (planches choisies).

## Voir les deux formes dans Blender

```sh
blender tools/druid/Bear.blend --python tools/druid/druid_viewer.py
```

Panneau latéral de la vue 3D (touche N), onglet « Druide » : un bouton par animation.

## Fichiers

| Fichier | Rôle |
|---|---|
| `build_druid.py` | Le druide, sur le squelette KayKit du Mage, dont le jeu lui prête les animations. |
| `build_bear.py` | L'ours : modèle, squelette propre (`Rig_Bear`, 16 os), cuisson et export. |
| `bear_actions.py` | Les animations de l'ours, en fonctions du temps (30 images/s). |
| `druid_common.py` | Texture, matériaux et feuilles, communs aux deux formes. |
| `druid_viewer.py` | Panneau de lecture des animations dans Blender. |
| `Druid.blend`, `Bear.blend` | Dernière construction, pour ouvrir les modèles sans les reconstruire. |

Les primitives viennent de `tools/sniper` et `tools/demon`, la cuisson de `tools/dragon`, l'export et les
rendus de `tools/golem`. `scripts/units/druid.gd` cale ses délais (`CLAWS_DELAY`, `SHIFT_DELAY`) sur ces gestes.
