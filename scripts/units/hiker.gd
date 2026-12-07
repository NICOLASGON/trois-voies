class_name Hiker
extends Hero
## Le Randonneur : coureur des bois qui vit de la forêt. Il farme les camps plus vite que personne
## et plante sa tente où il veut, pour se refaire entre deux camps.
##  Passif  Coureur des bois : +30 % de dégâts contre les monstres neutres.
##  Q  Hachette : lancée en ligne droite ; dégâts doublés contre les monstres.
##  W  Gourde : soin immédiat et regain de vitesse.
##  E  Tente : plante une tente pour 1 minute ; les héros alliés autour regagnent PV et mana (une seule à la fois).
##  R  Traque sauvage : 10 s de vitesse d'attaque et de déplacement ; le passif est doublé (niveaux 6, 11 et 16).

const WOOD := Color(0.55, 0.75, 0.35)
const WATER := Color(0.45, 0.75, 1.0)
const CAMP := Color(1.0, 0.8, 0.45)
const AXE := "res://assets/characters/series5/weapons/Caveman_Axe.gltf"
const TENT := "res://assets/characters/series5/weapons/Tent.gltf"
const BOTTLE := "res://assets/characters/series5/weapons/Waterbottle.gltf"
const MONSTER_BONUS := 0.3
const HATCHET_RANGE := 9.0
const TENT_RADIUS := 4.5
const TENT_TIME := 60.0
const TENT_RANGE := 6.0
const HUNT_TIME := 10.0

var hunt_left := 0.0
var _tent: GroundZone = null


