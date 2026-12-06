class_name Engineer
extends Hero
## L'Ingénieur : il contrôle le terrain avec des tourelles automatiques et des pièges.
##  Q  Tourelle : pose une tourelle automatique (25 s, 2 puis 3 au maximum selon le rang).
##  W  Piège à ressort : pose un piège invisible pour l'adversaire : dégâts et immobilisation 1,5 s
##                         au premier héros ou monstre qui marche dessus (60 s, 3 au maximum).
##  E  Grenade : explose après 0,5 s : dégâts et repousse les ennemis.
##  R  Canon d'artillerie : pose un canon lourd dont les obus touchent une zone (25 à 35 s)
##                           (niveaux 6, 11 et 16).

const SPARK := Color(1.0, 0.6, 0.2)
const MAX_TRAPS := 3

var turrets: Array[Turret] = []
var traps: Array[Trap] = []
var cannon: Turret = null


func _init() -> void:
	super._init()
	display_name = "Ingénieur"
	color = Color(0.95, 0.65, 0.2)
	ranged = true
	attack_range = 5.5
	projectile_speed = 34.0
	base_hp = 570.0
	base_ad = 52.0
	base_armor = 22.0
	base_as = 0.68
	base_mana = 340.0
	base_ms = 6.5
	primary = "int"
	base_str = 17.0
	str_per_level = 1.9
	base_agi = 16.0
	agi_per_level = 1.6
	base_int = 23.0
	int_per_level = 3.0
	hp_per_level = 51.8
	armor_per_level = 2.96
	as_growth = 0.0153
	mana_per_level = 4.0
	bot_build = ["boots", "talisman", "codex", "errant", "encensoir", "ronces", "couronne", "reliquaire"]
	abilities = [
		{"id": "q", "name": "Tourelle", "desc": "Pose une tourelle automatique qui tire sur les ennemis (25 s).",
			"cd": 0.0, "range": 6.0, "aim": "area", "radius": 0.8, "icon": "turret",
			"ranks": {"turret_ad": [24, 39, 54, 69], "turret_hp": [295, 382, 470, 557], "count": [2, 2, 3, 3], "cooldown": [9.0, 8.5, 8.0, 7.5], "mana": [55, 60, 65, 70]},
			"scale": {"turret_ad": {"lvl": 3.0}, "turret_hp": {"lvl": 17.5}},
			"tip": [["Dégâts par tir", "turret_ad", ""], ["Points de vie", "turret_hp", ""], ["Tourelles au plus", "count", ""]]},
		{"id": "w", "name": "Piège à ressort", "desc": "Piège invisible : dégâts et immobilisation au premier héros ou monstre qui marche dessus (3 au max.).",
			"cd": 0.0, "range": 8.0, "aim": "area", "radius": 1.2, "icon": "trap",
			"ranks": {"damage": [62, 117, 172, 227], "root": [1.0, 1.25, 1.5, 1.75], "cooldown": [11.0, 10.5, 10.0, 9.5], "mana": [50, 50, 50, 50]},
			"scale": {"damage": {"lvl": 11.0}},
			"tip": [["Dégâts", "damage", ""], ["Immobilisation", "root", "s"]]},
		{"id": "e", "name": "Grenade", "desc": "Explose après 0,5 s : dégâts et repousse les ennemis touchés.",
			"cd": 0.0, "range": 10.0, "aim": "area", "radius": 3.0, "icon": "grenade",
			"ranks": {"damage": [80, 145, 205, 270], "radius": [2.6, 2.8, 3.0, 3.2], "cooldown": [10.0, 9.5, 9.0, 8.5], "mana": [50, 55, 60, 65]},
			"scale": {"damage": {"lvl": 12.5, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Rayon", "radius", "m"]]},
		{"id": "r", "name": "Canon d'artillerie", "desc": "Pose un canon lourd dont les obus touchent une zone.", "ult": true,
			"cd": 0.0, "range": 6.0, "aim": "area", "radius": 1.2, "icon": "cannon",
			"ranks": {"turret_ad": [119, 154, 189], "turret_hp": [945, 1120, 1295], "lifetime": [25.0, 30.0, 35.0], "cooldown": [100.0, 90.0, 80.0], "mana": [120, 140, 160]},
			"scale": {"turret_ad": {"lvl": 7.0}, "turret_hp": {"lvl": 35.0}},
			"tip": [["Dégâts par obus", "turret_ad", ""], ["Points de vie", "turret_hp", ""], ["Durée", "lifetime", "s"]]},
	]
	# Grenade d'abord (dégâts), puis Tourelle et Piège.
	bot_skill_order = ["e", "q", "e", "w", "e", "r", "e", "q", "q", "q", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func w_damage() -> float:
	return spell_value("w", "damage")


func e_damage() -> float:
	return spell_value("e", "damage")


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("build", 0.5)
			var pos := Game.snap_to_nav(global_position + dir * clampf(dist, 1.5, 6.0))
			_prune()
			while turrets.size() >= int(spell_value("q", "count")):
				turrets.pop_front().expire()
			turrets.append(_place_turret(pos, false))
		"w":
			anim("build", 0.4)
			var pos := Game.snap_to_nav(global_position + dir * minf(dist, 8.0))
			_prune()
			if traps.size() >= MAX_TRAPS:
				traps.pop_front().queue_free()
			traps.append(Trap.spawn(self, pos, w_damage(), spell_value("w", "root")))
		"e":
			anim("throw", 0.4)
			var center := global_position + dir * minf(dist, 10.0)
			center.y = 0.0
			var rad := spell_value("e", "radius")
			Effects.telegraph(center, rad, SPARK, 0.5)
			_lob(global_position + Vector3(0, 1.5, 0), center, 0.5)
			get_tree().create_timer(0.5, false).timeout.connect(_explode.bind(center, e_damage(), rad))
		"r":
			anim("build", 0.6)
			if is_instance_valid(cannon) and not cannon.dead:
				cannon.expire()
			cannon = _place_turret(Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, 6.0)), true)
		_:
			return false
	return true


## Oublie les tourelles détruites et les pièges déclenchés ou expirés.
func _prune() -> void:
	for i in range(turrets.size() - 1, -1, -1):
		if not is_instance_valid(turrets[i]) or turrets[i].dead:
			turrets.remove_at(i)
	for i in range(traps.size() - 1, -1, -1):
		if not is_instance_valid(traps[i]) or traps[i].is_queued_for_deletion():
			traps.remove_at(i)


func _place_turret(pos: Vector3, heavy: bool) -> Turret:
	var id := "r" if heavy else "q"
	var t := Turret.new()
	t.setup(self, heavy, spell_value(id, "turret_hp"), spell_value(id, "turret_ad"), spell_value("r", "lifetime") if heavy else 25.0)
	t.position = pos
	Game.entity_root.add_child(t)
	Effects.ring(pos, 2.0 if heavy else 1.4, SPARK, 0.4)
	return t


## Grenade lancée en cloche (visuel seulement).
func _lob(from: Vector3, to: Vector3, duration: float) -> void:
	var g := MeshInstance3D.new()
	g.mesh = Unit.sphere_mesh(0.22)
	g.material_override = Unit.make_mat(Color(0.25, 0.27, 0.22))
	g.position = from
	Game.fx_root.add_child(g)
	var tw := g.create_tween()
	tw.tween_method(func(t: float) -> void:
		g.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 3.0, 0), 0.0, 1.0, duration)
	tw.tween_callback(g.queue_free)


func _explode(center: Vector3, dmg: float, rad: float) -> void:
	Effects.explosion(center, rad, SPARK)
	for u in Game.find_units(center, rad, ability_can_hit):
		u.take_damage(dmg, self)
		var away := u.global_position - center
		away.y = 0.0
		if away.length() < 0.1:
			away = u.global_position - global_position
		u.knockback(away, 3.0, 0.2)


func _alive_turrets_near(p: Vector3, r: float) -> int:
	var n := 0
	for t in turrets:
		if is_instance_valid(t) and not t.dead and t.flat_dist_to(p) <= r:
			n += 1
	return n


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	var toward := (enemy.global_position - global_position).normalized()
	if can_cast_id("q") and d < 10.0 and _alive_turrets_near(global_position, 7.0) < 2:
		cast_id("q", global_position + toward * 2.5)
	if can_cast_id("r") and d < 12.0:
		cast_id("r", global_position + toward * 2.0)
	if can_cast_id("w") and d < 8.0:
		cast_id("w", aim)
	if can_cast_id("e") and d < 5.0:
		cast_id("e", enemy.global_position)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("e") and flat_distance(threat) < 6.0:
		cast_id("e", threat.global_position)
	if can_cast_id("w"):
		cast_id("w", global_position + (global_position - home).normalized() * 1.5)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.6 and can_cast_id("q") and _alive_turrets_near(minion.global_position, 9.0) == 0:
		var dir := (minion.global_position - global_position).normalized()
		cast_id("q", global_position + dir * 2.0)


func _projectile_color() -> Color:
	return SPARK


func _build_visual() -> void:
	setup_model("Barbarian", 0.88, ["Barbarian_Cape"], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Ranged_Shoot",
		"death": "Death_B",
		"build": "Interact",
		"throw": "Throw",
		"channel": "Spellcasting",
	})
	model.get_slot("handslot_r").add_child(Engineer.make_wrench())


## Clé à molette construite en code, tenue dans la main droite.
static func make_wrench() -> Node3D:
	var w := Node3D.new()
	w.name = "Wrench"
	var metal := Unit.make_mat(Color(0.6, 0.6, 0.65))
	var handle := MeshInstance3D.new()
	handle.mesh = Unit.box_mesh(Vector3(0.08, 0.6, 0.08))
	handle.material_override = Unit.make_mat(Color(0.5, 0.3, 0.15))
	handle.position.y = 0.15
	w.add_child(handle)
	for side in [-1.0, 1.0]:
		var jaw := MeshInstance3D.new()
		jaw.mesh = Unit.box_mesh(Vector3(0.08, 0.18, 0.06))
		jaw.material_override = metal
		jaw.position = Vector3(0, 0.52, side * 0.07)
		w.add_child(jaw)
	var head := MeshInstance3D.new()
	head.mesh = Unit.box_mesh(Vector3(0.1, 0.08, 0.24))
	head.material_override = metal
	head.position.y = 0.44
	w.add_child(head)
	return w
