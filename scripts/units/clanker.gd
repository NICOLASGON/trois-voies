class_name Clanker
extends Hero
## Le Clanker : automate à vapeur massif, qui arrache ses cibles à leur camp et encaisse pour les siens.
##  Q  Grappin à vapeur : poing lancé en ligne (11 à 14 m selon le rang) ; attire le première unité touchée, alliée comprise (sans dégâts).
##  W  Surchauffe : armure renforcée ; brûle les ennemis proches pendant 5 s.
##  E  Propulsion : ruée propulsée par ses échappements ; dégâts et ralentissement à l'arrivée.
##  R  Électro-aimant : pendant 1,5 s, traîne vers lui tous les ennemis à 8 m, sans cesser de marcher ni de se battre ;
##     une surtension blesse et étourdit alors ceux qui sont restés près de lui (niveaux 6, 11 et 16). Un étourdissement le coupe.

const STEAM := Color(0.85, 0.88, 0.9)
const BRASS := Color(0.95, 0.7, 0.3)
const HEAT := Color(1.0, 0.45, 0.15)
const OVERHEAT_TIME := 5.0
const OVERHEAT_RADIUS := 3.0
const BOOST_RADIUS := 2.5
const MAGNET_RADIUS := 8.0
const MAGNET_TIME := 1.5
const MAGNET_TICK := 0.3 ## cinq impulsions de dégâts sur la durée
const MAGNET_SLOW := 0.3
## Traction (m/s) au bord du champ et au contact. Un héros ralenti marche à environ 5,4 m/s : il peut
## encore s'échapper par le bord, plus en deçà de 5 m, sauf avec un sort de déplacement.
const MAGNET_PULL_EDGE := 4.0
const MAGNET_PULL_CORE := 7.5
const SURGE_RADIUS := 3.5

var overheat_left := 0.0
var _heat_tick := 0.0
var magnet_left := 0.0
var _magnet_tick := 0.0


