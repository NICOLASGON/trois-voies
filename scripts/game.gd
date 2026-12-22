extends Node
## Singleton « Game » : constantes de la carte, registre des unités et règles de récompense.

signal hero_killed(victim: Hero, killer: Node)
signal structure_destroyed(structure: Unit)
signal game_over(winning_team: int)
signal announcement(text: String, color: Color)

const BLUE := 0
const RED := 1
const NEUTRAL := 2
const TEAM_NAMES := ["Bleue", "Rouge", "Neutre"]
const TEAM_COLORS := [Color(0.25, 0.55, 1.0), Color(1.0, 0.3, 0.25), Color(0.95, 0.75, 0.3)]

const MAP_HALF := 100.0
## Échelle des personnages (héros, sbires, monstres) par rapport au monde.
const CHARACTER_SCALE := 1.6
const NEXUS_POS := [Vector3(-80, 0, 80), Vector3(80, 0, -80)]
const FOUNTAIN_POS := [Vector3(-92, 0, 92), Vector3(92, 0, -92)]
const FOUNTAIN_RADIUS := 11.0
const XP_SHARE_RADIUS := 16.0
const PASSIVE_GOLD := 2.0
const HERO_KILL_GOLD := 300
const DENY_XP_MULT := 0.5 ## part de l'expérience laissée à l'adversaire sur une unité refusée
const DENY_STRUCTURE_GOLD_MULT := 0.5 ## part de la prime de bâtiment laissée sur une tour refusée

## Rythme global de la partie (1.0 = valeurs de base des unités).
const PACE_MOVE := 1.25        ## vitesse de déplacement de toutes les unités
const PACE_ATTACK := 1.3       ## vitesse d'attaque
const PACE_COOLDOWN := 0.8     ## durée des recharges de sorts
const PACE_PROJECTILE := 1.3   ## vitesse des projectiles
const PACE_RESPAWN := 0.8      ## durée de réapparition des héros
const ASSIST_GOLD := 100
const STRUCTURE_GOLD := 150

const LANE_NAMES := ["top", "mid", "bot"]
const LANE_LABELS := {"top": "du haut", "mid": "du milieu", "bot": "du bas"}
## Chemins des voies, du nexus bleu vers le nexus rouge (l'équipe rouge les parcourt à l'envers).
const LANE_PATHS := {
	"top": [Vector3(-80, 0, 68), Vector3(-86, 0, 20), Vector3(-86, 0, -70), Vector3(-70, 0, -86), Vector3(20, 0, -86), Vector3(68, 0, -80)],
	"mid": [Vector3(-70, 0, 70), Vector3(70, 0, -70)],
	"bot": [Vector3(-68, 0, 80), Vector3(-20, 0, 86), Vector3(70, 0, 86), Vector3(86, 0, 70), Vector3(86, 0, -20), Vector3(80, 0, -68)],
}

