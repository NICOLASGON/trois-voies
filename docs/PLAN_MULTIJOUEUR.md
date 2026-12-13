# Plan : multijoueur en réseau local (LAN)

Plan établi après lecture du code (décembre 2026). Les numéros de ligne cités datent de cette lecture et peuvent avoir bougé.

## État d'avancement

- [x] **Phase 0** (refactorisation sans réseau) : `Game.local_hero` / `Game.local_team` (plus de `Game.player`),
  `Hero.controller_peer`, `is_human()`, `set_controller()` ; `HeroCommands` (scripts/net/hero_commands.gd : move,
  attack, attack_move, stop, cast, learn, buy, sell, use_item, recall, chat, pause_request, surrender_vote) ; contrôles,
  panneau du héros, boutique (messages par `Net.command_result`) et mini-carte passent par `Net.send_command` ;
  `Unit.simulated`, `Unit.net_id` ; mort et réapparition séparées règles / visuel (`_death_visual`, `_respawn_visual`,
  `puppet_die`, `puppet_revive`) ; `Unit.anim()`, `anim_channel()`, `anim_stop()` à la place des `model.play_*` ;
  crochets `NetEvents.fx` en tête des effets de effects.gd et teleport_fx.gd ; `GameSetup` dans main.gd ; graine du
  décor de base_builder.gd ; `--net-loopback`.
  Vérifié : autotest 420 s (5 contre 5) et 900 s (3 contre 3) sans erreur de script, rapports comparables à ceux
  d'avant la refactorisation ; captures du solo et de la boutique inchangées ; 22 commandes d'essai (13 types) et
  13 commandes de jeu sérialisées sans perte.
- [x] **v1** : autoload `Net`, ENet, `--host`, `--join`, `--name`, `--port`, `--windowed`, `--dedicated` ; poignée
  de main (protocole, `map_seed`, empreinte des bâtiments) ; carte construite par le client (ni camps, ni vagues, ni
  cuisson du maillage) ; `NetFactory` (héros, sbires, monstres, tourelles) ; identifiants déterministes des bâtiments ;
  instantanés à 20 Hz (positions quantifiées au pas de 3,4 mm, PV, drapeaux, bloc héros ; unités inchangées omises
  sauf une fois sur dix) ; interpolation à 100 ms, courte extrapolation bornée, horloge de l'hôte estimée ;
  événements datés rejoués au temps de rendu ; projectiles visuels ; morts et réapparitions ; voile du brouillard
  calculé localement ; un bot reprend le héros d'un client déconnecté. Test de fumée `tools/net_smoke.sh`.
  Mesures (127.0.0.1) : écart de position affiché/hôte moyen 0,001 à 0,014 m, max 0,006 à 0,16 m ; écart de PV max
  0,01 ; débit reçu par client 9 à 15 Ko/s (1 contre 1 et 5 contre 5).
