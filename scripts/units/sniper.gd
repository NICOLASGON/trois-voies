class_name Sniper
extends Hero
## Le Sniper : tireur embusqué en tenue de camouflage, fragile de près, redoutable de loin.
##  Inné  Ghillie : près d'un arbre, il devient invisible après 2 s sans tirer ni lancer de sort
##                  offensif ; il peut longer la forêt sans se montrer.
##  Q  Claymore : pose une grosse mine invisible pour l'adversaire, dont le laser regarde dans le
##                sens de la visée ; elle explose dès qu'un héros ou un monstre ennemi coupe le
##                laser ou s'approche : dégâts de zone et ralentissement.
##  W  À plat ventre : s'allonge pour tirer bien plus loin, sans pouvoir se déplacer ; relancer le sort
##                     ou ordonner un déplacement le relève.
##  E  Tir ajusté (passif) : chaque tir a une chance de frapper bien plus fort et de ralentir ;
##                           la chance grandit à chaque tir ordinaire, puis retombe.
##  R  Ligne de mire : verrouille un héros ennemi au laser, puis tire une balle à très longue
##                     portée. Le premier héros ennemi qui se tient sur le laser prend la balle à
##                     sa place (niveaux 6, 11 et 16).

const MODEL_SCALE := 0.86
const ANIM_SOURCE := "res://assets/characters/Rogue_Hooded.glb"
const BASE_RANGE := 8.5 ## la plus longue portée de base du jeu, juste sous celle des tours (9 m)
const TRACER := Color(1.0, 0.9, 0.55)
const HOT := Color(1.0, 0.55, 0.2)
const LASER := Color(1.0, 0.16, 0.1)

## Bouche du fusil dans le repère du corps (modèle en joue debout, puis couché).
const MUZZLE_STAND := Vector3(-0.38, 0.92, 1.79) * MODEL_SCALE
const MUZZLE_PRONE := Vector3(-0.10, 0.32, 2.39) * MODEL_SCALE
## Le coup part quand l'animation de tir le montre, pas à son premier instant.
const STAND_FIRE_POINT := 0.25 ## part de la durée de l'animation debout
const PRONE_FIRE_DELAY := 0.06

const CAMO_RANGE := 3.0 ## distance aux arbres en deçà de laquelle le ghillie agit (m)
const CAMO_DELAY := 2.0 ## temps près des arbres, sans tirer, avant de disparaître (s)

const PLANT_DELAY := 0.3
const PRONE_IN_TIME := 0.5
# Réglages de l'IA (voir bot_fight)
const BOT_KEEP_MARGIN := 1.5 ## marge au-delà de la portée d'attaque de l'adversaire (m)
const BOT_KEEP_MIN := 5.5 ## distance à tenir face à un héros de mêlée (m)
const BOT_KITE_RETURN := 0.3 ## temps avant le prochain tir en deçà duquel on s'arrête pour viser (s)
const BOT_LOCK_SAFE := 6.0 ## pas de visée de la Ligne de mire avec un héros ennemi plus près (m)
const BOT_MINE_CALM := 14.0 ## pas de mine de garde avec un héros ennemi plus près (m)
const BOT_MINE_SPACING := 12.0 ## une seule mine de garde dans ce rayon (m)
const PRONE_OUT_TIME := 0.45
const PRECISE_SLOW_TIME := 1.5

const LOCK_SNAP := 4.0 ## le verrou prend le héros ennemi le plus proche du curseur, dans ce rayon
const LOCK_LEASH := 1.25 ## la cible rompt le verrou en sortant de cette part de la portée
const LOCK_REFUND := 0.3 ## part de la recharge gardée quand la cible échappe au verrou
const BULLET_SPEED := 110.0

var claymores: Array[Claymore] = []

var _camo_t := 0.0
var _shots := 0 ## tirs ordinaires depuis le dernier tir ajusté
var _lock_target: Hero = null
var _lock_left := 0.0
var _prone_shown := false
var _range_ring: MeshInstance3D
var _prone_lag := 0.0