## Héros jouables : id, nom, rôle, nom de l'adversaire, résumé.
const HEROES := [
	{"id": "archer", "name": "Archère", "enemy_name": "Archère ennemie", "role": "Tireuse", "desc": "Harcèle à distance, contrôle de zone."},
	{"id": "mage", "name": "Mage", "enemy_name": "Mage ennemi", "role": "Lanceur de sorts", "desc": "Sorts explosifs, gel et téléportation."},
	{"id": "barbarian", "name": "Barbare", "enemy_name": "Barbare ennemi", "role": "Combattant", "desc": "Mêlée brute : bonds, frénésie, tourbillon."},
	{"id": "hunter", "name": "Chasseur", "enemy_name": "Chasseur ennemi", "role": "Tireur", "desc": "Arbalète, filet et tir d'exécution à longue portée."},
	{"id": "sniper", "name": "Sniper", "enemy_name": "Sniper ennemi", "role": "Tireur", "desc": "Camouflage, mines, tir couché et balle au laser."},
	{"id": "soldier", "name": "Soldat", "enemy_name": "Soldat ennemi", "role": "Tank", "desc": "Étourdit, encaisse, et galvanise ses alliés."},
	{"id": "engineer", "name": "Ingénieur", "enemy_name": "Ingénieur ennemi", "role": "Contrôleur", "desc": "Tourelles automatiques, pièges et grenades."},
	{"id": "vampire", "name": "Vampire", "enemy_name": "Vampire ennemi", "role": "Combattant", "desc": "Draine la vie : morsure, nuée, festin de sang."},
	{"id": "witch", "name": "Sorcière", "enemy_name": "Sorcière ennemie", "role": "Soutien", "desc": "Fioles corrosives, élixirs et chaudron maudit."},
	{"id": "tiefling", "name": "Tieffeline", "enemy_name": "Tieffeline ennemie", "role": "Assassin", "desc": "Marque sa proie, bondit dans les flammes, l'exécute."},
	{"id": "caveman", "name": "Troglodyte", "enemy_name": "Troglodyte ennemi", "role": "Colosse", "desc": "Massue, jet de pierre, feu de camp et séisme."},
	{"id": "clanker", "name": "Clanker", "enemy_name": "Clanker ennemi", "role": "Tank", "desc": "Automate à vapeur : grappin, surchauffe, électro-aimant."},
	{"id": "golem", "name": "Golem", "enemy_name": "Golem ennemi", "role": "Tank", "desc": "Colosse de roche : pics, peau de granit, roulade, éboulement."},
	{"id": "demon", "name": "Démon de feu", "enemy_name": "Démon de feu ennemi", "role": "Lanceur de sorts", "desc": "Boule de feu, embrasement, souffle infernal, éruption."},
	{"id": "dragon", "name": "Dragon", "enemy_name": "Dragon ennemi", "role": "Lanceur de sorts", "desc": "Braise qui rebondit, bourrasque, plein ciel et souffle de feu."},
	{"id": "druid", "name": "Druide", "enemy_name": "Druide ennemi", "role": "Métamorphe", "desc": "Entrave et soigne, puis se change en ours redoutable."},
	{"id": "mech", "name": "Mécha", "enemy_name": "Mécha ennemi", "role": "Tireur", "desc": "Rafales, missiles, réacteurs et barrage de feu."},
	{"id": "elf", "name": "Lutin", "enemy_name": "Lutin ennemi", "role": "Contrôleur", "desc": "Sucre d'orge, pot de colle et petit train."},
	{"id": "hiker", "name": "Randonneur", "enemy_name": "Randonneur ennemi", "role": "Forestier", "desc": "Farme la forêt : hachette, gourde et tente."},
	{"id": "blackknight", "name": "Chevalier noir", "enemy_name": "Chevalier noir ennemi", "role": "Combattant", "desc": "Estoc, rempart, charge et serment qui fauche."},
]

var units: Array[Unit] = []
var heroes: Array[Hero] = []
var towers: Array[Tower] = []
var nexuses: Array[Nexus] = []
var walls: Array[Rect2] = []
var time := 0.0
var ended := false
var winner := -1
var kills := [0, 0]
var first_blood := false
## Héros du joueur de cette instance (présentation : HUD, caméra, boutique, brouillard affiché).
## La simulation ne le lit jamais : en réseau, chaque instance a le sien.
var local_hero: Hero = null
## Équipe du joueur de cette instance (bleue par défaut, sans héros local).
var local_team := BLUE
var camera: Camera3D = null
## Dernière position du curseur portée par un événement souris (repère de la fenêtre de jeu).
var mouse_pos := Vector2.INF
var nav_map: RID
var entity_root: Node3D = null
var fx_root: Node3D = null
var fog: FogOfWar = null
var autotest := false
## Unités par identifiant réseau (Unit.net_id), mortes comprises tant qu'elles existent.
var units_by_id := {}
var _next_net_id := 1


func reset() -> void:
	units.clear()
	heroes.clear()
	towers.clear()
	nexuses.clear()
	walls.clear()
	time = 0.0
	ended = false
	winner = -1
	kills = [0, 0]
	first_blood = false
	local_hero = null
	local_team = BLUE
	fog = null
	units_by_id.clear()
	_next_net_id = 1


func _physics_process(delta: float) -> void:
	# Chez un client, Game.time est l'horloge de l'hôte, estimée par Net.
	if not ended and not Net.is_client():
		time += delta


## Fixe le héros du joueur de cette instance (et son équipe).
func set_local_hero(h: Hero) -> void:
	local_hero = h
	local_team = h.team if h != null else BLUE