- [x] **v2** : commandes cast, learn, buy, sell, use_item, recall envoyées par le client et validées par l'hôte ;
  état privé de l'équipe à 10 Hz (rangs, recharges, besace, bonus, statistiques ; envoyé par paquets de 2 héros pour
  rester sous le MTU) ; effets, animations et projectiles de sorts rejoués ; tourelles ; cercle du rappel ; fil des
  éliminations, annonces et fin de partie. Zones au sol (`GroundZone` : apparition avec rayon, durée restante, couleur
  et décor, puis fin) et pièges de l'Ingénieur en événements : pièges annoncés à leur seule équipe, déclenchement
  envoyé à l'équipe du piège et à l'autre si elle voit l'endroit (`FogOfWar.point_visible`). Événements filtrés par
  équipe ou par pair (`push_event(ev, team, peer)`) : textes « +or » et bascule des bottes au seul joueur concerné
  (`Hero.owner_text`). Effets liés à une unité (coup critique, esquive, étourdissement, Fendoir, Bénédiction, départ
  du rappel…) décidés chez le client selon son brouillard (`NetEvents.if_seen` : l'unité « porteuse » voyage avec
  l'effet, le client ne le rejoue que s'il la voit). Objets des ennemis envoyés tant que l'équipe les voit (le client
  garde les derniers vus) ; ceux des alliés toujours. Cible des tours et tourelles dans les instantanés (drapeau
  `F_TARGET`) : anneau « vous êtes visé » et tête des tourelles orientée chez les clients. Bond du Barbare et grenade
  de l'Ingénieur en effets rejouables (`Effects.hop`, `Effects.lob`).
  Acceptation `tools/net_spell_test.sh` (`NetSpellTest`) : pour chacun des 6 héros, Q W E R lancés par le client sur
  un mannequin (niveau 16, sorts appris), plus Frénésie, Entrave, Bénédiction, Passage et bascule des bottes ; l'hôte
  vérifie l'effet (dégâts de sort, étourdissement, entrave, ralentissement, bouclier, déplacement, zones, pièges,
  tourelles, soins, mode d'objet), le client la réception des événements attendus et la recharge répliquée. 6 héros ×
  9 essais : OK.
- [x] **v3** : menu principal (`MainMenu` : nom mémorisé dans `user://settings.cfg`, Solo, Héberger, Rejoindre,
  Quitter) ; page Héberger (format 1 contre 1 à 5 contre 5, bots en renfort) ; page Rejoindre (découverte LAN
  `LanDiscovery` sur UDP 7351, adresse saisie, Actualiser) ; salon (`NetLobby` côté réseau, `Lobby` côté écran) : deux
  colonnes d'équipe (portrait, nom, héros, voie, ping, sceau « Prêt », places des bots), cartes des héros sans doublon
  par équipe, Changer d'équipe, Voie, Prêt, Lancer (hôte, quand tous sont prêts), discussion ; refus « Version
  différente », « Partie pleine », « Partie en cours », « Hôte injoignable » (7 s) ; écran « Chargement de la carte »
  (`LoadingScreen`, la partie démarre quand tous les clients ont construit leur carte, 60 s au plus) ; en partie : noms
  des joueurs en or, ping, discussion (Entrée), vote d'abandon par équipe (majorité des humains, 30 s), annonce des
  déconnexions, « Connexion perdue » ; écran de fin avec le tableau de tous les héros (dégâts aux héros envoyés avec
  la fin de partie) et « Retour au salon » pour tous. Le passage salon / partie recharge la scène sans couper la
  connexion (`Net.phase`, `Net.pending_setup`, `Net.reloading`). Pilote `LobbyBot` (`--auto-…`, `--discover`,
  `--ui-shot`) et essai d'acceptation `tools/net_lobby_test.sh` : hôte et 3 clients (1 par découverte, 2 par IP),
  2 contre 2 humains complétés par 6 bots en 5 contre 5, lancement refusé tant qu'un joueur n'est pas prêt, héros
  sans doublon, discussion au salon et en partie, vote d'abandon, Rejouer puis seconde manche ; refus de version et
  de partie pleine : OK.
