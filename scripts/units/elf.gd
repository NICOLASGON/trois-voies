class_name Elf
extends Hero
## Le Lutin : petit artisan farceur de l'atelier, qui englue et bouscule ses ennemis à distance.
##  Q  Sucre d'orge : lancé comme un boomerang ; blesse à l'aller et au retour.
##  W  Pot de colle : éclate sur la zone visée ; immobilise, puis la colle ralentit pendant 3 s.
##  E  Bond du lutin : saut vers le curseur, puis un regain de vitesse.
##  R  Petit train : un train jouet fonce en ligne droite ; renverse et étourdit tout sur son passage (niveaux 6, 11 et 16).

const CANDY := Color(0.95, 0.25, 0.3)
const GLUE := Color(0.85, 0.9, 0.95)
const TOY := Color(1.0, 0.8, 0.3)
const HAMMER := "res://assets/characters/series5/weapons/Hammer.gltf"
const CANDYCANE := "res://assets/characters/series5/weapons/Candycane.gltf"
const GLUE_POT := "res://assets/characters/series5/weapons/Glue_A.gltf"
const TRAIN := "res://assets/characters/series5/weapons/Toy_Train_Paint.gltf"
const CANE_RANGE := 9.0
const GLUE_RADIUS := 2.6
const GLUE_TIME := 3.0
const TRAIN_RANGE := 14.0
const TRAIN_WIDTH := 2.0


