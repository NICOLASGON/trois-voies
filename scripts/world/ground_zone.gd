class_name GroundZone
extends Node3D
## Zone posée au sol pour une durée donnée, qui appelle `on_tick(zone)` à intervalle régulier
## (Étendard de guerre…). Peut porter un élément de décor (bannière).
## En réseau, l'hôte l'annonce aux clients (NetEvents.zone), qui en montrent une copie sans effet.

var team := 0
var radius := 5.0
var duration := 5.0
var interval := 0.5
var color := Color.WHITE
var on_tick: Callable = Callable()
var prop_path := "" ## décor posé au centre (voir add_prop)
var prop_scale := 1.0

var _left := 0.0
var _tick := 0.0
var _disc_mat: StandardMaterial3D


static func spawn(pos: Vector3, team_id: int, r: float, dur: float, col: Color, tick: Callable, every := 0.5) -> GroundZone:
	var z := GroundZone.new()
	z.team = team_id
	z.radius = r
	z.duration = dur
	z.color = col
	z.on_tick = tick
	z.interval = every
	z.position = Vector3(pos.x, 0.0, pos.z)
	Game.fx_root.add_child(z)
	NetEvents.zone(z)
	return z


func _ready() -> void:
	_left = duration
	var disc := MeshInstance3D.new()
	disc.mesh = Unit.cyl_mesh(1.0, 1.0, 0.02, 48)
	_disc_mat = Effects._mat(Color(color.r, color.g, color.b, 0.16))
	disc.material_override = _disc_mat
	disc.scale = Vector3(radius, 1, radius)
	disc.position.y = 0.12
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	var edge := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.95
	t.outer_radius = 1.0
	t.rings = 64
	edge.mesh = t
	edge.material_override = Effects._mat(Color(color.r, color.g, color.b, 0.7))
	edge.scale = Vector3(radius, 0.05, radius)
	edge.position.y = 0.14
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(edge)


## Ajoute un décor (scène gltf) au centre de la zone.
func add_prop(path: String, scale_factor: float) -> void:
	prop_path = path
	prop_scale = scale_factor
	var prop := (load(path) as PackedScene).instantiate() as Node3D
	prop.scale = Vector3.ONE * scale_factor
	add_child(prop)


func _physics_process(delta: float) -> void:
	_left -= delta
	_tick -= delta
	if _tick <= 0.0:
		_tick = interval
		if on_tick.is_valid():
			on_tick.call(self)
	if _left <= 0.0:
		queue_free()


## Durée restante (s).
func time_left() -> float:
	return _left if is_inside_tree() and _left > 0.0 else duration


## Unités dans la zone qui vérifient `filter`.
func units_inside(filter: Callable) -> Array[Unit]:
	return Game.find_units(global_position, radius, filter)
