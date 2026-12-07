class_name Witch
extends Hero
## La Sorcière : soutien à distance, entre potions qui rongent l'ennemi et élixirs qui soignent les siens.
## Ses sorts gagnent en puissance avec sa mana maximale.
##  Q  Fiole corrosive : potion lancée en cloche ; dégâts et ralentissement dans la zone.
##  W  Élixir : soigne la Sorcière et les héros alliés dans la zone visée.
##  E  Envol : long vol sur son balai, au-dessus du terrain, puis un regain de vitesse.
##  R  Chaudron maudit : chaudron bouillonnant qui brûle, ralentit et affaiblit les ennemis autour (niveaux 6, 11 et 16).

const BREW := Color(0.45, 0.9, 0.25)
const HEAL := Color(0.55, 1.0, 0.7)
const HEX := Color(0.6, 0.3, 0.85)
const BROOM := "res://assets/characters/series5/weapons/Broom.gltf"
const CAULDRON := "res://assets/characters/series5/weapons/Cauldron.gltf"
const VIAL_RADIUS := 2.6
const ELIXIR_RADIUS := 3.5
const CAULDRON_RADIUS := 4.5
const CAULDRON_TIME := 5.0
const FLIGHT_SPEED := 27.0 ## m/s en vol (Envol)
const FLIGHT_HEIGHT := 4.5


func _init() -> void:
	super._init()
	display_name = "Sorcière"
	color = Color(0.4, 0.75, 0.3)
	ranged = true
	attack_range = 6.0
	projectile_speed = 26.0
	base_hp = 540.0
	base_ad = 48.0
	base_armor = 19.0
	base_as = 0.65
	base_mana = 380.0
	base_ms = 6.5
	primary = "int"
	base_str = 16.0
	str_per_level = 1.8
	base_agi = 14.0
	agi_per_level = 1.3
	base_int = 24.0
	int_per_level = 2.7
	hp_per_level = 52.0
	armor_per_level = 2.4
	as_growth = 0.013
	mana_per_level = 12.0
	bot_build = ["boots", "talisman", "encensoir", "errant", "reliquaire", "codex", "couronne", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Fiole corrosive", "desc": "Lance une fiole qui éclate après 0,5 s : dégâts et ralentissement de 30 % dans la zone.",
			"cd": 0.0, "range": 11.0, "aim": "area", "radius": VIAL_RADIUS, "icon": "potion",
			"ranks": {"damage": [85, 150, 215, 280], "cooldown": [7.0, 6.5, 6.0, 5.5], "mana": [45, 50, 55, 60]},
			"scale": {"damage": {"lvl": 13.0, "sp": 0.9}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Élixir", "desc": "Soigne la Sorcière et les héros alliés dans la zone visée.",
			"cd": 0.0, "range": 10.0, "aim": "area", "radius": ELIXIR_RADIUS, "icon": "elixir",
			"ranks": {"heal": [90, 150, 210, 270], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [70, 80, 90, 100]},
			"scale": {"heal": {"lvl": 10.0, "sp": 0.7}},
			"tip": [["Soin", "heal", ""]]},
		{"id": "e", "name": "Envol", "desc": "Décolle sur son balai et survole le terrain jusqu'au curseur, puis gagne 25 % de vitesse pendant 2 s.",
			"cd": 0.0, "range": 19.0, "aim": "dash", "mobility": true, "icon": "broom",
			"ranks": {"range": [13.0, 15.0, 17.0, 19.0], "cooldown": [16.0, 14.5, 13.0, 11.5], "mana": [55, 55, 55, 55]},
			"tip": [["Distance", "range", "m"]]},
		{"id": "r", "name": "Chaudron maudit", "desc": "Pose un chaudron 5 s : les ennemis autour brûlent, sont ralentis de 35 % et subissent davantage de dégâts.", "ult": true,
			"cd": 0.0, "range": 9.0, "aim": "area", "radius": CAULDRON_RADIUS, "icon": "cauldron",
			"ranks": {"damage": [40, 60, 80], "amp": [0.1, 0.15, 0.2], "cooldown": [85.0, 75.0, 65.0], "mana": [120, 150, 180]},
			"scale": {"damage": {"lvl": 3.0, "sp": 0.25}},
			"tip": [["Dégâts par impulsion", "damage", ""], ["Dégâts subis", "amp", "+%"]]},
	]
	# Fiole d'abord, Élixir ensuite, Envol en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


## Puissance des sorts : croît avec la mana maximale (niveaux, Intelligence et objets de mana).
func spell_power() -> float:
	return 0.1 * max_mana