- [x] **v4** : brouillard filtré par l'hôte : un instantané par équipe (positions, PV, état et bloc héros des seules
  unités que l'équipe voit, alliés et bâtiments toujours ; or et points de compétence des ennemis jamais envoyés),
  drapeau `F_HIDDEN` envoyé quand une unité sort de la vue (répété 3 fois) et masquage chez le client, retour dans la
  vue à la nouvelle position sans traînée (`Unit.net_hidden`, le brouillard du client suit l'hôte pour son équipe) ;
  apparitions des sbires, monstres et tourelles annoncées à tous sans position hors de vue (décision 9) ; effets,
  animations, projectiles et zones envoyés aux seules équipes qui voient le lieu ou l'unité, et à l'équipe de l'auteur
  (`NetEvents.actor_team`, posé pendant un sort ou un objet) ; projectile venu du brouillard montré à partir du premier
  point visible ; zone posée dans le brouillard annoncée quand l'équipe finit par la voir ; attaque d'une unité non
  vue refusée (« Cible hors de vue ») ; mode `--net-audit` (l'hôte vérifie chaque envoi, le client renvoie chaque
  position ennemie reçue, contrôlée contre la vue de son équipe à cet instantané). Reconnexion : jeton de session
  donné à l'arrivée (salon ou partie) et mémorisé dans `user://settings.cfg` (par nom de joueur), place gardée à la
  déconnexion (`Net.departed`), retour par jeton ou à défaut par nom : le bot s'efface, le joueur retrouve son héros
  (or, objets, niveaux, rangs), état complet renvoyé (unités, zones, pièges de l'équipe, propriétaires, pause), carte
  reconstruite et interface liée ; « X s'est reconnecté·e » chez tous ; écran « Connexion perdue » avec « Se
  reconnecter » et tentatives automatiques (10, toutes les 3 s). Pause : « Pause pour tous » (hôte), « Demander une
  pause » (client, l'hôte accorde ou refuse, d'office s'il n'a pas de joueur), bandeau « Partie en pause par X »,
  reprise après 3 s de compte à rebours, pause automatique de 30 s au plus à la déconnexion d'un humain (levée à son
  retour) ; Game.time figé chez l'hôte (arbre en pause) et chez les clients (horloge estimée gelée puis décalée de la
  durée de la pause : pas de dérive). Conditions simulées `--net-lag`, `--net-jitter`, `--net-loss` (`NetSimPeer`,
  enveloppe du pair ENet, paquets entrants et sortants retenus) et cadre `--net-stats` en jeu. Instantanés découpés en
  morceaux de 1 150 octets utiles au plus, chacun décodable seul ; état privé en partie rapide (recharges) et partie
  lente (rangs, objets, statistiques, buffs, bonus) envoyée seulement quand elle change ou toutes les 2 s. Salon :
  « Réglages de la partie » de l'hôte (format, bots) et « Expulser ». `--dedicated` : l'hôte n'a pas de héros, toutes
  les places vont aux clients et aux bots (au salon comme en ligne de commande).
  Acceptation `tools/net_v4_test.sh` (`NetV4Test`) : **audit** salon 3 contre 3, hôte `--dedicated`, 3 clients
  pilotés : 4 930 positions ennemies envoyées, 7 049 reçues et vérifiées, 0 hors de la vue, 75 drapeaux « caché »,
  attaque d'une unité cachée refusée chez les 3 clients ; **reconnect** coupure de la liaison puis reconnexion
  automatique (même héros, or 68 / 68, objets, niveau, rangs), puis client tué, repris par un bot, pause automatique
  expirée, client relancé avec le jeton de settings.cfg : même héros, objets conservés, état identique chez l'hôte
  et le client (or 96 / 94), annonce vue par un autre joueur ; **pause** Game.time figé (12,000 puis 12,000 après
  4 s chez l'hôte, écart 0 chez le client), écart d'horloge du client 0,004 s avant et 0,004 s après la reprise, pause
  demandée par le client puis reprise, pause automatique levée seule ; **lag** 120 ms dans chaque sens, 20 ms de
  gigue, 5 % de pertes : écart de position moyen 0,002 m, max 0,065 m, écart de PV max 0,01, commandes v2 appliquées ;
  **bandwidth** 5 contre 5 de fin de partie (niveau 16, six objets), 3 clients : débit reçu par client 16 Ko/s en
  moyenne, 23,6 Ko/s au plus sur 5 s (45 à 50 Ko/s avant la partie lente de l'état privé), plus gros morceau
  d'instantané 591 octets, plus gros paquet d'état privé 1 120 octets ; **lobby** réglages de l'hôte et expulsion.
  Reste : pas d'essai de la reconnexion par le seul nom (même code que le jeton) ; un écart de position isolé de
  4,4 m vu une fois en 3 contre 3 (glissade rapide prise pour une téléportation), journalisé désormais par l'hôte.
- [x] **v5 : serveur dédié en ligne** : `--server` (salon sans joueur hôte, implique `--host --lobby --dedicated`,
  cadence bridée à 60 images/s) ; au salon d'un serveur, personne ne lance, ne règle ni n'expulse (format et bots de la
  ligne de commande) : quand tous les joueurs présents sont prêts, compte à rebours de 10 s chez tous, arrêté si
  quelqu'un n'est plus prêt ou si un joueur pas prêt arrive, repris de 10 s ensuite, partie lancée à zéro ; retour seul
  au salon 45 s après la fin d'une partie ou après `--idle-reset` s sans joueur. Annuaire `NetDirectory`
  (`--directory[=port]`, UDP 7351) : les salons s'y inscrivent par battements `MOBA+` toutes les 2 s (`--register`,
  `--public-address`, `--public-port`, clé `--directory-key`, adieu `MOBA-`), salon muet oublié après 6 s ; les clients
  l'interrogent avec la demande `MOBA?` de la découverte LAN (`--online=hôte[:port]` pour les essais), accusé `MOBA=`
  puis une réponse `MOBA!` par salon ; contre l'amplification, une demande servie par adresse toutes les 0,5 s et 64
  salons au plus. Menu principal : Solo, « Jouer en réseau local » (Héberger ; Rejoindre : parties du réseau local,
  adresse `hôte[:port]`), « Jouer en ligne » (champ « Serveur en ligne » mémorisé, salons de l'annuaire seulement),
  Paramètres, Quitter ; `--open=lan|online`. Chaque salon a un nom visible des autres joueurs (listes et sous-titre de
  l'écran du salon) : « Nom du salon » de la page Héberger (« Salon de <nom> » par défaut, `--lobby-name=…`), `--name=`
  sur un serveur (`NOM` dans Docker). Protocole `moba-net-6`. Image
  Docker `troisvoies-serveur` (Dockerfile, docker/entrypoint.sh, variables d'environnement) et `docker-compose.yml` :
  annuaire et trois salons (7350, 7352, 7354). Mesures : environ 130 Mo par salon au repos, 300 Mo en partie 5 contre
  5 avec 9 bots, 6 à 8 % d'un cœur, image de 506 Mo. Acceptation `tools/net_server_test.sh` : **local** (annuaire avec
  clé, faux serveur à la mauvaise clé non listé, salon trouvé par l'annuaire, compte à rebours arrêté puis repris,
  départ automatique, retour au salon sans joueur) et **docker** (pile d'essai à part, trois salons inscrits, client
  local entré et parti en partie, nettoyage).

## 1. Objectif et périmètre

Parties en LAN de 2 à 10 joueurs humains (1 contre 1 à 5 contre 5), places restantes tenues par des bots. Le mode Solo et `--autotest` restent identiques.

Dans le périmètre :
- **Héberger** : serveur d'écoute (l'hôte joue aussi) ; option `--dedicated` en headless.
- **Rejoindre** : découverte LAN par diffusion UDP, ou adresse IP saisie.
- **Salon** : nom, équipe, héros, voie, état « Prêt » ; l'hôte choisit le format et le remplissage par bots, et lance quand tous sont prêts.
- **En partie** : commandes envoyées à l'hôte, état répliqué, brouillard filtré par équipe, ping, noms au-dessus des héros, discussion optionnelle.
- **Fin de partie** : écran de fin chez tous ; « Rejouer » ramène au salon.
- **Déconnexion** : un bot reprend le héros ; reconnexion possible avec le même nom et un jeton de session.

Internet (v5) : serveur dédié et annuaire joignables sur des ports UDP ouverts ; pas de traversée de NAT ni de relais.

Hors périmètre : traversée de NAT et relais (un serveur sur Internet exige des ports ouverts), matchmaking, spectateurs, arrivée en cours de partie d'un nouveau joueur, accélération du temps en réseau, anti-triche au-delà du filtrage par équipe.

## 2. Décisions validées

1. L'hôte joue aussi (serveur d'écoute). `--dedicated` reste possible en headless.
2. Pas de prédiction en v1 : interpolation seule (délai d'environ 100 ms). Retours immédiats locaux : marqueur de clic, indicateur de visée, curseur.
3. Or et objets des alliés visibles ; objets des ennemis visibles seulement quand le héros est vu.
4. Pas deux fois le même héros dans une équipe.
5. Pause réservée à l'hôte, plus pause automatique de 30 s au maximum à la déconnexion d'un humain. Échap n'arrête pas le jeu en réseau.
6. Déconnexion : un bot prend le relais immédiatement ; le joueur récupère son héros s'il revient.
7. Abandon par vote d'équipe en réseau.
8. Instantanés à 20 Hz.
9. Filtrage souple : l'existence des sbires et monstres hors de vue peut fuiter, pas leur position.

## 3. Architecture

- Transport : `ENetMultiplayerPeer` + `SceneMultiplayer`. Ports : 7350 (jeu), 7351 (découverte, et annuaire d'un serveur en ligne en v5).
- RPC fiables pour le salon, les commandes, l'apparition et la disparition d'entités, les événements et la discussion. Instantanés d'état en `PackedByteArray` par RPC `unreliable_ordered`, découpés en morceaux de 1 200 octets au plus, chacun décodable seul. Pas de MultiplayerSynchronizer (entités créées en code, besoin de filtrage par équipe et de quantification).
- Canaux ENet : 0 fiable (salon, commandes, apparitions, événements), 1 non fiable ordonné (instantanés), 2 fiable (discussion).
- Autoload `Net` (scripts/net/net.gd), `mode` ∈ {OFFLINE, HOST, CLIENT}. OFFLINE = hôte sans client : toute action passe par l'API de commandes, appliquée localement.
- HOST : simulation complète comme aujourd'hui. CLIENT : « marionnettes » (mêmes classes `Mage`, `Minion`, `Tower`… pour réutiliser visuels, portraits et interface) avec `simulated = false` : pas d'agent de navigation, pas de `_think`, pas de combat.

Hôte seulement : `Unit._physics_process` et `Hero._physics_process`, IA (BotController, BotJungle, sbires, monstres, tours, tourelles), `Game.on_unit_died`, `Game.scale_creep`, vagues, `JungleCamp._spawn`, navigation et cuisson du maillage, `FogOfWar._update` pour les deux équipes et filtrage, hasard du jeu (critique, esquive, commotion, `Game.spawn_point`).

Clients (et hôte s'il joue) : rendu, interpolation, animations déduites de la vitesse interpolée, interface, curseurs, `AimIndicator`, marqueurs de clic, caméra, effets rejoués depuis des événements, projectiles purement visuels, voile du brouillard calculé localement à partir des alliés reçus.

### Commandes (`HeroCommands.apply(hero, cmd)`, scripts/net/hero_commands.gd)

| Commande | Champs | Méthode existante | Validation par l'hôte |
|---|---|---|---|
| move | pos | `command_move` | pos bornée à ±MAP_HALF |
| attack | unit_id | `command_attack` | cible valide et `visible_to[team]` |
| attack_move | pos | `command_attack_move` | |
| stop | | `command_stop` | |
| cast | slot, point | `cast` | `can_cast` |
| learn | slot 0..4 | `learn_spell` | `can_learn` |
| buy | item_id, mode « au mieux » | `buy` puis `next_piece` (logique sortie de `shop_panel._acquire`) | `can_shop()` côté hôte |
| sell | slot | `sell` | |
| use_item | slot, point | `use_item` (bascule d'attribut comprise) | `can_use_item` |
| recall | | `start_recall` | |
| chat, pause_request, surrender_vote | | nouveau | limite de débit |

Envoi par `rpc_id(1, ...)` fiable avec numéro de séquence. Les retours d'échec (« Il vous manque N pièces d'or »…) reviennent en événement `toast` à l'émetteur seul.

## 4. Identité, apparition, état

- `Unit.net_id` (u16) attribué par l'hôte dans `Game.register`, recyclé 5 s après disparition. Projectiles et zones : espace u16 tournant à part.
- Structures (tours, nexus) et fontaines : identifiants déterministes (même ordre de création des deux côtés), sans message d'apparition. `JungleCamp` n'existe que sur l'hôte.
- Message `spawn` fiable : {id, type, paramètres de `setup`, équipe, position, nom, couleur, pair propriétaire}. Côté client, `NetFactory.create(desc)` appelle les mêmes `setup` avec `simulated = false`. `despawn` quand le corps disparaît. Mort : drapeau dans l'instantané plus événement `died` ; `Unit._on_death` séparé entre règles et `_death_visual()`. Les héros ne disparaissent jamais : `respawn` est un événement.

| Bloc | Contenu | Destinataires | Fréquence |
|---|---|---|---|
| En-tête | tick hôte, `Game.time`, score | tous | chaque instantané |
| Unité mobile | id, x/z en i16, cap u8, PV (fraction u16), PV max au changement, drapeaux (mort, étourdi, immobilisé, bouclier, marque, ralenti, téléporté, rappel en cours) | alliés, plus ennemis si `visible_to[team]` | 20 Hz |
| Structure | id, PV, mort | tous | au changement |
| Héros, public | niveau, mana, bouclier, statuts avec durées, cible, K/D/A, sbires tués | alliés ; ennemis si visible | 10 Hz |
| Héros, privé | or, XP, points de compétence, rangs, recharges, buffs, stats affichées, For/Agi/Int | propriétaire et alliés | 10 Hz ou au changement |
| Objets | {id, mode, cd_max} | propriétaire et alliés ; ennemis si visible | fiable, au changement |
| Événements | effets, animations, projectiles, annonces, éliminations, fin | filtrés par position visible | fiable, regroupés |

Marionnettes : recalculer localement les champs de rang (`_apply_rank`, pure) ; ne jamais appeler `recalc_stats` ni `_refresh_items` sur une marionnette.

Débit estimé : environ 25 Ko/s par client en 5v5, environ 2 Mbit/s émis par l'hôte pour 9 clients.

## 5. Brouillard de guerre

- Filtrage par l'hôte à partir de `visible_to[0/1]` déjà calculé par `FogOfWar._update`. Quand une unité sort de la vue, un drapeau « caché » est envoyé une fois ; le client fait `set_fog_hidden(true)`.
- `FogOfWar.point_visible(team, pos)` pour filtrer les événements localisés (sorts, rappel, projectiles).
- Pièges de l'Ingénieur : apparition jamais envoyée à l'équipe adverse, seul l'événement « déclenché » l'est.
- Client : `FogOfWar` en mode présentation (pas de `_update` de règles), `visible_to` reçu du réseau, voile calculé sur les alliés de `Net.local_team`. `Game.player.team` devient `Game.local_team`.
- L'hôte refuse `attack(unit_id)` sur une unité non visible pour l'équipe.

## 6. Refactorisations

1. **Joueur local** : `Game.player` (hud, shop_panel, hero_panel, minimap, health_bars, kill_feedback, tower, trap, fog_of_war, hero) devient `Game.local_hero` (présentation) et `Game.local_team`. La simulation ne lit plus le joueur local : `_finish_recall` (masquage à l'arrivée) passe en présentation ; la cible automatique `is_player` devient `is_human()` ; l'anneau vert est créé par la présentation ; textes flottants « +or » en événement au propriétaire. Nouveau `Hero.controller_peer` (0 = bot) ; invalider le cache `_is_bot` à la reprise par un bot.
2. **Commandes** : player_controller (déplacement, attaque, attaque-déplacement, stop, sorts, apprentissage, rappel, objets), hero_panel (apprentissage), shop_panel (`_acquire`, `_sell`, messages attendant la réponse `shop_result`), minimap (déplacement) passent par `Net.send_command`. Les outils de capture de main.gd (`--use-item`, kit de débogage) restent directs, en OFFLINE.
3. **Simulation et présentation** : `Unit.simulated` (pas d'agent, `collision_layer = 0`, pas de `_physics_process` de règles sur une marionnette) ; interpolation dans `NetWorld._process` ; mort et réapparition séparées règles/visuel ; `knockback` et `dash_to` côté hôte, drapeau « téléporté » pour éviter les traînées (Transfert, Passage, rappel, réapparition).
4. **Effets, animations, projectiles** : crochet `NetEvents.fx(name, args)` en tête des fonctions statiques de effects.gd et teleport_fx.gd (actif seulement sur l'hôte en réseau, unités converties en `net_id`) ; `RecallFx` piloté côté client par le drapeau « rappel en cours » plus événements `complete` et `fizzle` ; appels `model.play_*` remplacés par `Unit.anim(role, duration)` qui joue localement et émet ; `Projectile` inchangé sur l'hôte, `spawn_homing` et `spawn_skillshot` émettent {pid, look, couleur, échelle, départ, direction, vitesse, distance ou cible} (émission différée d'une image car `look` est réglé après le spawn), copie visuelle sans dégâts côté client, `proj_end(pid)` à l'impact ; `GroundZone`, `Trap`, `Turret` créés par événements d'apparition ; minuteurs différés des sorts côté hôte, télégraphes en événements.
5. **Temps** : `Game.time` = horloge de l'hôte ; le client l'estime et la recale en douceur ; temps de rendu = temps estimé moins le délai d'interpolation. `Net` en `PROCESS_MODE_ALWAYS`, pause globale par RPC de l'hôte ; en réseau, `hud.open_pause_menu` ne met plus `get_tree().paused`.
6. **Hasard** : seul l'hôte simule. La carte doit être identique partout : `base_builder.gd` (rotation des décors en `randf()` sans graine) passe à un `RandomNumberGenerator` à graine fixe. L'hôte envoie `map_seed` et un hachage de version du protocole.
7. **Démarrage** (`main.gd`) : menu principal, puis Solo (`HeroSelect`) ou salon, puis un `GameSetup` {team_size, map_seed, slots: [{team, lane, hero_id, peer_id, name, bot}]}. `_spawn_heroes` lit les slots. `--hero`, `--enemy`, `--team-size` construisent un `GameSetup` solo (aucune régression). Noms affichés selon l'équipe du spectateur (`Game.display_name_for`). Client : carte construite (cuisson à éviter si possible), ni camps ni vagues, attend l'état initial. `--dedicated` : ni caméra ni HUD.
8. **Autotest** : reste OFFLINE avec `time_scale` 8 ; accélération interdite si `--host` ou `--join`.
9. **Niveaux** : `learn_spell`, `can_learn`, `skill_points`, `stat_rank`, `rank_of`, `_apply_rank` appelés via la commande `learn` ; rangs et points répliqués dans l'état privé ; `bot_learn` côté hôte.

Risques : nombre d'appels d'effets et d'animations à instrumenter (mode `--net-loopback` pour repérer les oublis) ; clôtures des projectiles et minuteurs à garder sur l'hôte ; `recalc_stats` sur marionnette ; charge de l'hôte d'écoute en 5v5 ; sous macOS, autorisation des connexions entrantes et plein écran exclusif (prévoir `--windowed`).

## 7. Interface (style de `UiStyle`, `OrnateButton`, `OrnatePanel`)

- Menu principal (scripts/ui/main_menu.gd) : Solo, Héberger, Rejoindre, Quitter ; nom du joueur mémorisé dans `user://settings.cfg`.
- Héberger : format (1v1 à 5v5), compléter avec des bots.
- Rejoindre : liste des parties trouvées (hôte, places, ping, version), champ IP, Actualiser.
- Salon (scripts/ui/lobby.gd) : deux colonnes Bleue et Rouge, une case par place (portrait, nom, héros, voie, sceau « Prêt », ping), places vides « Bot », grille de héros (`HeroSelect.HeroCard`), Changer d'équipe, Prêt, Lancer (hôte), discussion.
- Connexion : bandeau d'état (« Connexion à… », « Version différente », « Partie pleine », « Hôte injoignable »), écran « Chargement de la carte ».
- En jeu : ping dans le `TopBanner`, nom au-dessus des héros humains, annonce de déconnexion, discussion (Entrée).
- Fin : écran de fin avec tableau des héros ; « Rejouer » renvoie au salon.

## 8. Tests

- Plusieurs instances : `Godot --path . -- --host --name=Alice --team-size=1 --windowed` et `Godot --path . -- --join=127.0.0.1 --name=Bob --windowed`.
- Découverte : seuls les hôtes écoutent 7351 ; un client diffuse depuis un port éphémère, les hôtes répondent en unicast ; diffuser aussi vers l'adresse de sous-réseau et 127.0.0.1.
- Hôte headless : `Godot --headless --path . -- --host --dedicated --team-size=2`.
- Fumée automatique (tools/net_smoke.sh) : hôte headless plus clients headless `--net-bot` pilotés par `NetSmokeDriver` qui n'utilise que l'état répliqué et envoie de vraies commandes ; sorties `[net-smoke] OK/FAIL`, code de sortie non nul en cas d'échec.
- Latence simulée : `--net-lag=120 --net-jitter=30 --net-loss=5`.
- Mesures : `--net-stats` (octets par seconde), temps de simulation de l'hôte en 5v5.

## 9. Feuille de route

| Phase | Contenu | Acceptation | Estimation |
|---|---|---|---|
| 0 | Refactorisation sans réseau : `local_hero`/`local_team`, `controller_peer`/`is_human()`, API de commandes, `Unit.simulated`, mort règles/visuel, `Unit.anim()`, crochets d'événements, `GameSetup`, graine de base_builder | autotest 420 s sans erreur et rapports comparables, captures inchangées, solo jouable, `--net-loopback` sérialise chaque commande sans perte | 3 à 4 j |
| v1 | `Net` (ENet, `--host`, `--join`, `--name`), poignée de main (version, `map_seed`), carte côté client, `NetFactory`, instantanés 20 Hz et interpolation, commandes move/attack/attack_move/stop, projectiles d'attaque visuels, morts et réapparitions, pas encore de filtrage | deux instances : le client déplace son héros et tue des sbires, mêmes PV chez l'hôte, écart de position < 0,5 m, fumée au vert | 4 à 5 j |
| v2 | cast, learn, buy, sell, use_item, recall ; états public et privé, objets ; effets, animations, projectiles de sorts, zones, pièges, tourelles, rappel, téléportations ; signaux de jeu réémis chez les clients | les 6 héros lancent Q W E R chez le client, achat assemblé et revente, apprentissage d'un rang, rappel complet et annulé, Passage, fin de partie | 5 à 7 j |
| v3 | menu, salon, découverte LAN, jusqu'à 10 humains, bots en remplissage, noms, ping, discussion, Rejouer vers le salon | 3 instances (découverte et IP), 2v2 complété en 5v5, lancement seulement si tous prêts, refus propre (version, partie pleine) | 4 à 5 j |
| v4 | brouillard filtré, pièges cachés, reprise par bot, reconnexion par jeton, pause, `--net-lag`/`--net-loss`, découpage des instantanés | aucune position ennemie hors de vue reçue, reconnexion avec or et objets, jouable à 120 ms et 5 % de pertes, moins de 40 Ko/s par client en 5v5 | 4 à 6 j |
