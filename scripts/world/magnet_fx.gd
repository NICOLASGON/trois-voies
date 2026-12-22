class_name MagnetFx
extends Node3D
## Électro-aimant du Clanker : un fer à cheval géant vibre au-dessus de l'automate, des lignes de
## champ l'entourent et la ferraille du décor file vers lui. Un disque se remplit à ses pieds jusqu'à
## la surtension finale, seul moment où la foudre jaillit de l'aimant (voir Clanker._surge).
## Purement visuel, chez l'hôte comme chez les clients (voir SpellFx.magnet). Porté par le corps de
## l'unité, dont il partage la visibilité dans le brouillard, sans en suivre la rotation ni l'échelle.

const FIELD := Color(0.35, 0.75, 1.0)
const RED := Color(0.85, 0.13, 0.1)
const STEEL := Color(0.78, 0.8, 0.85)
const IRON := Color(0.36, 0.37, 0.41)
const BRASS := Color(0.86, 0.6, 0.24)
const RISE_TIME := 0.25
const FADE_TIME := 0.2
const WAVES := 3
const WAVE_TIME := 0.9 ## durée d'une onde, du bord au centre
const SCRAPS := 18
const HOVER := 4.5 ## hauteur de l'aimant au-dessus de la tête de l'unité
const META := "magnet_fx"

var unit: Unit
var radius := 8.0
var surge_radius := 3.5
var duration := 1.5

var _time := 0.0
var _ending := -1.0 ## temps écoulé depuis l'arrêt, -1 tant que l'aimant est actif
var _magnet: Node3D
var _field: Node3D
var _field_mat: StandardMaterial3D
var _reach: MeshInstance3D
var _charge: MeshInstance3D
var _waves: Array[MeshInstance3D] = []
var _scraps: Array[Dictionary] = []


static func start(u: Unit, field_radius: float, blast_radius: float, time: float) -> void:
	if u.body == null:
		return
	stop(u)
	var fx := MagnetFx.new()
	fx.unit = u
	fx.radius = field_radius
	fx.surge_radius = blast_radius
	fx.duration = time
	u.body.add_child(fx)
	u.set_meta(META, fx)


## Coupe l'aimant de `u`, s'il en porte un (surtension, étourdissement).
static func stop(u: Unit) -> void:
	if not u.has_meta(META):
		return
	var fx: Variant = u.get_meta(META)
	u.remove_meta(META)
	if is_instance_valid(fx):
		(fx as MagnetFx)._end()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, _ground())
	_reach = Effects.zone_disc(radius, FIELD, 1)
	add_child(_reach)
	_charge = Effects.zone_disc(surge_radius, Color(1.0, 0.8, 0.3), 0)
	(_charge.material_override as ShaderMaterial).set_shader_parameter("progress", 0.0)
	add_child(_charge)
	_build_magnet()
	_build_field()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.96
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	for k in WAVES:
		_waves.append(SpellFx._mesh(self, torus, Effects._glow(FIELD, 0.0), Vector3(0, 0.25, 0)))
	_build_scraps()
	var lamp := TeleportFx.light(FIELD, 7.0, 2.0)
	lamp.position.y = unit.height
	add_child(lamp)


func _process(delta: float) -> void:
	if not is_instance_valid(unit):
		queue_free()
		return
	_time += delta
	if _ending < 0.0 and (unit.dead or _time > duration + 0.5):
		_end() # mort, ou ordre d'arrêt jamais reçu
	var power := clampf(_time / RISE_TIME, 0.0, 1.0)
	if _ending >= 0.0:
		_ending += delta
		if _ending >= FADE_TIME:
			queue_free()
			return
		power = 1.0 - _ending / FADE_TIME
	global_position = _ground()
	_animate(power, clampf(_time / duration, 0.0, 1.0))


func _end() -> void:
	if _ending < 0.0:
		_ending = 0.0


func _ground() -> Vector3:
	return Vector3(unit.global_position.x, 0.0, unit.global_position.z)


## Point entre les deux pôles de l'aimant porté par `u`, d'où part la foudre de la surtension.
static func poles(u: Unit) -> Vector3:
	return u.global_position + Vector3(0, u.height + HOVER - 0.65, 0)


