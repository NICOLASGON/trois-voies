# Démon de feu : sources Blender

Le modèle du héros Démon de feu et les effets de ses quatre sorts sont entièrement produits par
script : maillages, squelettes, textures et animations. Rien n'est modelé à la main ; pour changer
le démon ou un sort, on modifie le script et on reconstruit.

Testé avec Blender 5.3.

## Reconstruire le héros

```sh
blender -b --python tools/demon/build_demon.py     # écrit Demon.blend et Demon.glb ici
cp tools/demon/Demon.glb assets/characters/demon/Demon.glb
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Options (après `--`) : `--out dossier`, `--no-export`, `--render` (vues du modèle), `--sheets`
(planches d'images par animation, dans `renders/`), `--sheet-yaws -35,90`, `--sheet-top` (vue
plongeante, proche de la caméra du jeu), `--only Idle,Death`.

Dans Godot, `Demon.glb.import` doit garder `animation/remove_immutable_tracks=false` : chaque
animation pose tous les os, pour ne rien laisser de la précédente (la mort éteint les flammes).

| Fichier | Rôle |
|---|---|
| `build_demon.py` | Palette, morceaux du modèle, squelette, assemblage. |
| `demon_actions.py` | Les animations, pose par pose (30 images/s), et le mouvement des flammes, ailes, queue, mâchoire et pagne (`secondary`). |
| `demon_anim.py` | Cuisson des animations et export glTF. |
| `Demon.blend` | Dernière construction, pour ouvrir le modèle sans le reconstruire. |

Ces scripts réutilisent les primitives de `tools/sniper/build_sniper.py` ainsi que le squelette et
les outils d'animation de `tools/golem` : une modification là-bas peut toucher le démon.

## Structure du modèle

- Une brute cornue au style des modèles KayKit, sur le squelette « Rig_Large » (23 os, comme le
  Chevalier noir et le Golem), plus ses os propres : `flame.*`, `wing.*`, `wingtip.*`, `tail.*`,
  `jaw`, `cloth.*`, et les points d'accroche `Sort.Bouche` (départ du Souffle) et `Sort.Lame`.
- Maillages `Demon_Body/Head/ArmLeft/ArmRight/LegLeft/LegRight` (environ 6 000 sommets), une texture
  en palette de dégradés, et le matériau lumineux `FlammeHeros`. L'éclat des matières lumineuses en
  jeu est réglé dans `scripts/world/demon_fx.gd` (`GLOW`), pas dans Blender.
- Animations : `Idle`, `Run`, `Attack`, `Spell_Fireball`, `Spell_Ignite`, `Spell_Breath`,
  `Spell_Eruption`, `Channel`, `Death` (rôles : voir `scripts/units/demon.gd`).

## Effets de sort

Chaque sort est une scène à part (squelette, maillage, animations), jouée en jeu par
`scripts/world/demon_fx.gd` :

| Fichier du jeu | Animations | Emploi |
|---|---|---|
| `fx/fireball.glb` | `BouleDeFeu.Vol` (boucle), `BouleDeFeu.Impact` | projectile de la Boule de feu, puis explosion |
| `fx/ignite.glb` | `Embrasement.Debut`, `.Brule` (boucle), `.Fin` | brasier posé sur une unité qui se consume |
| `fx/breath.glb` | `Souffle.Debut`, `.Boucle`, `.Fin` | cône de flammes du Souffle infernal |
| `fx/eruption.glb` | `Eruption` | colonne de lave et pics de roche de l'Éruption |

Pour les reconstruire :

```sh
cd tools/demon
blender -b -P generer_sorts.py -- .          # écrit sorts/*.glb et textures/*.png
cp sorts/boule_de_feu.glb ../../assets/characters/demon/fx/fireball.glb
cp sorts/embrasement.glb ../../assets/characters/demon/fx/ignite.glb
cp sorts/souffle.glb ../../assets/characters/demon/fx/breath.glb
cp sorts/eruption.glb ../../assets/characters/demon/fx/eruption.glb
```
