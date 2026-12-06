class_name AimIndicator
extends Node3D
## Indicateur de visée affiché au sol pendant qu'on dirige un sort :
##   line  : rectangle (tir en ligne)        cone : éventail (volée)
##   dash  : trajet + point d'arrivée (bond) area : zone ciblée + portée maximale
## La forme est donnée par le champ "aim" du sort (voir Hero.abilities).

const COLOR := Color(0.55, 0.85, 1.0, 0.32)
const EDGE := Color(0.7, 0.95, 1.0, 0.85)

var shape := ""
var max_range := 10.0
var width := 1.0
var cone_angle := deg_to_rad(60.0)
var area_radius := 5.0

var _line: MeshInstance3D
var _cone: MeshInstance3D
var _disc: MeshInstance3D
var _disc_edge: MeshInstance3D
var _range_ring: MeshInstance3D


func _ready() -> void:
	_line = _make(Unit.box_mesh(Vector3(1, 0.02, 1)), COLOR)
	_cone = _make(_fan_mesh(), COLOR)
	_disc = _make(Unit.cyl_mesh(1, 1, 0.02, 48), COLOR)
	_disc_edge = _make(_torus(0.94), EDGE)
	_range_ring = _make(_torus(0.985), Color(EDGE.r, EDGE.g, EDGE.b, 0.5))
	hide_all()


func _make(mesh: Mesh, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = true
	m.render_priority = 10
	m.albedo_color = color
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _torus(inner: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = 1.0
	t.rings = 64
	return t


## Éventail de rayon 1 centré sur +Z, d'ouverture `cone_angle`.
func _fan_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var steps := 24
	for i in steps:
		var a0 := -cone_angle / 2.0 + cone_angle * i / steps
		var a1 := -cone_angle / 2.0 + cone_angle * (i + 1) / steps
		verts.append(Vector3.ZERO)
		verts.append(Vector3(sin(a0), 0, cos(a0)))
		verts.append(Vector3(sin(a1), 0, cos(a1)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func hide_all() -> void:
	for mi in [_line, _cone, _disc, _disc_edge, _range_ring]:
		mi.visible = false
	shape = ""


## Prépare l'indicateur d'un sort.
func show_for(a: Dictionary) -> void:
	hide_all()
	max_range = float(a.range)
	shape = String(a.get("aim", "area"))
	match shape:
		"line":
			width = float(a.get("width", 1.0))
		"dash":
			width = 0.6
		"cone":
			var angle := deg_to_rad(float(a.get("angle", 60.0)))
			if not is_equal_approx(angle, cone_angle):
				cone_angle = angle
				_cone.mesh = _fan_mesh()
		_:
			shape = "area"
			area_radius = float(a.get("radius", 2.0))


## Met à jour la forme selon la position du héros et du curseur au sol.
func update(origin: Vector3, cursor: Vector3) -> void:
	var dir := cursor - origin
	dir.y = 0.0
	var dist := dir.length()
	if dist < 0.01:
		dir = Vector3(0, 0, 1)
	dir = dir.normalized()
	var yaw := atan2(dir.x, dir.z)
	var y := 0.16
	match shape:
		"line":
			_place_line(origin, dir, max_range, width, y)
		"dash":
			var d := minf(dist, max_range) if dist > 1.0 else max_range
			_place_line(origin, dir, d, width, y)
			_place_disc(origin + dir * d, 1.0, y)
		"cone":
			_cone.visible = true
			_cone.position = Vector3(origin.x, y, origin.z)
			_cone.rotation.y = yaw
			_cone.scale = Vector3(max_range, 1, max_range)
		"area":
			var c := origin + dir * minf(dist, max_range)
			_place_disc(c, area_radius, y)
			_range_ring.visible = true
			_range_ring.position = Vector3(origin.x, y, origin.z)
			_range_ring.scale = Vector3(max_range, 0.05, max_range)


func _place_line(origin: Vector3, dir: Vector3, length: float, w: float, y: float) -> void:
	_line.visible = true
	var mid := origin + dir * (length / 2.0)
	_line.position = Vector3(mid.x, y, mid.z)
	_line.rotation.y = atan2(dir.x, dir.z)
	_line.scale = Vector3(w, 1, length)


func _place_disc(c: Vector3, r: float, y: float) -> void:
	_disc.visible = true
	_disc_edge.visible = true
	_disc.position = Vector3(c.x, y, c.z)
	_disc.scale = Vector3(r, 1, r)
	_disc_edge.position = Vector3(c.x, y + 0.01, c.z)
	_disc_edge.scale = Vector3(r, 0.05, r)