func _init() -> void:
	super._init()
	display_name = "Lutin"
	color = Color(0.3, 0.7, 0.35)
	ranged = true
	attack_range = 5.8
	projectile_speed = 24.0
	base_hp = 540.0
	base_ad = 52.0
	base_armor = 20.0
	base_as = 0.7
	base_mana = 320.0
	base_ms = 6.7
	primary = "int"
	base_str = 16.0
	str_per_level = 1.8
	base_agi = 18.0
	agi_per_level = 2.0
	base_int = 22.0
	int_per_level = 2.6
	hp_per_level = 50.0
	armor_per_level = 2.4
	as_growth = 0.013
	mana_per_level = 13.0
	bot_build = ["boots", "talisman", "masque", "errant", "codex", "jumelles", "couronne", "cape"]
	abilities = [
		{"id": "q", "name": "Sucre d'orge", "desc": "Lance un sucre d'orge qui revient comme un boomerang : il blesse les ennemis traversés à l'aller et au retour.",
			"cd": 0.0, "range": CANE_RANGE, "aim": "line", "width": 1.0, "icon": "candycane",
			"ranks": {"damage": [55, 90, 125, 160], "cooldown": [8.0, 7.5, 7.0, 6.5], "mana": [45, 50, 55, 60]},
			"scale": {"damage": {"lvl": 7.0, "ad": 0.5}},
			"tip": [["Dégâts (par passage)", "damage", ""]]},
		{"id": "w", "name": "Pot de colle", "desc": "Le pot éclate après 0,5 s : les ennemis touchés sont immobilisés, puis la colle ralentit de 45 % pendant 3 s.",
			"cd": 0.0, "range": 10.0, "aim": "area", "radius": GLUE_RADIUS, "icon": "glue",
			"ranks": {"damage": [60, 100, 140, 180], "root": [1.0, 1.2, 1.4, 1.6], "cooldown": [15.0, 14.0, 13.0, 12.0], "mana": [70, 75, 80, 85]},
			"scale": {"damage": {"lvl": 8.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Immobilisation", "root", "s"]]},
		{"id": "e", "name": "Bond du lutin", "desc": "Saute vers le curseur, puis gagne 30 % de vitesse pendant 2 s.",
			"cd": 0.0, "range": 7.0, "aim": "dash", "mobility": true, "icon": "elfhop",
			"ranks": {"range": [5.5, 6.0, 6.5, 7.0], "cooldown": [15.0, 13.5, 12.0, 10.5], "mana": [50, 50, 50, 50]},
			"tip": [["Distance", "range", "m"]]},
		{"id": "r", "name": "Petit train", "desc": "Un train jouet fonce en ligne droite : dégâts, recul et étourdissement de tous les ennemis sur son passage.", "ult": true,
			"cd": 0.0, "range": TRAIN_RANGE, "aim": "line", "width": TRAIN_WIDTH, "icon": "toytrain",
			"ranks": {"damage": [180, 280, 380], "stun": [0.8, 1.0, 1.2], "cooldown": [85.0, 75.0, 65.0], "mana": [110, 135, 160]},
			"scale": {"damage": {"lvl": 12.0, "ad": 0.6}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"]]},
	]
	# Sucre d'orge d'abord, Pot de colle ensuite, Bond en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _projectile_color() -> Color:
	return CANDY


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("throw", 0.4)
			var dmg := spell_value("q", "damage")
			var p := _cane(global_position + Vector3(0, 1.0, 0) + dir * 0.6, dir, CANE_RANGE, dmg)
			p.on_end = func(at: Vector3) -> void:
				if dead:
					return
				var back := global_position + Vector3(0, 1.0, 0) - at
				_cane(at, back, back.length(), dmg)
		"w":
			anim("throw", 0.4)
			var center := global_position + dir * minf(dist, 10.0)
			center.y = 0.0
			Effects.telegraph(center, GLUE_RADIUS, GLUE, 0.5)
			Effects.lob(global_position + Vector3(0, 1.2, 0), center, 0.5, GLUE)
			get_tree().create_timer(0.5, false).timeout.connect(_glue.bind(center, spell_value("w", "damage"), spell_value("w", "root")))
		"e":
			var dest := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			anim("hop", 0.4)
			busy_time = 0.35
			stop_moving()
			var tw := create_tween()
			tw.tween_property(self, "global_position", dest, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			Effects.hop(self, 1.6, 0.35)
			SpellFx.stars(global_position + Vector3(0, 0.8, 0), 0.8, TOY, 0.4)
			add_buff("ms", 0.3, 2.35)
		"r":
			anim("train", 0.5)
			var p := Projectile.spawn_skillshot(self, global_position + dir * 0.8, dir, TRAIN_RANGE, 13.0, TRAIN_WIDTH, spell_value("r", "damage"), TOY)
			p.look = TRAIN
			p.scale_factor = 2.2
			SpellFx.stars(global_position + Vector3(0, 1.0, 0) + dir, 1.2, TOY, 0.5)
			SpellFx.steam(global_position + dir * 0.8, 0.8, Color(0.95, 0.95, 1.0), 0.3, false)
			p.pierce = true
			var stun := spell_value("r", "stun")
			var heading := dir
			p.on_hit = func(u: Unit) -> void:
				# Le train écarte ses victimes sur le côté le plus proche de la voie.
				var side := heading.cross(Vector3.UP)
				if side.dot(u.global_position - p.global_position) < 0.0:
					side = -side
				u.knockback(side + heading * 0.5, 2.0, 0.2)
				u.apply_stun(stun)
				SpellFx.stars(u.global_position + Vector3(0, u.height * 0.6, 0), 0.8, CANDY, 0.3)
		_:
			return false
	return true


## Sucre d'orge (aller ou retour) : traverse les ennemis, chaque passage blesse une fois.
func _cane(from: Vector3, dir: Vector3, reach: float, dmg: float) -> Projectile:
	var p := Projectile.spawn_skillshot(self, from, dir, reach, 20.0, 1.0, dmg, CANDY)
	p.look = CANDYCANE
	p.scale_factor = 1.8
	p.pierce = true
	return p


func _glue(center: Vector3, dmg: float, root: float) -> void:
	SpellFx.splash(center, GLUE_RADIUS, GLUE)
	for u in Game.find_units(center, GLUE_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_root(root)
	var zone := GroundZone.spawn(center, team, GLUE_RADIUS, GLUE_TIME, GLUE, func(z: GroundZone) -> void:
		for u in z.units_inside(ability_can_hit):
			u.apply_slow(0.45, 0.6))
	zone.add_prop(GLUE_POT, 2.0)


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("w") and d < 9.5:
		cast_id("w", aim)
	if can_cast_id("q") and d < CANE_RANGE - 0.5:
		cast_id("q", aim)
	if can_cast_id("r") and d < 11.0 and (enemy.is_rooted() or enemy.is_stunned() or enemy.hp / enemy.max_hp < 0.5):
		cast_id("r", aim)
	if can_cast_id("e") and d < 3.0:
		cast_id("e", global_position + (global_position - enemy.global_position))


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("w") and flat_distance(threat) < 8.0:
		cast_id("w", threat.global_position)
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and randf() < 0.12:
		cast_id("q", minion.global_position)


func _build_visual() -> void:
	setup_model("series5/Helper_A", 0.9, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "Throw",
		"death": "Death_A",
		"throw": "Throw",
		"hop": "Jump_Full_Short",
		"train": "Spellcast_Shoot",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", HAMMER)
