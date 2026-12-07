class_name Mage
extends Hero
## Le Mage : dégâts magiques à distance et contrôle. Ses sorts gagnent en puissance avec sa mana maximale.
##  Q  Boule de feu : projectile qui explose au premier impact (zone).
##  W  Prison de givre : zone qui gèle après un court délai : dégâts et immobilisation.
##  E  Transfert : téléportation instantanée.
##  R  Météore : énorme zone frappée après 1,2 s, étourdit (niveaux 6, 11 et 16).

const FIRE := Color(1.0, 0.5, 0.15)
const FROST := Color(0.55, 0.85, 1.0)
const ARCANE := Color(0.7, 0.45, 1.0)


func _init() -> void:
	super._init()
	display_name = "Mage"
	color = Color(0.6, 0.4, 0.95)
	ranged = true
	attack_range = 6.5
	projectile_speed = 30.0
	base_hp = 520.0
	base_ad = 50.0
	base_armor = 18.0
	base_as = 0.65
	base_mana = 400.0
	base_ms = 6.4
	primary = "int"
	base_str = 15.0
	str_per_level = 1.6
	base_agi = 14.0
	agi_per_level = 1.3
	base_int = 25.0
	int_per_level = 2.8
	hp_per_level = 53.2
	armor_per_level = 2.48
	as_growth = 0.014
	mana_per_level = 11.4
	bot_build = ["boots", "talisman", "encensoir", "errant", "codex", "ronces", "couronne", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Boule de feu", "desc": "Projectile qui explose au premier impact et brûle les ennemis autour.",
			"cd": 0.0, "range": 15.0, "aim": "line", "width": 1.0, "icon": "fireball",
			"ranks": {"damage": [100, 175, 250, 325], "cooldown": [6.0, 5.5, 5.0, 4.5], "mana": [45, 50, 55, 60]},
			"scale": {"damage": {"lvl": 15.0, "sp": 1.0}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Prison de givre", "desc": "Après 0,6 s, la zone gèle : dégâts et immobilisation.",
			"cd": 0.0, "range": 12.0, "aim": "area", "radius": 3.0, "icon": "frost",
			"ranks": {"damage": [72, 127, 182, 237], "root": [0.9, 1.1, 1.3, 1.5], "cooldown": [12.0, 11.0, 11.0, 10.0], "mana": [60, 70, 80, 90]},
			"scale": {"damage": {"lvl": 11.0, "sp": 0.6}},
			"tip": [["Dégâts", "damage", ""], ["Immobilisation", "root", "s"]]},
		{"id": "e", "name": "Transfert", "desc": "Se téléporte instantanément vers le curseur.",
			"cd": 0.0, "range": 7.0, "aim": "dash", "mobility": true, "icon": "blink",
			"ranks": {"range": [5.5, 6.5, 7.5, 8.5], "cooldown": [17.0, 15.0, 13.0, 11.0], "mana": [60, 60, 60, 60]},
			"tip": [["Distance", "range", "m"]]},
		{"id": "r", "name": "Météore", "desc": "Un météore s'écrase après 1,2 s : lourds dégâts et étourdissement.", "ult": true,
			"cd": 0.0, "range": 20.0, "aim": "area", "radius": 5.0, "icon": "meteor",
			"ranks": {"damage": [410, 560, 710], "stun": [0.8, 1.0, 1.2], "cooldown": [90.0, 80.0, 70.0], "mana": [120, 150, 180]},
			"scale": {"damage": {"lvl": 30.0, "sp": 2.0}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"]]},
	]
	# Boule de feu d'abord, Prison de givre ensuite, Transfert en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


## Puissance des sorts : croît avec la mana maximale (niveaux, Intelligence et objets de mana).
func spell_power() -> float:
	return 0.1 * max_mana


func q_damage() -> float:
	return spell_value("q", "damage")


func w_damage() -> float:
	return spell_value("w", "damage")


func r_damage() -> float:
	return spell_value("r", "damage")


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	var origin := global_position + Vector3(0, 1.4, 0)
	match id:
		"q":
			anim("cast", 0.45)
			var p := Projectile.spawn_skillshot(self, origin + dir * 0.8, dir, 15.0, 30.0, 1.0, 0.0, FIRE)
			p.look = "fire"
			p.scale_factor = 1.4
			SpellFx.arcane(origin + dir * 0.8, 0.5, FIRE)
			var dmg := q_damage()
			p.on_end = func(at: Vector3) -> void:
				SpellFx.flames(at, 2.5, FIRE, 0.35)
				SpellFx.arcane(at + Vector3(0, 0.8, 0), 1.6, FIRE)
				for u in Game.find_units(at, 2.5, ability_can_hit):
					u.take_damage(dmg, self)
		"w":
			anim("cast_area", 0.5)
			var center := global_position + dir * minf(dist, 12.0)
			Effects.telegraph(center, 3.0, FROST, 0.6)
			SpellFx.arcane(origin, 0.7, FROST)
			get_tree().create_timer(0.6, false).timeout.connect(_frost.bind(center, w_damage(), spell_value("w", "root")))
		"e":
			var dest := Game.snap_to_nav(global_position + dir * minf(maxf(dist, 2.0), spell_value("e", "range")))
			var from := global_position
			TeleportFx.blink_out(self, ARCANE)
			stop_moving()
			global_position = dest
			TeleportFx.blink_in(self, from, ARCANE)
		"r":
			anim("cast_big", 0.9)
			var center := global_position + dir * minf(dist, 20.0)
			Effects.telegraph(center, 5.0, FIRE, 1.2)
			SpellFx.arcane(origin + Vector3(0, 0.8, 0), 1.2, FIRE)
			SpellFx.meteor(center, 5.0, 1.2)
			get_tree().create_timer(1.2, false).timeout.connect(_meteor.bind(center, r_damage(), spell_value("r", "stun")))
		_:
			return false
	return true


func _projectile_look() -> String:
	return "orb"


func _frost(center: Vector3, dmg: float, root: float) -> void:
	SpellFx.ice_spikes(center, 3.0, FROST, maxf(root, 0.8))
	for u in Game.find_units(center, 3.0, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_root(root)


func _meteor(center: Vector3, dmg: float, stun: float) -> void:
	for u in Game.find_units(center, 5.0, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_stun(stun)


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if d < 14.0 and can_cast_id("q"):
		cast_id("q", aim)
	if d < 11.0 and can_cast_id("w"):
		cast_id("w", aim)
	if can_cast_id("r") and d < 18.0 and (enemy.is_rooted() or enemy.hp / enemy.max_hp < 0.55):
		cast_id("r", enemy.global_position if enemy.is_rooted() else aim)
	if can_cast_id("e") and d < 3.0:
		cast_id("e", global_position + (global_position - enemy.global_position))


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("w") and flat_distance(threat) < 8.0:
		cast_id("w", threat.global_position)
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and randf() < 0.15:
		cast_id("q", minion.global_position)


func _projectile_color() -> Color:
	return ARCANE


func _build_visual() -> void:
	setup_model("Mage", 0.9, ["Mage_Hat", "Mage_Cape", "2H_Staff"], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "Spellcast_Shoot",
		"death": "Death_A",
		"cast": "Spellcast_Shoot",
		"cast_area": "Spellcast_Long",
		"cast_big": "Spellcast_Raise",
		"channel": "Spellcasting",
	})
