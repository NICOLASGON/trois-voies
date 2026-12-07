class_name Vampire
extends Hero
## Le Vampire : combattant de mêlée qui se maintient en vie en drainant celle de ses ennemis.
##  Q  Morsure : coup en cône court ; rend une part des dégâts infligés (davantage sur les héros).
##  W  Soif de sang : 6 s de vol de vie sur les attaques et de vitesse d'attaque.
##  E  Nuée : se disperse en chauves-souris jusqu'au curseur ; dégâts et ralentissement à l'arrivée.
##  R  Festin nocturne : 4 s à drainer tous les ennemis proches, soigné d'une part des dégâts (niveaux 6, 11 et 16).

const BLOOD := Color(0.85, 0.08, 0.18)
const NIGHT := Color(0.45, 0.15, 0.55)
const SWORD := "res://assets/characters/series5/weapons/Vampire_Sword.gltf"
const BITE_REACH := 3.0
const BITE_ANGLE := 80.0
const BITE_CREEP_RATIO := 0.4 ## part du soin de Morsure conservée sur les unités non-héros
const SWARM_RADIUS := 2.5
const FEAST_TIME := 4.0
const FEAST_RADIUS := 4.5
const FEAST_CREEP_RATIO := 0.3 ## part du soin du Festin conservée sur les unités non-héros

var feast_left := 0.0
var _feast_tick := 0.0


