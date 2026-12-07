class_name BlackKnight
extends Hero
## Le Chevalier noir : colosse en armure, épée et bouclier, qui fond sur la mêlée et la fauche.
##  Q  Fente impie : estoc en ligne droite ; dégâts et ralentissement.
##  W  Rempart noir : bouclier pendant 4 s ; à la fin, il éclate et blesse les ennemis autour.
##  E  Charge sombre : ruée vers le curseur ; dégâts et étourdissement à l'arrivée.
##  R  Serment noir : 8 s plus grand et plus fort ; ses attaques fauchent tout autour de la cible (niveaux 6, 11 et 16).

const SHADOW := Color(0.45, 0.2, 0.65)
const GLOOM := Color(0.25, 0.1, 0.35)
const SWORD := "res://assets/characters/series5/weapons/BlackKnight_Sword_Large.gltf"
const SHIELD := "res://assets/characters/series5/weapons/BlackKnight_Shield_Large.gltf"
const THRUST_REACH := 4.5
const THRUST_WIDTH := 1.4
const WARD_TIME := 4.0
const WARD_RADIUS := 3.0
const CHARGE_RADIUS := 2.0
const OATH_TIME := 8.0
const OATH_GROW := 1.25
const CLEAVE_RADIUS := 2.5

var oath_left := 0.0