## Renforcement des sbires et des monstres avec le temps de jeu : plus la partie avance,
## plus ils sont durs à tuer (et rapportent un peu plus). Croissance linéaire par minute,
## plafonnée à CREEP_SCALING_MAX_MIN minutes. Les monstres épiques montent plus vite.
const CREEP_SCALING_MAX_MIN := 40.0
const CREEP_SCALING := {
	"minion": {"hp": 0.05, "ad": 0.04, "armor": 0.4, "gold": 0.02, "xp": 0.03},
	"monster": {"hp": 0.05, "ad": 0.04, "armor": 0.3, "gold": 0.025, "xp": 0.03},
	"epic": {"hp": 0.06, "ad": 0.05, "armor": 0.5, "gold": 0.02, "xp": 0.03},
}


## Applique le renforcement correspondant au temps de jeu actuel (à appeler à l'apparition).
func scale_creep(u: Unit, category: String) -> void:
	var m := minf(time / 60.0, CREEP_SCALING_MAX_MIN)
	var k: Dictionary = CREEP_SCALING[category]
	u.max_hp *= 1.0 + k.hp * m
	u.hp = u.max_hp
	u.attack_damage *= 1.0 + k.ad * m
	u.armor += k.armor * m
	u.gold_value = roundi(u.gold_value * (1.0 + k.gold * m))
	u.xp_value = roundi(u.xp_value * (1.0 + k.xp * m))


## Point de (ré)apparition des héros : sur le parvis de l'église, côté carte.
func spawn_point(team: int) -> Vector3:
	return church_front(team) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))


## Parvis de l'église (devant le bâtiment, dans la zone de soin).
func church_front(team: int) -> Vector3:
	var toward_map := Vector3(1, 0, -1) if team == BLUE else Vector3(-1, 0, 1)
	return FOUNTAIN_POS[team] + toward_map.normalized() * 9.5


## Crée le héros d'identifiant `id` (voir HEROES).
func create_hero(id: String) -> Hero:
	var h: Hero
	match id:
		"mage":
			h = Mage.new()
		"barbarian":
			h = Barbarian.new()
		"hunter":
			h = Hunter.new()
		"sniper":
			h = Sniper.new()
		"soldier":
			h = Soldier.new()
		"engineer":
			h = Engineer.new()
		"vampire":
			h = Vampire.new()
		"witch":
			h = Witch.new()
		"tiefling":
			h = Tiefling.new()
		"caveman":
			h = Caveman.new()
		"clanker":
			h = Clanker.new()
		"golem":
			h = Golem.new()
		"demon":
			h = Demon.new()
		"dragon":
			h = Dragon.new()
		"druid":
			h = Druid.new()
		"mech":
			h = Mech.new()
		"blackknight":
			h = BlackKnight.new()
		"elf":
			h = Elf.new()
		"hiker":
			h = Hiker.new()
		_:
			h = Archer.new()
			id = "archer"
	h.hero_id = id
	return h


## Nom d'un héros piloté par l'IA, vu par l'équipe `viewer_team` : « Mage ennemi » ou « Mage allié ».
func bot_hero_name(id: String, team: int, viewer_team: int) -> String:
	var n := String(hero_info(id).enemy_name)
	return n if team != viewer_team else n.replace("ennemie", "alliée").replace("ennemi", "allié")


## Couleur caractéristique d'un héros (sans l'instancier dans la scène).
func create_hero_color(id: String) -> Color:
	var h := create_hero(id)
	var c := h.color
	h.free()
	return c


func hero_info(id: String) -> Dictionary:
	for h in HEROES:
		if h.id == id:
			return h
	return HEROES[0]


func random_hero_id() -> String:
	return HEROES[randi() % HEROES.size()].id


func register(u: Unit) -> void:
	# Identifiant réseau : attribué dans l'ordre de création (les bâtiments, créés dans le même
	# ordre partout, ont donc le même identifiant chez l'hôte et chez les clients). Une marionnette
	# de client arrive avec l'identifiant choisi par l'hôte.
	if u.net_id == 0:
		u.net_id = _alloc_net_id()
	units_by_id[u.net_id] = u
	# Hôte en réseau : vue initiale de chaque équipe, avant le prochain calcul du brouillard (une
	# unité qui vient d'apparaître ne doit pas être envoyée à une équipe qui ne la voit pas).
	if fog != null and Net.is_host_online() and u.kind != Unit.Kind.TOWER and u.kind != Unit.Kind.NEXUS:
		for t in 2:
			u.visible_to[t] = u.team == t or (not u.stealth and fog.point_visible(t, u.global_position))
	u.tree_exiting.connect(_forget_unit.bind(u), CONNECT_ONE_SHOT)
	units.append(u)
	if u is Hero:
		heroes.append(u as Hero)


