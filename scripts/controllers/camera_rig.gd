class_name CameraRig
extends Node3D
## Caméra de MOBA : vue plongeante, défilement par les bords de l'écran ou les flèches,
## molette pour zoomer, molette enfoncée pour faire glisser la vue, Espace (maintenu) pour recentrer,
## Y pour verrouiller sur le héros. Le verrouillage est mémorisé d'une partie à l'autre
## (user://settings.cfg, section « camera ») ; la molette enfoncée et la mini-carte permettent
## alors de regarder ailleurs, et la vue revient sur le héros au relâchement.

const PITCH := 1.0 ## ~57° de plongée
const EDGE_MARGIN := 12.0
const PAN_SPEED := 50.0
const SECTION := "camera"

static var locked := false ## caméra centrée en permanence sur le héros

var camera: Camera3D
var distance := 34.0
var follow: Node3D = null
var _follow_was_dead := false ## pour recentrer la caméra quand le héros réapparaît
var _dragging := false ## molette enfoncée : la vue glisse avec le curseur
var _drag_anchor := Vector3.ZERO ## point du sol saisi, gardé sous le curseur
var _peeking := false ## clic gauche maintenu sur la mini-carte
var _follow_last_pos := Vector3.INF ## pour détecter un rappel (saut de position)
const RECENTER_JUMP := 15.0 ## déplacement en une image au-delà duquel on recentre (rappel)


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) == OK:
		locked = bool(cfg.get_value(SECTION, "locked", false))


## Verrouille ou libère la caméra, et mémorise le choix.
static func set_locked(on: bool) -> void:
	locked = on
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH) # garde le reste du fichier
	cfg.set_value(SECTION, "locked", locked)
	cfg.save(Net.SETTINGS_PATH)


func _ready() -> void:
	load_settings()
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
			_dragging = false # sinon le point saisi ramènerait aussitôt la vue en arrière
			focus(pos)
		_follow_was_dead = dead
		_follow_last_pos = pos
	if _dragging:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_drag()
			return
		_dragging = false
	if _peeking and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_peeking = false
	if follow != null and is_instance_valid(follow) and ((locked and not _peeking) or Input.is_action_pressed("camera_center")):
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
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			var g = Game.screen_to_ground(event.position)
			if g != null:
				_drag_anchor = g
				_dragging = true


func _notification(what: int) -> void:
	# Perte de focus : le relâchement de la molette peut ne jamais arriver au jeu.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_dragging = false


## Déplace la vue pour que le point du sol saisi reste sous le curseur.
func _drag() -> void:
	var g = Game.screen_to_ground(Game.mouse_position())
	if g != null:
		focus(global_position + _drag_anchor - g)


## Regarde un point depuis la mini-carte, tant que le clic gauche est maintenu si la caméra est verrouillée.
func peek(pos: Vector3) -> void:
	_peeking = true
	focus(pos)


func focus(pos: Vector3) -> void:
	var h := Game.MAP_HALF
	global_position = Vector3(clampf(pos.x, -h, h), 0.0, clampf(pos.z, -h + 10.0, h + 10.0))


func _update_camera() -> void:
	camera.position = Vector3(0, sin(PITCH), cos(PITCH)) * distance
	camera.rotation = Vector3(-PITCH, 0, 0)