func _init() -> void:
	super._init()
	display_name = "Sniper"
	color = Color(0.5, 0.58, 0.3)
	ranged = true
	attack_range = BASE_RANGE
	projectile_speed = 70.0
	base_hp = 540.0
	base_ad = 62.0
	base_armor = 19.0
	base_as = 0.6
	base_mana = 290.0
	base_ms = 6.4
	primary = "agi"
	base_str = 16.0
	str_per_level = 1.7
	base_agi = 24.0
	agi_per_level = 3.5
	base_int = 15.0
	int_per_level = 1.6
	hp_per_level = 50.0
	armor_per_level = 1.9
	as_growth = 0.011
	mana_per_level = 16.0
	bot_build = ["boots", "bandeau", "croc", "errant", "masque", "jumelles", "blade", "cape"]
	innate = {"name": "Ghillie", "icon": "ghillie",
		"desc": "Près d'un arbre, le Sniper devient invisible après 2 s sans tirer ni lancer de sort offensif. Il peut longer la forêt sans se montrer. Tours, donjons et cierges de vérité révèlent l'invisible."}
	abilities = [
		{"id": "q", "name": "Claymore", "desc": "Pose une grosse mine invisible pour l'adversaire, tournée dans le sens de la visée. Armée en 1 s, elle explose dès qu'un héros ou un monstre ennemi coupe son laser, long de près de 9 m, ou s'approche d'elle : dégâts et ralentissement de 2 s à tous les ennemis autour de la mine et le long du laser. La poser ne rompt pas le camouflage.",
			"cd": 0.0, "range": 7.0, "aim": "area", "radius": 3.0, "icon": "claymore", "stealth": true,
			"ranks": {"damage": [90, 150, 210, 270], "slow": [0.3, 0.35, 0.4, 0.45], "count": [2, 3, 3, 4], "cooldown": [13.0, 12.0, 11.0, 10.0], "mana": [50, 55, 60, 65]},
			"scale": {"damage": {"lvl": 12.0, "ad": 0.4}},
			"tip": [["Dégâts", "damage", ""], ["Ralentissement", "slow", "%"], ["Mines au plus", "count", ""]]},
		{"id": "w", "name": "À plat ventre", "desc": "S'allonge derrière son fusil : la portée de ses attaques grandit énormément, jusqu'à dépasser sa propre vue (il lui faut alors les yeux d'un allié), mais il ne se déplace plus et ne poursuit pas une cible qui sort de portée. Relancer le sort ou ordonner un déplacement le relève. Contre un bâtiment, la portée reste celle d'un tir debout : il ne le frappe que de là où une tour peut riposter. S'allonger ne rompt pas le camouflage.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "prone", "stealth": true,
			"ranks": {"reach": [5.0, 7.0, 9.0, 11.0], "cooldown": [6.0, 6.0, 6.0, 6.0], "mana": [0, 0, 0, 0]},
			"tip": [["Portée en plus", "reach", "m"]]},
		{"id": "e", "name": "Tir ajusté", "desc": "Chaque tir a une chance d'être un tir ajusté : dégâts en plus et ralentissement de 1,5 s. La chance grandit à chaque tir ordinaire et retombe à sa base après un tir ajusté. Sans effet sur les bâtiments.",
			"cd": 0.0, "range": 0.0, "aim": "self", "icon": "crosshair", "passive": true,
			"ranks": {"chance": [0.08, 0.1, 0.12, 0.14], "growth": [0.04, 0.05, 0.06, 0.07], "bonus": [40, 70, 100, 130], "slow": [0.25, 0.3, 0.35, 0.4], "cooldown": [0.0, 0.0, 0.0, 0.0], "mana": [0, 0, 0, 0]},
			"scale": {"bonus": {"lvl": 5.0, "ad": 0.5}},
			"tip": [["Chance de base", "chance", "%"], ["Gain par tir", "growth", "+%"], ["Dégâts en plus", "bonus", ""], ["Ralentissement", "slow", "%"]]},
		{"id": "r", "name": "Ligne de mire", "desc": "Verrouille au laser le héros ennemi en vue le plus proche du curseur, puis tire une balle à très longue portée. Le premier héros ennemi qui se tient sur le laser prend la balle à sa place. Une fois verrouillée, la cible reste visée même si elle disparaît dans le brouillard ; le verrou ne saute que si elle s'éloigne trop.", "ult": true,
			"cd": 0.0, "range": 28.0, "aim": "area", "radius": LOCK_SNAP, "icon": "laser",
			"ranks": {"damage": [340, 480, 620], "range": [28.0, 34.0, 40.0], "lock": [1.8, 1.6, 1.4], "cooldown": [90.0, 80.0, 70.0], "mana": [100, 125, 150]},
			"scale": {"damage": {"lvl": 22.0, "ad": 1.3}},
			"tip": [["Dégâts", "damage", ""], ["Portée", "range", "m"], ["Visée", "lock", "s"]]},
	]
	# Tir ajusté d'abord (dégâts soutenus), la position couchée ensuite, les mines en dernier.
	bot_skill_order = ["e", "w", "e", "q", "e", "r", "e", "w", "w", "w", "r", "q", "q", "q", "s",
		"r", "s", "s", "s", "s", "s", "s", "s", "s", "s"]


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not simulated:
		return
	attack_range = _reach_on(target)
	_tick_camouflage(delta)
	_tick_lock(delta)
	_note_chance()


