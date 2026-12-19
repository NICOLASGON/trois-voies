# Sniper : sources Blender

Le modèle du héros Sniper est entièrement produit par script : maillage, texture, fusil et
animations. Rien n'est modelé à la main ; pour le changer, on modifie les scripts et on reconstruit.

Testé avec Blender 5.3.

## Reconstruire

```sh
blender -b --python tools/sniper/build_sniper.py     # écrit Sniper.blend et Sniper.glb ici
```

Options (après `--`) : `--out dossier`, `--no-export`, `--render` (vues du modèle dans `renders/`),
`--sheets` (une planche d'images par animation), `--sheet-yaws -40,90`, `--sheet-top` (vue
plongeante, proche de la caméra du jeu), `--only Rifle_Idle,Prone_In`, `--video` (images d'un film
de contrôle dans `renders/film/`, à assembler avec ffmpeg : la commande est dans `sniper_anim.py`).

## Mettre à jour le jeu

Le jeu lit sa propre copie du modèle. Après une reconstruction :

```sh
cp tools/sniper/Sniper.glb assets/characters/sniper/Sniper.glb
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Le héros est décrit dans `scripts/units/sniper.gd`. Ce script nomme les animations (`Rifle_Idle`,
`Prone_Shoot`…) et place la bouche du fusil (`MUZZLE_STAND`, `MUZZLE_PRONE`) d'après les poses de
`sniper_actions.py` : si une pose de tir ou la longueur du fusil change, ces deux constantes sont à
reprendre. Les animations absentes du modèle (mort, canalisation) sont empruntées à
`assets/characters/Rogue_Hooded.glb`, qui a le même squelette.

## Voir les animations dans Blender

```sh
blender tools/sniper/Sniper.blend --python tools/sniper/sniper_viewer.py
```

Panneau latéral de la vue 3D (touche N), onglet « Sniper » : un bouton par animation.

## Fichiers

| Fichier | Rôle |
|---|---|
| `build_sniper.py` | Point d'entrée : primitives de modélisation, corps, tête, fusil, texture, rendus. |
| `sniper_actions.py` | Les animations, pose par pose (30 images/s). |
| `sniper_anim.py` | Squelette de contrôle (bras en cinématique inverse), cuisson des animations, export glTF. |
| `sniper_viewer.py` | Panneau de lecture des animations dans Blender. |
| `Sniper.blend` | Dernière construction, pour ouvrir le modèle sans le reconstruire. |

## Structure du modèle

- Squelette « Rig_Medium » de KayKit, importé du Rogue (`assets/characters/Rogue_Hooded.glb`) avec
  ses animations : le Sniper joue donc aussi toutes les animations KayKit.
- Maillages `Sniper_Body/Head/ArmLeft/ArmRight/LegLeft/LegRight`, texture en palette à dégradés,
  matériaux `LensGreen` (vision nocturne) et `LensBlue` (lunette) émissifs, `sniper_net` (filet,
  visible des deux côtés).
- Le fusil `SniperRifle` est un objet à part, accroché à l'os `handslot.r` à la place de l'arbalète
  à deux mains du Rogue.

## Animations

Chaque animation part d'une animation KayKit (jambes, bassin, balancement) ; les bras sont remplacés :
le fusil est posé dans l'espace, la main droite le suit, la main gauche vient s'y poser.

| Animation | Rôle |
|---|---|
| `Rifle_Idle` | Attente, fusil en travers du torse (boucle). |
| `Rifle_Run` | Course (boucle). |
| `Rifle_Shoot` | Tir debout : coup de feu à l'image 6. |
| `Rifle_Aim` | Visée debout tenue (boucle). |
| `Rifle_Plant` | Pose d'une mine au sol de la main gauche. |
| `Prone_In` / `Prone_Out` | Se coucher, se relever. |
| `Prone_Idle` | Couché, à l'affût (boucle). |
| `Prone_Shoot` | Tir couché : coup de feu à l'image 2. |

Les autres rôles (coup reçu, mort, rappel) viennent des animations KayKit, que le jeu emprunte au
Rogue (`CharacterModel.anim_source`).