func _projectile_color() -> Color:
	return BREW


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("throw", 0.4)
			var center := global_position + dir * minf(dist, 11.0)
			center.y = 0.0
			Effects.telegraph(center, VIAL_RADIUS, BREW, 0.5)
			Effects.lob(global_position + Vector3(0, 1.5, 0), center, 0.5, BREW)
			get_tree().create_timer(0.5, false).timeout.connect(_vial.bind(center, spell_value("q", "damage")))
		"w":
			anim("elixir", 0.5)
			var center := global_position + dir * minf(dist, 10.0)
			center.y = 0.0
			SpellFx.stars(center + Vector3(0, 1.2, 0), ELIXIR_RADIUS * 0.8, HEAL, 1.2)
			var amount := spell_value("w", "heal")
			var healed: Array[Unit] = [self]
			for u in Game.find_units(center, ELIXIR_RADIUS, func(v: Unit) -> bool:
					return v.kind == Kind.HERO and v.team == team and not v.dead and v != self):
				healed.append(u)
			for u in healed:
				u.heal(amount)
				Effects.burst(u.global_position + Vector3(0, u.height * 0.6, 0), HEAL, 1.2)
				Effects.pillar(u.global_position, HEAL, 0.8, 0.6)
				Effects.floating_text(u.global_position + Vector3(0, u.height, 0), "+%d" % int(amount), Color(0.4, 1.0, 0.4))
		"e":
			# Long vol au-dessus du terrain (arbres et falaises compris) : décollage, croisière, piqué.
			var dest := Game.snap_to_nav(global_position + dir * clampf(dist, 3.0, spell_value("e", "range")))
			var flight := clampf(0.3 + flat_dist_to(dest) / FLIGHT_SPEED, 0.5, 1.0)
			anim_channel("ride")
			busy_time = flight
			stop_moving()
			var tw := create_tween()
			tw.tween_property(self, "global_position", dest, flight).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tw.tween_callback(_touch_down)
			SpellFx.broom_flight(self, FLIGHT_HEIGHT, flight, BREW)
			add_buff("ms", 0.25, flight + 2.0)
		"r":
			anim("cauldron", 0.6)
			var center := Game.snap_to_nav(global_position + dir * minf(dist, 9.0))
			var dmg := spell_value("r", "damage")
			var amp := spell_value("r", "amp")
			var zone := GroundZone.spawn(center, team, CAULDRON_RADIUS, CAULDRON_TIME, HEX, func(z: GroundZone) -> void:
				for u in z.units_inside(ability_can_hit):
					u.apply_vulnerability(1.0 + amp, 0.6)
					u.take_damage(dmg, self)
					u.apply_slow(0.35, 0.6))
			zone.add_prop(CAULDRON, 3.4)
			SpellFx.arcane(center + Vector3(0, 1.4, 0), 2.0, HEX)
			SpellFx.bubbles(center, 1.5, BREW, CAULDRON_TIME)
		_:
			return false
	return true


func _touch_down() -> void:
	if not dead:
		anim_stop()


func _projectile_look() -> String:
	return "orb"


func _vial(center: Vector3, dmg: float) -> void:
	SpellFx.splash(center, VIAL_RADIUS, BREW)
	SpellFx.bubbles(center, VIAL_RADIUS * 0.7, BREW, 0.8)
	SpellFx.arcane(center + Vector3(0, 0.6, 0), 1.2, BREW)
	for u in Game.find_units(center, VIAL_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_slow(0.3, 2.0)


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if d < 10.5 and can_cast_id("q"):
		cast_id("q", aim)
	if can_cast_id("w") and hp / max_hp < 0.6:
		cast_id("w", global_position)
	if can_cast_id("r") and d < 8.5 and (enemy.is_rooted() or enemy.is_stunned() or enemy.hp / enemy.max_hp < 0.6):
		cast_id("r", enemy.global_position)
	if can_cast_id("e") and d < 3.0:
		cast_id("e", global_position + (global_position - enemy.global_position).normalized() * 10.0)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("q") and flat_distance(threat) < 9.0:
		cast_id("q", threat.global_position)
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * spell_value("e", "range"))
	elif can_cast_id("w") and hp / max_hp < 0.5:
		cast_id("w", global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and randf() < 0.12:
		cast_id("q", minion.global_position)


func _build_visual() -> void:
	setup_model("series5/Witch", 0.9, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "Spellcast_Shoot",
		"death": "Death_A",
		"throw": "Throw",
		"elixir": "Spellcast_Raise",
		"fly": "Jump_Full_Short",
		"ride": "Sit_Chair_Idle",
		"cauldron": "Spellcast_Long",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", BROOM)
