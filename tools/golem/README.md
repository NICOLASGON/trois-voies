# Golem de pierre — sources Blender

Le modèle du héros Golem (`assets/characters/golem/StoneGolem.glb`) est entièrement produit par
script : maillage, squelette, texture et animations. Rien n'est modelé à la main ; pour changer le
golem, on modifie les scripts et on reconstruit.

Testé avec Blender 5.3.

## Reconstruire

```sh
blender -b --python tools/golem/build_golem.py          # écrit StoneGolem.blend et StoneGolem.glb ici
cp tools/golem/StoneGolem.glb assets/characters/golem/
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Options (après `--`) : `--out dossier`, `--no-export`, `--render` (vues du modèle),
`--sheets` (planches d'images par animation, dans `renders/`), `--sheet-yaws -35,90`,
`--sheet-top` (vue plongeante, proche de la caméra du jeu), `--only Idle,Death,Spawn`
(`Spawn` part du tas laissé par `Death` : les générer ensemble).

Dans Godot, `StoneGolem.glb.import` doit garder `animation/remove_immutable_tracks=false` :
chaque animation pose tous les os, pour ne rien laisser de la précédente (la mort déplace
toutes les pierres).

## Voir les animations dans Blender

```sh
blender tools/golem/StoneGolem.blend --python tools/golem/golem_viewer.py
```

Panneau latéral de la vue 3D (touche N), onglet « Golem » : un bouton par animation.

## Fichiers

| Fichier | Rôle |
|---|---|
| `build_golem.py` | Point d'entrée : blocs de roche (`build_chunks`), palette et texture, squelette, rendus. |
| `golem_actions.py` | Les animations, pose par pose (30 images/s). |
| `golem_anim.py` | Squelette de contrôle (jambes en cinématique inverse), cuisson des animations, export glTF. |
| `golem_rocks.py` | Chute des pierres à la mort, rassemblement à la réapparition, rocher de la Roulade. |
| `golem_viewer.py` | Panneau de lecture des animations dans Blender. |
| `StoneGolem.blend` | Dernière construction, pour ouvrir le modèle sans le reconstruire. |

## Structure du modèle

- Squelette « Rig_Large » de KayKit (23 os, mêmes noms et proportions que le Clanker), plus un os
  par pierre (`rock.*`, 66 en tout), enfant de l'os du membre qui la porte.
- Les os `rock.*` ne bougent que dans `Death` (écroulement simulé pierre par pierre), `Spawn`
  (rassemblement) et `Spell_Roll*` (les pierres se resserrent en un rocher qui roule).
- Maillages `StoneGolem_Body/Head/ArmLeft/ArmRight/LegLeft/LegRight`, texture en palette à dégradés,
  matériau `Glow` émissif pour les yeux, le cœur et les runes.
- Animations : `Idle`, `Run`, `Attack_R`, `Attack_L`, `Spell_Spikes`, `Spell_Harden`, `Spell_Roll` (un tour),
  `Spell_Roll_Long` (deux tours),
  `Spell_Avalanche`, `Channel`, `Hit`, `Taunt`, `Death`, `Spawn` (rôles : voir `scripts/units/golem.gd`).
