class_name Clanker
extends Hero
## Le Clanker : automate à vapeur massif, qui arrache ses cibles à leur camp et encaisse pour les siens.
##  Q  Grappin à vapeur : poing lancé en ligne (11 à 14 m selon le rang) ; attire le première unité touchée, alliée comprise (sans dégâts).
##  W  Surchauffe : armure renforcée ; brûle les ennemis proches pendant 5 s.
##  E  Propulsion : ruée propulsée par ses échappements ; dégâts et ralentissement à l'arrivée.
##  R  Décharge de vapeur : après 0,6 s, souffle les ennemis autour, les repousse et les ralentit (niveaux 6, 11 et 16).

const STEAM := Color(0.85, 0.88, 0.9)
const BRASS := Color(0.95, 0.7, 0.3)
const HEAT := Color(1.0, 0.45, 0.15)
const OVERHEAT_TIME := 5.0
const OVERHEAT_RADIUS := 3.0
const BOOST_RADIUS := 2.5
const VENT_RADIUS := 5.0

var overheat_left := 0.0
var _heat_tick := 0.0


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
		{"id": "r", "name": "Décharge de vapeur", "desc": "Après 0,6 s, souffle tous les ennemis autour : dégâts, recul et ralentissement de 50 % pendant 2 s.", "ult": true,
			"cd": 0.0, "range": VENT_RADIUS, "aim": "self", "icon": "steam",
			"ranks": {"damage": [180, 270, 360], "cooldown": [80.0, 70.0, 60.0], "mana": [110, 135, 160]},
			"scale": {"damage": {"lvl": 12.0, "ad": 0.7}},
			"tip": [["Dégâts", "damage", ""]]},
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
			anim("vent", 0.7)
			busy_time = 0.6
			stop_moving()
			Effects.telegraph(global_position, VENT_RADIUS, STEAM, 0.6)
			get_tree().create_timer(0.6, false).timeout.connect(_vent.bind(spell_value("r", "damage")))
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


func _vent(dmg: float) -> void:
	if dead:
		return
	SpellFx.steam(global_position, VENT_RADIUS, STEAM, 0.5)
	SpellFx.steam(global_position, 1.0, STEAM, 0.5, false)
	for u in Game.find_units(global_position, VENT_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_slow(0.5, 2.0)
		var away := u.global_position - global_position
		away.y = 0.0
		u.knockback(away if away.length() > 0.1 else Vector3.FORWARD, 3.0, 0.25)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if overheat_left <= 0.0 or dead or not simulated:
		return
	overheat_left -= delta
	_heat_tick -= delta
	if _heat_tick <= 0.0:
		_heat_tick = 0.5
		SpellFx.flames(global_position, OVERHEAT_RADIUS * 0.45, HEAT, 0.3)
		var burn := spell_value("w", "burn")
		for u in Game.find_units(global_position, OVERHEAT_RADIUS, ability_can_hit):
			u.take_damage(burn, self)


func _on_death() -> void:
	overheat_left = 0.0
	super._on_death()


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("q") and d > 3.0 and d < 9.5:
		cast_id("q", aim)
	if can_cast_id("e") and d > 3.0 and d < 7.0 and not can_cast_id("q"):
		cast_id("e", aim)
	if can_cast_id("w") and d < OVERHEAT_RADIUS:
		cast_id("w", global_position)
	if can_cast_id("r") and d < VENT_RADIUS - 1.5:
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
		"vent": "Spellcast_Long",
		"channel": "Spellcasting",
	})
