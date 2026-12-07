class_name Soldier
extends Hero
## Le Soldat : épée et bouclier, il encaisse, engage et protège ses alliés.
##  Q  Coup de bouclier : frappe les ennemis juste devant lui et les étourdit.
##  W  Rempart : bouclier qui absorbe les dégâts et bonus d'armure pendant 4 s.
##  E  Charge : fonce vers le curseur ; dégâts et ralentissement sur le trajet et à l'arrivée.
##  R  Étendard de guerre : plante une bannière (5 à 7 s) : les alliés gagnent armure et dégâts,
##                           les ennemis sont blessés et ralentis (niveaux 6, 11 et 16).

const STEEL := Color(0.8, 0.85, 1.0)
const GOLD := Color(1.0, 0.82, 0.35)


func _init() -> void:
	super._init()
	display_name = "Soldat"
	color = Color(0.7, 0.75, 0.85)
	ranged = false
	attack_range = 1.5
	base_hp = 700.0
	base_ad = 58.0
	base_armor = 32.0
	base_as = 0.7
	base_mana = 280.0
	base_ms = 6.5
	primary = "str"
	base_str = 24.0
	str_per_level = 3.3
	base_agi = 14.0
	agi_per_level = 1.8
	base_int = 15.0
	int_per_level = 1.6
	hp_per_level = 50.6
	armor_per_level = 3.78
	as_growth = 0.0131
	mana_per_level = 12.8
	bot_build = ["boots", "brassard", "haubert", "errant", "reliquaire", "maillet", "heart", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Coup de bouclier", "desc": "Frappe les ennemis juste devant soi et les étourdit.",
			"cd": 0.0, "range": 3.2, "aim": "cone", "angle": 80.0, "icon": "bash",
			"ranks": {"damage": [65, 130, 190, 255], "stun": [0.75, 0.9, 1.05, 1.2], "cooldown": [10.0, 9.5, 9.0, 8.5], "mana": [40, 40, 45, 45]},
			"scale": {"damage": {"lvl": 12.5, "ad": 0.6}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"]]},
		{"id": "w", "name": "Rempart", "desc": "Bouclier qui absorbe les dégâts et bonus d'armure pendant 4 s.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "bulwark",
			"ranks": {"shield": [110, 185, 260, 335], "armor": [15, 20, 25, 30], "cooldown": [15.0, 14.0, 13.0, 12.0], "mana": [50, 50, 55, 55]},
			"scale": {"shield": {"lvl": 15.0, "hp": 0.06}},
			"tip": [["Bouclier", "shield", ""], ["Armure", "armor", "+"]]},
		{"id": "e", "name": "Charge", "desc": "Fonce vers le curseur : dégâts et ralentissement sur le trajet et à l'arrivée.",
			"cd": 0.0, "range": 7.0, "aim": "dash", "mobility": true, "icon": "charge",
			"ranks": {"damage": [60, 110, 160, 210], "slow": [0.3, 0.35, 0.4, 0.45], "range": [6.0, 6.5, 7.0, 7.5], "cooldown": [12.0, 11.0, 10.0, 9.0], "mana": [45, 45, 45, 45]},
			"scale": {"damage": {"lvl": 10.0, "ad": 0.6}},
			"tip": [["Dégâts", "damage", ""], ["Ralentissement", "slow", "%"], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Étendard de guerre", "desc": "Bannière : alliés plus solides et plus forts ; ennemis blessés et ralentis.", "ult": true,
			"cd": 0.0, "range": 8.0, "aim": "area", "radius": 7.0, "icon": "banner",
			"ranks": {"ad": [22, 27, 32], "armor": [20, 25, 30], "damage": [36, 51, 66], "duration": [5.0, 6.0, 7.0], "cooldown": [80.0, 70.0, 60.0], "mana": [100, 125, 150]},
			"scale": {"ad": {"lvl": 1.0}, "damage": {"lvl": 3.0}},
			"tip": [["Dégâts des alliés", "ad", "+"], ["Armure des alliés", "armor", "+"], ["Dégâts par impulsion", "damage", ""], ["Durée", "duration", "s"]]},
	]
	# Coup de bouclier d'abord (contrôle), puis Rempart, Charge en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func q_damage() -> float:
	return spell_value("q", "damage")


func w_shield() -> float:
	return spell_value("w", "shield")


func e_damage() -> float:
	return spell_value("e", "damage")


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("bash", 0.4)
			Effects.sweep(global_position, dir, 2.6, 80.0, STEEL)
			var half := deg_to_rad(40.0)
			for u in Game.find_units(global_position, 3.2, ability_can_hit):
				var to := u.global_position - global_position
				to.y = 0.0
				if to.length() < u.radius + radius or absf(dir.signed_angle_to(to.normalized(), Vector3.UP)) <= half:
					u.take_damage(q_damage(), self)
					u.apply_stun(spell_value("q", "stun"))
		"w":
			anim("block", 0.6)
			add_shield(w_shield(), 4.0)
			add_buff("armor", spell_value("w", "armor"), 4.0)
			SpellFx.shield_dome(self, STEEL, 4.0)
		"e":
			var length := clampf(dist, 2.0, spell_value("e", "range"))
			var start := global_position
			var end := Game.snap_to_nav(start + dir * length)
			var hits: Array[Unit] = []
			for u in Game.find_units(start + dir * length * 0.5, length * 0.5 + 1.5, ability_can_hit):
				var rel := u.global_position - start
				rel.y = 0.0
				var along := clampf(rel.dot(dir), 0.0, length)
				if (rel - dir * along).length() <= 1.5 + u.radius:
					hits.append(u)
			anim("charge", 0.35)
			dash_to(end, 0.3)
			var dmg := e_damage()
			var slow := spell_value("e", "slow")
			get_tree().create_timer(0.3, false).timeout.connect(func() -> void:
				for u in Game.find_units(global_position, 2.2, ability_can_hit):
					if not hits.has(u):
						hits.append(u)
				for u in hits:
					if is_instance_valid(u) and not u.dead:
						u.take_damage(dmg, self)
						u.apply_slow(slow, 1.5)
				SpellFx.ground_slam(global_position, 2.2, Color(0.5, 0.45, 0.4)))
		"r":
			anim("banner", 0.6)
			var center := global_position + dir * minf(dist, 8.0)
			var ally_ad := spell_value("r", "ad")
			var ally_armor := spell_value("r", "armor")
			var dmg := spell_value("r", "damage")
			var zone := GroundZone.spawn(center, team, 7.0, spell_value("r", "duration"), GOLD, func(z: GroundZone) -> void:
				for u in z.units_inside(func(v: Unit) -> bool: return v.kind == Kind.HERO and v.team == team):
					(u as Hero).add_buff("armor", ally_armor, 0.6)
					(u as Hero).add_buff("ad", ally_ad, 0.6)
				for u in z.units_inside(ability_can_hit):
					u.take_damage(dmg, self)
					u.apply_slow(0.25, 0.6))
			zone.add_prop("res://assets/buildings/flag_%s.gltf" % ("blue" if team == Game.BLUE else "red"), 2.5)
			Effects.pillar(center, GOLD, 1.3, 1.0)
			SpellFx.stars(center + Vector3(0, 1.5, 0), 3.0, GOLD, 1.2)
		_:
			return false
	return true


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("e") and d > 3.0 and d < 7.0:
		cast_id("e", aim)
	if can_cast_id("q") and d < 3.0:
		cast_id("q", enemy.global_position)
	if can_cast_id("w") and (hp / max_hp < 0.6 or d < 3.0):
		cast_id("w", global_position)
	if can_cast_id("r") and d < 6.0:
		cast_id("r", enemy.global_position)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("w"):
		cast_id("w", global_position)
	if can_cast_id("q") and flat_distance(threat) < 3.0:
		cast_id("q", threat.global_position)
	elif can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.0)


func bot_engage_range() -> float:
	return 12.0


func _build_visual() -> void:
	setup_model("Knight", 0.84, ["1H_Sword", "Round_Shield", "Knight_Helmet", "Knight_Cape"], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Melee_Attack_Slice_Diagonal",
		"death": "Death_A",
		"bash": "Block_Attack",
		"block": "Block",
		"charge": "1H_Melee_Attack_Stab",
		"banner": "Cheer",
		"channel": "Spellcasting",
	})