## Position couchée : le visuel suit l'état. Sur l'hôte il change avec le sort ; chez un client,
## l'animation diffusée le règle (voir puppet_anim), et l'état reçu rattrape un événement manqué.
func _process(delta: float) -> void:
	_update_range_ring()
	if prone == _prone_shown:
		_prone_lag = 0.0
		return
	_prone_lag += delta
	if simulated or _prone_lag > 0.35:
		_show_prone(prone)


## Cercle de portée au sol, tant qu'il est couché. Seul son joueur le voit : montré aux autres,
## il trahirait un tireur camouflé.
func _update_range_ring() -> void:
	if not prone or dead or Game.local_hero != self:
		if _range_ring != null:
			_range_ring.visible = false
		return
	if _range_ring == null:
		_range_ring = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(2.0, 2.0)
		_range_ring.mesh = plane
		var m := ShaderMaterial.new()
		m.shader = AimIndicator.AIM_SHADER
		m.set_shader_parameter("mode", 3) # anneau de portée, comme celui de la visée des sorts
		m.set_shader_parameter("tint", color.lerp(Color(1, 1, 1), 0.3))
		_range_ring.material_override = m
		_range_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range_ring.position.y = 0.14
		add_child(_range_ring)
	# Portée calculée ici (attack_range n'est pas diffusé aux clients), gabarit du tireur compris.
	var reach := BASE_RANGE + spell_value("w", "reach") + radius
	_range_ring.visible = true
	_range_ring.scale = Vector3(reach, 1.0, reach)
	(_range_ring.material_override as ShaderMaterial).set_shader_parameter("size", Vector2(reach, reach))


# --- Ghillie (don inné) --------------------------------------------------------

func innate_active() -> bool:
	return stealth


func _tick_camouflage(delta: float) -> void:
	if dead or JungleLayout.tree_dist.is_empty():
		_camo_t = 0.0
		return
	var covered := JungleLayout.tree_distance(global_position.x, global_position.z) <= CAMO_RANGE
	if not covered or _lock_target != null:
		_camo_t = 0.0
		if stealth and stealth_time <= 0.0:
			stealth = false # il a quitté le couvert des arbres
		return
	_camo_t += delta
	if _camo_t >= CAMO_DELAY and not stealth:
		stealth = true
		stealth_time = 0.0
		ambush_bonus = 0.0


## Tirer ou lancer un sort offensif le montre : le délai du camouflage repart de zéro.
func break_stealth() -> void:
	super.break_stealth()
	_camo_t = 0.0


func _on_attack_start() -> void:
	_camo_t = 0.0
	super._on_attack_start()


# --- Sorts ---------------------------------------------------------------------

