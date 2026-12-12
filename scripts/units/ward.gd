class_name Ward
extends Unit
## Balise posée par un héros, immobile et invisible pour l'adversaire. Deux sortes :
##  - Lanterne de guet : éclaire le brouillard de guerre pour son équipe ;
##  - Cierge de vérité (`sentry`) : ne donne pas de vision, mais révèle l'invisible alentour
##    (les balises adverses, donc) à condition que son équipe voie l'endroit.
## Une balise révélée se détruit en HITS attaques de base d'un héros ; rien d'autre ne la touche
## (ni sorts, ni sbires, ni tours). Trois balises de chaque sorte au plus par équipe : en poser
## une de plus éteint la plus ancienne.

const MAX_PER_TEAM := 3
const HITS := 3
const BOUNTY := 50

var sentry := false
var lifetime := 180.0
var _flame: MeshInstance3D


## `reach` : rayon de vision (lanterne) ou de révélation (cierge).
func setup(team_id: int, is_sentry: bool, reach: float, life: float) -> void:
	team = team_id
	sentry = is_sentry
	kind = Kind.WARD
	display_name = "Cierge de vérité" if sentry else "Lanterne de guet"
	stealth = true
	targetable = false # hors de portée des sorts, sbires et tours ; voir Hero.is_valid_target
	can_move = false
	max_hp = float(HITS)
	attack_damage = 0.0
	radius = 0.3
	height = 1.8
	visual_scale = 1.5
	vision_radius = 0.0 if sentry else reach
	true_sight = reach if sentry else 0.0
	lifetime = life
	gold_value = BOUNTY
	xp_value = 0


## Pose une balise en `pos` (hôte ou partie solo), en éteignant la plus ancienne de la même
## sorte dans l'équipe si la limite est atteinte.
static func place(team_id: int, is_sentry: bool, pos: Vector3, reach: float, life: float) -> Ward:
	var mine: Array[Ward] = []
	for u in Game.units:
		if u is Ward and u.team == team_id and not u.dead and (u as Ward).sentry == is_sentry:
			mine.append(u)
	if mine.size() >= MAX_PER_TEAM:
		mine.sort_custom(func(a: Ward, b: Ward) -> bool: return a.lifetime < b.lifetime)
		mine[0].expire()
	var w := Ward.new()
	w.setup(team_id, is_sentry, reach, life)
	w.position = Vector3(pos.x, 0.0, pos.z)
	Game.entity_root.add_child(w)
	return w


func _ready() -> void:
	super._ready()
	collision_layer = 0 # ne gêne ni les déplacements ni les projectiles
	collision_mask = 0


func _physics_process(delta: float) -> void:
	if _flame != null and not dead:
		_flame.scale = Vector3.ONE * (1.0 + 0.12 * sin(Time.get_ticks_msec() / 1000.0 * 5.0 + position.x))
	if dead or not simulated:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		expire()


## Seules les attaques de base d'un héros l'entament, d'un cran chacune.
func take_damage(_amount: float, source: Node, _true_damage := false) -> float:
	if dead or not simulated:
		return 0.0
	var src := source as Unit if is_instance_valid(source) else null
	if src == null or src.kind != Kind.HERO or src.team == team or src.damage_kind != DamageKind.ATTACK:
		return 0.0
	hp -= 1.0
	if hp <= 0.0:
		hp = 0.0
		die(source)
	return 1.0


func net_desc() -> Dictionary:
	return {"k": "ward", "team": team, "sentry": sentry, "reach": true_sight if sentry else vision_radius, "life": lifetime}


## Fin de vie (ou remplacée par une plus récente) : ne rapporte rien.
func expire() -> void:
	gold_value = 0
	die(null)


func _death_visual() -> void:
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(1.0, 0.02, 1.0), 0.35)
	if simulated:
		tw.tween_callback(queue_free)


func _build_visual() -> void:
	var team_c: Color = Game.TEAM_COLORS[team]
	var wood := Color(0.42, 0.28, 0.15)
	var iron := Color(0.22, 0.22, 0.25)
	var glow := Color(0.55, 0.75, 1.0) if sentry else Color(1.0, 0.8, 0.5)
	var flame_at := Vector3(0, 1.62, 0) if sentry else Vector3(0.36, 1.29, 0)
	if sentry:
		# Chandelier de fer, cierge pâle à flamme bleue
		_add_mesh(Unit.cyl_mesh(0.04, 0.05, 1.1, 8), iron, Vector3(0, 0.55, 0))
		_add_mesh(Unit.cyl_mesh(0.2, 0.26, 0.06, 10), iron, Vector3(0, 0.03, 0))
		_add_mesh(Unit.cyl_mesh(0.16, 0.05, 0.08, 10), iron, Vector3(0, 1.12, 0))
		_add_mesh(Unit.cyl_mesh(0.07, 0.08, 0.38, 8), Color(0.93, 0.9, 0.8), Vector3(0, 1.35, 0))
		_flame = _add_mesh(Unit.sphere_mesh(0.08), Color(0.5, 0.75, 1.0), flame_at, 4.0)
	else:
		# Piquet planté, potence, lanterne suspendue
		_add_mesh(Unit.cyl_mesh(0.05, 0.07, 1.7, 8), wood, Vector3(0, 0.85, 0))
		_add_mesh(Unit.box_mesh(Vector3(0.45, 0.06, 0.06)), wood, Vector3(0.18, 1.62, 0))
		_add_mesh(Unit.cyl_mesh(0.02, 0.16, 0.12, 6), iron, Vector3(0.36, 1.5, 0))
		_add_mesh(Unit.box_mesh(Vector3(0.24, 0.3, 0.24)), Color(1.0, 0.82, 0.45), flame_at, 1.2)
		_add_mesh(Unit.box_mesh(Vector3(0.28, 0.04, 0.28)), iron, Vector3(0.36, 1.13, 0))
		_flame = _add_mesh(Unit.sphere_mesh(0.09), Color(1.0, 0.7, 0.3), flame_at, 4.0)
	# Ruban aux couleurs de l'équipe
	_add_mesh(Unit.cyl_mesh(0.075, 0.085, 0.14, 8), team_c, Vector3(0, 0.7 if sentry else 1.15, 0), 0.5)
	var light := OmniLight3D.new()
	light.light_color = glow
	light.light_energy = 1.2
	light.omni_range = 4.0
	light.position = flame_at
	body.add_child(light)