func unregister(u: Unit) -> void:
	units.erase(u)


func _forget_unit(u: Unit) -> void:
	units.erase(u)
	if units_by_id.get(u.net_id) == u:
		units_by_id.erase(u.net_id)


func unit_by_id(id: int) -> Unit:
	var u: Unit = units_by_id.get(id)
	return u if is_instance_valid(u) else null


## Prochain identifiant libre (u16, 0 réservé), en sautant ceux encore pris.
func _alloc_net_id() -> int:
	for _i in 65535:
		var id := _next_net_id
		_next_net_id = _next_net_id % 65535 + 1
		if not units_by_id.has(id):
			return id
	return 0


# --- Géométrie -------------------------------------------------------------

func lane_path(lane: String, team: int) -> Array[Vector3]:
	var p: Array[Vector3] = []
	for v in LANE_PATHS[lane]:
		p.append(v)
	if team == RED:
		p.reverse()
	return p


## Point situé à la fraction t (0..1) de la longueur d'un chemin.
func point_along(path: Array[Vector3], t: float) -> Vector3:
	var total := 0.0
	for i in range(path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	var goal := total * t
	for i in range(path.size() - 1):
		var seg := path[i].distance_to(path[i + 1])
		if goal <= seg:
			return path[i].lerp(path[i + 1], goal / seg)
		goal -= seg
	return path[path.size() - 1]


func find_units(pos: Vector3, radius: float, filter: Callable = Callable()) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in units:
		if u.dead:
			continue
		var dx := u.global_position.x - pos.x
		var dz := u.global_position.z - pos.z
		var r := radius + u.radius
		if dx * dx + dz * dz <= r * r and (not filter.is_valid() or filter.call(u)):
			out.append(u)
	return out


func closest_unit(pos: Vector3, radius: float, filter: Callable = Callable()) -> Unit:
	var best: Unit = null
	var best_d := INF
	for u in units:
		if u.dead:
			continue
		var dx := u.global_position.x - pos.x
		var dz := u.global_position.z - pos.z
		var d2 := dx * dx + dz * dz
		var r := radius + u.radius
		if d2 <= r * r and d2 < best_d and (not filter.is_valid() or filter.call(u)):
			best = u
			best_d = d2
	return best


## Ramène un point sur le maillage de navigation. Le maillage ne couvre que le sol
## (MapBuilder.bake retire le dessus des obstacles) : le point le plus proche est praticable.
func snap_to_nav(pos: Vector3) -> Vector3:
	var flat := Vector3(pos.x, 0.0, pos.z)
	if NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		return flat
	var p := NavigationServer3D.map_get_closest_point(nav_map, flat)
	return Vector3(p.x, 0.0, p.z)


## Position du curseur à l'écran. On préfère celle du dernier événement souris : la position
## interrogée auprès du système saute en (0, 0) quand le curseur touche le bord extrême de
## l'écran sous macOS (le héros et la caméra filaient alors vers le coin haut gauche).
func mouse_position() -> Vector2:
	return mouse_pos if mouse_pos != Vector2.INF else get_viewport().get_mouse_position()


## Point du sol (y = 0) sous une position d'écran, ou null.
func screen_to_ground(screen_pos: Vector2) -> Variant:
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)


# --- Récompenses -----------------------------------------------------------

func on_unit_died(victim: Unit, killer: Node) -> void:
	var killer_hero: Hero = killer as Hero
	if killer_hero == null and victim.kind == Unit.Kind.HERO:
		killer_hero = _last_damager(victim, 10.0)
	# Refus : un héros achève une unité de son propre camp. Personne ne touche l'or de la victime,
	# l'adversaire ne reçoit qu'une part de l'expérience.
	var denied := killer_hero != null and killer_hero.team == victim.team and victim.kind != Unit.Kind.HERO
	if denied:
		killer_hero.denies += 1
		_deny_mark(victim)
	if killer_hero != null and killer_hero.team == victim.team:
		killer_hero = null

	if killer_hero != null and victim.gold_value > 0:
		killer_hero.add_gold(victim.gold_value, victim.global_position)
		if victim.kind == Unit.Kind.MINION or victim.kind == Unit.Kind.MONSTER:
			killer_hero.cs += 1

	if victim.xp_value > 0:
		var receivers: Array[Hero] = []
		for h in heroes:
			if h.dead or h.team == victim.team:
				continue
			if h == killer_hero or h.global_position.distance_to(victim.global_position) <= XP_SHARE_RADIUS:
				receivers.append(h)
		if not receivers.is_empty():
			var n := receivers.size()
			var share := victim.xp_value * (1.0 + 0.25 * (n - 1)) / n * (DENY_XP_MULT if denied else 1.0)
			for h in receivers:
				h.add_xp(share)

	match victim.kind:
		Unit.Kind.HERO:
			_on_hero_death(victim as Hero, killer_hero)
		Unit.Kind.TOWER, Unit.Kind.NEXUS:
			_on_structure_death(victim, denied)
		Unit.Kind.MONSTER:
			var m := victim as Monster
			if m.team_gold > 0 and killer_hero != null:
				for h in heroes:
					if h.team == killer_hero.team:
						h.add_gold(m.team_gold, null, true)
				_announce("L'équipe %s a vaincu : %s !" % [TEAM_NAMES[killer_hero.team], m.display_name], TEAM_COLORS[killer_hero.team])


