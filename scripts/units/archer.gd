class_name Archer
extends Hero
## L'Archère : tireuse à distance, harcèlement et contrôle de zone.
##  Q  Flèche perçante : tir en ligne qui transperce tous les ennemis.
##  W  Volée : éventail de 7 flèches qui ralentissent.
##  E  Roulade : bond court ; la prochaine attaque inflige un bonus (+30 à +75 % selon le rang).
##  R  Pluie de flèches : zone ciblée frappée 4 fois, ralentit (niveaux 6, 11 et 16).

const ARROW_COLOR := Color(1.0, 0.92, 0.6)

var empowered_until := -1.0


func _init() -> void:
	super._init()
	display_name = "Archère"
	color = Color(0.35, 0.75, 0.45)
	ranged = true
	attack_range = 6.0
	projectile_speed = 38.0
	base_hp = 580.0
	base_ad = 58.0
	base_armor = 22.0
	base_as = 0.72
	base_mana = 310.0
	base_ms = 6.6
	primary = "agi"
	base_str = 17.0
	str_per_level = 1.9
	base_agi = 24.0
	agi_per_level = 3.4
	base_int = 15.0
	int_per_level = 1.6
	hp_per_level = 53.8
	armor_per_level = 2.14
	as_growth = 0.0109
	mana_per_level = 15.8
	bot_build = ["boots", "bandeau", "masque", "errant", "croc", "jumelles", "cape", "blade"]
	abilities = [
		{"id": "q", "name": "Flèche perçante", "desc": "Tire une flèche en ligne qui transperce tous les ennemis.",
			"cd": 0.0, "range": 16.0, "aim": "line", "width": 1.8, "icon": "arrow",
			"ranks": {"damage": [85, 150, 210, 275], "cooldown": [7.0, 6.5, 6.0, 5.5], "mana": [40, 45, 50, 55]},
			"scale": {"damage": {"lvl": 12.5, "ad": 0.9}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Volée", "desc": "Décoche 7 flèches en éventail qui blessent et ralentissent.",
			"cd": 0.0, "range": 10.0, "aim": "cone", "angle": 60.0, "icon": "volley",
			"ranks": {"damage": [44, 79, 114, 149], "slow": [0.2, 0.25, 0.3, 0.35], "cooldown": [10.0, 9.5, 9.0, 8.5], "mana": [50, 55, 60, 65]},
			"scale": {"damage": {"lvl": 7.0, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Ralentissement", "slow", "%"]]},
		{"id": "e", "name": "Roulade", "desc": "Bond vers le curseur ; la prochaine attaque frappe plus fort.",
			"cd": 0.0, "range": 5.0, "aim": "dash", "mobility": true, "icon": "roll",
			"ranks": {"bonus": [0.3, 0.45, 0.6, 0.75], "range": [4.0, 4.5, 5.0, 5.5], "cooldown": [12.0, 11.0, 10.0, 9.0], "mana": [30, 30, 30, 30]},
			"tip": [["Attaque suivante", "bonus", "+%"], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Pluie de flèches", "desc": "Zone frappée 4 fois en 2 s, qui ralentit.", "ult": true,
			"cd": 0.0, "range": 18.0, "aim": "area", "radius": 5.5, "icon": "rain",
			"ranks": {"damage": [120, 170, 220], "slow": [0.3, 0.4, 0.5], "radius": [5.0, 5.5, 6.0], "cooldown": [80.0, 70.0, 60.0], "mana": [100, 125, 150]},
			"scale": {"damage": {"lvl": 10.0, "ad": 0.45}},
			"tip": [["Dégâts par vague", "damage", ""], ["Ralentissement", "slow", "%"], ["Rayon", "radius", "m"]]},
	]
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func q_damage() -> float:
	return spell_value("q", "damage")


func w_damage() -> float:
	return spell_value("w", "damage")


func r_damage() -> float:
	return spell_value("r", "damage")


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	var origin := global_position + Vector3(0, 1.3, 0)
	match id:
		"q":
			anim("cast", 0.45)
			var p := Projectile.spawn_skillshot(self, origin + dir * 0.8, dir, 16.0, 40.0, 0.9, q_damage(), ARROW_COLOR)
			p.pierce = true
			p.look = "arrow"
			p.scale_factor = 1.8
		"w":
			anim("volley", 0.5)
			var hit := {} # partagé entre les 7 flèches : un ennemi n'est touché qu'une fois
			for k in 7:
				var angle := deg_to_rad(-30.0 + 10.0 * k)
				var d := dir.rotated(Vector3.UP, angle)
				var p := Projectile.spawn_skillshot(self, origin + d * 0.6, d, 10.0, 34.0, 0.6, w_damage(), ARROW_COLOR)
				p.look = "arrow"
				p.hit_registry = hit
				p.slow = spell_value("w", "slow")
				p.slow_duration = 1.5
		"e":
			var reach := spell_value("e", "range")
			var d := minf(dist, reach) if dist > 1.0 else reach
			dash_to(global_position + dir * d, 0.2)
			anim("dodge", 0.4)
			empowered_until = Game.time + 3.0
			attack_cooldown = 0.0
			SpellFx.leaves(self, Color(0.4, 0.7, 0.3), 0.5)
		"r":
			var center := global_position + dir * minf(dist, 18.0)
			center.y = 0.0
			var rad := spell_value("r", "radius")
			Effects.telegraph(center, rad, ARROW_COLOR, 2.0)
			anim("rain", 0.7)
			for wave in 4:
				get_tree().create_timer(0.5 * wave + 0.2, false).timeout.connect(_rain_wave.bind(center, r_damage(), rad, spell_value("r", "slow")))
		_:
			return false
	return true


func _projectile_look() -> String:
	return "arrow"


func _rain_wave(center: Vector3, dmg: float, rad: float, slow: float) -> void:
	for k in 10:
		var off := Vector3(randf_range(-rad, rad), 0, randf_range(-rad, rad)).limit_length(rad - 0.5)
		SpellFx.arrow_fall(center + off, ARROW_COLOR)
	for u in Game.find_units(center, rad, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_slow(slow, 0.8)


func get_attack_damage() -> float:
	if Game.time < empowered_until:
		return super.get_attack_damage() * (1.0 + spell_value("e", "bonus"))
	return super.get_attack_damage()


func _attack(t: Unit) -> void:
	super._attack(t)
	empowered_until = -1.0


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if d < 14.0 and can_cast_id("q"):
		cast_id("q", aim)
	if d < 9.0 and can_cast_id("w"):
		cast_id("w", enemy.global_position)
	if can_cast_id("r") and d < 16.0 and (enemy.hp / enemy.max_hp < 0.5 or enemy.hp < attack_damage * 6.0):
		cast_id("r", aim)
	# Roulade pour garder la distance si l'ennemi colle, ou pour achever une cible en fuite.
	if can_cast_id("e"):
		if d < 3.0:
			cast_id("e", global_position + (global_position - enemy.global_position))
		elif enemy.hp / enemy.max_hp < 0.15 and d > attack_range + 1.0 and d < 10.0:
			cast_id("e", enemy.global_position)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 5.0)
	if can_cast_id("w") and flat_distance(threat) < 8.0:
		cast_id("w", threat.global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.75 and can_cast_id("q") and randf() < 0.15:
		cast_id("q", minion.global_position)


func _projectile_color() -> Color:
	return ARROW_COLOR


func _build_visual() -> void:
	# Modèle KayKit : capuche pour l'équipe bleue, tête nue (teintée de rouge) pour l'équipe rouge.
	setup_model("Rogue_Hooded" if team == Game.BLUE else "Rogue", 0.9, ["Rogue_Cape"], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Ranged_Shoot",
		"death": "Death_A",
		"cast": "1H_Ranged_Shoot",
		"volley": "1H_Ranged_Shooting",
		"dodge": "Dodge_Forward",
		"rain": "Spellcast_Raise",
		"channel": "Spellcasting",
	})
	model.get_slot("handslot_r").add_child(Archer.make_bow())


## Arc construit en code (le pack n'en fournit pas), à fixer sur l'os "handslot_r".
## Dans le repère du point d'accroche, la visée est selon +X : les branches de l'arc
## sont verticales (Y) et le ventre de l'arc est tourné vers +X.
static func make_bow() -> Node3D:
	var bow := Node3D.new()
	bow.name = "Bow"
	bow.basis = Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
	var wood := Unit.make_mat(Color(0.42, 0.26, 0.13))
	var segments := 13
	var half := 0.6
	var depth := 0.2
	var prev := Vector3.ZERO
	for i in segments + 1:
		var t := float(i) / segments * 2.0 - 1.0
		var p := Vector3(0, t * half, depth * (1.0 - t * t))
		if i > 0:
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var len := prev.distance_to(p)
			bm.size = Vector3(0.07, len + 0.01, 0.08)
			seg.mesh = bm
			seg.material_override = wood
			seg.position = (prev + p) / 2.0
			seg.rotation.x = -atan2(p.z - prev.z, p.y - prev.y)
			bow.add_child(seg)
		prev = p
	var string := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.006
	cm.bottom_radius = 0.006
	cm.height = half * 2.0
	string.mesh = cm
	string.material_override = Unit.make_mat(Color(0.9, 0.9, 0.85))
	bow.add_child(string)
	return bow