func _cast_ability(id: String, dir: Vector3, dist: float, point: Vector3) -> bool:
	match id:
		"q":
			var pos := Game.snap_to_nav(global_position + dir * minf(dist, spell_value("q", "range")))
			stop_moving()
			if prone:
				busy_time = 0.2 # couché, il la glisse devant lui sans se relever
			else:
				anim("plant", 0.6)
				busy_time = 0.45
			get_tree().create_timer(PLANT_DELAY if not prone else 0.1, false).timeout.connect(
				_plant.bind(pos, atan2(dir.x, dir.z), spell_value("q", "damage"), float(abilities[ability_index("q")].radius), spell_value("q", "slow")))
		"w":
			if prone:
				_stand_up(false)
			else:
				_lie_down()
		"r":
			var victim := _lock_candidate(point if dist > 0.01 else global_position, spell_value("r", "range"))
			if victim == null:
				owner_text(global_position + Vector3(0, 1.0, 0), "Aucune cible à verrouiller", Color(1.0, 0.8, 0.5))
				return false
			_begin_lock(victim)
		_:
			return false
	return true


# --- Q : claymore ----------------------------------------------------------------

func _plant(pos: Vector3, yaw: float, dmg: float, radius: float, slow: float) -> void:
	if dead:
		return
	for i in range(claymores.size() - 1, -1, -1):
		if not is_instance_valid(claymores[i]) or claymores[i].is_queued_for_deletion():
			claymores.remove_at(i)
	while claymores.size() >= int(spell_value("q", "count")):
		claymores.pop_front().queue_free()
	claymores.append(Claymore.plant(self, pos, yaw, dmg, radius, slow))


# --- W : à plat ventre -------------------------------------------------------------

func ability_engaged(slot: int) -> bool:
	return prone and slot == ability_index("w")


func _lie_down() -> void:
	stop_moving()
	attack_moving = false
	prone = true
	_show_prone(true)
	anim("prone_in", PRONE_IN_TIME)
	busy_time = PRONE_IN_TIME


## `instant` : sans l'animation ni le temps de se relever (mort, rappel).
func _stand_up(instant: bool) -> void:
	if not prone:
		return
	prone = false
	_show_prone(false)
	if not instant:
		anim("prone_out", PRONE_OUT_TIME)
		busy_time = maxf(busy_time, PRONE_OUT_TIME)


func _show_prone(on: bool) -> void:
	_prone_shown = on
	_prone_lag = 0.0
	if model != null:
		model.roles["idle"] = "Prone_Idle" if on else "Rifle_Idle"


## Couché, un joueur ne poursuit jamais sa cible : si elle sort de portée, il la lâche et reste
## allongé, prêt à tirer sur le prochain ennemi à portée. Seuls un ordre de déplacement ou le sort
## le relèvent. L'IA, elle, se relève pour suivre sa cible : c'est sa façon de donner l'ordre.
func _process_combat(delta: float) -> void:
	attack_range = _reach_on(target) # avant tout tir : la cible a pu changer dans cette image
	if prone and is_human() and target != null and is_valid_target(target) \
			and flat_distance(target) > attack_range + radius + target.radius:
		if not _auto_acquired:
			owner_text(global_position + Vector3(0, 1.0, 0), "Bâtiment hors de portée" if _is_building(target) else "Hors de portée",
				Color(1.0, 0.8, 0.5))
		target = null
		_auto_acquired = false
		return
	super._process_combat(delta)


static func _is_building(u: Variant) -> bool:
	return is_instance_valid(u) and u is Unit and (u.kind == Kind.TOWER or u.kind == Kind.NEXUS)


## Portée d'attaque contre `u`. Un bâtiment ne se frappe que de là où il peut riposter : contre lui
## la portée reste celle d'un tir debout, sous celle des tours, même couché.
func _reach_on(u: Variant) -> float:
	if _is_building(u):
		return minf(BASE_RANGE, u.attack_range) if u.attack_range > 0.0 else BASE_RANGE
	return BASE_RANGE + (spell_value("w", "reach") if prone else 0.0)