func _init() -> void:
	super._init()
	display_name = "Clanker"
	color = Color(0.75, 0.6, 0.35)
	ranged = false
	attack_range = 1.9
	radius = 0.9
	height = 2.8
	base_hp = 740.0
	base_ad = 58.0
	base_armor = 32.0
	base_as = 0.64
	base_mana = 270.0
	base_ms = 6.3
	primary = "str"
	base_str = 25.0
	str_per_level = 3.4
	base_agi = 12.0
	agi_per_level = 1.4
	base_int = 15.0
	int_per_level = 1.6
	hp_per_level = 54.0
	armor_per_level = 3.8
	as_growth = 0.012
	mana_per_level = 13.0
	bot_build = ["boots", "brassard", "haubert", "errant", "heart", "reliquaire", "maillet", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Grappin à vapeur", "desc": "Lance son poing en ligne droite : dégâts, et la première unité touchée, ennemie ou alliée, est attirée jusqu'au Clanker (un allié ne subit pas de dégâts).",
			"cd": 0.0, "range": 14.0, "aim": "line", "width": 1.0, "icon": "hook",
			"ranks": {"damage": [80, 140, 200, 260], "range": [11.0, 12.0, 13.0, 14.0], "cooldown": [16.0, 15.0, 14.0, 13.0], "mana": [70, 75, 80, 85]},
			"scale": {"damage": {"lvl": 12.0, "ad": 0.6}},
			"tip": [["Dégâts", "damage", ""], ["Portée", "range", "m"]]},
		{"id": "w", "name": "Surchauffe", "desc": "Pendant 5 s, gagne de l'armure et brûle les ennemis proches toutes les 0,5 s.",
			"cd": 0.0, "range": OVERHEAT_RADIUS, "aim": "self", "icon": "gear",
			"ranks": {"armor": [10, 15, 20, 25], "burn": [15, 30, 45, 60], "cooldown": [16.0, 15.0, 14.0, 13.0], "mana": [55, 60, 65, 70]},
			# Calé sur le Rot de Pudge (30/60/90/120 par seconde) rapporté aux PV effectifs : les héros d'ici
			# encaissent environ 2,5 % de plus par niveau que ceux de Dota, d'où +1,5 par impulsion et par niveau.
			"scale": {"burn": {"lvl": 1.5}},
			"tip": [["Armure", "armor", "+"], ["Brûlure par impulsion", "burn", ""]]},
		{"id": "e", "name": "Propulsion", "desc": "Se propulse vers le curseur : dégâts et ralentissement de 40 % autour du point d'arrivée.",
			"cd": 0.0, "range": 7.0, "aim": "dash", "mobility": true, "icon": "thrust",
			"ranks": {"damage": [60, 105, 150, 195], "range": [5.5, 6.0, 6.5, 7.0], "cooldown": [15.0, 14.0, 13.0, 12.0], "mana": [50, 50, 50, 50]},
			"scale": {"damage": {"lvl": 9.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Électro-aimant", "desc": "Pendant 1,5 s, devient un aimant géant : tous les ennemis à 8 m sont traînés vers lui, ralentis de 30 % et blessés toutes les 0,3 s, pendant qu'il continue de marcher et de se battre. Une surtension frappe ensuite les ennemis à 3,5 m : dégâts et étourdissement. Être étourdi coupe l'aimant.", "ult": true,
			"cd": 0.0, "range": MAGNET_RADIUS, "aim": "self", "icon": "magnet",
			"ranks": {"tick": [16, 24, 32], "damage": [140, 210, 280], "stun": [1.0, 1.25, 1.5], "cooldown": [90.0, 80.0, 70.0], "mana": [110, 135, 160]},
			"scale": {"tick": {"lvl": 1.0}, "damage": {"lvl": 8.0, "ad": 0.5}},
			"tip": [["Dégâts par impulsion", "tick", ""], ["Dégâts de la surtension", "damage", ""], ["Étourdissement", "stun", "s"]]},
	]
	# Grappin d'abord (engagement), Surchauffe ensuite, Propulsion en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("hook", 0.4)
			var origin := global_position + Vector3(0, 1.3, 0) + dir * 0.9
			var p := Projectile.spawn_skillshot(self, origin, dir, spell_value("q", "range"), 30.0, 1.0, 0.0, BRASS)
			p.look = "hook"
			p.hits_allies = true
			var dmg := spell_value("q", "damage")
			p.on_hit = func(u: Unit) -> void:
				if u.team != team:
					u.take_damage(dmg, self)
				Effects.burst(u.global_position + Vector3(0, u.height * 0.6, 0), BRASS, 1.2)
				SpellFx.steam(u.global_position, 0.8, STEAM, 0.2, false)
				var to_me := global_position - u.global_position
				to_me.y = 0.0
				var pull := to_me.length() - (radius + u.radius + 0.4)
				if pull > 0.3:
					u.knockback(to_me, pull, 0.3)
		"w":
			anim("overheat", 0.5)
			add_buff("armor", spell_value("w", "armor"), OVERHEAT_TIME)
			overheat_left = OVERHEAT_TIME
			_heat_tick = 0.0
			SpellFx.steam(global_position, 1.2, STEAM, 0.3, false)
		"e":
			var dest := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			anim("boost", 0.35)
			SpellFx.thrust(global_position + Vector3(0, 1.2, 0), -dir, HEAT, 0.3)
			dash_to(dest, 0.3)
			get_tree().create_timer(0.3, false).timeout.connect(_land.bind(spell_value("e", "damage")))
		"r":
			anim("magnet", 0.5)
			magnet_left = MAGNET_TIME
			_magnet_tick = MAGNET_TICK * 0.5 # pile cinq impulsions, aucune sur l'instant de la surtension
			SpellFx.magnet(self, MAGNET_RADIUS, SURGE_RADIUS, MAGNET_TIME)
		_:
			return false
	return true


func _land(dmg: float) -> void:
	if dead:
		return
	SpellFx.ground_slam(global_position, BOOST_RADIUS, Color(0.5, 0.45, 0.4))
	SpellFx.steam(global_position, BOOST_RADIUS * 0.6, STEAM, 0.2)
	for u in Game.find_units(global_position, BOOST_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_slow(0.4, 1.5)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if dead or not simulated:
		return
	_process_overheat(delta)
	_process_magnet(delta)


func _process_overheat(delta: float) -> void:
	if overheat_left <= 0.0:
		return
	overheat_left -= delta
	_heat_tick -= delta
	if _heat_tick <= 0.0:
		_heat_tick = 0.5
		SpellFx.flames(global_position, OVERHEAT_RADIUS * 0.45, HEAT, 0.3)
		var burn := spell_value("w", "burn")
		for u in Game.find_units(global_position, OVERHEAT_RADIUS, ability_can_hit):
			u.take_damage(burn, self)


func _process_magnet(delta: float) -> void:
	if magnet_left <= 0.0:
		return
	magnet_left -= delta
	_magnet_tick -= delta
	var pulse := _magnet_tick <= 0.0
	if pulse:
		_magnet_tick += MAGNET_TICK
	var tick := spell_value("r", "tick")
	for u in Game.find_units(global_position, MAGNET_RADIUS, ability_can_hit):
		if pulse:
			u.take_damage(tick, self)
			if u.dead:
				continue
		if magnet_can_pull(self, u):
			u.apply_slow(MAGNET_SLOW, 0.2)
			_drag(u, delta)
	if magnet_left <= 0.0:
		_surge(spell_value("r", "damage"), spell_value("r", "stun"))


## Vrai si l'aimant de `by` déplace `u` : tout ennemi mobile.
static func magnet_can_pull(by: Unit, u: Unit) -> bool:
	return u.team != by.team and u.can_move and u.targetable and not u.invulnerable


## Rapproche `u` pendant `delta` secondes, d'autant plus fort qu'il est près, sans lui faire traverser de mur.
func _drag(u: Unit, delta: float) -> void:
	var to_me := global_position - u.global_position
	to_me.y = 0.0
	var gap := to_me.length() - (radius + u.radius + 0.3)
	if gap <= 0.0:
		return
	var pull := lerpf(MAGNET_PULL_CORE, MAGNET_PULL_EDGE, clampf(gap / MAGNET_RADIUS, 0.0, 1.0))
	var step := minf(pull * delta, gap)
	var dest := Game.snap_to_nav(u.global_position + to_me.normalized() * step)
	# Contre un mur, il glisse le long ; un point ramené plus loin serait de l'autre côté.
	if u.flat_dist_to(dest) <= step * 1.5 + 0.05:
		u.global_position = Vector3(dest.x, u.global_position.y, dest.z)


## Fin de l'aimant : l'énergie accumulée se décharge d'un coup, un éclair frappant chaque ennemi proche.
func _surge(dmg: float, stun: float) -> void:
	magnet_left = 0.0
	anim("surge", 0.6)
	SpellFx.magnet_stop(self)
	SpellFx.magnet_surge(global_position, SURGE_RADIUS)
	for u in Game.find_units(global_position, SURGE_RADIUS, ability_can_hit):
		SpellFx.lightning(MagnetFx.poles(self), u.global_position + Vector3(0, u.height * 0.5, 0), MagnetFx.FIELD)
		u.take_damage(dmg, self)
		u.apply_stun(stun)


## Un étourdissement coupe l'aimant, sans surtension.
func _on_crowd_controlled() -> void:
	super._on_crowd_controlled()
	if magnet_left > 0.0 and stun_time > 0.0:
		magnet_left = 0.0
		SpellFx.magnet_stop(self)


func _on_death() -> void:
	overheat_left = 0.0
	magnet_left = 0.0 # MagnetFx s'éteint de lui-même à la mort
	super._on_death()


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("q") and d > 3.0 and d < 9.5:
		cast_id("q", aim)
	if can_cast_id("e") and d > 3.0 and d < 7.0 and not can_cast_id("q"):
		cast_id("e", aim)
	if can_cast_id("w") and d < OVERHEAT_RADIUS:
		cast_id("w", global_position)
	if can_cast_id("r") and d < MAGNET_RADIUS - 3.0:
		cast_id("r", global_position)


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("w") and flat_distance(minion) < OVERHEAT_RADIUS and randf() < 0.1:
		cast_id("w", global_position)


func bot_engage_range() -> float:
	return 12.0


func _build_visual() -> void:
	# Grand gabarit (rig Large) : nettement plus massif que les autres héros.
	setup_model("series5/Clanker", 0.8, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "Unarmed_Melee_Attack_Punch_A",
		"death": "Death_A",
		"hook": "Unarmed_Melee_Attack_Punch_B",
		"overheat": "Spellcast_Raise",
		"boost": "Dodge_Forward",
		"magnet": "Spellcast_Raise",
		"surge": "Spellcast_Long",
		"channel": "Spellcasting",
	})
