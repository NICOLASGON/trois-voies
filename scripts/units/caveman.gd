class_name Caveman
extends Hero
## Le Troglodyte : colosse de mêlée, rustre et increvable, qui ouvre les combats à coups de massue.
##  Q  Coup de massue : coup en cône qui repousse et ralentit.
##  W  Jet de pierre : pierre lancée en ligne ; étourdit la première cible touchée.
##  E  Feu de camp : allume un feu à ses pieds qui soigne les héros alliés autour et brûle les ennemis.
##  R  Séisme : frappe le sol ; après 0,5 s, dégâts et étourdissement dans une large zone (niveaux 6, 11 et 16).

const EARTH := Color(0.65, 0.45, 0.25)
const FIRE := Color(1.0, 0.55, 0.15)
const CLUB := "res://assets/characters/series5/weapons/Caveman_Club.gltf"
const CAMPFIRE := "res://assets/characters/series5/weapons/Campfire_Logs.gltf"
const SMASH_REACH := 2.8
const SMASH_ANGLE := 100.0
const CAMP_RADIUS := 3.5
const CAMP_TIME := 6.0
const QUAKE_RADIUS := 5.5


func _init() -> void:
	super._init()
	display_name = "Troglodyte"
	color = Color(0.7, 0.5, 0.3)
	ranged = false
	attack_range = 1.7
	base_hp = 720.0
	base_ad = 62.0
	base_armor = 30.0
	base_as = 0.66
	base_mana = 260.0
	base_ms = 6.5
	primary = "str"
	base_str = 26.0
	str_per_level = 3.6
	base_agi = 13.0
	agi_per_level = 1.5
	base_int = 14.0
	int_per_level = 1.4
	hp_per_level = 52.0
	armor_per_level = 3.6
	as_growth = 0.0125
	mana_per_level = 12.5
	bot_build = ["boots", "brassard", "haubert", "errant", "heart", "maillet", "reliquaire", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Coup de massue", "desc": "Coup en cône devant soi : repousse et ralentit de 30 % pendant 1,5 s.",
			"cd": 0.0, "range": SMASH_REACH, "aim": "cone", "angle": SMASH_ANGLE, "icon": "club",
			"ranks": {"damage": [75, 135, 195, 255], "cooldown": [8.0, 7.5, 7.0, 6.5], "mana": [35, 40, 45, 50]},
			"scale": {"damage": {"lvl": 12.0, "ad": 0.9}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Jet de pierre", "desc": "Lance une pierre en ligne droite : dégâts et étourdissement de la première cible touchée.",
			"cd": 0.0, "range": 12.0, "aim": "line", "width": 1.0, "icon": "rock",
			"ranks": {"damage": [70, 120, 170, 220], "stun": [0.8, 1.0, 1.2, 1.4], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [60, 65, 70, 75]},
			"scale": {"damage": {"lvl": 10.0, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"]]},
		{"id": "e", "name": "Feu de camp", "desc": "Allume un feu à ses pieds pendant 6 s : soigne les héros alliés autour et brûle les ennemis.",
			"cd": 0.0, "range": CAMP_RADIUS, "aim": "self", "icon": "campfire",
			"ranks": {"heal": [12, 18, 24, 30], "burn": [10, 16, 22, 28], "cooldown": [20.0, 19.0, 18.0, 17.0], "mana": [70, 75, 80, 85]},
			"scale": {"heal": {"lvl": 1.2}, "burn": {"lvl": 1.0}},
			"tip": [["Soin par impulsion", "heal", ""], ["Brûlure par impulsion", "burn", ""]]},
		{"id": "r", "name": "Séisme", "desc": "Frappe le sol : après 0,5 s, dégâts et étourdissement de tous les ennemis autour.", "ult": true,
			"cd": 0.0, "range": QUAKE_RADIUS, "aim": "self", "icon": "quake",
			"ranks": {"damage": [200, 300, 400], "stun": [1.2, 1.5, 1.8], "cooldown": [90.0, 80.0, 70.0], "mana": [120, 150, 180]},
			"scale": {"damage": {"lvl": 15.0, "ad": 0.8}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"]]},
	]
	# Massue d'abord, Jet de pierre ensuite (engagement), Feu de camp en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, _dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("smash", 0.45)
			Effects.sweep(global_position, dir, SMASH_REACH - 0.2, SMASH_ANGLE, EARTH)
			var dmg := spell_value("q", "damage")
			for u in _units_in_cone(dir, SMASH_REACH, SMASH_ANGLE):
				u.take_damage(dmg, self)
				u.apply_slow(0.3, 1.5)
				var push := u.global_position - global_position
				u.knockback(push if push.length() > 0.1 else dir, 1.8, 0.2)
		"w":
			anim("throw", 0.4)
			var origin := global_position + Vector3(0, 1.3, 0) + dir * 0.8
			var p := Projectile.spawn_skillshot(self, origin, dir, 12.0, 26.0, 1.0, 0.0, EARTH)
			p.look = "orb"
			p.scale_factor = 1.1
			var dmg := spell_value("w", "damage")
			var stun := spell_value("w", "stun")
			p.on_hit = func(u: Unit) -> void:
				u.take_damage(dmg, self)
				u.apply_stun(stun)
				Effects.burst(u.global_position + Vector3(0, u.height * 0.7, 0), EARTH, 1.3)
		"e":
			anim("camp", 0.5)
			var heal_amount := spell_value("e", "heal")
			var burn := spell_value("e", "burn")
			var zone := GroundZone.spawn(global_position, team, CAMP_RADIUS, CAMP_TIME, FIRE, func(z: GroundZone) -> void:
				Effects.burst(z.global_position + Vector3(0, 0.7, 0), FIRE, 0.9)
				for u in z.units_inside(func(v: Unit) -> bool: return v.kind == Kind.HERO and v.team == team and not v.dead):
					u.heal(heal_amount)
				for u in z.units_inside(ability_can_hit):
					u.take_damage(burn, self))
			zone.add_prop(CAMPFIRE, 1.6)
			Effects.ring(global_position, CAMP_RADIUS, FIRE, 0.5)
		"r":
			anim("quake", 0.6)
			var center := global_position
			Effects.telegraph(center, QUAKE_RADIUS, EARTH, 0.5)
			get_tree().create_timer(0.5, false).timeout.connect(_quake.bind(center, spell_value("r", "damage"), spell_value("r", "stun")))
		_:
			return false
	return true


func _quake(center: Vector3, dmg: float, stun: float) -> void:
	Effects.explosion(center, QUAKE_RADIUS, EARTH)
	for u in Game.find_units(center, QUAKE_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_stun(stun)


func _units_in_cone(dir: Vector3, reach: float, angle_deg: float) -> Array[Unit]:
	var out: Array[Unit] = []
	var half := deg_to_rad(angle_deg) / 2.0
	for u in Game.find_units(global_position, reach, ability_can_hit):
		var to := u.global_position - global_position
		to.y = 0.0
		if to.length() < u.radius + radius or absf(dir.signed_angle_to(to.normalized(), Vector3.UP)) <= half:
			out.append(u)
	return out


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("w") and d > 3.0 and d < 11.0:
		cast_id("w", aim)
	if can_cast_id("q") and d < SMASH_REACH:
		cast_id("q", enemy.global_position)
	if can_cast_id("r") and d < QUAKE_RADIUS - 1.5:
		cast_id("r", global_position)
	if can_cast_id("e") and hp / max_hp < 0.6:
		cast_id("e", global_position)


func bot_escape(threat: Hero, _home: Vector3) -> void:
	if can_cast_id("w") and flat_distance(threat) < 11.0:
		cast_id("w", threat.global_position)
	if can_cast_id("e"):
		cast_id("e", global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and flat_distance(minion) < SMASH_REACH and randf() < 0.15:
		cast_id("q", minion.global_position)


func bot_engage_range() -> float:
	return 12.0


func _build_visual() -> void:
	setup_model("series5/Caveman", 0.98, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Melee_Attack_Chop",
		"death": "Death_A",
		"smash": "2H_Melee_Attack_Slice",
		"throw": "Throw",
		"camp": "Interact",
		"quake": "2H_Melee_Attack_Chop",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", CLUB)