func _on_hero_death(victim: Hero, killer_hero: Hero) -> void:
	victim.deaths += 1
	kills[1 - victim.team] += 1
	if killer_hero != null:
		killer_hero.kills += 1
		var reward := HERO_KILL_GOLD
		if not first_blood:
			first_blood = true
			reward += 100
		killer_hero.add_gold(reward, victim.global_position, true)
		for h in victim.last_hero_damage.keys():
			if h != killer_hero and is_instance_valid(h) and h.team != victim.team and time - victim.last_hero_damage[h] < 10.0:
				h.assists += 1
				h.add_gold(ASSIST_GOLD, null, true)
	hero_killed.emit(victim, killer_hero)
	NetEvents.game_signal("hero_killed", [victim, killer_hero])


func _on_structure_death(victim: Unit, denied := false) -> void:
	for h in heroes:
		if h.team != victim.team:
			h.add_gold(STRUCTURE_GOLD * (DENY_STRUCTURE_GOLD_MULT if denied else 1.0), null, true)
	structure_destroyed.emit(victim)
	NetEvents.game_signal("structure_destroyed", [victim])
	if victim.kind == Unit.Kind.NEXUS:
		end_game(1 - victim.team)
	else:
		var t := victim as Tower
		if t is Workshop:
			_announce("L'atelier de siège %s de la voie %s a été %s : plus de catapultes sur cette voie" % ["bleu" if victim.team == BLUE else "rouge", LANE_LABELS[t.lane], "refusé" if denied else "détruit"], TEAM_COLORS[1 - victim.team])
			return
		_announce("Une tour %s de la voie %s a été %s" % ["bleue" if victim.team == BLUE else "rouge", LANE_LABELS[t.lane], "refusée" if denied else "détruite"], TEAM_COLORS[1 - victim.team])


## Point d'exclamation au-dessus d'une unité refusée (visible de tous, comme dans DotA).
func _deny_mark(victim: Unit) -> void:
	Effects.floating_text(victim.global_position + Vector3(0, victim.height + 0.6, 0), "!", Color(1.0, 0.95, 0.85))


## Rachat : prévient les deux équipes (l'adversaire doit savoir qu'un héros est revenu).
func announce_buyback(h: Hero) -> void:
	_announce("%s a racheté sa vie" % h.display_name, TEAM_COLORS[h.team])


## Annonce de jeu (règles) : affichée ici et chez les clients.
func _announce(text: String, color: Color) -> void:
	announcement.emit(text, color)
	NetEvents.game_signal("announcement", [text, color])


func _last_damager(victim: Unit, window: float) -> Hero:
	var best: Hero = null
	var best_t := -INF
	for h in victim.last_hero_damage.keys():
		var t: float = victim.last_hero_damage[h]
		if is_instance_valid(h) and h.team != victim.team and time - t < window and t > best_t:
			best = h
			best_t = t
	return best


func toggle_fullscreen() -> void:
	var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED


func end_game(winning_team: int) -> void:
	if ended:
		return
	ended = true
	winner = winning_team
	# Tableau de fin chez les clients : dégâts infligés aux héros (le reste suit les instantanés).
	var dmg := {}
	for h in heroes:
		dmg[h.net_id] = int(h.hero_damage_dealt)
	NetEvents.game_signal("game_over", [winning_team, dmg])
	game_over.emit(winning_team)
	get_tree().set_deferred("paused", true)
