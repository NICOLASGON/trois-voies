# Démon de feu : sources Blender

Le modèle du héros Démon de feu (`assets/characters/demon/Demon.glb`) et les effets de ses quatre
sorts (`assets/characters/demon/fx/*.glb`) sont entièrement produits par un seul script : maillages,
squelettes, textures et animations. Rien n'est modelé à la main ; pour changer le démon ou un sort,
on modifie le script et on reconstruit.

Testé avec Blender 5.3.

## Reconstruire

```sh
cd tools/demon
blender -b -P generer_demon.py -- .          # écrit demon.blend, demon.glb, sorts/*.glb, textures/*.png
cp demon.glb ../../assets/characters/demon/Demon.glb
cp sorts/boule_de_feu.glb ../../assets/characters/demon/fx/fireball.glb
cp sorts/embrasement.glb ../../assets/characters/demon/fx/ignite.glb
cp sorts/souffle.glb ../../assets/characters/demon/fx/breath.glb
cp sorts/eruption.glb ../../assets/characters/demon/fx/eruption.glb
cd ../.. && /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

Options (après `--`) : `--render` (vues `apercu_*.png` du modèle et des sorts), `--video` (petites
vidéos des animations, avec ffmpeg). Variables : `VUES=devant,tete,…` limite les vues rendues,
`HALO=0` retire le halo de compositing.

Dans Godot, les fichiers `.import` des cinq `.glb` doivent garder
`animation/remove_immutable_tracks=false` : chaque animation pose tous les os, pour ne rien laisser
de la précédente (les flammes changent d'échelle d'une animation à l'autre).

## Structure du modèle

- Personnage tourné vers -Y dans Blender (vers +Z une fois dans Godot), côté gauche en +X.
- Un squelette `Demon` de 55 os aux noms français (`Hanches`, `Torse`, `Poitrine`, `Tete`,
  `Bras.L`…, `Robe.1`, `Robe.2`, `Flamme.*`, `Trainee.*`) et deux maillages : `Demon.Corps` et
  `Demon.Trainee` (la traînée de flammes, repliée à zéro hors de la marche).
- Matières lumineuses : `Flamme`, `Lave`, `CoeurDeFeu`, `Braise`, `Orbite`. Leur éclat en jeu est
  réglé dans `scripts/world/demon_fx.gd` (`GLOW`), pas dans Blender.
- Points d'accroche : `Sort.Lame` (pointe de l'épée), `Sort.Bouche`, `Sort.Sol`, `Sort.Main.R`.
  Godot remplace les points par des tirets bas (`Sort_Bouche`, `Sort_BouleDeFeu`…).
- Animations du héros (24 images/s ; rôles : voir `scripts/units/demon.gd`) : `Repos`, `Marche`
  (avec la traînée de flammes), `Attaque`, `Canalisation`, `Touche`, `Mort`, `Sort.BouleDeFeu`,
  `Sort.Embrasement`, `Sort.Souffle`, `Sort.Eruption`.

## Effets de sort

Chaque sort est une scène à part (squelette, maillage, animations), jouée en jeu par
`scripts/world/demon_fx.gd` :

| Fichier du jeu | Animations | Emploi |
|---|---|---|
| `fx/fireball.glb` | `BouleDeFeu.Vol` (boucle), `BouleDeFeu.Impact` | projectile de la Boule de feu, puis explosion |
| `fx/ignite.glb` | `Embrasement.Debut`, `.Brule` (boucle), `.Fin` | brasier posé sur une unité qui se consume |
| `fx/breath.glb` | `Souffle.Debut`, `.Boucle`, `.Fin` | cône de flammes du Souffle infernal |
| `fx/eruption.glb` | `Eruption` | colonne de lave et pics de roche de l'Éruption |
