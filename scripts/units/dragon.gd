class_name Dragon
extends Hero
## Le Dragon : un jeune dragon émeraude, mage à distance, fragile, qui contrôle le terrain par le feu et le vent.
## Il vole en permanence, mais ce n'est qu'une allure : pour les règles il suit le sol comme tout le monde.
## Seul Plein ciel lui fait franchir les obstacles. Ses sorts gagnent en puissance avec sa mana maximale.
##  Q  Braise bondissante : une braise rebondit trois fois en ligne droite ; chaque rebond explose.
##  W  Bourrasque : un battement d'ailes, en cône, repousse et ralentit.
##  E  Plein ciel : prend de l'altitude (voir « Vol ») : survole tout et voit par-dessus la forêt.
##  R  Souffle du dragon : balaie de flammes une longue bande de terrain, qui brûle ensuite 4 s
##     (niveaux 6, 11 et 16).

const FIRE := Color(1.0, 0.5, 0.14)
const WIND := Color(0.8, 1.0, 0.88)
const MODEL_SCALE := 0.86

const EMBER_ANIM := 0.5
const EMBER_DELAY := 0.22     ## la braise quitte la gueule
const EMBER_HOPS := 3
const EMBER_STEP := 4.0       ## distance entre deux rebonds (m)
const EMBER_HOP_TIME := 0.24
const EMBER_RADIUS := 2.0
const EMBER_AGAIN := 0.5      ## part des dégâts sur une cible que la même braise a déjà touchée

const GUST_ANIM := 0.6
const GUST_DELAY := 0.24      ## les ailes se rabattent
const GUST_REACH := 7.5
const GUST_ANGLE := 75.0
const GUST_PUSH := 3.5

const FLIGHT_TIME := 2.5
const FLIGHT_LIFT := 4.2      ## altitude (m)
const LANDING_SPEED := 22.0   ## vitesse du retour vers le sol praticable le plus proche (m/s)

const BREATH_ANIM := 1.6
const BREATH_DELAY := 0.4     ## il s'élève et inspire
const BREATH_LENGTH := 16.0
const BREATH_WIDTH := 6.0
const BREATH_START := 1.5     ## début de la bande, devant lui
const BREATH_PARTS := 4       ## la bande s'embrase par tronçons successifs
const BREATH_PART_TIME := 0.2
const BURN_TIME := 4.0
const BURN_EVERY := 0.5

var flight_left := 0.0
var _landing: Tween = null
var _lift := 0.0              ## altitude affichée
var _ground_height := 0.0     ## `height` à son altitude ordinaire