## À l'arrêt, il ne prend pas d'office un bâtiment qu'il n'a pas le droit de frapper de là où il est.
func _auto_target_filter(u: Unit) -> bool:
	return super._auto_target_filter(u) and (not _is_building(u) or flat_distance(u) <= _reach_on(u) + radius + u.radius)


## Tout ordre de déplacement (le joueur, l'IA) le relève d'abord ; pendant la visée de la Ligne de
## mire, il reste en place.
func _set_move(pos: Vector3) -> void:
	if prone:
		if _lock_target != null:
			return
		_stand_up(false)
	super._set_move(pos)


func start_recall() -> void:
	if not dead and recall_left <= 0.0 and busy_time <= 0.0:
		_stand_up(true)
	super.start_recall()


func puppet_anim(role: String, duration: float) -> void:
	match role:
		"prone_in":
			_show_prone(true)
		"prone_out":
			_show_prone(false)
	super.puppet_anim(role, duration)


# --- Attaques de base et E : tir ajusté -----------------------------------------------

## Chance que le prochain tir soit un tir ajusté.
func precise_chance() -> float:
	if rank_of(ability_index("e")) < 1:
		return 0.0
	return minf(spell_value("e", "chance") + spell_value("e", "growth") * _shots, 1.0)


func ability_badge(slot: int) -> String:
	if slot != ability_index("e") or not buffs.has("aim"):
		return ""
	return "%d %%" % roundi(float(buffs.aim[0]) * 100.0)


## La chance en cours voyage avec les bonus du héros : son joueur la lit sur l'alvéole du sort,
## en solo comme en réseau.
func _note_chance() -> void:
	var c := precise_chance()
	if c <= 0.0:
		buffs.erase("aim")
	elif not buffs.has("aim") or not is_equal_approx(float(buffs.aim[0]), c):
		buffs["aim"] = [c, INF]


func demo_passive(dummy: Hero) -> void:
	_shots = 1000 # un tir ajusté à coup sûr
	face(dummy.global_position)
	_attack(dummy)


func _attack(t: Unit) -> void:
	attack_cooldown = 1.0 / get_attack_speed()
	var duration := minf(0.75, 0.9 / get_attack_speed())
	anim("prone_attack" if prone else "attack", duration)
	var precise := false
	if t.kind == Kind.HERO or t.kind == Kind.MINION or t.kind == Kind.MONSTER:
		precise = randf() < precise_chance()
		if rank_of(ability_index("e")) >= 1:
			_shots = 0 if precise else _shots + 1
	var delay := PRONE_FIRE_DELAY if prone else duration * STAND_FIRE_POINT
	get_tree().create_timer(delay, false).timeout.connect(_fire.bind(t, precise))


## Le coup part. `t` sans type : la cible a pu être libérée entre-temps.
func _fire(t, precise: bool) -> void:
	if dead or stun_time > 0.0 or not is_instance_valid(t) or (t as Unit).dead:
		return
	var victim := t as Unit
	var from := _muzzle()
	var shot := Projectile.spawn_homing(self, victim, get_attack_damage(), projectile_speed, HOT if precise else TRACER)
	shot.global_position = from
	shot.is_attack = true
	shot.look = "bullet"
	if not precise:
		return
	shot.scale_factor = 1.8
	var bonus := spell_value("e", "bonus")
	var slow := spell_value("e", "slow")
	shot.on_hit = func(u: Unit) -> void: _precise_hit(u, bonus, slow)
	var to := victim.global_position + Vector3(0, victim.height * 0.6, 0) - from
	NetEvents.if_seen(self, func() -> void: SpellFx.muzzle(from, to.normalized(), HOT))


func _precise_hit(u: Unit, bonus: float, slow: float) -> void:
	if not is_instance_valid(u) or u.dead:
		return
	damage_kind = DamageKind.PROC # ces dégâts ne redéclenchent ni bonus ni effets
	u.take_damage(bonus, self)
	damage_kind = DamageKind.SPELL
	u.apply_slow(slow, PRECISE_SLOW_TIME)
	NetEvents.if_seen(u, func() -> void:
		Effects.floating_text(u.global_position + Vector3(0, u.height * 0.3, 0), "Tir ajusté !", HOT)
		Effects.burst(u.global_position + Vector3(0, u.height * 0.6, 0), HOT, 1.3))


