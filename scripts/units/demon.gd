class_name Demon
extends Hero
## Le Démon de feu : seigneur des braises en armure noire, crâne en flammes et robe de lave.
## Il ne lance que des sorts de feu, et ses dégâts gagnent en puissance avec sa mana maximale.
##  Q  Boule de feu : part de la pointe de son épée et explose au premier impact (zone).
##  W  Embrasement : enflamme les ennemis de la zone visée, qui se consument pendant plusieurs secondes.
##  E  Souffle infernal : crache un cône de flammes pendant 1,2 s ; il ne bouge pas tant qu'il souffle.
##  R  Éruption : le sol s'ouvre sous la zone visée ; une colonne de lave blesse et étourdit, puis la
##     lave répandue brûle et ralentit 4 s (niveaux 6, 11 et 16).
## Quand il marche, sa robe laisse une traînée de flammes derrière lui (animation du modèle).

const FIRE := Color(1.0, 0.42, 0.1)
const EMBER := Color(1.0, 0.7, 0.25)
const MODEL_SCALE := 1.3
const FIREBALL_ANIM := 0.65   ## durée du geste ; la boule quitte l'épée à FIREBALL_DELAY
const FIREBALL_DELAY := 0.27
const FIREBALL_RADIUS := 2.4
const IGNITE_ANIM := 0.8
const IGNITE_DELAY := 0.33
const IGNITE_RADIUS := 2.6
const BURN_EVERY := 0.5       ## intervalle entre deux brûlures de l'Embrasement (s)
const BREATH_ANIM := 1.7
const BREATH_DELAY := 0.38    ## du lancer aux premières flammes
const BREATH_TIME := 1.2
const BREATH_EVERY := 0.3
const BREATH_ANGLE := 50.0
const ERUPTION_ANIM := 1.5
const ERUPTION_CAST := 0.6    ## immobilisation du lanceur
const ERUPTION_OPEN := 0.55   ## le sol s'ouvre
const ERUPTION_RISE := 0.4    ## du sol qui s'ouvre à la colonne de lave
const ERUPTION_RADIUS := 3.6
const LAVA_TIME := 4.0

## Unités qui se consument : identifiant d'instance -> {"unit", "ticks" restants, "wait" avant le prochain, "dmg"}.
var _burns := {}


func _init() -> void:
	super._init()
	display_name = "Démon de feu"
	color = Color(1.0, 0.45, 0.15)
	ranged = false
	attack_range = 2.0
	radius = 0.95
	height = 4.9
	base_hp = 600.0
	base_ad = 56.0
	base_armor = 24.0
	base_as = 0.66
	base_mana = 360.0
	base_ms = 6.3
	primary = "int"
	base_str = 19.0
	str_per_level = 2.1
	base_agi = 13.0
	agi_per_level = 1.3
	base_int = 24.0
	int_per_level = 2.7
	hp_per_level = 52.0
	armor_per_level = 2.9
	as_growth = 0.012
	mana_per_level = 12.0
	bot_build = ["boots", "talisman", "encensoir", "errant", "codex", "ronces", "couronne", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Boule de feu", "desc": "Abat son épée : une boule de feu part de la lame et explose au premier impact, brûlant les ennemis autour.",
			"cd": 0.0, "range": 13.0, "aim": "line", "width": 1.0, "icon": "fireball",
			"ranks": {"damage": [85, 150, 215, 280], "cooldown": [7.0, 6.5, 6.0, 5.5], "mana": [45, 50, 55, 60]},
			"scale": {"damage": {"lvl": 13.0, "sp": 0.8}},
			"tip": [["Dégâts", "damage", ""]]},
		{"id": "w", "name": "Embrasement", "desc": "Enflamme les ennemis de la zone visée : ils se consument, où qu'ils aillent, et subissent des dégâts toutes les 0,5 s. Relancé sur une cible qui brûle, il repart pour toute sa durée.",
			"cd": 0.0, "range": 10.0, "aim": "area", "radius": IGNITE_RADIUS, "icon": "ignite",
			"ranks": {"tick": [14, 22, 30, 38], "duration": [3.0, 3.5, 4.0, 4.5], "cooldown": [13.0, 12.0, 11.0, 10.0], "mana": [60, 65, 70, 75]},
			"scale": {"tick": {"lvl": 1.6, "sp": 0.12}},
			"tip": [["Dégâts par brûlure", "tick", ""], ["Durée", "duration", "s"]]},
		{"id": "e", "name": "Souffle infernal", "desc": "Crache un cône de flammes pendant 1,2 s : dégâts toutes les 0,3 s aux ennemis devant lui. Il ne bouge pas tant qu'il souffle ; un étourdissement l'interrompt.",
			"cd": 0.0, "range": 8.5, "aim": "cone", "angle": BREATH_ANGLE, "icon": "firebreath",
			"ranks": {"tick": [28, 44, 60, 76], "cooldown": [12.0, 11.0, 10.0, 9.0], "mana": [55, 60, 65, 70]},
			"scale": {"tick": {"lvl": 3.0, "sp": 0.2}},
			"tip": [["Dégâts par souffle", "tick", ""]]},
		{"id": "r", "name": "Éruption", "desc": "Après 1 s, le sol s'ouvre sous la zone : une colonne de lave blesse et étourdit. La lave répandue brûle ensuite 4 s : dégâts toutes les 0,5 s et ralentissement de 30 %.", "ult": true,
			"cd": 0.0, "range": 11.0, "aim": "area", "radius": ERUPTION_RADIUS, "icon": "eruption",
			"ranks": {"damage": [260, 380, 500], "stun": [0.8, 1.0, 1.2], "tick": [20, 32, 44], "cooldown": [95.0, 85.0, 75.0], "mana": [120, 150, 180]},
			"scale": {"damage": {"lvl": 20.0, "sp": 1.4}, "tick": {"lvl": 1.5, "sp": 0.1}},
			"tip": [["Dégâts", "damage", ""], ["Étourdissement", "stun", "s"], ["Dégâts de la lave", "tick", ""]]},
	]
	# Boule de feu d'abord, Embrasement ensuite (harcèlement), le Souffle en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


