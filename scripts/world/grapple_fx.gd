class_name GrappleFx
extends Node3D
## Grappin à vapeur du Clanker : pince mécanique à trois griffes au bout d'une chaîne à maillons.
## La pince part en vrille, griffes ouvertes, en dévidant la chaîne d'un treuil fixé au poignet ;
## à l'impact elle se referme sur la cible, puis le treuil rembobine (et ramène la prise).
## Purement visuel : suit un Projectile (look "hook"), chez l'hôte comme chez les clients, puis
## joue seul le retour une fois le projectile terminé.

const BRASS := Color(0.86, 0.6, 0.24)
const BRASS_LIGHT := Color(1.0, 0.8, 0.42)
const STEEL := Color(0.3, 0.31, 0.35)
const HEAT := Color(1.0, 0.5, 0.15)
const STEAM := Color(0.85, 0.88, 0.9, 0.8)
const LINK_SPACING := 0.25 ## distance entre deux maillons (ils se chevauchent, comme une vraie chaîne)
const MAX_LINKS := 72
const CLAW_OPEN := 0.6
const CLAW_SHUT := -0.38
const LATCH_TIME := 0.34 ## durée de la traction (le recul de la cible dure 0,3 s)

enum Phase { FLY, LATCH, REEL }

static var _mats := {}

var proj: Projectile
var caster: Unit
var phase := Phase.FLY
var latched: Unit

var _head: Node3D
var _hinges: Array[Node3D] = []
var _chain: MultiMeshInstance3D
var _winch: Node3D
var _drum: Node3D
var _steam: GPUParticles3D
var _anchor := Vector3.ZERO
var _head_pos := Vector3.ZERO
var _dir := Vector3.FORWARD
var _size := 1.0
var _roll := 0.0
var _time := 0.0
var _phase_time := 0.0
var _whip := 1.0 ## amplitude de l'ondulation de la chaîne (s'amortit en vol)
var _prev_len := 0.0
var _spark_timer := 0.0
var _hand: Node3D


static func attach(p: Projectile) -> void:
	var g := GrappleFx.new()
	g.proj = p
	g.caster = p.source if is_instance_valid(p.source) else _nearest_clanker(p.global_position)
	g._size = maxf(p.scale_factor, 1.0)
	g._dir = p.direction
	g._head_pos = p.global_position
	Game.fx_root.add_child(g)
	p.tree_exiting.connect(g._on_projectile_gone)


## Chez un client le projectile visuel n'a pas de lanceur : c'est le Clanker le plus proche du départ.
static func _nearest_clanker(pos: Vector3) -> Unit:
	var best: Unit = null
	var best_d := 5.0
	for h in Game.heroes:
		if h is Clanker and not h.dead and h.flat_dist_to(pos) < best_d:
			best_d = h.flat_dist_to(pos)
			best = h
	return best


static func _mat(key: String) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		match key:
			"brass":
				m.albedo_color = BRASS
				m.metallic = 0.65
				m.roughness = 0.38
				m.emission_enabled = true
				m.emission = BRASS
				m.emission_energy_multiplier = 0.18
			"light":
				m.albedo_color = BRASS_LIGHT
				m.metallic = 0.7
				m.roughness = 0.3
				m.emission_enabled = true
				m.emission = BRASS_LIGHT
				m.emission_energy_multiplier = 0.3
			"steel":
				m.albedo_color = STEEL
				m.metallic = 0.7
				m.roughness = 0.45
			_: # cœur de chauffe
				m.albedo_color = HEAT
				m.emission_enabled = true
				m.emission = HEAT
				m.emission_energy_multiplier = 4.5
		_mats[key] = m
	return _mats[key]


