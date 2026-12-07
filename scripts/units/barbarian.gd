class_name Barbarian
extends Hero
## Le Barbare : combattant de mêlée tout en force, qui se soigne en frappant.
##  Q  Fendoir : coup de hache en arc de cercle ; se soigne pour chaque héros touché.
##  W  Cri de guerre : frénésie (vitesse d'attaque, +15 % vitesse) et ralentit les ennemis proches.
##  E  Bond : saute vers le curseur ; à l'atterrissage, dégâts et ralentissement autour.
##  R  Tourbillon : tournoie 3 s en frappant tout autour, en se déplaçant plus vite (niveaux 6, 11 et 16).

const RAGE := Color(1.0, 0.35, 0.2)
const SPIN_TIME := 3.0
const SPIN_RADIUS := 3.5

var spin_left := 0.0
var _spin_tick := 0.0


func _init() -> void:
	super._init()
	display_name = "Barbare"
	color = Color(0.85, 0.45, 0.2)
	ranged = false
	attack_range = 1.6
	base_hp = 680.0
	base_ad = 64.0
	base_armor = 28.0
	base_as = 0.68
	base_mana = 260.0
	base_ms = 6.7
	primary = "str"
	base_str = 25.0
	str_per_level = 4.0
	base_agi = 16.0
	agi_per_level = 2.0
	base_int = 13.0
	int_per_level = 1.4
	hp_per_level = 33.0
	armor_per_level = 3.2
	as_growth = 0.0154
	mana_per_level = 13.2
	bot_build = ["boots", "brassard", "cognee", "errant", "maillet", "heart", "haubert", "blade"]
	abilities = [
		{"id": "q", "name": "Fendoir", "desc": "Coup de hache en arc devant soi ; rend une part des PV max par héros touché.",
			"cd": 0.0, "range": 4.0, "aim": "cone", "angle": 110.0, "icon": "cleave",
			"ranks": {"damage": [78, 148, 218, 288], "heal": [0.04, 0.05, 0.06, 0.07], "cooldown": [7.0, 6.5, 6.0, 5.5], "mana": [30, 35, 40, 45]},
			"scale": {"damage": {"lvl": 14.0, "ad": 1.0}},
			"tip": [["Dégâts", "damage", ""], ["Soin par héros", "heal", "%"]]},
		{"id": "w", "name": "Cri de guerre", "desc": "Frénésie 5 s (vitesse d'attaque, +15 % vitesse) ; ralentit les ennemis proches.",
			"cd": 0.0, "range": 5.0, "aim": "self", "icon": "shout",
			"ranks": {"as": [0.25, 0.35, 0.45, 0.55], "slow": [0.2, 0.25, 0.3, 0.35], "cooldown": [14.0, 14.0, 13.0, 12.0], "mana": [50, 50, 50, 50]},
			"tip": [["Vitesse d'attaque", "as", "+%"], ["Ralentissement", "slow", "%"]]},
		{"id": "e", "name": "Bond", "desc": "Saute vers le curseur : dégâts et ralentissement de 40 % à l'atterrissage.",
			"cd": 0.0, "range": 8.0, "aim": "dash", "mobility": true, "icon": "leap",
			"ranks": {"damage": [62, 117, 172, 227], "range": [6.5, 7.0, 7.5, 8.0], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [45, 45, 45, 45]},
			"scale": {"damage": {"lvl": 11.0, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Tourbillon", "desc": "Tournoie 3 s : frappe tout autour toutes les 0,5 s, en se déplaçant plus vite.", "ult": true,
			"cd": 0.0, "range": 3.5, "aim": "self", "icon": "whirl",
			"ranks": {"damage": [74, 109, 144], "ms": [0.2, 0.3, 0.4], "cooldown": [70.0, 60.0, 50.0], "mana": [80, 100, 120]},
			"scale": {"damage": {"lvl": 7.0, "ad": 0.45}},
			"tip": [["Dégâts par coup", "damage", ""], ["Vitesse", "ms", "+%"]]},
	]
	# Fendoir d'abord, puis Bond (engagement), Cri de guerre en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "e", "e", "e", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func q_damage() -> float:
	return spell_value("q", "damage")


func e_damage() -> float:
	return spell_value("e", "damage")


func r_damage() -> float:
	return spell_value("r", "damage")


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			if spin_left > 0.0:
				return false
			anim("cleave", 0.45)
			Effects.sweep(global_position, dir, 3.6, 110.0, RAGE)
			var heroes_hit := 0
			for u in _units_in_cone(dir, 4.0, 110.0):
				u.take_damage(q_damage(), self)
				if u.kind == Kind.HERO:
					heroes_hit += 1
			if heroes_hit > 0:
				var amount := max_hp * spell_value("q", "heal") * heroes_hit
				heal(amount)
				Effects.pillar(global_position, Color(0.5, 1.0, 0.55), 0.8, 0.4)
				Effects.floating_text(global_position, "+%d" % int(amount), Color(0.4, 1.0, 0.4))
		"w":
			anim("shout", 0.6)
			add_buff("as", spell_value("w", "as"), 5.0)
			add_buff("ms", 0.15, 5.0)
			attack_cooldown = 0.0
			SpellFx.shout(global_position, 5.0, RAGE)
			SpellFx.spiral(self, RAGE, 1.6)
			var slow := spell_value("w", "slow")
			for u in Game.find_units(global_position, 5.0, ability_can_hit):
				u.apply_slow(slow, 2.0)
		"e":
			var land := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			anim("leap", 0.5)
			busy_time = 0.45
			stop_moving()
			var tw := create_tween()
			tw.tween_property(self, "global_position", land, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			Effects.hop(self, 2.2, 0.45)
			var tw2 := create_tween()
			tw2.tween_interval(0.45)
			tw2.tween_callback(_land.bind(e_damage()))
		"r":
			spin_left = SPIN_TIME
			_spin_tick = 0.0
			SpellFx.whirlwind(self, RAGE, SPIN_RADIUS, SPIN_TIME)
			add_buff("ms", spell_value("r", "ms"), SPIN_TIME)
			anim_channel("spin")
		_:
			return false
	return true


func _land(dmg: float) -> void:
	SpellFx.ground_slam(global_position, 3.0, Color(0.55, 0.42, 0.3))
	for u in Game.find_units(global_position, 3.0, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_slow(0.4, 1.5)


func _units_in_cone(dir: Vector3, reach: float, angle_deg: float) -> Array[Unit]:
	var out: Array[Unit] = []
	var half := deg_to_rad(angle_deg) / 2.0
	for u in Game.find_units(global_position, reach, ability_can_hit):
		var to := u.global_position - global_position
		to.y = 0.0
		if to.length() < u.radius + radius or absf(dir.signed_angle_to(to.normalized(), Vector3.UP)) <= half:
			out.append(u)
	return out


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if spin_left <= 0.0 or dead or not simulated:
		return
	spin_left -= delta
	attack_cooldown = maxf(attack_cooldown, 0.2) # pas d'attaque normale pendant le tourbillon
	_spin_tick -= delta
	if _spin_tick <= 0.0:
		_spin_tick = 0.5
		for u in Game.find_units(global_position, SPIN_RADIUS, ability_can_hit):
			u.take_damage(r_damage(), self)
	if spin_left <= 0.0 and model != null:
		anim_stop()


func _on_crowd_controlled() -> void:
	if spin_left > 0.0 and stun_time > 0.0:
		spin_left = 0.0
		if model != null:
			anim_stop()


func _on_death() -> void:
	spin_left = 0.0
	super._on_death()


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("e") and d > 3.5 and d < 8.0:
		cast_id("e", aim)
	if can_cast_id("w") and d < 4.0:
		cast_id("w", global_position)
	if can_cast_id("q") and d < 3.8:
		cast_id("q", enemy.global_position)
	if can_cast_id("r") and d < 3.0:
		cast_id("r", global_position)


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 8.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and flat_distance(minion) < 3.5 and randf() < 0.2:
		cast_id("q", minion.global_position)


func bot_engage_range() -> float:
	return 12.0


func _build_visual() -> void:
	setup_model("Barbarian", 0.95, ["2H_Axe", "Barbarian_Hat"], {
		"idle": "2H_Melee_Idle",
		"move": "Running_A",
		"attack": "2H_Melee_Attack_Chop",
		"death": "Death_A",
		"cleave": "2H_Melee_Attack_Slice",
		"shout": "Cheer",
		"leap": "Jump_Full_Short",
		"spin": "2H_Melee_Attack_Spinning",
		"channel": "Spellcasting",
	})