## Puissance des sorts : croît avec la mana maximale (niveaux, Intelligence et objets de mana).
func spell_power() -> float:
	return 0.1 * max_mana


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not simulated or _burns.is_empty():
		return
	for key in _burns.keys():
		var b: Dictionary = _burns[key]
		var u: Variant = b.unit
		if not is_instance_valid(u) or (u as Unit).dead:
			_burns.erase(key)
			continue
		b.wait -= delta
		if b.wait > 0.0:
			continue
		b.wait += BURN_EVERY
		b.ticks -= 1
		(u as Unit).take_damage(float(b.dmg), self)
		if int(b.ticks) <= 0:
			_burns.erase(key)


func _cast_ability(id: String, dir: Vector3, dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("fireball", FIREBALL_ANIM)
			busy_time = FIREBALL_DELAY + 0.1
			stop_moving()
			get_tree().create_timer(FIREBALL_DELAY, false).timeout.connect(
				_fireball.bind(dir, spell_value("q", "range"), spell_value("q", "damage")))
		"w":
			anim("ignite", IGNITE_ANIM)
			busy_time = IGNITE_DELAY + 0.1
			stop_moving()
			var center := global_position + dir * minf(dist, spell_value("w", "range"))
			Effects.telegraph(center, IGNITE_RADIUS, FIRE, IGNITE_DELAY)
			get_tree().create_timer(IGNITE_DELAY, false).timeout.connect(
				_ignite.bind(center, spell_value("w", "tick"), spell_value("w", "duration")))
		"e":
			anim("breath", BREATH_ANIM)
			busy_time = BREATH_DELAY + BREATH_TIME
			stop_moving()
			var reach := spell_value("e", "range")
			var dmg := spell_value("e", "tick")
			var tree := get_tree()
			tree.create_timer(BREATH_DELAY, false).timeout.connect(func() -> void:
				if not dead and not is_stunned():
					SpellFx.fire_breath(self, reach, BREATH_TIME))
			for k in int(BREATH_TIME / BREATH_EVERY):
				tree.create_timer(BREATH_DELAY + BREATH_EVERY * (k + 0.5), false).timeout.connect(_breath_tick.bind(dir, reach, dmg))
		"r":
			anim("eruption", ERUPTION_ANIM)
			busy_time = ERUPTION_CAST
			stop_moving()
			var center := Game.snap_to_nav(global_position + dir * minf(dist, spell_value("r", "range")))
			var delay := ERUPTION_OPEN + ERUPTION_RISE
			Effects.telegraph(center, ERUPTION_RADIUS, FIRE, delay)
			var tree := get_tree()
			tree.create_timer(ERUPTION_OPEN, false).timeout.connect(func() -> void:
				SpellFx.eruption(center, ERUPTION_RADIUS))
			tree.create_timer(delay, false).timeout.connect(
				_erupt.bind(center, spell_value("r", "damage"), spell_value("r", "stun"), spell_value("r", "tick")))
		_:
			return false
	return true


## La boule de feu quitte la lame : elle explose au premier ennemi touché, ou en bout de course.
func _fireball(dir: Vector3, reach: float, dmg: float) -> void:
	if dead:
		return
	var p := Projectile.spawn_skillshot(self, global_position + Vector3(0, 1.7, 0) + dir * 1.3, dir, reach, 26.0, 1.0, 0.0, FIRE)
	p.look = "hellfire"
	p.scale_factor = 1.2
	p.on_end = func(at: Vector3) -> void:
		SpellFx.fire_blast(at, FIREBALL_RADIUS)
		for u in Game.find_units(at, FIREBALL_RADIUS, ability_can_hit):
			u.take_damage(dmg, self)


## Embrasement : les ennemis de la zone prennent feu pour `duration` secondes.
func _ignite(center: Vector3, tick: float, duration: float) -> void:
	SpellFx.flames(center, IGNITE_RADIUS * 0.6, FIRE, 0.3)
	for u in Game.find_units(center, IGNITE_RADIUS, ability_can_hit):
		set_ablaze(u, tick, duration)


## Met le feu à `u` : `tick` dégâts toutes les BURN_EVERY secondes pendant `duration` s.
## Une unité qui brûle déjà repart pour toute la durée.
func set_ablaze(u: Unit, tick: float, duration: float) -> void:
	_burns[u.get_instance_id()] = {"unit": u, "ticks": maxi(roundi(duration / BURN_EVERY), 1), "wait": BURN_EVERY, "dmg": tick}
	SpellFx.ignite(u, duration)


## Vrai si `u` se consume sous l'Embrasement de ce démon.
func is_ablaze(u: Unit) -> bool:
	return _burns.has(u.get_instance_id())


## Une bouffée du Souffle infernal : tout ennemi dans le cône devant lui est brûlé.
func _breath_tick(dir: Vector3, reach: float, dmg: float) -> void:
	if dead or is_stunned():
		return
	var cos_half := cos(deg_to_rad(BREATH_ANGLE * 0.5))
	for u in Game.find_units(global_position, reach + 2.0, ability_can_hit):
		var rel := u.global_position - global_position
		rel.y = 0.0
		var d := rel.length()
		if d > reach + u.radius:
			continue
		if d < radius + u.radius or rel.normalized().dot(dir) >= cos_half:
			u.take_damage(dmg, self)


## La colonne de lave jaillit : dégâts et étourdissement, puis la lave brûle et ralentit LAVA_TIME s.
func _erupt(center: Vector3, dmg: float, stun: float, tick: float) -> void:
	for u in Game.find_units(center, ERUPTION_RADIUS, ability_can_hit):
		u.take_damage(dmg, self)
		u.apply_stun(stun)
	SpellFx.flames(center, ERUPTION_RADIUS * 0.75, FIRE, LAVA_TIME)
	GroundZone.spawn(center, team, ERUPTION_RADIUS, LAVA_TIME, FIRE, func(z: GroundZone) -> void:
		for u in z.units_inside(ability_can_hit):
			u.take_damage(tick, self)
			u.apply_slow(0.3, 0.7))


func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	var held := enemy.is_stunned() or enemy.is_rooted()
	if can_cast_id("r") and d < 10.0 and (held or enemy.hp / enemy.max_hp < 0.6):
		cast_id("r", enemy.global_position if held else aim)
	if can_cast_id("e") and d < 7.0:
		cast_id("e", enemy.global_position)
	if can_cast_id("w") and d < 9.5 and not is_ablaze(enemy):
		cast_id("w", aim)
	if can_cast_id("q") and d < 12.0:
		cast_id("q", aim)


func bot_escape(threat: Hero, _home: Vector3) -> void:
	# Pas de sort de fuite : il fait payer la poursuite.
	var d := flat_distance(threat)
	if can_cast_id("w") and d < 9.0 and not is_ablaze(threat):
		cast_id("w", threat.global_position)
	elif can_cast_id("q") and d < 8.0:
		cast_id("q", threat.global_position)


func bot_farm(minion: Unit) -> void:
	if mana < max_mana * 0.6:
		return
	if can_cast_id("w") and flat_distance(minion) < 9.0 and randf() < 0.12:
		cast_id("w", minion.global_position)
	elif can_cast_id("e") and flat_distance(minion) < 6.0 and randf() < 0.08:
		cast_id("e", minion.global_position)


func bot_engage_range() -> float:
	return 12.0


func _build_visual() -> void:
	# Modèle maison (Blender, sources dans tools/demon) avec son propre squelette et ses propres
	# animations ; la traînée de flammes fait partie de l'animation de marche.
	DemonFx.tune()
	setup_model("demon/Demon", MODEL_SCALE, [], {
		"idle": "Repos",
		"move": "Marche",
		"attack": "Attaque",
		"death": "Mort",
		"fireball": "Sort_BouleDeFeu",
		"ignite": "Sort_Embrasement",
		"breath": "Sort_Souffle",
		"eruption": "Sort_Eruption",
		"channel": "Canalisation",
	})