static func _part(parent: Node3D, mesh: Mesh, mat: String, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 14
	t.ring_segments = 8
	return t


func _ready() -> void:
	if caster != null and caster.model != null:
		_hand = caster.model.get_slot("handslot_r")
	_build_head()
	_build_chain()
	_build_winch()
	_anchor = _anchor_point()
	_place()


# --- Construction ------------------------------------------------------------

## Pince : corps de laiton riveté, collerette d'acier, cœur de chauffe, trois griffes articulées.
## L'avant de la pince est vers +Z.
func _build_head() -> void:
	_head = Node3D.new()
	_head.scale = Vector3.ONE * 1.5 * _size
	add_child(_head)
	var along := Vector3(PI * 0.5, 0, 0) # couche un cylindre (axe Y) le long de Z
	_part(_head, Unit.cyl_mesh(0.2, 0.2, 0.34, 14), "brass", Vector3.ZERO, along)
	_part(_head, _torus(0.17, 0.25), "steel", Vector3(0, 0, 0.17), along)
	_part(_head, _torus(0.19, 0.225), "steel", Vector3(0, 0, -0.08), along)
	# Culot conique, tige de piston et manille où s'accroche la chaîne.
	_part(_head, Unit.cyl_mesh(0.2, 0.09, 0.16, 14), "brass", Vector3(0, 0, -0.25), along)
	_part(_head, Unit.cyl_mesh(0.05, 0.05, 0.14, 8), "steel", Vector3(0, 0, -0.38), along)
	_part(_head, _torus(0.04, 0.09), "steel", Vector3(0, 0, -0.5), Vector3(0, 0, PI * 0.5))
	for i in 6:
		var a := TAU * i / 6.0
		_part(_head, Unit.sphere_mesh(0.032), "light", Vector3(cos(a) * 0.2, sin(a) * 0.2, 0.06))
	_part(_head, Unit.sphere_mesh(0.11), "heat", Vector3(0, 0, 0.2))
	var glow := TeleportFx.light(HEAT, 3.0, 1.6)
	glow.position = Vector3(0, 0, 0.3)
	_head.add_child(glow)
	for i in 3:
		var a := TAU * i / 3.0 + PI * 0.5
		var pivot := Node3D.new() # +X local = vers l'extérieur de la pince
		pivot.position = Vector3(cos(a) * 0.2, sin(a) * 0.2, 0.17)
		pivot.rotation.z = a
		_head.add_child(pivot)
		var hinge := Node3D.new()
		hinge.rotation.y = CLAW_OPEN
		pivot.add_child(hinge)
		_hinges.append(hinge)
		_part(hinge, Unit.cyl_mesh(0.06, 0.06, 0.14, 10), "steel")
		_part(hinge, Unit.box_mesh(Vector3(0.07, 0.11, 0.34)), "brass", Vector3(0, 0, 0.17))
		_part(hinge, Unit.box_mesh(Vector3(0.02, 0.13, 0.2)), "steel", Vector3(0.04, 0, 0.17))
		var tip := Node3D.new() # seconde phalange, recourbée vers l'intérieur
		tip.position = Vector3(0, 0, 0.34)
		tip.rotation.y = -0.95
		hinge.add_child(tip)
		_part(tip, Unit.cyl_mesh(0.05, 0.05, 0.12, 10), "steel")
		_part(tip, Unit.box_mesh(Vector3(0.06, 0.09, 0.22)), "brass", Vector3(0, 0, 0.11))
		_part(tip, Unit.cyl_mesh(0.0, 0.05, 0.18, 8), "steel", Vector3(0, 0, 0.3), along)
	# Panache de vapeur laissé dans le sillage de la pince.
	_steam = SpellFx._smoke(_head, 0.08, STEAM, 26, 0.5, 0.55, 0.5)
	_steam.local_coords = false
	_steam.position = Vector3(0, 0, -0.3)
	_steam.emitting = false # lancé une image après la pose (sinon une bouffée à l'origine du monde)


func _build_chain() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _torus(0.065, 0.12 * _size)
	mm.instance_count = MAX_LINKS
	mm.visible_instance_count = 0
	_chain = MultiMeshInstance3D.new()
	_chain.multimesh = mm
	_chain.material_override = _mat("steel")
	_chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chain.custom_aabb = AABB(Vector3(-1000, -20, -1000), Vector3(2000, 60, 2000))
	add_child(_chain)


## Treuil au poignet : tambour de laiton entre deux flasques d'acier, boulonné, qui tourne
## quand la chaîne file ou revient.
func _build_winch() -> void:
	_winch = Node3D.new()
	_winch.scale = Vector3.ONE * _size
	add_child(_winch)
	_drum = Node3D.new()
	_winch.add_child(_drum)
	var side := Vector3(0, 0, PI * 0.5) # couche un cylindre le long de X (axe du tambour)
	_part(_drum, Unit.cyl_mesh(0.15, 0.15, 0.2, 12), "brass", Vector3.ZERO, side)
	for sx: float in [-0.12, 0.12]:
		_part(_drum, Unit.cyl_mesh(0.22, 0.22, 0.04, 14), "steel", Vector3(sx, 0, 0), side)
		for i in 4:
			var a := TAU * i / 4.0
			_part(_drum, Unit.sphere_mesh(0.035), "light", Vector3(sx * 1.2, cos(a) * 0.15, sin(a) * 0.15))
	_part(_drum, Unit.cyl_mesh(0.04, 0.04, 0.36, 8), "steel", Vector3.ZERO, side)


# --- Déroulement -------------------------------------------------------------

func _anchor_point() -> Vector3:
	if is_instance_valid(caster) and not caster.dead:
		if is_instance_valid(_hand) and _hand.is_inside_tree():
			return _hand.global_position
		return caster.global_position + Vector3(0, 1.3, 0) + _dir * 0.6
	return _anchor


func _on_projectile_gone() -> void:
	if not is_inside_tree() or phase != Phase.FLY:
		return
	_head_pos = proj.global_position
	# Arrêté avant le bout de sa course : il a mordu quelqu'un.
	if proj.travelled < proj.max_distance - 0.05:
		var best_d := INF
		for u in Game.find_units(_head_pos, 1.6):
			if u == caster or (is_instance_valid(caster) and u.team == caster.team):
				continue
			var d := u.flat_dist_to(_head_pos)
			if d < best_d:
				best_d = d
				latched = u
	_steam.emitting = false
	_phase_time = 0.0
	_snap_claws(CLAW_SHUT, 0.05)
	if latched != null:
		phase = Phase.LATCH
		_whip = 0.15
		TeleportFx.sparks(self, _head_pos, BRASS_LIGHT, 14, 7.0, 0.35, -_dir, 70.0, Vector3(0, -8, 0), 0.14)
	else:
		phase = Phase.REEL
		_whip = 1.6 # la chaîne fouette en repartant à vide


func _snap_claws(angle: float, duration: float) -> void:
	var tw := create_tween().set_parallel(true)
	for h in _hinges:
		tw.tween_property(h, "rotation:y", angle, duration)


func _process(delta: float) -> void:
	_time += delta
	_phase_time += delta
	_anchor = _anchor_point()
	match phase:
		Phase.FLY:
			if not _steam.emitting and _time > 0.03:
				# Une image après la création : le point d'accroche de la main est alors à jour.
				# Départ : coup de vapeur au poignet et gerbe d'étincelles dans l'axe du tir.
				_steam.emitting = true
				_puff(_anchor, 10, 0.9)
				TeleportFx.sparks(self, _anchor, BRASS_LIGHT, 10, 8.0, 0.3, _dir, 28.0, Vector3(0, -7, 0), 0.13)
			if is_instance_valid(proj):
				_head_pos = proj.global_position
			_roll += TAU * 2.2 * delta
			_whip = move_toward(_whip, 0.35, delta * 2.0)
		Phase.LATCH:
			if is_instance_valid(latched) and not latched.dead and _phase_time < LATCH_TIME:
				var chest := latched.global_position + Vector3(0, latched.height * 0.55, 0)
				var back := _anchor - chest
				back.y = 0.0
				_head_pos = chest + back.normalized() * latched.radius * 0.7
				_reel_sparks(delta)
			else:
				phase = Phase.REEL
				_phase_time = 0.0
				_snap_claws(CLAW_OPEN * 0.5, 0.06)
		Phase.REEL:
			var speed := 28.0 + 130.0 * _phase_time
			_head_pos = _head_pos.move_toward(_anchor, speed * delta)
			_whip = move_toward(_whip, 0.1, delta * 5.0)
			_reel_sparks(delta)
			if _head_pos.distance_to(_anchor) < 0.5:
				_finish()
				return
	_place()


## Étincelles au treuil pendant que la chaîne revient.
func _reel_sparks(delta: float) -> void:
	_spark_timer -= delta
	if _spark_timer <= 0.0:
		_spark_timer = 0.07
		TeleportFx.sparks(self, _anchor, BRASS_LIGHT, 3, 4.0, 0.25, Vector3.UP, 60.0, Vector3(0, -9, 0), 0.1)


func _finish() -> void:
	# La pince claque dans son logement : vapeur et étincelles au poignet.
	_puff(_anchor, 12, 1.4)
	var n := Effects._holder(_anchor, 0.6)
	TeleportFx.sparks(n, Vector3.ZERO, BRASS_LIGHT, 8, 5.0, 0.3, Vector3.UP, 80.0, Vector3(0, -8, 0), 0.12)
	queue_free()


func _puff(pos: Vector3, amount: int, rise: float) -> void:
	var n := Effects._holder(pos, 1.6)
	var s := SpellFx._smoke(n, 0.15, STEAM, amount, rise, 0.7, 0.8)
	s.one_shot = true
	s.explosiveness = 0.85
	s.emitting = true


## Pose la pince, le treuil et les maillons de la chaîne entre le poignet et la pince.
func _place() -> void:
	var span := _head_pos - _anchor
	var length := span.length()
	if length > 0.3:
		_dir = span / length
	var up := Vector3.UP if absf(_dir.y) < 0.95 else Vector3.RIGHT
	var look := Basis.looking_at(_dir, up, true)
	_head.global_transform = Transform3D(look * Basis(Vector3.BACK, _roll) * Basis.from_scale(_head.scale), _head_pos)
	_drum.rotate_x((length - _prev_len) / 0.17)
	_prev_len = length
	_winch.global_transform = Transform3D(look * Basis.from_scale(_winch.scale), _anchor)
	# Chaîne : du culot de la pince jusqu'au treuil, maillons croisés un sur deux, comptés depuis
	# la pince pour qu'ils sortent du treuil (et y rentrent) au lieu de s'étirer.
	var tail := _head_pos - _dir * 0.62 * _head.scale.x
	var chain_len := (tail - _anchor).length()
	var mm := _chain.multimesh
	var count := clampi(int(chain_len / LINK_SPACING), 0, MAX_LINKS)
	mm.visible_instance_count = count
	if count == 0:
		return
	var side := up.cross(_dir).normalized()
	var sag := 0.0 if phase == Phase.LATCH else minf(chain_len * 0.035, 0.3)
	for i in count:
		var s := 1.0 - (i + 0.5) * LINK_SPACING / chain_len
		var p := _chain_point(tail, s, sag, side)
		var d := (_chain_point(tail, s + 0.02, sag, side) - _chain_point(tail, s - 0.02, sag, side)).normalized()
		var x := up.cross(d).normalized()
		var y := d.cross(x)
		var b := Basis(x, y, d * 1.45) if i % 2 == 0 else Basis(y, -x, d * 1.45)
		mm.set_instance_transform(i, Transform3D(b, p))


## Point de la chaîne à la fraction `s` (0 : treuil, 1 : pince), avec flèche et ondulation.
func _chain_point(tail: Vector3, s: float, sag: float, side: Vector3) -> Vector3:
	var belly := 4.0 * s * (1.0 - s)
	var wave := sin(s * 11.0 - _time * 26.0) * 0.09 * _whip * belly
	return _anchor.lerp(tail, s) + Vector3.DOWN * sag * belly + side * wave + Vector3.UP * wave * 0.5