func _muzzle_local() -> Vector3:
	return MUZZLE_PRONE if prone else MUZZLE_STAND


func _muzzle() -> Vector3:
	if body == null:
		return global_position + Vector3(0, 1.3, 0)
	return body.global_transform * _muzzle_local()


func _projectile_color() -> Color:
	return TRACER


# --- R : ligne de mire -------------------------------------------------------------

## Héros ennemi en vue le plus proche de `point`, à portée.
func _lock_candidate(point: Vector3, reach: float) -> Hero:
	var best: Hero = null
	var best_d := INF
	for h in Game.heroes:
		if h.team == team or not is_valid_target(h) or not h.visible_to[team]:
			continue
		if flat_distance(h) > reach + radius + h.radius:
			continue
		var d := Vector2(h.global_position.x - point.x, h.global_position.z - point.z).length()
		if d <= LOCK_SNAP + h.radius and d < best_d:
			best_d = d
			best = h
	return best


func _begin_lock(victim: Hero) -> void:
	_lock_target = victim
	_lock_left = spell_value("r", "lock")
	busy_time = _lock_left + 0.3
	stop_moving()
	face(victim.global_position)
	anim_channel("prone_aim" if prone else "aim")
	var local := _muzzle_local()
	SpellFx.laser_sight(victim, self, _muzzle(), local, LASER, _lock_left)
	Effects.floating_text(victim.global_position + Vector3(0, victim.height * 0.4, 0), "Verrouillé", LASER)


func _tick_lock(delta: float) -> void:
	if _lock_target == null:
		return
	var t := _lock_target
	if dead or stun_time > 0.0:
		_break_lock(false) # interrompu : la recharge est perdue
		return
	if not is_instance_valid(t) or t.dead or not t.targetable or t.invulnerable \
			or flat_distance(t) > spell_value("r", "range") * LOCK_LEASH + radius + t.radius:
		_break_lock(true)
		return
	# Une cible verrouillée le reste jusqu'au tir, même si elle disparaît dans le brouillard.
	face(t.global_position)
	_lock_left -= delta
	if _lock_left <= 0.0:
		_shoot_lock()


## La visée est rompue. `escaped` : la cible s'est dérobée, la recharge est en grande partie rendue.
func _break_lock(escaped: bool) -> void:
	var t := _lock_target
	_lock_target = null
	if is_instance_valid(t):
		SpellFx.laser_stop(t)
	if dead:
		return
	anim_stop()
	busy_time = minf(busy_time, 0.15)
	if escaped:
		var a := abilities[ability_index("r")]
		a.cd = minf(float(a.cd), float(a.cooldown) * Game.PACE_COOLDOWN * LOCK_REFUND)
		owner_text(global_position + Vector3(0, 1.0, 0), "Cible perdue", Color(1.0, 0.8, 0.5))


func _shoot_lock() -> void:
	var t := _lock_target
	_lock_target = null
	SpellFx.laser_stop(t)
	anim_stop()
	anim("prone_attack" if prone else "attack", 0.5)
	busy_time = 0.4
	var from := _muzzle()
	var to := t.global_position + Vector3(0, t.height * 0.6, 0) - from
	SpellFx.muzzle(from, to.normalized(), LASER.lerp(Color(1.0, 0.85, 0.5), 0.5))
	# Un ennemi collé au canon, entre le tireur et la bouche du fusil, prend la balle lui aussi.
	var close := Projectile.first_hero_between(global_position, from, team, t, LaserSight.HALF_WIDTH)
	var p := Projectile.spawn_homing(self, close if close != null else t, spell_value("r", "damage"), BULLET_SPEED, LASER)
	p.global_position = from
	p.look = "bullet"
	p.scale_factor = 3.0
	p.width = LaserSight.HALF_WIDTH * 2.0
	p.interceptable = true
	p.on_hit = func(u: Unit) -> void:
		var at := u.global_position + Vector3(0, u.height * 0.6, 0)
		Effects.burst(at, LASER, 2.2)
		SpellFx.stars(at, 0.8, LASER, 0.2)
		if u != t:
			Effects.floating_text(u.global_position + Vector3(0, u.height * 0.4, 0), "Intercepté !", Color(1.0, 0.85, 0.5))