## `power` : 0 à 1, apparition puis extinction ; `charge` : avancement vers la surtension.
func _animate(power: float, charge: float) -> void:
	# De plus en plus nerveux à l'approche de la surtension.
	var shake := 0.02 + 0.1 * charge * charge
	_magnet.position = Vector3(randf_range(-shake, shake), unit.height + HOVER + sin(_time * 5.0) * 0.1, randf_range(-shake, shake))
	_magnet.rotation.y = sin(_time * 2.2) * 0.45
	_magnet.scale = Vector3.ONE * maxf(power, 0.01) * (1.0 + 0.2 * charge)
	_field.rotation.y = _time * 0.9
	_field.scale = Vector3.ONE * maxf(power, 0.01)
	_field_mat.albedo_color.a = power * (0.3 + 0.15 * sin(_time * 14.0))
	(_reach.material_override as ShaderMaterial).set_shader_parameter("fade", power)
	var cm := _charge.material_override as ShaderMaterial
	cm.set_shader_parameter("progress", charge)
	cm.set_shader_parameter("fade", power)
	for k in _waves.size():
		var t := fposmod(_time / WAVE_TIME + float(k) / WAVES, 1.0)
		var r := lerpf(radius, 0.6, t * t)
		_waves[k].scale = Vector3(r, 1.0, r)
		(_waves[k].material_override as StandardMaterial3D).albedo_color.a = power * 0.75 * sin(PI * t)
	for s in _scraps:
		var t := fposmod(_time / float(s.time) + float(s.phase), 1.0)
		var r := lerpf(radius * float(s.reach), 0.5, t * t)
		var a := float(s.angle) + t * t * 1.6
		var node: Node3D = s.node
		node.position = Vector3(cos(a) * r, lerpf(0.15, unit.height * 0.6, t * t * t), sin(a) * r)
		node.rotation = (s.spin as Vector3) * _time
		node.scale = Vector3.ONE * maxf(power * minf(t * 6.0, 1.0), 0.01)


## Fer à cheval, pôles vers le bas : arche et branches rouges, embouts d'acier.
func _build_magnet() -> void:
	_magnet = Node3D.new()
	add_child(_magnet)
	var red := Unit.make_mat(RED, 0.35)
	red.roughness = 0.35
	red.cull_mode = BaseMaterial3D.CULL_DISABLED
	var steel := Unit.make_mat(STEEL, 0.4)
	steel.metallic = 0.4
	steel.roughness = 0.3
	var bend := 0.8
	var half := Vector2(0.27, 0.27)
	SpellFx._mesh(_magnet, _arch_mesh(bend, half), red, Vector3(0, 0.3, 0))
	for side in [-1.0, 1.0]:
		SpellFx._mesh(_magnet, Unit.box_mesh(Vector3(half.x * 2.0, 0.6, half.y * 2.0)), red, Vector3(side * bend, 0.0, 0))
		SpellFx._mesh(_magnet, Unit.box_mesh(Vector3(half.x * 2.1, 0.38, half.y * 2.1)), steel, Vector3(side * bend, -0.48, 0))


## Demi-anneau de section rectangulaire, dans le plan XY, bombé vers le haut.
static func _arch_mesh(bend: float, half: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	for k in steps:
		for c in 4:
			var quad: Array[Vector3] = []
			for p: Array in [[k, c], [k + 1, c], [k + 1, c + 1], [k, c], [k + 1, c + 1], [k, c + 1]]:
				var a := PI * float(p[0]) / steps
				var corner: Vector2 = corners[int(p[1]) % 4]
				quad.append(Vector3(cos(a), sin(a), 0.0) * (bend + corner.x) + Vector3(0, 0, corner.y))
			# Normale sortante, à facettes : à l'opposé de l'âme de l'arche.
			var n := (quad[1] - quad[0]).cross(quad[2] - quad[0]).normalized()
			var mid := (quad[0] + quad[2]) * 0.5
			var core := Vector3(mid.x, mid.y, 0.0).normalized() * bend
			if n.dot(mid - core) < 0.0:
				n = -n
			for v in quad:
				st.set_normal(n)
				st.add_vertex(v)
	return st.commit()


## Lignes de champ d'un dipôle (r = R sin²θ), du sommet de l'automate jusqu'au sol.
func _build_field() -> void:
	_field = Node3D.new()
	add_child(_field)
	_field_mat = Effects._glow(FIELD, 0.0, 1.8)
	for k in 12:
		var reach := radius * (0.92 if k % 2 == 0 else 0.55)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var steps := 20
		for i in steps + 1:
			var a := lerpf(0.15, PI * 0.5, float(i) / steps)
			var r := reach * sin(a) * sin(a)
			var p := Vector3(r * sin(a), r * cos(a) + 0.2, 0.0)
			st.add_vertex(p + Vector3(0, 0, 0.045))
			st.add_vertex(p - Vector3(0, 0, 0.045))
		SpellFx._mesh(_field, st.commit(), _field_mat).rotation.y = TAU * k / 12.0


## Ferraille attirée : boulons, plaques et écrous.
func _build_scraps() -> void:
	var meshes: Array[Mesh] = [Unit.cyl_mesh(0.13, 0.13, 0.5, 6), Unit.box_mesh(Vector3(0.42, 0.07, 0.32)), Unit.cyl_mesh(0.22, 0.22, 0.14, 6)]
	var mats: Array[Material] = [Unit.make_mat(STEEL), Unit.make_mat(IRON), Unit.make_mat(BRASS)]
	for k in SCRAPS:
		var node := SpellFx._mesh(self, meshes[k % 3], mats[(k / 3) % 3])
		_scraps.append({"node": node, "angle": k * 2.39996, "phase": randf(), "time": randf_range(0.7, 1.1),
			"reach": randf_range(0.7, 1.0), "spin": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))})
