class_name Tiefling
extends Hero
## La Tieffeline : assassin de mêlée au sang infernal, qui marque sa proie puis l'achève.
##  Q  Entaille infernale : coup en cône ; les cibles touchées sont marquées (+20 % de dégâts subis 3 s).
##  W  Peau de braise : bouclier et regain de vitesse pendant 3 s.
##  E  Bond de flammes : ruée vers le curseur qui brûle les ennemis traversés.
##  R  Exécution : apparaît sur la zone visée et frappe fort, d'autant plus que la cible est blessée (niveaux 6, 11 et 16).

const HELLFIRE := Color(1.0, 0.42, 0.1)
const EMBER := Color(1.0, 0.7, 0.25)
const SWORD := "res://assets/characters/series5/weapons/Tiefling_Sword.gltf"
const SLASH_REACH := 2.8
const SLASH_ANGLE := 90.0
const MARK := 1.2
const DASH_WIDTH := 1.4
const EXECUTE_RADIUS := 2.2


func _init() -> void:
	super._init()
	display_name = "Tieffeline"
	color = Color(0.9, 0.35, 0.2)
	ranged = false
	attack_range = 1.6
	base_hp = 560.0
	base_ad = 64.0
	base_armor = 22.0
	base_as = 0.74
	base_mana = 270.0
	base_ms = 6.9
	primary = "agi"
	base_str = 18.0
	str_per_level = 2.0
	base_agi = 24.0
	agi_per_level = 3.4
	base_int = 15.0
	int_per_level = 1.6
	hp_per_level = 44.0
	armor_per_level = 2.4
	as_growth = 0.0145
	mana_per_level = 13.0
	bot_build = ["boots", "bandeau", "croc", "errant", "masque", "jumelles", "blade", "cape"]
	abilities = [
		{"id": "q", "name": "Entaille infernale", "desc": "Coup en cône devant soi ; les cibles touchées subissent 20 % de dégâts en plus pendant 3 s.",
			"cd": 0.0, "range": SLASH_REACH, "aim": "cone", "angle": SLASH_ANGLE, "icon": "hellslash",
			"ranks": {"damage": [80, 145, 210, 275], "cooldown": [7.0, 6.5, 6.0, 5.5], "mana": [35, 40, 45, 50]},
			"scale": {"damage": {"lvl": 13.0, "ad": 1.0}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Peau de braise", "desc": "Bouclier pendant 3 s et vitesse accrue.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "emberskin",
			"ranks": {"shield": [80, 140, 200, 260], "ms": [0.15, 0.2, 0.25, 0.3], "cooldown": [16.0, 15.0, 14.0, 13.0], "mana": [50, 55, 60, 65]},
			"scale": {"shield": {"lvl": 10.0}},
			"tip": [["Bouclier", "shield", ""], ["Vitesse", "ms", "+%"]]},
		{"id": "e", "name": "Bond de flammes", "desc": "Se rue vers le curseur et brûle les ennemis traversés.",
			"cd": 0.0, "range": 7.0, "aim": "dash", "mobility": true, "icon": "firedash",
			"ranks": {"damage": [60, 110, 160, 210], "range": [5.5, 6.0, 6.5, 7.0], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [50, 50, 50, 50]},
			"scale": {"damage": {"lvl": 10.0, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Exécution", "desc": "Apparaît sur la zone visée et frappe les ennemis autour ; dégâts accrus d'une part des PV manquants de chaque cible.", "ult": true,
			"cd": 0.0, "range": 6.0, "aim": "area", "radius": EXECUTE_RADIUS, "icon": "execute",
			"ranks": {"damage": [180, 280, 380], "missing": [0.15, 0.2, 0.25], "cooldown": [75.0, 65.0, 55.0], "mana": [100, 125, 150]},
			"scale": {"damage": {"lvl": 15.0, "ad": 1.2}},
			"tip": [["Dégâts", "damage", ""], ["PV manquants", "missing", "%"]]},
	]
	# Entaille d'abord, Bond ensuite (engagement), Peau de braise en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "e", "e", "e", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("slash", 0.4)
			Effects.sweep(global_position, dir, SLASH_REACH - 0.2, SLASH_ANGLE, HELLFIRE)
			var dmg := spell_value("q", "damage")
			for u in _units_in_cone(dir, SLASH_REACH, SLASH_ANGLE):
				u.take_damage(dmg, self)
				u.apply_vulnerability(MARK, 3.0)
				SpellFx.flames(u.global_position, 0.5, HELLFIRE, 0.3)
		"w":
			anim("ward", 0.5)
			add_shield(spell_value("w", "shield"), 3.0)
			add_buff("ms", spell_value("w", "ms"), 3.0)
			SpellFx.shield_dome(self, EMBER, 3.0)
		"e":
			var from := global_position
			var dest := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			anim("dash", 0.3)
			dash_to(dest, 0.25)
			for k in 4:
				SpellFx.flames(from.lerp(dest, k / 4.0), 0.5, HELLFIRE, 0.9)
			var dmg := spell_value("e", "damage")
			for u in _units_on_path(from, dest, DASH_WIDTH):
				u.take_damage(dmg, self)
			get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
				if not dead:
					SpellFx.flames(global_position, 1.4, HELLFIRE, 0.4))
		"r":
			var center := Game.snap_to_nav(global_position + dir * minf(dist, 6.0))
			var from := global_position
			TeleportFx.blink_out(self, HELLFIRE)
			stop_moving()
			global_position = center
			TeleportFx.blink_in(self, from, HELLFIRE)
			anim("execute", 0.5)
			SpellFx.flames(center, EXECUTE_RADIUS, HELLFIRE, 0.5)
			Effects.pillar(center, HELLFIRE, 1.0, 0.35)
			var dmg := spell_value("r", "damage")
			var missing := spell_value("r", "missing")
			for u in Game.find_units(center, EXECUTE_RADIUS, ability_can_hit):
				u.take_damage(dmg + (u.max_hp - u.hp) * missing, self)
		_:
			return false
	return true


func _units_in_cone(dir: Vector3, reach: float, angle_deg: float) -> Array[Unit]:
	var out: Array[Unit] = []
	var half := deg_to_rad(angle_deg) / 2.0
	for u in Game.find_units(global_position, reach, ability_can_hit):
		var to := u.global_position - global_position
		to.y = 0.0
		if to.length() < u.radius + radius or absf(dir.signed_angle_to(to.normalized(), Vector3.UP)) <= half:
			out.append(u)
	return out


## Ennemis à moins de `width` / 2 du segment parcouru.
func _units_on_path(from: Vector3, to: Vector3, width: float) -> Array[Unit]:
	var out: Array[Unit] = []
	var mid := (from + to) * 0.5
	var reach := from.distance_to(to) * 0.5 + width
	for u in Game.find_units(mid, reach, ability_can_hit):
		var p := Geometry3D.get_closest_point_to_segment(Vector3(u.global_position.x, from.y, u.global_position.z), from, to)
		if p.distance_to(Vector3(u.global_position.x, from.y, u.global_position.z)) <= width * 0.5 + u.radius:
			out.append(u)
	return out


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("e") and d > 3.0 and d < 7.0:
		cast_id("e", aim)
	if can_cast_id("q") and d < SLASH_REACH:
		cast_id("q", enemy.global_position)
	if can_cast_id("r") and d < 6.0 and enemy.hp / enemy.max_hp < 0.45:
		cast_id("r", enemy.global_position)
	if can_cast_id("w") and hp / max_hp < 0.5:
		cast_id("w", global_position)


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("w"):
		cast_id("w", global_position)
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and flat_distance(minion) < SLASH_REACH and randf() < 0.15:
		cast_id("q", minion.global_position)


func bot_engage_range() -> float:
	return 11.0


func _build_visual() -> void:
	setup_model("series5/Tiefling", 0.92, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Melee_Attack_Slice_Diagonal",
		"death": "Death_A",
		"slash": "1H_Melee_Attack_Slice_Horizontal",
		"ward": "Block",
		"dash": "Dodge_Forward",
		"execute": "1H_Melee_Attack_Chop",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", SWORD)