# --- Mort et réapparition ------------------------------------------------------------

func _on_death() -> void:
	if _lock_target != null:
		_break_lock(false)
	_stand_up(true)
	super._on_death()


# --- IA ------------------------------------------------------------------------------

## L'IA joue le Sniper sur sa portée : elle garde l'adversaire à distance en reculant entre deux
## tirs, ne se couche que hors d'atteinte, mine le chemin de qui la charge et garde sa balle à
## longue portée pour une cible blessée.
func bot_fight(enemy: Hero, d: float, aim: Vector3) -> void:
	if _lock_target != null:
		return
	var contact := radius + enemy.radius
	var stand_reach := BASE_RANGE + contact
	# Distance à tenir : hors de la portée d'attaque de l'adversaire, sans sortir de la nôtre.
	var keep := clampf(enemy.attack_range + contact + BOT_KEEP_MARGIN, BOT_KEEP_MIN, stand_reach - 1.0)
	var hp_ratio := enemy.hp / enemy.max_hp
	if can_cast_id("r") and d > maxf(keep, 6.0) and d < spell_value("r", "range") - 2.0 \
			and (hp_ratio < 0.5 or enemy.is_rooted() or _bot_lock_kills(enemy)):
		cast_id("r", enemy.global_position)
		return
	var away := global_position - enemy.global_position
	away.y = 0.0
	var approach := -enemy.velocity.dot(away.normalized()) if away.length() > 0.1 else 0.0
	var flee := _bot_flee_dir(away)
	if can_cast_id("q"):
		if d < 7.0 and (not enemy.ranged or approach > 2.0):
			# Il nous charge : une mine sur notre route de repli, laser dans le sens de la fuite.
			# Elle explose quand il la dépasse.
			cast_id("q", global_position + flee * 1.5)
		elif enemy.ranged and d < 9.5 and approach < 2.0:
			# Il tire à distance sans bouger : une mine à nos pieds, laser pointé sur lui.
			cast_id("q", global_position.lerp(aim, 0.25))
	# Entre deux tirs, on recule dès qu'il entre dans la distance à tenir (le coup parti d'abord).
	if d < keep and busy_time <= 0.0 and attack_cooldown > BOT_KITE_RETURN:
		var since := 1.0 / get_attack_speed() - attack_cooldown
		var fire_delay := PRONE_FIRE_DELAY if prone else minf(0.75, 0.9 / get_attack_speed()) * STAND_FIRE_POINT
		var dest := Game.snap_to_nav(global_position + flee * 3.5)
		if since > fire_delay + 0.05 and flat_dist_to(dest) > 1.5:
			target = null
			move_to(dest) # un ordre de déplacement le relève s'il était couché
			return
	# Couché seulement quand la cible est hors de la portée debout et que personne n'est sur nous.
	var prone_reach := stand_reach + spell_value("w", "reach")
	if not prone and can_cast_id("w") and d > stand_reach + 0.3 and d < prone_reach - 0.5 and approach < 3.0 \
			and _bot_foe_within(keep + 2.0) == null:
		cast_id("w", global_position)


## Sens de la fuite : à l'opposé de l'adversaire, infléchi vers notre base (jamais vers la sienne).
func _bot_flee_dir(away: Vector3) -> Vector3:
	var home := Game.church_front(team) - global_position
	home.y = 0.0
	var dir := away.normalized() + home.normalized() * 0.6
	return dir.normalized() if dir.length() > 0.1 else home.normalized()