func _init() -> void:
	super._init()
	display_name = "Chevalier noir"
	color = Color(0.4, 0.3, 0.55)
	ranged = false
	attack_range = 2.0
	radius = 0.8
	height = 2.4
	base_hp = 700.0
	base_ad = 64.0
	base_armor = 30.0
	base_as = 0.66
	base_mana = 270.0
	base_ms = 6.5
	primary = "str"
	base_str = 25.0
	str_per_level = 3.3
	base_agi = 14.0
	agi_per_level = 1.7
	base_int = 14.0
	int_per_level = 1.4
	hp_per_level = 52.0
	armor_per_level = 3.4
	as_growth = 0.013
	mana_per_level = 12.5
	bot_build = ["boots", "brassard", "croc", "errant", "heart", "maillet", "haubert", "blade"]
	abilities = [
		{"id": "q", "name": "Fente impie", "desc": "Estoc en ligne droite : dégâts et ralentissement de 40 % pendant 1,5 s.",
			"cd": 0.0, "range": THRUST_REACH, "aim": "line", "width": THRUST_WIDTH, "icon": "darkthrust",
			"ranks": {"damage": [80, 140, 200, 260], "cooldown": [8.0, 7.5, 7.0, 6.5], "mana": [40, 45, 50, 55]},
			"scale": {"damage": {"lvl": 12.0, "ad": 0.9}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Rempart noir", "desc": "Bouclier pendant 4 s. À la fin, il éclate : dégâts autour, plus la moitié du bouclier restant.",
			"cd": 0.0, "range": WARD_RADIUS, "aim": "self", "icon": "darkward",
			"ranks": {"shield": [90, 150, 210, 270], "damage": [50, 85, 120, 155], "cooldown": [16.0, 15.0, 14.0, 13.0], "mana": [55, 60, 65, 70]},
			"scale": {"shield": {"lvl": 12.0}, "damage": {"lvl": 6.0, "ad": 0.3}},
			"tip": [["Bouclier", "shield", ""], ["Dégâts de l'éclat", "damage", ""]]},
		{"id": "e", "name": "Charge sombre", "desc": "Fond vers le curseur : dégâts et étourdissement des ennemis autour du point d'arrivée.",
			"cd": 0.0, "range": 7.0, "aim": "dash", "mobility": true, "icon": "darkcharge",
			"ranks": {"damage": [60, 100, 140, 180], "stun": [0.7, 0.85, 1.0, 1.15], "range": [5.5, 6.0, 6.5, 7.0], "cooldown": [17.0, 16.0, 15.0, 14.0], "mana": [60, 60, 60, 60]},
			"scale": {"damage": {"lvl": 8.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"], ["Distance", "range", "m"]]},
		{"id": "r", "name": "Serment noir", "desc": "Pendant 8 s, grandit, gagne dégâts et armure ; ses attaques blessent aussi les ennemis autour de la cible.", "ult": true,
			"cd": 0.0, "range": CLEAVE_RADIUS, "aim": "self", "icon": "oath",
			"ranks": {"ad": [30, 50, 70], "armor": [10, 15, 20], "cleave": [0.4, 0.55, 0.7], "cooldown": [80.0, 70.0, 60.0], "mana": [100, 125, 150]},
			"scale": {"ad": {"lvl": 2.0}},
			"tip": [["Dégâts", "ad", "+"], ["Armure", "armor", "+"], ["Fauchage", "cleave", "%"]]},
	]
	# Fente d'abord, Charge ensuite (engagement), Rempart en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "e", "e", "e", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("thrust", 0.4)
			Effects.sweep(global_position, dir, THRUST_REACH, 24.0, SHADOW)
			var dmg := spell_value("q", "damage")
			for u in _units_on_path(global_position, global_position + dir * THRUST_REACH, THRUST_WIDTH):
				u.take_damage(dmg, self)
				u.apply_slow(0.4, 1.5)
				SpellFx.shadow_burst(u.global_position, 0.9, SHADOW)
		"w":
			anim("ward", 0.5)
			var amount := spell_value("w", "shield")
			add_shield(amount, WARD_TIME)
			SpellFx.shield_dome(self, SHADOW, WARD_TIME)
			get_tree().create_timer(WARD_TIME, false).timeout.connect(_ward_burst.bind(amount, spell_value("w", "damage")))
		"e":
			var dest := Game.snap_to_nav(global_position + dir * clampf(dist, 2.0, spell_value("e", "range")))
			anim("charge", 0.35)
			dash_to(dest, 0.3)
			get_tree().create_timer(0.3, false).timeout.connect(_charge_land.bind(spell_value("e", "damage"), spell_value("e", "stun")))
		"r":
			anim("oath", 0.6)
			oath_left = OATH_TIME
			add_buff("ad", spell_value("r", "ad"), OATH_TIME)
			add_buff("armor", spell_value("r", "armor"), OATH_TIME)
			Effects.grow(self, OATH_GROW, OATH_TIME)
			SpellFx.shadow_burst(global_position, 2.2, SHADOW)
			SpellFx.spiral(self, SHADOW, OATH_TIME)
		_:
			return false
	return true


## Fin du Rempart : éclat de base, plus la moitié de ce qu'il reste du bouclier accordé.
func _ward_burst(granted: float, dmg: float) -> void:
	if dead:
		return
	var left := clampf(shield, 0.0, granted)
	SpellFx.shadow_burst(global_position, WARD_RADIUS, SHADOW)
	for u in Game.find_units(global_position, WARD_RADIUS, ability_can_hit):
		u.take_damage(dmg + left * 0.5, self)


func _charge_land(dmg: float, stun: float) -> void:
	if dead:
		return
	SpellFx.ground_slam(global_position, CHARGE_RADIUS, Color(0.4, 0.36, 0.42))
	SpellFx.shadow_burst(global_position, CHARGE_RADIUS * 0.7, SHADOW)
	for u in Game.find_units(global_position, CHARGE_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_stun(stun)


func _on_attack_hit(t: Unit, dealt: float) -> void:
	super._on_attack_hit(t, dealt)
	if oath_left <= 0.0:
		return
	var share := dealt * spell_value("r", "cleave")
	Effects.sweep(global_position, t.global_position - global_position, CLEAVE_RADIUS + 1.0, 150.0, SHADOW)
	for u in Game.find_units(t.global_position, CLEAVE_RADIUS, ability_can_hit):
		if u != t:
			u.take_damage(share, self)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if oath_left > 0.0:
		oath_left -= delta


func _on_death() -> void:
	oath_left = 0.0
	super._on_death()


## Ennemis à moins de `width` / 2 du segment parcouru.
func _units_on_path(from: Vector3, to: Vector3, width: float) -> Array[Unit]:
	var out: Array[Unit] = []
	var mid := (from + to) * 0.5
	var reach := from.distance_to(to) * 0.5 + width
	for u in Game.find_units(mid, reach, ability_can_hit):
		var flat := Vector3(u.global_position.x, from.y, u.global_position.z)
		if Geometry3D.get_closest_point_to_segment(flat, from, to).distance_to(flat) <= width * 0.5 + u.radius:
			out.append(u)
	return out


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("e") and d > 3.0 and d < 7.0:
		cast_id("e", aim)
	if can_cast_id("q") and d < THRUST_REACH:
		cast_id("q", aim)
	if can_cast_id("r") and d < 3.5:
		cast_id("r", global_position)
	if can_cast_id("w") and d < WARD_RADIUS + 1.0:
		cast_id("w", global_position)


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("w"):
		cast_id("w", global_position)
	if can_cast_id("e"):
		cast_id("e", global_position + (home - global_position).normalized() * 7.0)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and flat_distance(minion) < THRUST_REACH and randf() < 0.12:
		cast_id("q", minion.global_position)


func bot_engage_range() -> float:
	return 11.0


func _build_visual() -> void:
	# Rig Large, ramené à une taille proche des autres héros.
	setup_model("series5/BlackKnight", 0.68, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Melee_Attack_Slice_Diagonal",
		"death": "Death_A",
		"thrust": "1H_Melee_Attack_Stab",
		"ward": "Block",
		"charge": "Dodge_Forward",
		"oath": "Spellcast_Raise",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", SWORD)
	model.attach_prop("handslot_l", SHIELD)