func _init() -> void:
	super._init()
	display_name = "Dragon"
	color = Color(0.25, 0.8, 0.5)
	ranged = true
	attack_range = 6.5
	projectile_speed = 28.0
	base_hp = 500.0
	base_ad = 49.0
	base_armor = 18.0
	base_as = 0.64
	base_mana = 400.0
	base_ms = 6.3
	primary = "int"
	base_str = 15.0
	str_per_level = 1.6
	base_agi = 14.0
	agi_per_level = 1.3
	base_int = 25.0
	int_per_level = 2.8
	hp_per_level = 52.0
	armor_per_level = 2.4
	as_growth = 0.013
	mana_per_level = 11.4
	height = 5.2 # il vole : corps à 3 m du sol, cornes à 5 m (la barre de vie passe au-dessus)
	_ground_height = height
	bot_build = ["boots", "talisman", "encensoir", "errant", "codex", "ronces", "couronne", "scapulaire"]
	abilities = [
		{"id": "q", "name": "Braise bondissante", "desc": "Crache une braise qui rebondit 3 fois en ligne droite. Chaque rebond explose en zone ; une cible déjà touchée par la même braise subit moitié moins de dégâts.",
			"cd": 0.0, "range": EMBER_STEP * EMBER_HOPS + EMBER_RADIUS, "aim": "line", "width": EMBER_RADIUS * 2.0, "icon": "ember",
			"ranks": {"damage": [90, 155, 220, 285], "cooldown": [6.5, 6.0, 5.5, 5.0], "mana": [45, 50, 55, 60]},
			"scale": {"damage": {"lvl": 13.0, "sp": 0.9}},
			"tip": [["Dégâts par rebond", "damage", ""]]},
		{"id": "w", "name": "Bourrasque", "desc": "Un grand battement d'ailes balaie un cône devant lui : dégâts, repousse les ennemis et les ralentit pendant 1,5 s.",
			"cd": 0.0, "range": GUST_REACH, "aim": "cone", "angle": GUST_ANGLE, "icon": "gust",
			"ranks": {"damage": [55, 95, 135, 175], "slow": [0.3, 0.35, 0.4, 0.45], "cooldown": [14.0, 13.0, 12.0, 11.0], "mana": [60, 65, 70, 75]},
			"scale": {"damage": {"lvl": 8.0, "sp": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Ralentissement", "slow", "%"]]},
		{"id": "e", "name": "Plein ciel", "desc": "Prend de l'altitude pendant 2,5 s : il survole arbres, falaises et remparts et voit par-dessus la forêt. Il ne peut pas attaquer en vol, et tous peuvent le viser. Un étourdissement ou une immobilisation le fait redescendre.",
			"cd": 0.0, "range": 0.0, "aim": "self", "mobility": true, "icon": "soar",
			"ranks": {"cooldown": [24.0, 21.0, 18.0, 15.0], "mana": [70, 70, 70, 70]},
			"tip": []},
		{"id": "r", "name": "Souffle du dragon", "desc": "S'élève et balaie de flammes une bande de 16 m sur 6 : dégâts immédiats. Le sol brûle ensuite 4 s et blesse toutes les 0,5 s les ennemis qui y restent. Il ne bouge pas tant qu'il souffle ; un étourdissement l'interrompt.", "ult": true,
			"cd": 0.0, "range": BREATH_START + BREATH_LENGTH, "aim": "line", "width": BREATH_WIDTH, "icon": "dragonbreath",
			"ranks": {"damage": [230, 330, 430], "tick": [28, 42, 56], "cooldown": [100.0, 90.0, 80.0], "mana": [120, 150, 180]},
			"scale": {"damage": {"lvl": 20.0, "sp": 1.2}, "tick": {"lvl": 1.5, "sp": 0.1}},
			"tip": [["Dégâts du souffle", "damage", ""], ["Dégâts du sol en feu", "tick", ""]]},
	]
	# Braise d'abord, Bourrasque ensuite, Plein ciel en dernier.
	bot_skill_order = ["q", "w", "q", "e", "q", "r", "q", "w", "w", "w", "r", "e", "e", "e", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


## Puissance des sorts : croît avec la mana maximale (niveaux, Intelligence et objets de mana).
func spell_power() -> float:
	return 0.1 * max_mana


func _cast_ability(id: String, dir: Vector3, _dist: float, _point: Vector3) -> bool:
	match id:
		"q":
			anim("ember", EMBER_ANIM)
			busy_time = EMBER_DELAY + 0.08
			stop_moving()
			_after(EMBER_DELAY, _ember.bind(dir, spell_value("q", "damage")))
		"w":
			anim("gust", GUST_ANIM)
			busy_time = GUST_DELAY + 0.1
			stop_moving()
			_after(GUST_DELAY, _gust.bind(dir, spell_value("w", "damage"), spell_value("w", "slow")))
		"e":
			_take_off()
		"r":
			anim("breath", BREATH_ANIM)
			busy_time = BREATH_DELAY + BREATH_PARTS * BREATH_PART_TIME + 0.15
			stop_moving()
			_breathe(dir, spell_value("r", "damage"), spell_value("r", "tick"))
		_:
			return false
	return true


## Exécute `what` après `delay` s, au nom de l'équipe du Dragon (ses effets restent visibles des siens
## au-dessus de la forêt), s'il n'est pas mort ou étourdi entre-temps.
func _after(delay: float, what: Callable) -> void:
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if not dead and not is_stunned():
			_acting(what))


func _acting(what: Callable) -> void:
	var outer := NetEvents.actor_team
	NetEvents.actor_team = team
	what.call()
	NetEvents.actor_team = outer


# --- Sorts -------------------------------------------------------------------------------

func _ember(dir: Vector3, dmg: float) -> void:
	var from := global_position
	SpellFx.ember_bounce(from + Vector3(0, height * 0.65, 0) + dir * 1.4, from, dir, EMBER_STEP, EMBER_HOPS, EMBER_HOP_TIME, EMBER_RADIUS, FIRE)
	var hit := {}
	for k in EMBER_HOPS:
		# La braise une fois partie ne dépend plus de lui : elle rebondit même s'il est étourdi.
		get_tree().create_timer(EMBER_HOP_TIME * (k + 1), false).timeout.connect(
			_ember_blast.bind(from + dir * EMBER_STEP * (k + 1), dmg, hit))


func _ember_blast(at: Vector3, dmg: float, hit: Dictionary) -> void:
	for u in Game.find_units(at, EMBER_RADIUS, ability_can_hit):
		var key := u.get_instance_id()
		u.take_damage(dmg * (EMBER_AGAIN if hit.has(key) else 1.0), self)
		hit[key] = true


func _gust(dir: Vector3, dmg: float, slow: float) -> void:
	SpellFx.gust(global_position, dir, GUST_REACH, GUST_ANGLE, WIND)
	var cos_half := cos(deg_to_rad(GUST_ANGLE * 0.5))
	for u in Game.find_units(global_position, GUST_REACH, ability_can_hit):
		var rel := u.global_position - global_position
		rel.y = 0.0
		if rel.length() > radius + u.radius and rel.normalized().dot(dir) < cos_half:
			continue
		u.take_damage(dmg, self)
		u.apply_slow(slow, 1.5)
		u.knockback(rel if rel.length() > 0.1 else dir, GUST_PUSH, 0.25)


## Souffle : la bande s'embrase tronçon par tronçon. Interrompu, il ne brûle que ce qu'il a déjà atteint.
func _breathe(dir: Vector3, dmg: float, tick: float) -> void:
	var from := global_position
	SpellFx.strip_telegraph(from + dir * BREATH_START, dir, BREATH_LENGTH, BREATH_WIDTH, FIRE, BREATH_DELAY)
	_after(BREATH_DELAY - 0.05, func() -> void:
		SpellFx.dragon_jet(self, from + dir * BREATH_START, from + dir * (BREATH_START + BREATH_LENGTH), BREATH_PARTS * BREATH_PART_TIME + 0.1, FIRE))
	var hit := {}
	for k in BREATH_PARTS:
		_after(BREATH_DELAY + BREATH_PART_TIME * (k + 0.5), _scorch.bind(from, dir, k, dmg, tick, hit))


## Tronçon `k` de la bande : dégâts du souffle (une fois par cible), puis sol en feu pendant BURN_TIME s.
func _scorch(from: Vector3, dir: Vector3, k: int, dmg: float, tick: float, hit: Dictionary) -> void:
	var part := BREATH_LENGTH / BREATH_PARTS
	var center := from + dir * (BREATH_START + part * (k + 0.5))
	SpellFx.fire_strip(center, dir, part, BREATH_WIDTH, BURN_TIME, FIRE)
	for u in _units_in_part(center, dir, part):
		if not hit.has(u.get_instance_id()):
			hit[u.get_instance_id()] = true
			u.take_damage(dmg, self)
	# Zone sans marque au sol (couleur transparente) : fire_strip la montre. Sa première brûlure
	# attend BURN_EVERY s, et une unité à cheval sur deux tronçons ne brûle qu'une fois par passage.
	var born := Game.time
	GroundZone.spawn(center, team, 1.0, BURN_TIME + 0.05, Color(FIRE, 0.0), func(z: GroundZone) -> void:
		if Game.time - born < BURN_EVERY * 0.5:
			return
		for u in _units_in_part(z.global_position, dir, part):
			if Game.time - float(_burnt_at.get(u.get_instance_id(), -10.0)) >= BURN_EVERY * 0.8:
				_burnt_at[u.get_instance_id()] = Game.time
				u.take_damage(tick, self), BURN_EVERY)


var _burnt_at := {} ## unité -> instant de sa dernière brûlure par le sol en feu


## Ennemis dont le corps mord sur le tronçon de centre `center`, long de `length`.
func _units_in_part(center: Vector3, dir: Vector3, length: float) -> Array[Unit]:
	var side := Vector3(dir.z, 0, -dir.x)
	return Game.find_units(center, Vector2(length, BREATH_WIDTH).length() * 0.5, func(u: Unit) -> bool:
		if not ability_can_hit(u):
			return false
		var rel := u.global_position - center
		return absf(rel.dot(dir)) <= length * 0.5 + u.radius and absf(rel.dot(side)) <= BREATH_WIDTH * 0.5 + u.radius)


# --- Vol (Plein ciel) --------------------------------------------------------------------
# En altitude (`aloft`, diffusé aux clients), le Dragon va tout droit sans maillage ni collisions, voit
# par-dessus les obstacles et se voit de même (voir FogOfWar). À la fin il rejoint le sol praticable le plus proche.

func _take_off() -> void:
	if _landing != null and _landing.is_valid():
		_landing.kill()
	aloft = true
	flight_left = FLIGHT_TIME
	anim("takeoff", 0.45)
	SpellFx.wing_dust(global_position, WIND)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not simulated or not aloft:
		return
	flight_left -= delta
	if flight_left <= 0.0 or is_rooted():
		_land()


func _land() -> void:
	if not aloft:
		return
	aloft = false
	flight_left = 0.0
	var goal := move_goal
	var going := moving
	var dest := Game.snap_to_nav(global_position)
	var gap := flat_dist_to(dest)
	stop_moving()
	if gap > 0.05:
		var t := clampf(gap / LANDING_SPEED, 0.12, 0.6)
		busy_time = maxf(busy_time, t)
		_landing = create_tween()
		_landing.tween_property(self, "global_position", dest, t).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_acting(func() -> void: SpellFx.wing_dust(dest, WIND))
	if going and not is_rooted():
		_set_move(Game.snap_to_nav(goal)) # il poursuit sa route à terre


func ability_engaged(slot: int) -> bool:
	return slot == 2 and aloft


func command_move(pos: Vector3) -> void:
	if not aloft:
		super.command_move(pos)
		return
	target = null
	attack_moving = false
	_set_move(pos)


func _set_move(pos: Vector3) -> void:
	if not aloft:
		super._set_move(pos)
		return
	var edge := Game.MAP_HALF - 2.0
	move_goal = Vector3(clampf(pos.x, -edge, edge), 0.0, clampf(pos.z, -edge, edge))
	moving = true


func _process_movement(delta: float) -> void:
	if not aloft:
		super._process_movement(delta)
		return
	agent.velocity = Vector3.ZERO
	_real_speed = 0.0
	if not moving:
		return
	var to := move_goal - global_position
	to.y = 0.0
	var step := minf(get_move_speed() * delta, to.length())
	if to.length() < 0.1:
		moving = false
		return
	global_position += to.normalized() * step
	_real_speed = step / maxf(delta, 0.0001)
	face(move_goal)


func _on_velocity_computed(safe: Vector3) -> void:
	if not aloft:
		super._on_velocity_computed(safe)


## En vol il n'attaque pas : il suit sa cible et la frappera une fois posé.
func _process_combat(delta: float) -> void:
	if not aloft:
		super._process_combat(delta)
		return
	if target == null:
		return
	if not is_valid_target(target) or not can_see(target):
		target = null
	elif flat_distance(target) > attack_range + radius + target.radius:
		_set_move(target.global_position)
	elif moving:
		stop_moving()


func knockback(dir: Vector3, dist: float, duration := 0.2) -> void:
	_land()
	if _landing != null and _landing.is_valid():
		_landing.kill()
	super.knockback(dir, dist, duration)


func start_recall() -> void:
	if not aloft:
		super.start_recall()


func _on_death() -> void:
	if aloft:
		aloft = false
		flight_left = 0.0
		global_position = Game.snap_to_nav(global_position)
	super._on_death()


func respawn() -> void:
	if _landing != null and _landing.is_valid():
		_landing.kill()
	super.respawn()


# --- Visuel ------------------------------------------------------------------------------

## Altitude du modèle (hôte et clients). `height` la suit : barre de vie, clic et projectiles visent
## le Dragon là où on le voit.
func _process(delta: float) -> void:
	var goal := FLIGHT_LIFT if aloft and not dead else 0.0
	if is_equal_approx(_lift, goal):
		return
	_lift = move_toward(lerpf(_lift, goal, 1.0 - exp(-9.0 * delta)), goal, delta * 1.5)
	height = _ground_height + _lift
	if model != null:
		model.position.y = _lift / visual_scale


func _projectile_look() -> String:
	return "orb"


func _projectile_color() -> Color:
	return FIRE


func _build_visual() -> void:
	# Modèle maison (Blender, sources dans tools/dragon), avec son squelette et ses animations.
	setup_model("dragon/Dragon", MODEL_SCALE, [], {
		"idle": "Idle",
		"move": "Fly",
		"attack": "Attack",
		"death": "Death",
		"ember": "Spell_Ember",
		"gust": "Spell_Gust",
		"takeoff": "Takeoff",
		"breath": "Spell_Breath",
		"channel": "Channel",
	})
	model.get_slot("Sort_Bouche") # point d'accroche créé d'avance : le souffle en part


# --- IA ----------------------------------------------------------------------------------

func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	var held := enemy.is_rooted() or enemy.slow_time > 0.4
	if can_cast_id("r") and d < 14.0 and (held or enemy.hp / enemy.max_hp < 0.55):
		cast_id("r", enemy.global_position if enemy.is_rooted() else aim)
	if can_cast_id("q") and d < 13.0:
		cast_id("q", aim)
	if can_cast_id("w") and d < 6.0:
		cast_id("w", enemy.global_position)


func bot_escape(threat: Hero, _home: Vector3) -> void:
	if can_cast_id("w") and flat_distance(threat) < 6.0:
		cast_id("w", threat.global_position)
	if can_cast_id("e") and flat_distance(threat) < 11.0:
		cast_id("e", global_position)


func bot_farm(minion: Unit) -> void:
	if mana > max_mana * 0.7 and can_cast_id("q") and flat_distance(minion) < 12.0 and randf() < 0.15:
		cast_id("q", minion.global_position)