func _init() -> void:
	super._init()
	display_name = "Randonneur"
	color = Color(0.45, 0.6, 0.3)
	ranged = false
	attack_range = 1.6
	base_hp = 600.0
	base_ad = 62.0
	base_armor = 24.0
	base_as = 0.72
	base_mana = 280.0
	base_ms = 6.8
	primary = "agi"
	base_str = 20.0
	str_per_level = 2.4
	base_agi = 22.0
	agi_per_level = 3.0
	base_int = 15.0
	int_per_level = 1.5
	hp_per_level = 50.0
	armor_per_level = 2.8
	as_growth = 0.014
	mana_per_level = 13.0
	bot_build = ["boots", "bandeau", "croc", "errant", "masque", "heart", "blade", "cape"]
	abilities = [
		{"id": "q", "name": "Hachette", "desc": "Lance sa hachette en ligne droite sur la première cible touchée ; dégâts doublés contre les monstres.",
			"cd": 0.0, "range": HATCHET_RANGE, "aim": "line", "width": 1.0, "icon": "hatchet",
			"ranks": {"damage": [70, 115, 160, 205], "cooldown": [6.0, 5.5, 5.0, 4.5], "mana": [30, 35, 40, 45]},
			"scale": {"damage": {"lvl": 9.0, "ad": 0.8}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Gourde", "desc": "Boit une gorgée : soin immédiat et 20 % de vitesse pendant 2 s.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "bottle",
			"ranks": {"heal": [80, 130, 180, 230], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [45, 50, 55, 60]},
			"scale": {"heal": {"lvl": 9.0}},
			"tip": [["Soin", "heal", ""]]},
		{"id": "e", "name": "Tente", "desc": "Plante une tente pour 1 minute : chaque seconde, les héros alliés autour regagnent une part de leurs PV et de leur mana. Une seule tente à la fois.",
			"cd": 0.0, "range": TENT_RANGE, "aim": "area", "radius": TENT_RADIUS, "icon": "tent",
			"ranks": {"regen": [0.025, 0.03, 0.035, 0.04], "cooldown": [40.0, 36.0, 32.0, 28.0], "mana": [60, 60, 60, 60]},
			"tip": [["PV et mana par seconde", "regen", "%"]]},
		{"id": "r", "name": "Traque sauvage", "desc": "Pendant 10 s, gagne vitesse d'attaque et vitesse de déplacement ; Coureur des bois est doublé.", "ult": true,
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "hunt",
			"ranks": {"as": [0.4, 0.6, 0.8], "ms": [0.15, 0.2, 0.25], "cooldown": [70.0, 60.0, 50.0], "mana": [100, 110, 120]},
			"tip": [["Vitesse d'attaque", "as", "+%"], ["Vitesse", "ms", "+%"]]},
	]
	# Hachette d'abord (farm), Tente ensuite, Gourde en dernier.
	bot_skill_order = ["q", "e", "q", "w", "q", "r", "q", "e", "e", "e", "r", "w", "w", "w", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


## Bonus contre les monstres neutres (doublé pendant la Traque sauvage).
func monster_damage_bonus() -> float:
	return MONSTER_BONUS * (2.0 if hunt_left > 0.0 else 1.0)


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("throw", 0.4)
			var dmg := spell_value("q", "damage")
			var p := Projectile.spawn_skillshot(self, global_position + Vector3(0, 1.1, 0) + dir * 0.6, dir, HATCHET_RANGE, 24.0, 1.0, 0.0, WOOD)
			p.look = AXE
			p.scale_factor = 1.6
			p.on_hit = func(u: Unit) -> void:
				var mult := 2.0 + monster_damage_bonus() if u.kind == Kind.MONSTER else 1.0
				u.take_damage(dmg * mult, self)
		"w":
			anim("drink", 0.5)
			var amount := spell_value("w", "heal")
			heal(amount)
			add_buff("ms", 0.2, 2.0)
			Effects.burst(global_position + Vector3(0, height * 0.6, 0), WATER, 1.2)
			Effects.floating_text(global_position + Vector3(0, height, 0), "+%d" % int(amount), Color(0.4, 1.0, 0.4))
		"e":
			anim("pitch", 0.6)
			var center := Game.snap_to_nav(global_position + dir * minf(dist, TENT_RANGE))
			if is_instance_valid(_tent):
				_tent.queue_free()
			var regen := spell_value("e", "regen")
			_tent = GroundZone.spawn(center, team, TENT_RADIUS, TENT_TIME, CAMP, func(z: GroundZone) -> void:
				for u in z.units_inside(func(v: Unit) -> bool: return v.kind == Kind.HERO and v.team == team and not v.dead):
					var h := u as Hero
					h.heal(h.max_hp * regen)
					h.mana = minf(h.max_mana, h.mana + h.max_mana * regen)
					Effects.burst(h.global_position + Vector3(0, h.height * 0.5, 0), CAMP, 0.5), 1.0)
			_tent.add_prop(TENT, 1.4)
			Effects.ring(center, TENT_RADIUS, CAMP, 0.6)
		"r":
			anim("hunt", 0.5)
			hunt_left = HUNT_TIME
			add_buff("as", spell_value("r", "as"), HUNT_TIME)
			add_buff("ms", spell_value("r", "ms"), HUNT_TIME)
			Effects.aura(self, WOOD, HUNT_TIME)
		_:
			return false
	return true


func _on_attack_hit(t: Unit, dealt: float) -> void:
	super._on_attack_hit(t, dealt)
	if t.kind == Kind.MONSTER and not t.dead:
		t.take_damage(dealt * monster_damage_bonus(), self)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if hunt_left > 0.0:
		hunt_left -= delta


func _on_death() -> void:
	hunt_left = 0.0
	super._on_death()


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if can_cast_id("q") and d < HATCHET_RANGE - 0.5:
		cast_id("q", aim)
	if can_cast_id("r") and d < 4.0:
		cast_id("r", global_position)
	if can_cast_id("w") and hp / max_hp < 0.5:
		cast_id("w", global_position)


func bot_escape(_threat: Hero, home: Vector3) -> void:
	if can_cast_id("w"):
		cast_id("w", global_position)
	if can_cast_id("e") and hp / max_hp < 0.4:
		cast_id("e", global_position + (home - global_position).normalized() * TENT_RANGE)


func bot_farm(target: Unit) -> void:
	if target.kind == Kind.MONSTER:
		if can_cast_id("q") and mana > 60.0:
			cast_id("q", target.global_position)
		# Une tente à côté du camp pour se refaire entre deux monstres.
		if can_cast_id("e") and hp / max_hp < 0.75 and not is_instance_valid(_tent):
			cast_id("e", global_position)
		if can_cast_id("w") and hp / max_hp < 0.4:
			cast_id("w", global_position)
	elif mana > max_mana * 0.7 and can_cast_id("q") and randf() < 0.12:
		cast_id("q", target.global_position)


func _build_visual() -> void:
	setup_model("series5/Hiker", 0.92, [], {
		"idle": "Idle",
		"move": "Running_A",
		"attack": "1H_Melee_Attack_Chop",
		"death": "Death_A",
		"throw": "Throw",
		"drink": "Use_Item",
		"pitch": "Interact",
		"hunt": "Cheer",
		"channel": "Spellcasting",
	})
	model.attach_prop("handslot_r", AXE)
