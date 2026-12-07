class_name Mech
extends Hero
## Le Mécha : armure de combat à distance, minigun au bras, qui inonde la zone de projectiles.
##  Q  Rafale : trois tirs rapides en ligne droite.
##  W  Missiles : salve qui s'abat sur la zone visée après 0,7 s ; dégâts et ralentissement.
##  E  Réacteurs : saut propulsé vers le curseur.
##  R  Barrage : 3 s de tir automatique sur l'ennemi le plus proche (niveaux 6, 11 et 16).

const TRACER := Color(1.0, 0.85, 0.35)
const ROCKET := Color(1.0, 0.4, 0.15)
const THRUST := Color(0.5, 0.8, 1.0)
const MINIGUN := "res://assets/characters/series5/weapons/CombatMech_Minigun.gltf"
const BURST_SHOTS := 3
const MISSILE_RADIUS := 3.0
const BARRAGE_TIME := 3.0
const BARRAGE_RANGE := 8.5
const BARRAGE_EVERY := 0.25

var barrage_left := 0.0
var _barrage_tick := 0.0


func _init() -> void:
	super._init()
	display_name = "Mécha"
	color = Color(0.45, 0.6, 0.8)
	ranged = true
	attack_range = 6.2
	projectile_speed = 34.0
	base_hp = 570.0
	base_ad = 56.0
	base_armor = 24.0
	base_as = 0.72
	base_mana = 300.0
	base_ms = 6.5
	primary = "agi"
	base_str = 18.0
	str_per_level = 2.0
	base_agi = 22.0
	agi_per_level = 3.2
	base_int = 15.0
	int_per_level = 1.6
	hp_per_level = 52.0
	armor_per_level = 2.4
	as_growth = 0.012
	mana_per_level = 15.0
	bot_build = ["boots", "bandeau", "masque", "errant", "croc", "jumelles", "cape", "blade"]
	abilities = [
		{"id": "q", "name": "Rafale", "desc": "Trois tirs rapides en ligne droite ; chacun s'arrête sur la première cible touchée.",
			"cd": 0.0, "range": 11.0, "aim": "line", "width": 0.8, "icon": "burst",
			"ranks": {"damage": [35, 60, 85, 110], "cooldown": [7.0, 6.5, 6.0, 5.5], "mana": [40, 45, 50, 55]},
			"scale": {"damage": {"lvl": 5.0, "ad": 0.45}},
			"tip": [["Dégâts par tir", "damage", ""]]},
		{"id": "w", "name": "Missiles", "desc": "Une salve s'abat sur la zone après 0,7 s : dégâts et ralentissement de 30 %.",
			"cd": 0.0, "range": 11.0, "aim": "area", "radius": MISSILE_RADIUS, "icon": "missiles",
			"ranks": {"damage": [80, 140, 200, 260], "cooldown": [12.0, 11.0, 10.0, 9.0], "mana": [60, 65, 70, 75]},
			"scale": {"damage": {"lvl": 11.0, "ad": 0.6}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "e", "name": "Réacteurs", "desc": "Saut propulsé vers le curseur.",
			"cd": 0.0, "range": 7.5, "aim": "dash", "mobility": true, "icon": "jets",
			"ranks": {"range": [6.0, 6.5, 7.0, 7.5], "cooldown": [16.0, 14.5, 13.0, 11.5], "mana": [50, 50, 50, 50]},
			"tip": [["Distance", "range", "m"]]},
		{"id": "r", "name": "Barrage", "desc": "Pendant 3 s, tire automatiquement sur l'ennemi le plus proche (héros en priorité) toutes les 0,25 s.", "ult": true,
			"cd": 0.0, "range": BARRAGE_RANGE, "aim": "self", "icon": "barrage",
			"ranks": {"damage": [35, 50, 65], "cooldown": [75.0, 65.0, 55.0], "mana": [100, 125, 150]},
			"scale": {"damage": {"lvl": 2.5, "ad": 0.25}},
			"tip": [["Dégâts par tir", "damage", ""]]},
	]
	# Rafale d'abord, Missiles ensuite, Réacteurs en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _projectile_color() -> Color:
	return TRACER


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("burst", 0.5)
			var dmg := spell_value("q", "damage")
			for k in BURST_SHOTS:
				if k == 0:
					_fire(dir, dmg, 11.0)
				else:
					get_tree().create_timer(0.12 * k, false).timeout.connect(func() -> void:
						if not dead:
							_fire(dir, dmg, 11.0))
		"w":
			anim("missiles", 0.5)
			var center := global_position + dir * minf(dist, 11.0)
			center.y = 0.0
			Effects.telegraph(center, MISSILE_RADIUS, ROCKET, 0.7)
			for k in 3:
				var off := Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))
				Effects.lob(global_position + Vector3(0, 2.0, 0), center + off, 0.7, ROCKET)
			get_tree().create_timer(0.7, false).timeout.connect(_missiles.bind(center, spell_value("w", "damage")))
		"e":
			var land := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			anim("jets", 0.45)
			SpellFx.thrust(global_position + Vector3(0, 0.8, 0), Vector3.DOWN, THRUST, 0.4)
			busy_time = 0.4
			stop_moving()
			var tw := create_tween()
			tw.tween_property(self, "global_position", land, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			Effects.hop(self, 2.0, 0.4)
		"r":
			anim_channel("barrage")
			barrage_left = BARRAGE_TIME
			_barrage_tick = 0.0
		_:
			return false
	return true


## Tir de minigun en ligne : s'arrête sur la première cible touchée.
func _fire(dir: Vector3, dmg: float, reach: float) -> void:
	# Le tir part de la bouche du minigun (bras droit tendu), et converge vers la ligne de visée.
	var origin := global_position + Vector3(0, 1.25, 0) + dir * 1.25 + dir.cross(Vector3.UP) * 0.42
	var aim := global_position + Vector3(0, 1.25, 0) + dir * reach
	dir = (aim - origin).normalized()
	SpellFx.muzzle(origin, dir, TRACER)
	var p := Projectile.spawn_skillshot(self, origin, dir, reach - 1.2, 40.0, 0.8, 0.0, TRACER)
	p.on_hit = func(u: Unit) -> void:
		u.take_damage(dmg, self)


func _missiles(center: Vector3, dmg: float) -> void:
	SpellFx.flames(center, MISSILE_RADIUS, ROCKET, 0.4)
	SpellFx.ground_slam(center, MISSILE_RADIUS * 0.6, Color(0.4, 0.36, 0.32))
	for u in Game.find_units(center, MISSILE_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_slow(0.3, 1.5)


## Cible du barrage : le héros ennemi le plus proche, sinon l'unité la plus proche.
func _barrage_target() -> Unit:
	var best: Unit = null
	var best_d := INF
	for u in Game.find_units(global_position, BARRAGE_RANGE, ability_can_hit):
		var d := flat_distance(u) - (100.0 if u.kind == Kind.HERO else 0.0)
		if d < best_d:
			best_d = d
			best = u
	return best


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if barrage_left <= 0.0 or dead or not simulated:
		return
	barrage_left -= delta
	_barrage_tick -= delta
	if _barrage_tick <= 0.0 and stun_time <= 0.0:
		_barrage_tick = BARRAGE_EVERY
		var t := _barrage_target()
		if t != null:
			var to := t.global_position - global_position
			to.y = 0.0
			face(t.global_position)
			_fire(to.normalized(), spell_value("r", "damage"), BARRAGE_RANGE + 1.0)
	if barrage_left <= 0.0 and model != null:
		anim_stop()


func _on_crowd_controlled() -> void:
	if barrage_left > 0.0 and stun_time > 0.0:
		barrage_left = 0.0
		if model != null:
			anim_stop()


func _on_death() -> void:
	barrage_left = 0.0
	super._on_death()


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("q") and d < 10.5:
		cast_id("q", aim)
	if can_cast_id("w") and d < 10.5:
		cast_id("w", aim)
	if can_cast_id("r") and d < BARRAGE_RANGE - 1.0:
		cast_id("r", global_position)
	if can_cast_id("e") and d < 3.0:
		cast_id("e", global_position + (global_position - enemy.global_position))


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.5)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("w") and randf() < 0.1:
		cast_id("w", minion.global_position)


func _build_visual() -> void:
	setup_model("series5/CombatMech", 0.92, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Ranged_Shoot",
		"death": "Death_A",
		"burst": "1H_Ranged_Shooting",
		"missiles": "Spellcast_Shoot",
		"jets": "Jump_Full_Short",
		"barrage": "1H_Ranged_Shooting",
		"channel": "Spellcasting",
	})
	# Les fûts du modèle sont en travers de la main : un quart de tour les aligne sur le bras tendu.
	model.attach_prop("handslot_r", MINIGUN, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