func _init() -> void:
	super._init()
	display_name = "Vampire"
	color = Color(0.75, 0.12, 0.22)
	ranged = false
	attack_range = 1.6
	base_hp = 600.0
	base_ad = 66.0
	base_armor = 24.0
	base_as = 0.7
	base_mana = 280.0
	base_ms = 6.7
	primary = "agi"
	base_str = 20.0
	str_per_level = 2.4
	base_agi = 22.0
	agi_per_level = 3.0
	base_int = 14.0
	int_per_level = 1.5
	hp_per_level = 46.0
	armor_per_level = 2.6
	as_growth = 0.0135
	mana_per_level = 13.5
	bot_build = ["boots", "bandeau", "croc", "errant", "masque", "maillet", "heart", "blade"]
	abilities = [
		{"id": "q", "name": "Morsure", "desc": "Coup en cône devant soi ; rend une part des dégâts infligés aux héros (40 % de ce soin sur les autres unités).",
			"cd": 0.0, "range": BITE_REACH, "aim": "cone", "angle": BITE_ANGLE, "icon": "bite",
			"ranks": {"damage": [85, 155, 225, 295], "drain": [0.5, 0.6, 0.7, 0.8], "cooldown": [8.0, 7.5, 7.0, 6.5], "mana": [35, 40, 45, 50]},
			"scale": {"damage": {"lvl": 14.0, "ad": 1.1}},
			"tip": [["Dégâts", "damage", ""], ["Vol de vie", "drain", "%"]]},
		{"id": "w", "name": "Soif de sang", "desc": "Pendant 6 s, les attaques volent de la vie et gagnent en vitesse.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "bloodlust",
			"ranks": {"lifesteal": [0.2, 0.28, 0.36, 0.44], "as": [0.15, 0.2, 0.25, 0.3], "cooldown": [16.0, 15.0, 14.0, 13.0], "mana": [50, 55, 60, 65]},
			"tip": [["Vol de vie", "lifesteal", "%"], ["Vitesse d'attaque", "as", "+%"]]},
		{"id": "e", "name": "Nuée", "desc": "Se disperse en chauves-souris jusqu'au curseur : dégâts et ralentissement de 35 % autour du point d'arrivée.",
			"cd": 0.0, "range": 8.0, "aim": "dash", "mobility": true, "icon": "bats",
			"ranks": {"damage": [70, 125, 180, 235], "range": [6.0, 6.5, 7.0, 8.0], "cooldown": [15.0, 14.0, 13.0, 12.0], "mana": [55, 55, 55, 55]},
			"scale": {"damage": {"lvl": 11.0, "ad": 0.5}},
			"tip": [["Dégâts", "damage", ""], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Festin nocturne", "desc": "Pendant 4 s, draine les ennemis proches toutes les 0,5 s et se soigne d'une part des dégâts (30 % de ce soin sur les unités non-héros).", "ult": true,
			"cd": 0.0, "range": FEAST_RADIUS, "aim": "self", "icon": "feast",
			"ranks": {"damage": [55, 85, 115], "drain": [0.6, 0.75, 0.9], "cooldown": [80.0, 70.0, 60.0], "mana": [100, 125, 150]},
			"scale": {"damage": {"lvl": 5.0, "ad": 0.35}},
			"tip": [["Dégâts par impulsion", "damage", ""], ["Vol de vie", "drain", "%"]]},
	]
	# Morsure d'abord (maintien en ligne), puis Soif de sang, Nuée en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("bite", 0.4)
			Effects.sweep(global_position, dir, BITE_REACH - 0.4, BITE_ANGLE, BLOOD)
			var dmg := spell_value("q", "damage")
			var drain := spell_value("q", "drain")
			var healed := 0.0
			for u in _units_in_cone(dir, BITE_REACH, BITE_ANGLE):
				var dealt := u.take_damage(dmg, self)
				healed += dealt * drain * (1.0 if u.kind == Kind.HERO else BITE_CREEP_RATIO)
				Effects.blood_splash(u.global_position + Vector3(0, u.height * 0.6, 0), u.global_position - global_position)
			_drain_heal(healed)
		"w":
			anim("thirst", 0.5)
			var dur := 6.0
			add_buff("lifesteal", spell_value("w", "lifesteal"), dur)
			add_buff("as", spell_value("w", "as"), dur)
			SpellFx.spiral(self, BLOOD, dur)
		"e":
			var dest := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			var from := global_position
			TeleportFx.blink_out(self, NIGHT)
			Effects.bat_swarm(from, dest)
			stop_moving()
			global_position = dest
			TeleportFx.blink_in(self, from, NIGHT)
			SpellFx.shadow_burst(dest, SWARM_RADIUS, Color(0.5, 0.15, 0.55))
			var dmg := spell_value("e", "damage")
			for u in Game.find_units(dest, SWARM_RADIUS, ability_can_hit):
				u.take_damage(dmg, self)
				u.apply_slow(0.35, 1.5)
		"r":
			anim("feast", 0.6)
			feast_left = FEAST_TIME
			_feast_tick = 0.0
			SpellFx.shadow_burst(global_position, FEAST_RADIUS * 0.7, BLOOD)
			SpellFx.spiral(self, BLOOD, FEAST_TIME)
		_:
			return false
	return true


## Soigne le Vampire et affiche le montant récupéré.
func _drain_heal(amount: float) -> void:
	if amount < 1.0:
		return
	heal(amount)
	Effects.floating_text(global_position + Vector3(0, height, 0), "+%d" % int(amount), Color(1.0, 0.35, 0.4))


func _units_in_cone(dir: Vector3, reach: float, angle_deg: float) -> Array[Unit]:
	var out: Array[Unit] = []
	var half := deg_to_rad(angle_deg) / 2.0
	for u in Game.find_units(global_position, reach, ability_can_hit):
		var to := u.global_position - global_position
		to.y = 0.0
		if to.length() < u.radius + radius or absf(dir.signed_angle_to(to.normalized(), Vector3.UP)) <= half:
			out.append(u)
	return out


## Soif de sang : vol de vie sur les attaques (en plus des passifs d'objets).
func _on_attack_hit(t: Unit, dealt: float) -> void:
	super._on_attack_hit(t, dealt)
	var steal := buff("lifesteal")
	if steal > 0.0 and t.kind != Kind.TOWER and t.kind != Kind.NEXUS:
		heal(dealt * steal)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if feast_left <= 0.0 or dead or not simulated:
		return
	feast_left -= delta
	_feast_tick -= delta
	if _feast_tick <= 0.0:
		_feast_tick = 0.5
		for u in Game.find_units(global_position, FEAST_RADIUS, ability_can_hit):
			Effects.blood_splash(u.global_position + Vector3(0, u.height * 0.6, 0), global_position - u.global_position)
		var dmg := spell_value("r", "damage")
		var drain := spell_value("r", "drain")
		var healed := 0.0
		for u in Game.find_units(global_position, FEAST_RADIUS, ability_can_hit):
			var dealt := u.take_damage(dmg, self)
			healed += dealt * drain * (1.0 if u.kind == Kind.HERO else FEAST_CREEP_RATIO)
		_drain_heal(healed)


func _on_crowd_controlled() -> void:
	if feast_left > 0.0 and stun_time > 0.0:
		feast_left = 0.0


func _on_death() -> void:
	feast_left = 0.0
	super._on_death()


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("e") and d > 3.5 and d < 8.0:
		cast_id("e", aim)
	if can_cast_id("q") and d < BITE_REACH:
		cast_id("q", enemy.global_position)
	if can_cast_id("w") and d < 3.0:
		cast_id("w", global_position)
	if can_cast_id("r") and d < FEAST_RADIUS - 1.0 and (hp / max_hp < 0.6 or enemy.hp / enemy.max_hp < 0.5):
		cast_id("r", global_position)


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 8.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.6 and hp / max_hp < 0.8 and can_cast_id("q") and flat_distance(minion) < BITE_REACH and randf() < 0.25:
		cast_id("q", minion.global_position)


func bot_engage_range() -> float:
	return 12.0


func _build_visual() -> void:
	setup_model("series5/Vampire", 0.95, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Melee_Attack_Slice_Diagonal",
		"death": "Death_A",
		"bite": "1H_Melee_Attack_Stab",
		"thirst": "Spellcast_Raise",
		"feast": "Spellcast_Long",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", SWORD)
