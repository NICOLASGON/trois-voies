class_name CameraRig
extends Node3D
## Caméra de MOBA : vue plongeante, défilement par les bords de l'écran ou les flèches,
## molette pour zoomer, Espace (maintenu) pour recentrer, Y pour verrouiller sur le héros.

const PITCH := 1.0 ## ~57° de plongée
const EDGE_MARGIN := 12.0
const PAN_SPEED := 50.0

var camera: Camera3D
var distance := 34.0
var locked := false
var follow: Node3D = null
var _follow_was_dead := false ## pour recentrer la caméra quand le héros réapparaît
var _follow_last_pos := Vector3.INF ## pour détecter un rappel (saut de position)
const RECENTER_JUMP := 15.0 ## déplacement en une image au-delà duquel on recentre (rappel)


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 45.0
	camera.far = 500.0
	add_child(camera)
	camera.current = true
	_update_camera()


func _process(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	# Réapparition du héros suivi : la caméra revient sur lui (à l'église).
	if follow is Unit and is_instance_valid(follow):
		var dead := (follow as Unit).dead
		var pos := follow.global_position
		# Réapparition, ou fin de rappel (le héros saute d'un coup jusqu'à l'église).
		var jumped := _follow_last_pos != Vector3.INF and pos.distance_to(_follow_last_pos) > RECENTER_JUMP
		if (_follow_was_dead and not dead) or (jumped and not dead):
			focus(pos)
		_follow_was_dead = dead
		_follow_last_pos = pos
	if follow != null and is_instance_valid(follow) and (locked or Input.is_action_pressed("camera_center")):
		focus(follow.global_position)
		return
	var move := Vector2.ZERO
	var vp := get_viewport()
	var mp := Game.mouse_position()
	var size := vp.get_visible_rect().size
	# Rectangle élargi d'un pixel : collé au bord droit ou bas, le curseur vaut exactement la largeur
	# ou la hauteur de l'image, que has_point() exclut (le défilement s'arrêtait alors net).
	if not Game.autotest and DisplayServer.window_is_focused() and Rect2(Vector2.ZERO, size).grow(1.0).has_point(mp):
		if mp.x < EDGE_MARGIN: move.x -= 1
		if mp.x > size.x - EDGE_MARGIN: move.x += 1
		if mp.y < EDGE_MARGIN: move.y -= 1
		if mp.y > size.y - EDGE_MARGIN: move.y += 1
	move.x += Input.get_axis("cam_left", "cam_right")
	move.y += Input.get_axis("cam_up", "cam_down")
	if move != Vector2.ZERO:
		var step := move.normalized() * PAN_SPEED * real_delta * (distance / 34.0)
		focus(global_position + Vector3(step.x, 0, step.y))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = clampf(distance - 3.0, 16.0, 55.0)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = clampf(distance + 3.0, 16.0, 55.0)
			_update_camera()


func focus(pos: Vector3) -> void:
	var h := Game.MAP_HALF
	global_position = Vector3(clampf(pos.x, -h, h), 0.0, clampf(pos.z, -h + 10.0, h + 10.0))


func _update_camera() -> void:
	camera.position = Vector3(0, sin(PITCH), cos(PITCH)) * distance
	camera.rotation = Vector3(-PITCH, 0, 0)
