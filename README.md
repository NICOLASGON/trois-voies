# Trois Voies

[![Dernière version](https://img.shields.io/github/v/release/NICOLASGON/trois-voies?label=version)](https://github.com/NICOLASGON/trois-voies/releases/latest)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf?logo=godotengine&logoColor=white)](https://godotengine.org)

**Un donjon à abattre, trois voies pour y parvenir.** Trois Voies est un MOBA médiéval en 3D, vue de dessus, dans l'esprit des classiques du genre : deux équipes de héros, des vagues de sbires sur trois voies, des tours à faire tomber et le donjon adverse à détruire. Il se joue seul contre des bots, en réseau local ou en ligne.

Le jeu est fait avec Godot 4.8 et écrit en GDScript. La carte, les unités et l'interface sont générées par le code.

![Une partie : l'Archère dans sa base, devant le donjon bleu](docs/images/partie.png)

## Télécharger

La dernière version se trouve sur la page [Releases](https://github.com/NICOLASGON/trois-voies/releases/latest).

| Système | Fichier | Installation |
|---|---|---|
| macOS (Apple Silicon et Intel) | `TroisVoies-<version>-macos.dmg` | Ouvrir le .dmg et glisser l'application dans Applications. |
| Windows 10 ou 11 (64 bits) | `TroisVoies-<version>-windows.zip` | Décompresser puis lancer `TroisVoies.exe`. |
| Linux (x86_64) | `TroisVoies-<version>-linux.tar.gz` | Décompresser puis lancer `./TroisVoies.x86_64`. |

Les exécutables ne sont pas signés, le système affiche donc un avertissement au premier lancement :

- **macOS** : clic droit sur l'application, puis « Ouvrir ».
- **Windows** : dans la fenêtre SmartScreen, « Informations complémentaires », puis « Exécuter quand même ».

**Mises à jour** : à chaque lancement, le jeu regarde si une version plus récente est publiée sur cette page. Si c'est le cas, un bandeau l'annonce en haut du menu principal : « Mettre à jour » la télécharge, l'installe à la place de l'ancienne et relance le jeu. Quand le jeu ne peut pas se remplacer lui-même (dossier protégé en écriture, application macOS lancée depuis son image disque ou depuis le dossier Téléchargements), le bouton ouvre la page de la version. Les versions 1.0.1 et antérieures n'ont pas ce mécanisme : il faut les remplacer à la main une dernière fois.

**Sous Linux**, le jeu utilise Vulkan par défaut : il faut une carte graphique et des pilotes compatibles Vulkan. Si le jeu ne démarre pas ou si l'affichage est incorrect, lancez-le avec OpenGL :

```sh
./TroisVoies.x86_64 --rendering-method gl_compatibility --rendering-driver opengl3
```

## Jouer

![L'écran de sélection des héros](docs/images/heros.png)

- **Solo** : choisissez un héros et affrontez une équipe de bots.
- **Jouer en réseau local** : un joueur héberge un salon, les autres le trouvent automatiquement sur le même réseau.
- **Jouer en ligne** : le menu liste les salons du serveur officiel. La partie démarre quand tous les joueurs du salon sont prêts, après un compte à rebours de 10 secondes ; des bots complètent les équipes.

Clic droit pour se déplacer et attaquer, A Z E R pour les sorts (clavier AZERTY), P pour la boutique, B pour le rappel à la base. La liste complète est dans [Contrôles](#contrôles).

## Sommaire

- [Contenu](#contenu) : héros, sbires, monstres, bâtiments
- [Niveaux et points de compétence](#niveaux-et-points-de-compétence)
- [Attributs et objets](#attributs-et-objets)
- [Contrôles](#contrôles)
- [Lancer depuis les sources](#lancer-depuis-les-sources)
- [Architecture](#architecture)
- [Multijoueur en réseau local](#multijoueur-en-réseau-local)
- [Serveur dédié en ligne (Docker)](#serveur-dédié-en-ligne-docker) : héberger ses propres salons
- [Crédits](#crédits)

## Contenu

- **20 héros au choix** (écran de sélection au lancement ; quelques-uns dans le tableau), contre un héros adverse piloté par l'IA (au hasard ou choisi). Sorts Q W E (4 rangs), ultime R (3 rangs, aux niveaux 6, 11 et 16), appris avec les points de compétence : voir « Niveaux et points de compétence » plus bas.

| Héros | Rôle | Q | W | E | R |
|---|---|---|---|---|---|
| **Archère** | tireuse | Flèche perçante (ligne, transperce) | Volée (7 flèches, ralentit) | Roulade (bond, attaque +60 %) | Pluie de flèches (zone ×4) |
| **Mage** | sorts | Boule de feu (explose en zone) | Prison de givre (immobilise) | Transfert (téléportation) | Météore (zone, étourdit) |
| **Barbare** | mêlée, force | Fendoir (arc, se soigne) | Cri de guerre (frénésie, ralentit) | Bond (saut, dégâts à l'atterrissage) | Tourbillon (3 s autour de lui) |
| **Chasseur** | arbalète | Carreau lourd (marque : +15 % dégâts subis) | Instinct du traqueur (VA, vitesse) | Filet (immobilise, recule) | Tir du traqueur (très longue portée, héros seulement, exécute) |
| **Soldat** | tank | Coup de bouclier (étourdit) | Rempart (bouclier + armure) | Charge (ligne, ralentit) | Étendard de guerre (zone : buff alliés, blesse les ennemis) |
| **Ingénieur** | contrôle | Tourelle automatique (3 max, 25 s) | Piège à ressort (invisible, immobilise, 3 max) | Grenade (repousse) | Canon d'artillerie (tourelle lourde, tirs en zone) |
| **Dragon** | sorts, en vol | Braise bondissante (3 rebonds explosifs) | Bourrasque (cône, repousse et ralentit) | Plein ciel (2,5 s : survole et voit par-dessus tout) | Souffle du dragon (bande de 16 × 6 m, le sol brûle 4 s) |
| **Druide** | métamorphe | Ronces (zone, immobilise) ; ours : Coup de griffes | Sève de vie (soigne les alliés autour) ; ours : Rugissement (ralentit, affaiblit) | Peau d'écorce (bouclier, vitesse) ; ours : Charge (étourdit) | Forme d'ours (18 à 24 s : mêlée, +350 à +850 PV, +30 à +80 dégâts, armure) |

- Effets de contrôle communs (`units/unit.gd`) : étourdissement, immobilisation, ralentissement, repoussement, bouclier, vulnérabilité ; bonus temporaires des héros (`Hero.add_buff`).
- **Carte 3 voies + jungle** : 2 tours par voie et par équipe, donjons (nexus), églises (soin et réapparition), 8 camps de jungle, 2 monstres épiques (Golem de givre, Golem de givre ancien).
- **Jungle en forêt dense** (`world/jungle_layout.gd`) : tout l'intérieur de l'anneau des voies est une masse d'arbres, où sont creusés des sentiers étroits et sinueux, les clairières des camps et quelques clairières secondaires (dont une clairière secrète en cul-de-sac). Les arbres sont l'obstacle principal et le principal écran à la vue.
  - *Relief* : collines boisées, crêtes rocheuses, bosquets de plaine aux arbres serrés, chaos rocheux bas (infranchissables, mais on voit par-dessus).
  - *Bouquets d'arbres isolés* : au bord des voies, sur les berges et le long des sentiers, de petites trouées entourent un bouquet d'arbres dont on peut faire le tour pour rompre la ligne de vue d'un poursuivant.
  - *Hautes terres* : le petit camp de chaque quadrant est sur un plateau ceint d'un escarpement rocheux, prolongé par une corniche qui surplombe la fosse d'un monstre épique ; la clairière secrète est elle aussi en hauteur. On y accède par des rampes dallées. Depuis le bas on ne voit pas ce qui s'y trouve, depuis le haut on voit en contrebas. Le déplacement reste à plat : la hauteur est une règle de vision, signalée par le sol sec et pierreux, l'escarpement et les rampes.
  - Le plan est décrit pour un quadrant (listes `CLEARINGS`, `CORRIDORS`, `CLUMPS`, `HIGH_GROUND`…) puis reproduit par symétrie ; il est converti en grille de 200 × 200 cellules d'où sortent les collisions, le relief, les arbres (MultiMesh par blocs de carte), le fond de la mini-carte et la ligne de vue. Les poches inaccessibles sont bouchées, et le maillage de navigation ne garde que le sol relié au centre de la carte : aucune unité ne peut se retrouver enfermée.
- **Bases en village médiéval fortifié** (`world/base_builder.gd`) : enceinte de remparts entièrement close, sauf trois portes de la largeur d'une voie, flanquées de tours de garde à bannières ; les tours intérieures gardent les portes ; donjon (le nexus) au centre, église au fond (soin, réapparition, boutique), caserne, forge, maisons, moulin, taverne, marché, puits et rues pavées. Murs et bâtiments sont des obstacles.
- **Vagues de sbires** toutes les 30 s (3 mêlée + 3 lanceurs par voie).
- Or, expérience (niveau 25 max, un point de compétence par niveau), attributs (Force, Agilité, Intelligence), boutique de 36 objets à recettes, rappel, mini-carte : voir « Attributs et objets » plus bas.
- **Téléportations mises en scène** (`world/recall_fx.gd`, `world/teleport_fx.gd`, shaders `recall_circle`, `light_beam`, `dissolve`, `ghost`, `streak`) :
  - *Rappel* (6 s) : un cercle runique à la couleur de l'équipe s'inscrit au sol dans le sens des aiguilles d'une montre (c'est la jauge du rappel), un rideau de lumière monte du tracé, des lucioles s'élèvent et une colonne de lumière s'intensifie ; à la fin le héros se dissout en lumière, le cercle implose, puis le héros se matérialise devant son église sous une colonne descendante. Une interruption fait grésiller et s'éteindre le tracé. Les ennemis ne voient l'effet que s'ils voient le héros.
  - *Transfert du Mage* : image rémanente au départ, traînée d'arcane entre les deux points, éclat et matérialisation à l'arrivée (moins de 0,4 s, le déplacement reste instantané).
- **Musique** (`audio/music.gd`, singleton `Music`) : la piste suit l'état du jeu et se fond dans la suivante : menu et salon, partie au calme, base, combat de héros (un héros adverse en vue et à portée), monstre épique, victoire ou défaite. Une piste quittée reprend là où elle s'était arrêtée. Volume dans les Paramètres (Coupée, Basse, Moyenne, Forte), mémorisé dans `user://settings.cfg`. Pas de musique en `--autotest`, sans écran ni sur un serveur dédié.
- **Effets sonores** (`audio/sfx.gd`, singleton `Sfx`) : attaques, projectiles, sorts (par famille : feu, givre, foudre, choc, magie, soin, ombre…), morts, pièges, téléportations, et interface (clics, achats, montée de niveau, annonces). Les sons du monde sont placés dans l'espace autour du point que regarde la caméra, et on n'entend que ce que son équipe voit. Ils se greffent sur les événements déjà diffusés aux clients (effets visuels, animations, projectiles, morts) : un nouveau sort qui réutilise ces effets est sonorisé sans rien ajouter. Tables de correspondance en tête de `sfx.gd` (`FX_SOUNDS`, `ANIM_SOUNDS`). Volume « Effets sonores » dans les Paramètres.
- Victoire en détruisant le donjon rouge (il faut d'abord une tour intérieure).
- **IA adverse** (`controllers/bot_controller.gd`) : farm avec coups de grâce, échanges quand ils sont favorables, pas de plongée sous tour, retraite, rappel, achats. Le choix des sorts et le plan d'achat sont propres à chaque héros (`bot_fight`, `bot_escape`, `bot_farm`, `bot_build`) : l'IA vise le prochain objet de son plan, achète ses composants un à un, l'assemble dès que l'or suffit, et revend son objet le moins cher quand la besace est pleine. Elle se sert des actifs simples (Frénésie au contact d'un héros, Entrave, Bénédiction quand un allié est blessé, Passage pour fuir) ; elle ne change pas l'attribut des Bottes de l'errant.
  - *En forêt* (`controllers/bot_jungle.gd`) : quand sa voie est calme, l'IA part nettoyer un camp à sa portée (elle estime la durée du combat et les dégâts subis, se limite à sa moitié de forêt tant qu'un ennemi peut rôder en face) et rentre si une vague arrive ou si sa tour est menacée ; à haut niveau, en pleine forme et les ennemis morts ou vus au loin, elle tente un monstre épique, seule ou avec un allié qu'elle appelle. De temps en temps elle monte une embuscade : approche par les sentiers hors de la vue de sa proie, affût derrière les arbres, puis assaut si l'échange est favorable. En fuite, elle rompt la ligne de vue de son poursuivant (sentier, bouquet d'arbres) et attend de l'avoir semé pour se rappeler. Elle ne triche pas avec le brouillard : dernière position vue des ennemis, camps supposés occupés d'après les délais de réapparition, pas de poste d'embuscade au pied d'un plateau adverse.
- **Brouillard de guerre avec ligne de vue** (`world/fog_of_war.gd`, `shaders/fog.gdshader`) : chaque unité alliée éclaire un rayon, mais les arbres, collines, crêtes et remparts arrêtent la vue. Chaque source de vision lance des rayons sur la grille de la jungle et dessine son polygone de visibilité dans la carte de vision (256 × 256, rendue par le GPU, bords adoucis par le shader). On se cache en passant derrière les arbres ; depuis le bas, on ne voit pas sur les hautes terres. Les ennemis et monstres hors de vue sont cachés (écran, mini-carte, barres de vie) et ne peuvent plus être ciblés : une unité perd sa cible quand elle la perd de vue, et sbires, tours et tourelles n'attaquent que ce que leur équipe voit. L'IA y est soumise aussi. Les effets (sorts, projectiles, zones, téléportations) posés hors de vue sont masqués eux aussi, visuel par visuel, et reparaissent si l'endroit est découvert ; ceux de l'équipe du joueur restent montrés, comme ses retours d'interface (visée, repère de clic, signaux). Les bâtiments (tours, donjons) restent toujours visibles.
- **Modèles 3D animés** (`visual/character_model.gd`) : héroïnes, sbires squelettes, monstres, tours, châteaux et arbres issus des packs KayKit. Les personnages sont agrandis par `Game.CHARACTER_SCALE` (1,6).
- **Rendu** : sol procédural (`shaders/ground.gdshader`) dont les chemins de terre, places et rues pavées sont peints dans un masque (virages arrondis, bords irréguliers) ; jungle en forêt dense sur un relief bosselé (herbe sur le dessus, roche sur les pentes et les crêtes), sous-bois sombre, arbres petits en lisière et grands au cœur des massifs pour ne pas masquer les sentiers à la caméra ; rivière animée aux bords fondus (`shaders/water.gdshader`) ; tonemapping ACES, occlusion ambiante (SSAO), halo lumineux, ombres douces, MSAA ×8.
- **Interface** (`ui/ui_style.gd`) : système de design médiéval, entièrement vectoriel et dessiné dans le code : manuscrit enluminé, parchemin patiné, cuir et bronze noirci, filets et écoinçons dorés, émaux lapis (équipe bleue) et sang-de-bœuf (équipe rouge). Typographie : Cinzel et Cinzel Decorative pour les titres, EB Garamond pour le texte et les chiffres (`assets/fonts/`, licence OFL ; polices système à empattements en secours).
  - *En jeu* : bandeau héraldique du score et du chronomètre (`ui/top_banner.gd`) ; pupitre du héros (`ui/hero_panel.gd`) avec portrait en médaillon cerclé de l'expérience, sorts dans des alvéoles dorées (voile de recharge en secteur, touche sur un cartouche de parchemin), jauges émaillées, attributs (le principal rehaussé d'or), besace d'objets (voile de recharge et chiffre de la touche sur les objets à actif, infobulles) et bourse cliquable ; mini-carte encadrée de fer et d'or ; barres de vie assorties (`ui/health_bars.gd`).
  - *Boutique* (`ui/shop_panel.gd`) : le « Registre du Marchand », feuille de parchemin à cinq onglets (Composants par palier, Force, Agilité, Intelligence, Divers ; l'onglet et les articles qui servent l'attribut principal du héros portent un losange à sa couleur). Chaque article a sa carte (icône, stats, passif ou actif, recette en miniature avec les pièces déjà possédées, somme restant à payer, sceau de cire s'il est acquis). À droite, la besace (clic droit : revendre) et la notice de l'article choisi : effets, recette pièce par pièce (composants acquis cochés, prix du parchemin de recette), « Utilisé dans », et un bouton qui assemble l'objet ou, si l'or manque, achète le prochain composant abordable.
  - *Portraits des héros* (`ui/hero_portraits.gd`) : le vrai modèle 3D de chaque héros (même modèle, équipement et teinte d'équipe qu'en jeu) est photographié en buste, de trois quarts, dans un studio hors écran (lumière principale chaude, contre-jour à sa couleur), une seule fois au démarrage, puis gardé en texture (version en couleurs et version grisée). On les retrouve en niche cintrée sur l'écran de choix, en médaillon dans le pupitre (grisé pendant la réapparition), aux deux bouts des bannières d'élimination et sur l'écran de fin ; l'écu de classe reste en insigne sur le coin du cadre. Sans affichage (mode `--headless`) ou avec `--no-portraits`, l'emblème héraldique les remplace.
  - *Icônes* (`ui/ui_icons.gd`) : les 36 objets (teintés par famille : rouge sang-de-bœuf pour la Force, vert pour l'Agilité, lapis pour l'Intelligence, or et cuir pour le reste), le parchemin de recette et les emblèmes héraldiques des 6 héros sont des dessins vectoriels partagés par la boutique, l'inventaire et les écrans.
  - *Écrans* : choix du héros en salle d'armes (bannières des deux camps, un cartouche à portrait par héros, `ui/hero_select.gd`), menu de pause et écran de victoire / défaite sur panneaux ornés (`ui/ornate_panel.gd`, `ui/ornate_button.gd`).
  - Curseur en pointe d'ivoire, épée au survol d'une cible (`ui/cursors.gd`) ; éliminations mises en scène (`ui/kill_feedback.gd` : cartouche aux portraits du tueur et de la victime, titre doré, pièces qui volent jusqu'à la bourse).
- **Sorts dirigés** (`controllers/aim_indicator.gd`) : appuyer sur un sort affiche son indicateur au sol (ligne, éventail, bond, zone), qu'on oriente à la souris.

## Niveaux et points de compétence

Le modèle est celui des cartes d'arène de Warcraft III (genre DotA) ; les sorts et leurs noms restent ceux de ce jeu.

- **25 niveaux.** Chaque niveau, le premier compris, donne un **point de compétence** à dépenser. Le héros commence au niveau 1 avec un point.
- **Sorts de base (Q W E) : 4 rangs.** Le rang n s'apprend au niveau 2n − 1 au plus tôt (rangs aux niveaux 1, 3, 5 et 7).
- **Ultime (R) : 3 rangs**, aux niveaux 6, 11 et 16.
- **Bonus d'attributs : 10 rangs**, chacun +2 Force, +2 Agilité et +2 Intelligence, sans condition de niveau.
- Total : 4 × 3 + 3 + 10 = 25 points, un par niveau. Un sort de rang 0 ne se lance pas.
- **Expérience** (`Hero.xp_to_next`) : 250 + 45 (n − 1) + 4 (n − 1)² pour passer du niveau n au suivant (250 au niveau 1, 1100 au niveau 11, 3401 au niveau 24 ; 35 700 en tout). En 3 contre 3 (tests automatiques), le niveau 6 arrive vers 6 min, le 11 vers 13 min, le 16 vers 21 min (médianes) ; le 25 seulement dans les longues parties (niveau 19 au mieux à 25 min). Sbires et monstres rapportent plus avec le temps (`Game.scale_creep`). Tuer un héros rapporte 60 + 30 % de l'expérience de son prochain niveau, partagée entre les héros proches.
- **Réapparition** : (5 + 1,75 × niveau) s, au rythme de `Game.PACE_RESPAWN` (environ 5,5 s au niveau 1, 39 s au niveau 25).
- **Rangs des sorts** (`ranks` dans la fiche de chaque sort) : dégâts, durées des contrôles, ralentissements, rayons, distances, recharges et coûts en mana montent avec le rang ; les dégâts gardent une petite part qui suit le niveau du héros (`scale`) et leurs ratios (dégâts d'attaque, puissance des sorts du Mage, PV max du Soldat). Réglage : pour un sort qui valait autrefois A + B × niveau, le rang r vaut A − 1,5 B + 2,5 B r (sorts de base) ou A + B + 2,5 B r (ultime), plus 0,5 B par niveau au-delà du premier : un sort monté en premier gagne en puissance tôt, les autres plus tard, et l'ensemble reste proche de l'ancien équilibre au même moment de la partie (niveaux 1, 6, 11, 16), un peu au-dessus au niveau 25.

| Héros | Q | W | E | R |
|---|---|---|---|---|
| Archère | Flèche perçante : 85 à 275 dégâts, recharge 7 à 5,5 s | Volée : 44 à 149 dégâts, ralentit de 20 à 35 % | Roulade : attaque suivante +30 à +75 %, bond de 4 à 5,5 m | Pluie de flèches : 120 à 220 par vague, ralentit de 30 à 50 %, rayon 5 à 6 m |
| Mage | Boule de feu : 100 à 325 dégâts, recharge 6 à 4,5 s | Prison de givre : 72 à 237 dégâts, immobilise 0,9 à 1,5 s | Transfert : 5,5 à 8,5 m, recharge 17 à 11 s | Météore : 410 à 710 dégâts, étourdit 0,8 à 1,2 s |
| Barbare | Fendoir : 78 à 288 dégâts, soin 4 à 7 % par héros | Cri de guerre : +25 à +55 % vitesse d'attaque, ralentit de 20 à 35 % | Bond : 62 à 227 dégâts, 6,5 à 8 m | Tourbillon : 74 à 144 par coup, +20 à +40 % vitesse |
| Chasseur | Carreau lourd : 90 à 315 dégâts, marque +10 à +20 % | Instinct : +30 à +60 % vitesse d'attaque, +14 à +26 % vitesse | Filet : 45 à 158 dégâts, immobilise 1 à 1,75 s | Tir du traqueur : 345 à 620 dégâts (jusqu'au double sur cible blessée) |
| Soldat | Coup de bouclier : 65 à 255 dégâts, étourdit 0,75 à 1,2 s | Rempart : bouclier 110 à 335 (+6 % PV max), armure +15 à +30 | Charge : 60 à 210 dégâts, ralentit de 30 à 45 %, 6 à 7,5 m | Étendard : alliés +22 à +32 dégâts et +20 à +30 armure, 36 à 66 dégâts par impulsion, 5 à 7 s |
| Ingénieur | Tourelle : 24 à 69 dégâts par tir, 295 à 557 PV, 2 puis 3 tourelles | Piège : 62 à 227 dégâts, immobilise 1 à 1,75 s | Grenade : 80 à 270 dégâts, rayon 2,6 à 3,2 m | Canon : 119 à 189 par obus, 945 à 1295 PV, 25 à 35 s |

(Valeurs de base par rang, avant la part qui suit le niveau et les ratios.)

- **Interface** : sous chaque alvéole de sort, des losanges d'or marquent les rangs appris (4, ou 3 pour l'ultime) ; un sort pas encore appris est grisé (avec « NIV. 6 » sur l'ultime avant le niveau 6). À droite des sorts, l'alvéole « +2 » du bonus d'attributs et ses 10 barrettes. Quand un point est disponible, un médaillon d'or « + » luit au-dessus de chaque ligne qui peut le recevoir (éclat au passage d'un niveau), une pastille dorée accrochée au cartouche du niveau compte les points à dépenser et la ligne d'expérience l'annonce. L'infobulle d'un sort donne les valeurs de tous les rangs (le rang actuel en or souligné, le suivant en clair) et le niveau requis pour le prochain rang.
- **IA** : chaque héros a son ordre d'apprentissage (`Hero.bot_skill_order`) : le sort principal monté en premier, l'ultime aux niveaux 6, 11 et 16, le bonus d'attributs en dernier. Elle dépense ses points dès qu'elle les gagne ; un sort de rang 0 ne se lance pas, ce que ses choix de sorts respectent déjà (`can_cast_id`).

## Attributs et objets

**Analyse.** Le modèle est celui des cartes d'arène de Warcraft III, pas celui de League of Legends : la puissance d'un héros se lit dans trois attributs, et la boutique est un arbre de recettes plutôt qu'une liste d'objets finis. Chaque héros a une Force, une Agilité et une Intelligence qui montent à chaque niveau, et un attribut principal dont chaque point vaut aussi +1 dégât : un même objet ne vaut donc pas la même chose pour tous, et c'est ce qui donne un sens à des rayons « Force », « Agilité » et « Intelligence ». Côté boutique, on achète de petits composants bon marché, utiles tout de suite, puis on les fond dans un objet assemblé en payant un parchemin de recette : la somme des stats, souvent un peu plus, et surtout un effet unique (passif ou actif). Les composants gardent leur valeur et servent plusieurs recettes (l'Épée longue entre dans cinq objets), ce qui laisse bifurquer en cours de partie ; les six emplacements de la besace obligent à assembler et à revendre les objets de début de partie. Les noms, les icônes et les recettes sont propres à ce jeu.

**Attributs** (`units/hero.gd`) :

| Attribut | Par point gagné | Héros |
|---|---|---|
| Force | +18 PV, +0,05 PV/s | Barbare, Soldat |
| Agilité | +0,4 armure, +0,7 % de vitesse d'attaque | Archère, Chasseur |
| Intelligence | +12 mana, +0,06 mana/s | Mage, Ingénieur |

L'attribut principal donne en plus +1 dégât par point (pour le Mage, la mana gagnée nourrit aussi la puissance des sorts). Les statistiques de base valent pour les attributs de départ ; seuls les points gagnés (niveaux, bonus d'attributs, objets) comptent. La croissance par niveau est répartie entre attributs et croissance propre ; elle est étalée sur 24 niveaux (`Hero.LEVEL_GROWTH` = 17/24) de sorte qu'un héros niveau 25 sans bonus d'attributs vaille l'ancien niveau 18 (le maximum avant le passage à 25 niveaux).

**Règles de la boutique** (`world/items.gd`, `Hero.buy` / `sell`) :

- Un composant s'achète tel quel. Un objet assemblé coûte ses composants plus sa recette : l'acheter consomme les composants déjà dans la besace et fait payer d'un coup ce qui manque. Si l'or ne suffit pas, le bouton (ou le double-clic) achète le prochain composant abordable.
- Besace pleine : l'achat reste possible s'il consomme au moins un composant de la besace.
- Revente à moitié prix (clic droit sur la besace, à l'église).
- Passifs uniques : deux objets au même passif cumulent leurs stats, pas leur passif.
- Actifs : touches 1 à 6 selon l'emplacement, lancés aussitôt vers le curseur.

**Composants**

| Palier | Objet | Prix | Effet |
|---|---|---|---|
| 1 | Poing de fer / Plume d'épervier / Grimoire d'apprenti | 150 | +3 Force / Agilité / Intelligence |
| 1 | Diadème de cuivre | 180 | +2 tous attributs |
| 1 | Anneau de jouvence | 175 | +1,5 PV/s |
| 1 | Fiole de rosée | 175 | +1,5 mana/s |
| 2 | Épée longue | 350 | +12 dégâts |
| 2 | Cotte de mailles | 320 | +18 armure |
| 2 | Gants d'escrime | 300 | +12 % vitesse d'attaque |
| 2 | Bottes de marche | 300 | +0,8 vitesse |
| 2 | Cristal de rubis | 400 | +160 PV |
| 2 | Orbe de mana | 350 | +180 mana |
| 3 | Masse du colosse / Griffe de lynx / Sceptre d'augure | 900 | +10 Force / Agilité / Intelligence |
| 3 | Larme d'étoile | 1300 | +7 tous attributs |

**Objets assemblés** (prix total, recette comprise)

| Famille | Objet | Recette | Prix | Stats | Effet |
|---|---|---|---|---|---|
| Force | Brassard du bûcheron | Poing de fer + Diadème + 120 | 450 | +6 For, +3 Agi, +3 Int, +1 PV/s | |
| Force | Cognée du défricheur | Épée + Rubis + Anneau + 275 | 1200 | +16 dégâts, +200 PV, +2 PV/s | Passif Fauchage : 35 % des dégâts de mêlée autour de la cible |
| Force | Maillet du carrier | Masse + Épée + 300 | 1550 | +10 For, +15 dégâts | Passif Commotion : 20 % (10 % à distance) d'étourdir 0,9 s, +40 dégâts, recharge 2,5 s |
| Force | Haubert du croisé | Cotte + Rubis + Poing de fer + 280 | 1150 | +24 armure, +200 PV, +4 For | Passif Garde haute : chaque attaque subie perd 14 dégâts |
| Force | Cœur de géant | Masse + 2 Rubis + 400 | 2100 | +12 For, +420 PV | Passif Sang épais : 1,5 % des PV max par seconde hors combat |
| Agilité | Bandeau du rôdeur | Plume + Diadème + 120 | 450 | +6 Agi, +3 For, +3 Int, +3 dégâts | |
| Agilité | Masque du loup | Épée + Gants + 400 | 1050 | +12 dégâts, +12 % VA | Passif Morsure : vol de vie 10 %. Actif Frénésie (25 s) : +40 % VA, +10 % vitesse, +15 % dégâts subis, 5 s |
| Agilité | Cape de brume | Griffe + Cotte + 230 | 1450 | +10 Agi, +18 armure | Passif Insaisissable : 18 % d'esquive |
| Agilité | Croc de vouivre | 2 Épées + Gants + 500 | 1500 | +26 dégâts, +12 % VA | Passif Coup fatal : 20 % de chances de frapper à 175 % |
| Agilité | Lames jumelles | Griffe + 2 Gants + 600 | 2100 | +14 Agi, +28 % VA | Passif Rafale : une attaque sur quatre frappe deux fois (60 %) |
| Intelligence | Talisman du novice | Grimoire + Diadème + 120 | 450 | +6 Int, +3 For, +3 Agi, +1 mana/s | |
| Intelligence | Encensoir des veilleurs | Orbe + Fiole + 275 | 800 | +200 mana, +2 mana/s | Aura Recueillement : +2 mana/s aux héros alliés proches |
| Intelligence | Codex des braises | Sceptre + Grimoire + 350 | 1400 | +14 Int | Passif Embrasement : sorts, tourelles et pièges +15 % de dégâts |
| Intelligence | Sceptre des ronces | Sceptre + Orbe + 350 | 1600 | +10 Int, +200 mana, +1 mana/s | Actif Entrave (30 s) : immobilise un héros 2 s, 80 dégâts, portée 9 |
| Intelligence | Couronne de l'archimage | Larme + Sceptre + Fiole + 325 | 2700 | +18 Int, +7 For, +7 Agi, +2,5 mana/s | Passif Clairvoyance : recharges des sorts réduites de 20 % |
| Divers | Bottes de l'errant | Bottes + Gants + 200 | 800 | +1,2 vitesse, +12 % VA, +6 à un attribut | Actif : change l'attribut (Force, Agilité, Intelligence) |
| Divers | Scapulaire de l'exorciste | Rubis + Anneau + 325 | 900 | +180 PV, +2,5 PV/s | Passif Conjuration : 25 % de dégâts des sorts en moins |
| Divers | Reliquaire du pèlerin | Diadème + Anneau + Cotte + 325 | 1000 | +3 tous attributs, +18 armure, +2 PV/s | Actif Bénédiction (45 s) : soigne les héros alliés proches de 150 PV + 8 % |
| Divers | Pierre de passage | Plume + Grimoire + 900 | 1200 | +4 Agi, +4 Int | Actif Passage (14 s) : transport de 8 m, bloqué 3 s après un coup de héros |
| Divers | Lame du vaillant | Larme + Épée + Gants + 450 | 2400 | +8 tous attributs, +22 dégâts, +12 % VA | Passif Brise-garde : la cible subit 8 % de dégâts en plus, 3 s |

Les passifs s'accrochent au combat par trois points de `units/unit.gd` : `attack_hit` (impact d'une attaque de base, au contact ou à l'arrivée du projectile), `_modify_damage_dealt` et `_modify_damage_taken`, que `Hero` surcharge. Les dégâts portent une nature (`DamageKind` : sort, attaque, effet d'objet) pour que l'esquive et la parade ne jouent que sur les attaques, la Conjuration et l'Embrasement que sur les sorts.

## Contrôles

Les touches suivent la **position** QWERTY : sur AZERTY, les sorts sont **A Z E R**.

| Action | Touche (AZERTY) |
|---|---|
| Se déplacer / attaquer | Clic droit (maintenu : suit le curseur) |
| Attaquer une cible | Clic gauche sur l'ennemi |
| Sorts | A Z E R pour viser, puis clic gauche (ou la même touche) pour lancer ; clic droit / Échap pour annuler |
| Apprendre un rang (point de compétence) | Ctrl + A Z E R, Ctrl + T pour le bonus d'attributs, ou clic sur le « + » doré |
| Attaque-déplacement | Q |
| Stop | S |
| Objets à actif | 1 à 6 (rangée des chiffres, sans Maj), selon l'emplacement dans la besace |
| Rappel à la base | B |
| Boutique | P, ou clic sur la bourse (achats à l'église) : clic pour lire, double-clic ou clic droit pour acheter, clic droit sur la besace pour revendre |
| Recentrer la caméra | Espace (maintenu) |
| Verrouiller la caméra sur le héros | Y, ou « Toujours centrée sur le héros » dans les Paramètres (choix mémorisé) |
| Caméra | bords de l'écran, flèches, molette enfoncée (faire glisser la vue), mini-carte ; molette pour zoomer. Caméra verrouillée : molette enfoncée ou mini-carte pour regarder ailleurs, retour sur le héros au relâchement |
| Plein écran / fenêtre | F11 |
| Menu (pause, abandonner, menu principal, quitter) | Échap |
| Discussion (en réseau) | Entrée pour écrire et envoyer, Échap pour fermer |

Le jeu démarre en plein écran exclusif avec le curseur confiné à la fenêtre : sous macOS, pousser la souris en haut de l'écran fait défiler la caméra sans faire apparaître la barre de menus.

## Lancer depuis les sources

Il faut [Godot 4.8](https://godotengine.org/download). Ouvrir le dossier dans Godot 4.8 puis F5, ou :

```sh
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

### Produire les exécutables

```sh
./tools/package.sh
```

Produit dans `build/` : `TroisVoies-<version>-macos.dmg` (app universelle Intel et Apple Silicon, signature ad hoc), `TroisVoies-<version>-windows.zip` (exécutable avec icône et informations de version) et `TroisVoies-<version>-linux.tar.gz` (binaire, icône et fichier `.desktop`). La version vient de `config/version` dans `project.godot` et s'affiche en pied du menu principal.

- Icône : `icon.svg` (source unique), déclinée dans `assets/branding/` en `icon.icns` (macOS, avec la marge de la grille Apple), `icon.ico` (Windows, 16 à 256 px) et `icon_1024.png`. Écran de démarrage : `assets/branding/splash.png`.
- L'app macOS n'est pas notarisée : au premier lancement, clic droit sur l'app puis « Ouvrir ». Pour la notariser, renseigner l'identité Developer ID et l'équipe Apple dans le préréglage macOS.

### Publier une version

La mise à jour automatique (`scripts/net/updater.gd`, bandeau `scripts/ui/update_banner.gd`) lit la dernière release GitHub du dépôt. Pour qu'une version atteigne les joueurs :

1. Monter le numéro de version dans `project.godot` (`config/version`) et dans `export_presets.cfg` (macOS : `short_version` et `version` ; Windows : `file_version` et `product_version`).
2. Lancer `./tools/package.sh`.
3. Publier une release étiquetée `v<version>` (par exemple `v1.0.2`) qui porte les trois archives de `build/`, sans changer leurs noms :

```sh
gh release create v1.0.2 build/TroisVoies-1.0.2-* --title "Trois Voies 1.0.2" --notes "…"
```

Le jeu compare l'étiquette de la release à sa propre version, nombre par nombre (`v1.10.0` est plus récente que `1.9.3`). Il ignore les brouillons et les préversions : cocher « pre-release » permet de publier une version sans la proposer aux joueurs. Il reconnaît l'archive de sa plateforme à la fin de son nom (`-macos.dmg`, `-windows.zip`, `-linux.tar.gz`), contrôle sa taille et l'empreinte SHA-256 que GitHub annonce, prépare la nouvelle version à côté de l'ancienne, les échange, puis se relance. L'ancienne version est effacée au lancement suivant. Si le joueur est parti en partie pendant le téléchargement, la version reste prête et s'installe à la relance qu'il demande depuis le menu, ou à la fermeture du jeu.

Si les racines de certificats du système ne permettent pas de joindre GitHub (Windows n'en installe beaucoup qu'à la demande), le jeu recommence avec les siennes, `assets/certs/ca-bundle.crt` : liste de Mozilla, à renouveler de temps en temps depuis https://curl.se/docs/caextract.html.

Depuis l'éditeur, sans affichage (`--headless`) ou avec `--no-update`, le jeu ne vérifie rien. Pour les essais : `--update-version=1.0.0` (version installée supposée, force la vérification) et `--update-now` (lance l'installation sans attendre le clic).

## Architecture

```
scripts/
  game.gd                 autoload « Game » : constantes, registre des unités, récompenses
  main.gd                 assemble la partie, vagues de sbires, mode autotest
  units/unit.gd           base : PV, combat, déplacement (NavigationAgent3D + évitement)
  units/hero.gd           base des héros : niveaux, points de compétence et rangs des sorts, attributs, or, objets
                          (achat, recettes, passifs, actifs), sorts, rappel
  units/archer.gd, mage.gd, barbarian.gd, hunter.gd, soldier.gd, engineer.gd
                          les héros (ajouter un personnage = une sous-classe de Hero + une ligne dans Game.HEROES)
  units/turret.gd         tourelles de l'Ingénieur
  units/minion.gd, tower.gd, nexus.gd, monster.gd
  world/                  carte (map_builder), plan de la jungle (jungle_layout), bases (base_builder), camps, brouillard de guerre
                          et ligne de vue (fog_of_war), zone de l'église (fountain), projectiles, effets (effects, recall_fx, teleport_fx), objets
  controllers/            caméra, contrôles du joueur
  ui/                     système de design (ui_style, ui_icons), HUD, barres de vie, panneau du héros, mini-carte, boutique, écrans
  net/net.gd              autoload « Net » : mode (hors ligne, hôte, client), connexion ENet, poignée de main, commandes
  net/hero_commands.gd    API des commandes d'un héros (déplacement, attaque, sorts, apprentissage, achat, revente, objets,
                          rappel) : validation, exécution, sérialisation
  net/net_world.gd        réplication : annonces d'apparition, instantanés à 20 Hz, état privé de l'équipe, événements,
                          interpolation et horloge chez le client
  net/net_events.gd       crochets d'événements (effets, animations, projectiles, signaux de jeu), muets hors réseau
  net/net_factory.gd      marionnettes du client (mêmes classes, `simulated = false`)
  net/net_lobby.gd        salon : joueurs, équipes, héros, Prêt, discussion, vote d'abandon, compte à rebours d'un serveur
  net/lan_discovery.gd    découverte des parties (réseau local, et serveur en ligne s'il est réglé)
  net/net_directory.gd    annuaire des salons en ligne (--directory) et inscription d'un serveur (--register)
  net/net_sim_peer.gd     conditions réseau simulées (--net-lag, --net-jitter, --net-loss)
  net/lobby_bot.gd        pilote automatique du menu et du salon (--discover, --auto-…)
  net/updater.gd          autoload « Updater » : mise à jour d'après les releases GitHub (vérification, téléchargement,
                          remplacement du jeu, relance)
  net/net_smoke.gd        pilote du test de fumée réseau (--net-bot) ; net_spell_test.gd, net_v4_test.gd : essais
```

## Multijoueur en réseau local

Plan complet et avancement : `docs/PLAN_MULTIJOUEUR.md`. L'hôte simule toute la partie (il joue aussi) ; les clients
affichent des marionnettes interpolées et envoient les ordres de leur héros à l'hôte. Si un joueur se déconnecte, un
bot reprend aussitôt son héros (annonce à tous) et la partie se met en pause 30 s au plus ; s'il revient (même jeton
de session, ou à défaut même nom), il retrouve son héros avec son or, ses objets, ses niveaux et ses rangs.

### Menu principal

Sans argument, le jeu s'ouvre sur le menu principal : champ **Votre nom** (mémorisé dans `user://settings.cfg`),
**Solo** (écran de choix des héros, comme avant), **Jouer en réseau local**, **Jouer en ligne**, **Paramètres** et
**Quitter**.

**PC ancien** : dans les **Paramètres** (menu principal ou Échap en partie), le préréglage « PC ancien » calcule la 3D
à la moitié de la résolution (l'interface reste nette) et coupe l'anticrénelage, les ombres et les effets de lumière
(occlusion ambiante et halo). Chaque option se règle aussi séparément (`ui/graphics_settings.gd`). Il ne change ni la
limite d'images par seconde ni la synchronisation verticale.

Derrière le menu, les vingt héros se font face au gué du milieu, au crépuscule : neuf bleus à gauche, neuf
rouges à droite, le Dragon en vol au-dessus des bleus et le Druide auprès des rouges (`MenuScene`, une scène 3D à part, sans règles ni unités, montée sous le fond de cuir une fois
la fenêtre en place ; le cuir s'efface ensuite).

- **Jouer en réseau local** mène au choix entre **Héberger** et **Rejoindre** :
  - **Héberger** : **Nom du salon** (« Salon de <votre nom> » par défaut, visible des autres joueurs), format de la
    bataille (1 contre 1 à 5 contre 5) et « Compléter les équipes avec des bots », puis « Ouvrir le salon ». Le salon
    est annoncé sur le réseau local ;
  - **Rejoindre** : liste des parties trouvées sur le réseau local (nom du salon, format, places, ping ; clic pour
    rejoindre), champ **Adresse** pour une IP ou un nom saisi à la main (`hôte` ou `hôte:port`), **Actualiser** et
    **Retour**.
- **Jouer en ligne** : champ **Serveur en ligne** (adresse de l'annuaire d'un serveur dédié, mémorisée, voir
  « Serveur dédié en ligne ») et liste des seuls salons qu'il annonce (nom, format, places, ping jusqu'à l'annuaire),
  avec l'état de la recherche (aucun serveur réglé, recherche, serveur introuvable ou muet, aucun salon).

Refus clairs dans le bandeau d'état : « Version différente », « Partie pleine », « Partie en cours », « Hôte
injoignable » (« Salon injoignable » en ligne).

Découverte : seuls les hôtes écoutent (UDP 7351) ; un client diffuse sa demande depuis un port éphémère vers l'adresse
de diffusion de chaque interface, 255.255.255.255 et 127.0.0.1 ; l'hôte répond en direct (nom du salon, places,
version, phase, port), le ping est mesuré sur l'aller-retour. En ligne, la même demande part vers le seul annuaire, sans
diffusion locale. Jeu : UDP 7350. macOS peut demander d'autoriser les connexions entrantes de Godot sur l'hôte.
Protocole actuel : `moba-net-6` (un client d'une autre version est refusé).

### Salon

Sous le titre : nom du salon, format, bots et nombre de joueurs. Deux colonnes, **Équipe bleue** et **Équipe rouge** :
portrait, nom, héros et voie, ping, sceau « Prêt » de chaque joueur ; les places libres indiquent le bot qui les tiendra (et sa voie). Au centre, les cartes des héros : pas deux
fois le même héros dans une équipe (« Pris par … »). Actions : **Changer d'équipe**, **Voie** (haut, milieu, bas),
**Prêt** / **Plus prêt**, **Lancer la partie** (hôte seulement, actif quand tous les joueurs sont prêts),
**Quitter le salon**. Discussion en bas à gauche (Entrée pour envoyer). L'hôte a aussi **Réglages de la partie**
(format 1 contre 1 à 5 contre 5, « Compléter avec des bots » ; un changement retire le sceau « Prêt » de chacun) et
une plaque **Expulser** sur la case de chaque joueur.

Salon d'un serveur dédié (`--server`, voir « Serveur dédié en ligne ») : pas d'hôte joueur, donc ni **Lancer la
partie**, ni réglages, ni expulsion ; le format et les bots sont ceux du serveur. Dès que tous les joueurs présents
sont prêts, un compte à rebours de 10 s s'affiche chez tous ; si quelqu'un retire son « Prêt » (ou si un nouveau
joueur pas encore prêt arrive), il s'arrête, et repart de 10 s quand tout le monde est de nouveau prêt. À zéro, la
partie démarre (un joueur seul et prêt la lance donc aussi, avec les bots).

Au lancement : écran « Chargement de la carte » (les deux équipes face à face, jauge des joueurs prêts) ; la partie
démarre quand toutes les cartes sont construites (60 s au plus). Les places libres sont complétées par des bots si
l'option est cochée.

### En partie

- Noms des joueurs humains en or au-dessus de leur héros ; ping à droite du bandeau du haut.
- **Entrée** ouvre la discussion (Entrée envoie, Échap referme) ; les messages s'effacent après 10 s.
- **Échap** ouvre le menu sans arrêter le jeu : « Proposer l'abandon » lance un vote dans l'équipe (Pour / Contre, à
  la majorité des joueurs humains, 30 s au plus), « Menu principal » quitte la partie.
- **Pause** : l'hôte seul arrête la partie pour tous (Échap, « Pause pour tous », puis « Reprendre la partie ») ; un
  client « Demande une pause » que l'hôte accorde ou refuse (accordée d'office par un hôte sans joueur ; le client
  auteur de la pause peut demander la reprise). Bandeau « Partie en pause par X » chez tous, reprise après un compte
  à rebours de 3 s. Quand un humain se déconnecte, pause automatique de 30 s au plus, levée à son retour. Le temps de
  jeu est figé partout et reprend sans dérive ; les ordres reçus pendant la pause sont ignorés.
- Fin de partie : tableau de tous les héros (niveau, tués / morts / aides, sbires, dégâts infligés aux héros) ;
  **Retour au salon** ramène tous les joueurs au salon (l'hôte décide, un client le demande) pour rejouer.
- Si la liaison avec l'hôte est perdue, le client affiche « Connexion perdue » et tente de se reconnecter seul (10
  essais, toutes les 3 s), ou tout de suite avec **Se reconnecter** ; la partie est alors reconstruite (carte,
  marionnettes, interface) et le joueur reprend son héros. Le jeton de session est donné par l'hôte à l'arrivée et
  mémorisé dans `user://settings.cfg` (section `session`, par nom de joueur) : relancer le jeu et rejoindre la même
  partie suffit. Chez tous : « X s'est reconnecté·e ».

Ce qui passe par le réseau : déplacements, PV, morts et réapparitions, états (étourdi, immobilisé, ralenti, bouclier,
invulnérable, rappel), niveau, mana, or, XP et scores des héros ; pour l'équipe du joueur, rangs des sorts, recharges,
besace, bonus et statistiques ; objets des ennemis tant que l'équipe les voit ; cible des tours (anneau « vous êtes
visé »). Les ordres partent en commandes validées par l'hôte. Effets, animations, projectiles, zones au sol, pièges
(cachés à l'équipe adverse, leur déclenchement montré à qui voit l'endroit), cercle du rappel, textes « +or » (au seul
joueur concerné), fil des éliminations, annonces et fin de partie sont rejoués chez les clients ; les effets liés à
une unité ne s'affichent que si le client la voit.

Brouillard filtré par l'hôte (v4, anti-triche en réseau local) : un client ne reçoit la position, les PV et l'état
d'une unité que si son équipe la voit (alliés et bâtiments toujours). Quand une unité sort de la vue, un drapeau
« caché » part une fois (répété 3 fois, les instantanés n'étant pas fiables) et le client la masque ; elle reparaît
d'un coup à sa nouvelle position, sans traînée. L'existence des sbires, monstres et tourelles peut fuiter (annonce
d'apparition sans position), pas leur position. Effets, animations, projectiles et zones ne partent qu'aux équipes
qui voient l'endroit (ou l'unité), et à l'équipe de l'auteur d'un sort ; une zone posée dans le brouillard est
annoncée plus tard à qui finit par la voir. L'or et les points de compétence des héros ennemis ne sont jamais
envoyés. L'hôte refuse l'attaque d'une unité que l'équipe ne voit pas (« Cible hors de vue »).

Instantanés : un par équipe, découpés en morceaux de 1 150 octets utiles au plus (paquets sous 1 200 octets, jamais
fragmentés), chacun décodable seul ; l'état privé de l'équipe part en paquets remplis jusqu'à la même taille.
Mesures (127.0.0.1, 5 contre 5 de fin de partie, 3 clients) : voir `docs/PLAN_MULTIJOUEUR.md`.

### Lignes de commande

Elles sautent le menu (comme `--hero`, `--autotest` ou `--screenshot`) :

```sh
# partie lancée tout de suite, un client prend la place d'un bot (sans salon)
Godot --path . -- --host --team-size=3 --hero=mage --name=Alice --windowed
Godot --path . -- --join=127.0.0.1 --name=Bob --windowed
# salon ouvert tout de suite (format 5 contre 5) ; --no-bots pour ne pas compléter les équipes
Godot --path . -- --host --lobby --team-size=5 --name=Alice --lobby-name="Taverne d'Alice" --windowed
# menu principal ouvert sur une page (menu, lan, join, host, online, settings)
Godot --path . -- --open=join --windowed
```

Sur deux machines du même réseau, remplacer `127.0.0.1` par l'adresse IP de l'hôte. Hôte sans fenêtre :
`Godot --headless --path . -- --host --lobby --team-size=5` (son héros est confié à un bot).

Arguments : `--host`, `--join=adresse`, `--lobby`, `--no-bots`, `--port=N` (7350 par défaut), `--name=nom`,
`--windowed` (fenêtre sur une moitié d'écran), `--dedicated` (hôte sans joueur : au salon il n'a pas de place, toutes
vont aux clients et aux bots), `--team-size=N`, `--net-stats` (débit dans le journal toutes les 5 s, et cadre en jeu
au-dessus de la mini-carte : reçu, émis, ping, pertes simulées), `--net-loopback` (solo : chaque commande passe par la
sérialisation), `--open=menu|lan|join|host|online|settings` (page du menu principal ouverte au démarrage),
`--lobby-name=texte` (avec `--host --lobby` : nom du salon, « Salon de <nom> » par défaut).

Serveur dédié et annuaire (voir « Serveur dédié en ligne ») : `--server` (salon sans joueur hôte, implique `--host
--lobby --dedicated`, cadence bridée à 60 images/s), `--register=hôte[:port]` (inscrit le salon auprès de cet annuaire
au lieu de l'annoncer sur le réseau local), `--public-address=…` et `--public-port=N` (adresse et port annoncés à
l'annuaire), `--directory-key=clé` (clé partagée entre l'annuaire et les salons), `--idle-reset=s` (retour au salon
après s secondes de partie sans aucun joueur, 60 par défaut), `--directory[=port]` (cette instance n'est que
l'annuaire, port 7351 par défaut : ni menu, ni carte). Côté client : `--online=hôte[:port]` (annuaire utilisé par la
recherche, sans l'enregistrer ; `--discover` cherche alors dans cet annuaire seulement).

Conditions réseau simulées (v4, `NetSimPeer` enveloppe le pair ENet : chaque paquet entrant et sortant est retenu
avant d'être livré) : `--net-lag=ms` (délai ajouté dans chaque sens : l'aller-retour augmente de deux fois ce délai),
`--net-jitter=ms` (variation aléatoire), `--net-loss=pourcent` (un paquet non fiable perdu disparaît ; un fiable est
« réémis » après un aller-retour et retient les suivants du même canal). Par exemple :
`Godot --path . -- --join=127.0.0.1 --name=Bob --windowed --net-lag=120 --net-jitter=20 --net-loss=5 --net-stats`.
Autres : `--net-audit` (l'hôte vérifie chaque envoi, le client renvoie chaque position ennemie reçue, contrôlée contre
la vue de son équipe), `--net-autopause=s` (durée de la pause automatique, 30 par défaut), `--token=jeton` (jeton de
session imposé).

Pilote automatique du menu et du salon (essais, voir `scripts/net/lobby_bot.gd`) : `--discover` (rejoint la première
partie trouvée sur le réseau local, ou dans l'annuaire avec `--online=…`), `--auto-hero=id`, `--auto-team`, `--auto-ready[=s]`,
`--auto-unready=s` (retire « Prêt » s secondes après l'avoir donné, puis se redéclare prêt 3 s plus tard : arrêt et
reprise du compte à rebours d'un serveur), `--auto-launch=N` (hôte : lance dès que N joueurs sont là et prêts),
`--auto-end=s`, `--auto-replay=N`, `--auto-chat=texte`, `--auto-surrender`,
`--auto-quit=s`, `--ui-shot=chemin@s[,…]` (captures en temps réel, menus compris), `--protocol=…` (version annoncée,
pour l'essai de refus), `--load-hold=s` (écran de chargement tenu au moins s secondes), `--auto-settings=N,b` (hôte :
format et bots), `--auto-kick=nom` (hôte : expulse ce joueur), `--auto-open=settings` (ouvre les réglages du salon).

### Essais automatiques

```sh
tools/net_smoke.sh        # hôte et client sans fenêtre ; « [net-smoke] OK » et code 0
tools/net_spell_test.sh   # Q W E R des 20 héros et actifs d'objets lancés par un client ; « [net-spell] OK »
SHOTS=/tmp/sorts tools/net_spell_test.sh mage soldier   # même chose, client avec fenêtre et captures
tools/net_lobby_test.sh   # salon à 4 (découverte + IP), 2 contre 2 complété en 5 contre 5, Rejouer,
                          # refus « Version différente » et « Partie pleine » ; « [lobby-test] OK »
tools/net_v4_test.sh      # v4 : audit du brouillard, reconnexion, pause, 120 ms et 5 % de pertes, débit en 5 contre 5
tools/net_v4_test.sh pause reconnect   # scénarios choisis ; SHOTS=dossier : captures v4_*.png (clients avec fenêtre)
tools/net_server_test.sh  # serveur dédié : annuaire et salon locaux, puis pile Docker d'essai ; « [server-test] OK »
tools/net_server_test.sh local   # sans Docker seulement (ports 7470 à 7472) ; « docker » : la pile seule (7480 à 7484)
```

`tools/net_server_test.sh` : **local** (annuaire avec clé et serveur `--server` inscrit ; un faux serveur à la mauvaise
clé n'est pas listé ; Alice trouve le salon par l'annuaire, Bruno entre par IP ; compte à rebours arrêté quand un joueur
retire son « Prêt », repris, puis départ automatique de la partie ; tous partent : retour seul au salon avec
`--idle-reset=5` ; salon de nouveau ouvert) ; **docker** (projet `troisvoies-test` sur des ports à part, image
construite, trois salons inscrits, un client local trouve un salon par l'annuaire publié et y joue, retour au salon
après son départ, conteneurs et réseau de l'essai supprimés même en cas d'échec ; sauté si Docker est absent).

`tools/net_v4_test.sh` (`NetV4Test`, `--net-v4-test=mode`) : **audit** (salon 3 contre 3, hôte `--dedicated`, trois
clients pilotés avec `--net-audit` : aucune position ennemie hors de vue envoyée ni reçue, attaque d'une unité cachée
refusée) ; **reconnect** (coupure puis reconnexion automatique, puis client tué, repris par un bot, relancé avec son
jeton : même héros, or, objets, niveau et rangs, annonce vue par un autre joueur) ; **pause** (Game.time figé chez
l'hôte et le client, reprise sans dérive d'horloge, pause demandée par le client, pause automatique levée seule) ;
**lag** (test de fumée à 120 ms dans chaque sens, 20 ms de gigue, 5 % de pertes) ; **bandwidth** (débit reçu par
client et taille des paquets en 5 contre 5 de fin de partie).

`tools/net_smoke.sh` : le client, piloté par `NetSmokeDriver` qui n'utilise que l'état répliqué et de vraies
commandes (déplacement, sbire tué, apprentissage, revente et achat, sort, mort sous une tour, réapparition, rappel) ;
l'hôte mesure l'écart de position et de PV vu par le client. `tools/net_spell_test.sh` : `NetSpellTest` fait lancer
chaque sort et chaque actif (Frénésie, Entrave, Bénédiction, Passage, bottes) par le client sur un mannequin, l'hôte
vérifie les effets (dégâts, étourdissement, entrave, ralentissement, bouclier, déplacement, zones, pièges, tourelles)
et le client la réception des événements et des recharges.

## Serveur dédié en ligne (Docker)

Un serveur dédié héberge des salons permanents, sans joueur hôte, et un annuaire qui les liste aux clients. Une seule
image (`troisvoies-serveur`, Godot 4.8 sans écran, Debian, arm64 et amd64) tient les deux rôles ; `docker-compose.yml`
lance un annuaire (UDP 7351) et trois salons : « Taverne du Dragon » (5 contre 5, UDP 7350), « Pont des Trois Voies »
(5 contre 5, UDP 7352) et « Escarmouche à deux » (2 contre 2, UDP 7354), tous avec des bots en renfort.

```sh
cp .env.example .env               # facultatif : clé de l'annuaire, adresse publique
docker compose up -d --build       # construit l'image et démarre l'annuaire et les salons
docker compose logs -f salon-1     # journal d'un salon
docker compose down                # arrête et supprime les conteneurs
```

Variables d'environnement de l'image (`docker/entrypoint.sh`, qui les traduit en arguments du jeu) :

| Variable | Rôle | Défaut |
|---|---|---|
| `ROLE` | `salon`, `annuaire` ou `brut` (seuls les arguments de `docker run` sont passés) | `salon` |
| `NOM` | nom du salon, visible des joueurs (liste des salons, écran du salon) | `Salon Trois Voies` |
| `PORT` | port UDP de jeu du salon | `7350` |
| `FORMAT` | joueurs par équipe, de 1 à 5 | `5` |
| `BOTS` | `1` : des bots complètent les équipes ; `0` : pas de bots | `1` |
| `ANNUAIRE` | `hôte[:port]` de l'annuaire où inscrire le salon (vide : pas d'inscription) | vide |
| `ADRESSE_PUBLIQUE` | adresse que l'annuaire donne aux clients pour joindre ce salon | vide |
| `PORT_PUBLIC` | port donné aux clients, s'il diffère de `PORT` | vide |
| `CLE_ANNUAIRE` | clé partagée entre l'annuaire et les salons | vide |
| `DELAI_RETOUR_SALON` | secondes de partie sans aucun joueur avant le retour au salon (`--idle-reset`) | vide : 60 s |
| `PORT_ANNUAIRE` | port UDP de l'annuaire | `7351` |

Les arguments donnés à `docker run troisvoies-serveur …` sont ajoutés après ceux déduits des variables (ils
l'emportent en cas de doublon) ; un premier argument qui n'est pas une option est exécuté comme une commande (`sh`).

**Ajouter un salon** : copier le bloc `salon-3` de `docker-compose.yml` en `salon-4` et lui donner un port libre (par
exemple 7356) à la fois dans `PORT` et dans `ports` (`"7356:7356/udp"`) : le port du conteneur doit être égal au port
publié, car c'est lui que le salon annonce à l'annuaire. Éviter 7351, réservé à l'annuaire.

**Hébergement sur Internet** :
- ouvrir (pare-feu, redirection de ports de la box ou du routeur) le port UDP 7351 de l'annuaire et le port UDP de
  chaque salon (7350, 7352, 7354…). Pas de traversée de NAT ni de relais : sans ports ouverts, personne n'entre ;
- salons sur la même machine que l'annuaire : rien à régler, l'annuaire donne aux clients sa propre adresse (celle
  qu'ils ont utilisée pour le joindre) ;
- salon sur une autre machine : `ADRESSE_PUBLIQUE=<nom DNS ou IP publique de sa machine>`,
  `ANNUAIRE=<adresse de l'annuaire>:7351`, et `PORT_PUBLIC` si le port vu d'Internet diffère de `PORT` ;
- définir `CLE_ANNUAIRE` (même valeur partout, par exemple `openssl rand -hex 16`) : seuls vos salons peuvent alors
  s'inscrire, les battements sans la bonne clé sont ignorés.

**Rejoindre** : dans le menu, **Jouer en ligne**, saisir l'adresse de l'annuaire dans **Serveur en ligne** (par
exemple `jeu.exemple.com`, ou `jeu.exemple.com:7351` ; mémorisée) puis **Valider** : les salons apparaissent avec leur
nom (`NOM`), leur format, leurs places et leur ping. Sans annuaire, le champ **Adresse** de **Jouer en réseau local**,
**Rejoindre** accepte `hôte:port` pour entrer directement dans un salon (`jeu.exemple.com:7352`).

**Au salon** : personne ne lance, ne règle ni n'expulse ; le format et les bots sont ceux du serveur (`FORMAT`, `BOTS`).
Quand tous les joueurs présents sont prêts, un compte à rebours de 10 s démarre chez tous ; il s'arrête si quelqu'un
n'est plus prêt ou si un joueur pas encore prêt arrive, et repart de 10 s quand tout le monde est de nouveau prêt.

**Retours automatiques au salon** : 45 s après la fin d'une partie si personne n'a demandé « Retour au salon », et
après `DELAI_RETOUR_SALON` secondes (`--idle-reset`) de partie ou de chargement sans aucun joueur connecté (les bots ne
jouent pas seuls indéfiniment). Le salon reste ouvert et inscrit à l'annuaire, qui oublie un salon muet depuis 6 s.

**Sans Docker**, avec le binaire Godot et le projet :

```sh
# annuaire seul (ni menu, ni carte)
Godot --headless --path . -- --directory=7351 --directory-key=secret
# salon inscrit à cet annuaire
Godot --headless --path . -- --server --name="Taverne du Dragon" --port=7350 --team-size=5 \
  --register=127.0.0.1:7351 --directory-key=secret --idle-reset=60
```

Un `--server` sans `--register` s'annonce sur le réseau local comme un hôte ordinaire.

Consommation mesurée : environ 130 Mo de mémoire par salon au repos, 300 Mo en partie
5 contre 5 avec 9 bots, 6 à 8 % d'un cœur (cadence bridée à 60 images/s) ; image de 506 Mo.
Limites du compose : 1,5 cœur et 1 Go par salon, 0,5 cœur et 384 Mo pour l'annuaire.

## Test automatique

```sh
Godot --headless --path . -- --autotest --autotest-seconds=420
```

Simule une partie accélérée (x8, à 480 pas de physique par seconde pour garder le pas de 1/60 s du jeu), les deux héros pilotés par l'IA, et affiche un rapport toutes les 30 s.
Héros : `--hero=mage --enemy=engineer` (identifiants : archer, mage, barbarian, hunter, sniper, soldier, engineer, vampire, witch, tiefling, caveman, clanker, golem, demon, dragon, druid, mech, blackknight, elf, hiker ; au hasard sinon). Sans argument, le jeu ouvre le menu principal (Solo mène à l'écran de choix des héros).
Options : `--screenshot=capture.png --screenshot-at=30` (capture, avec fenêtre) et `--camera=x,z,distance` (caméra libre sur un point), `--hero-at=x,z` (fait apparaître le héros du joueur en ce point), `--no-fog` (retire le voile du brouillard, pour les vues d'ensemble), `--team-size=1` (duel), `--demo-kill=T` (simule une élimination par le joueur), `--demo-recall=T`, `--demo-recall-cancel=T` et `--demo-blink=T` (rappel, annulation du rappel, Transfert du Mage à l'instant T), `--open=select|shop|chat|pause|victory|defeat` (ouvre un écran de l'interface, pour les captures), `--gold=N`, `--items=a,b,c` et `--level=N` (or, objets et niveau du joueur au départ), `--skills=q,w,q,e,s` (rangs appris par le joueur dans l'ordre, `s` pour le bonus d'attributs ; `--skills=auto` suit l'ordre de l'IA ; sinon les points restent à dépenser), `--open=spell:N` (infobulle du sort N, 4 pour le bonus d'attributs), `--shop=onglet[,objet]` (onglet `comp`, `str`, `agi`, `int` ou `misc` et article montrés par la boutique ; `@2` pour le deuxième emplacement de la besace), `--use-item=N` (déclenche l'objet de l'emplacement N avant la capture), `--dump-portraits=dossier` (enregistre les portraits des héros en PNG), `--fx-demo=dragon --fx-demo-keys=AR` (démo de quelques sorts d'un héros), `--no-portraits` (emblèmes à la place des portraits).

## Crédits

Modèles 3D : packs **KayKit** de Kay Lousberg (www.kaylousberg.com), licence CC0 : Adventurers (dont le Mage), Skeletons et Medieval Hexagon. Les licences sont dans `assets/`. L'arc, la clé de l'Ingénieur, les tourelles et les pièges sont modélisés en code.

Musique : pistes d'OpenGameArt en CC0, de **RandomMind**, **cynicmusic**, **Emma_MA** et **Juhani Junkala** (titres et sources dans `assets/music/CREDITS.md`).

Effets sonores : packs d'OpenGameArt en CC0, de **rubberduck**, **artisticdude**, **Kenney** et d'autres (liste et sources dans `assets/sfx/CREDITS.md`).

Polices : **Cinzel** et **Cinzel Decorative** (Natanael Gama), **EB Garamond** (Georg Duffner, Octavio Pardo), sous licence SIL Open Font License 1.1 (textes des licences dans `assets/fonts/`).
