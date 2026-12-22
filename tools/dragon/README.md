# Dragon : sources Blender

Le modèle du héros Dragon est entièrement produit par script : maillage, squelette, texture et
animations. Rien n'est modelé à la main ; pour le changer, on modifie les scripts et on reconstruit.

Testé avec Blender 5.3.

## Reconstruire

```sh
blender -b --python tools/dragon/build_dragon.py     # écrit Dragon.blend et Dragon.glb ici
cp tools/dragon/Dragon.glb assets/characters/dragon/Dragon.glb
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Options (après `--`) : `--out dossier`, `--no-export`, `--render` (vues du modèle dans `renders/`),
`--sheets` (une planche d'images par animation), `--only Idle,Fly` (planches choisies).

## Voir les animations dans Blender

```sh
blender tools/dragon/Dragon.blend --python tools/dragon/dragon_viewer.py
```

Panneau latéral de la vue 3D (touche N), onglet « Dragon » : un bouton par animation.

## Fichiers

| Fichier | Rôle |
|---|---|
| `build_dragon.py` | Modèle, squelette propre (`Rig_Dragon`, 25 os), texture, cuisson et export. |
| `dragon_actions.py` | Les animations, en fonctions du temps (30 images/s). |
| `dragon_viewer.py` | Panneau de lecture des animations dans Blender. |
| `Dragon.blend` | Dernière construction, pour ouvrir le modèle sans le reconstruire. |

Les primitives de modélisation viennent de `tools/sniper` et `tools/demon`, l'export et les rendus de
`tools/golem`. L'os `Sort.Bouche` est le point d'où part le souffle. Son altitude
ordinaire (`HOVER`) est dans les animations ; l'altitude de Plein ciel est ajoutée par le jeu (`scripts/units/dragon.gd`), qui cale aussi
ses délais de sort sur ces gestes (`EMBER_DELAY`, `GUST_DELAY`, `BREATH_DELAY`).