## Héros ennemi en vue le plus proche, à moins de `reach` mètres, ou null.
func _bot_foe_within(reach: float) -> Hero:
	return Game.closest_unit(global_position, reach, func(u: Unit) -> bool:
		return u.kind == Kind.HERO and u.team != team and is_valid_target(u) and u.visible_to[team]) as Hero


## La balle de la Ligne de mire achève-t-elle `h` ? (armure comptée, avec une marge)
func _bot_lock_kills(h: Hero) -> bool:
	var dealt := spell_value("r", "damage") * 100.0 / (100.0 + maxf(h.armor, 0.0))
	return h.hp + h.shield <= dealt * 0.9


## Hors du combat rapproché : la balle à très longue portée sur un héros ennemi en vue qu'elle achève.
## Rien tant qu'un adversaire est assez près pour nous tomber dessus pendant la visée.
func bot_opportunity() -> bool:
	if _lock_target != null:
		return true # en pleine visée : on ne bouge pas
	if not can_cast_id("r") or _bot_foe_within(BOT_LOCK_SAFE) != null:
		return false
	var reach := spell_value("r", "range") - 2.0
	var best: Hero = null
	for h in Game.heroes:
		if h.team == team or not is_valid_target(h) or not h.visible_to[team]:
			continue
		if flat_distance(h) > reach or not _bot_lock_kills(h):
			continue
		if best == null or h.hp < best.hp:
			best = h
	return best != null and cast_id("r", best.global_position)


func bot_escape(threat: Hero, home: Vector3) -> void:
	if can_cast_id("q") and flat_distance(threat) < 9.0:
		cast_id("q", global_position + (home - global_position).normalized() * 1.5)


## Voie tranquille et mana en réserve : une mine en avant, laser vers la vague adverse, garde
## l'approche. Une seule à la fois près de soi ; les autres restent pour le combat.
func bot_farm(minion: Unit) -> void:
	if mana < max_mana * 0.6 or not can_cast_id("q") or _bot_foe_within(BOT_MINE_CALM) != null:
		return
	for c in claymores:
		if is_instance_valid(c) and not c.sprung and flat_distance(c) < BOT_MINE_SPACING:
			return
	var fwd := minion.global_position - global_position
	fwd.y = 0.0
	if fwd.length() > 1.0:
		cast_id("q", global_position + fwd.normalized() * 2.5)


## Fragile et sans échappatoire : il se replie plus tôt que les autres, et ne laisse pas un
## adversaire plus fort entrer dans la distance d'une charge.
func bot_retreat_hp() -> float:
	return 0.35


func bot_backoff_near() -> float:
	return 8.0


## Un tireur le touche de loin : il ne se rappelle pas en vue d'un héros ennemi à moins de 20 m.
func bot_threat_range() -> float:
	return 20.0


## Couché, il ne quitte pas son poste pour suivre un adversaire perdu de vue.
func bot_pursues() -> bool:
	return not prone


func bot_backoff_safe() -> float:
	return 9.0


func bot_engage_range() -> float:
	return 14.0


# --- Visuel --------------------------------------------------------------------------

func _build_visual() -> void:
	# Modèle maison (Blender, voir tools/sniper), au gabarit du rig Medium de KayKit : ses propres
	# animations de fusil, et celles de la Voleuse pour le reste (mort, canalisation).
	setup_model("sniper/Sniper", MODEL_SCALE, ["SniperRifle"], {
		"idle": "Rifle_Idle",
		"move": "Rifle_Run",
		"attack": "Rifle_Shoot",
		"death": "Death_A",
		"aim": "Rifle_Aim",
		"plant": "Rifle_Plant",
		"prone_in": "Prone_In",
		"prone_out": "Prone_Out",
		"prone_attack": "Prone_Shoot",
		"prone_aim": "Prone_Idle",
		"channel": "Spellcasting",
	}, 0.1, ANIM_SOURCE)
	if model.player != null:
		for loop in ["Prone_Idle", "Rifle_Aim"]:
			if model.player.has_animation(loop):
				model.player.get_animation(loop).loop_mode = Animation.LOOP_LINEAR


func _respawn_visual() -> void:
	_show_prone(false)
	super._respawn_visual()
