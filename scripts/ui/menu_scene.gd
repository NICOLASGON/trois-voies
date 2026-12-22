class_name MenuScene
extends Control
## Fond du menu principal : face à face des vingt héros au gué du milieu, au crépuscule.
## Neuf héros bleus à gauche, neuf rouges à droite, de part et d'autre de la rivière, le Dragon en vol
## au-dessus du camp bleu et le Druide auprès des rouges ; le panneau
## du menu occupe le centre de l'image, là où il n'y a que de l'eau.
##
## La scène vit dans un monde 3D à part (SubViewport) : elle n'a ni règles ni unités, seulement la
## carte du jeu et les modèles animés des héros. Elle ne touche donc ni à l'état de la partie
## (Game) ni au monde de la scène principale. Elle se monte par étapes, une par image, sous le
## fond de cuir habituel, qui s'efface quand tout est prêt. Sans affichage (serveur, tests
## automatiques), `backdrop()` rend le fond de cuir seul.

const TOWARD_RED := Vector3(0.7071, 0, -0.7071) ## du camp bleu vers le camp rouge
const ALONG_RIVER := Vector3(0.7071, 0, 0.7071) ## le long de la rivière, vers la caméra
## Trois rangs de trois par camp : combattants devant, tireurs et lanceurs de sorts derrière.
const BLUE_IDS: Array[String] = ["soldier", "blackknight", "barbarian", "golem", "vampire", "archer", "mage", "witch", "engineer"]
const RED_IDS: Array[String] = ["clanker", "caveman", "tiefling", "demon", "mech", "hunter", "sniper", "elf", "hiker"]
const FLYER := "dragon" ## le dix-neuvième : en l'air, derrière les bleus
const FLYER_POS := Vector3(-11.5, 2.3, 2.8)
const KEEPER := "druid" ## le vingtième : devant les rangs rouges, son adversaire est le Dragon
const KEEPER_POS := Vector3(7.5, 0, -1.85)
const CAM_POS := Vector3(16.26, 9.0, 16.26) ## ALONG_RIVER × 23, à 9 de haut
const CAM_LOOK := Vector3(0, 1.8, 0)
const CAM_FOV := 40.0          ## ouverture verticale en 16/9 ; élargie sur un écran moins large
const CAM_ASPECT := 16.0 / 9.0
const RANGED_FROM := 4.0       ## portée d'attaque à partir de laquelle un héros tire des projectiles
const BOLT_SPEED := 24.0
const FADE_IN := 0.8           ## durée du fondu du fond de cuir vers la scène
const WARM_FRAMES := 4         ## images rendues avant le fondu (compilation des shaders)
const VEIL := Color(0.05, 0.035, 0.03)
## Calme exigé après un changement de taille de la fenêtre avant de monter la scène : au lancement,
## le passage en plein écran est une animation du système (une seconde environ sous macOS) que le
## chargement de la carte et des modèles ferait saccader et durer.
const SETTLE_MS := 800

static var _seen_size := Vector2i.ZERO ## dernière taille de fenêtre observée, d'un menu à l'autre
static var _resized_at := 0            ## instant de son dernier changement (ms)

var _vp: SubViewport
var _world: Node3D
var _cam: Camera3D
var _fx: Node3D
var _cover: MenuBackdrop
var _step := -1 ## étape de montage ; au-delà de la dernière, la scène est prête
var _warm := 0
var _slots: Array[Dictionary] = [] ## héros à poser : {"id", "team", "pos"}
var _actors: Array[Dictionary] = [] ## héros posés : {"model", "pos", "foe", "wait", "roles", "ranged", "color", "height"}
var _bolt_mesh: SphereMesh


## Fond à poser en premier enfant du menu principal.
static func backdrop() -> Control:
	if DisplayServer.get_name() == "headless":
		return MenuBackdrop.new()
	return MenuScene.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.gui_disable_input = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_world = Node3D.new()
	_vp.add_child(_world)

	var view := TextureRect.new()
	view.texture = _vp.get_texture()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view)
	var veil := Control.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.draw.connect(_draw_veil.bind(veil))
	veil.resized.connect(veil.queue_redraw)
	add_child(veil)
	# Fond de cuir affiché le temps du montage.
	_cover = MenuBackdrop.new(false)
	add_child(_cover)

	for team in 2:
		var ids := BLUE_IDS if team == Game.BLUE else RED_IDS
		var side := -1.0 if team == Game.BLUE else 1.0
		for k in ids.size():
			var rank := k / 3
			var col := k % 3
			var depth := 5.8 + rank * 3.4 + (0.9 if col == 1 else 0.0)
			var along := (col - 1) * 4.4 + (2.2 if rank == 1 else 0.0) - 2.4
			_slots.append({"id": ids[k], "team": team, "pos": TOWARD_RED * side * depth + ALONG_RIVER * along})
	_slots.append({"id": FLYER, "team": Game.BLUE, "pos": FLYER_POS})
	_slots.append({"id": KEEPER, "team": Game.RED, "pos": KEEPER_POS})
	resized.connect(_fit)
	_fit()


## Le rendu suit la taille réelle de la fenêtre (l'interface, elle, est mise à l'échelle).
func _fit() -> void:
	if _vp == null:
		return
	var px := size * get_viewport().get_stretch_transform().get_scale()
	_vp.size = Vector2i(maxi(int(ceilf(px.x)), 64), maxi(int(ceilf(px.y)), 64)) # jamais nul (fenêtre pas encore dimensionnée)
	if _cam != null:
		# Sur un écran moins large que le 16/9, on ouvre l'angle pour garder les deux camps à l'image.
		var aspect := float(_vp.size.x) / float(_vp.size.y)
		var half := tan(deg_to_rad(CAM_FOV * 0.5))
		_cam.fov = rad_to_deg(2.0 * atan(half * maxf(CAM_ASPECT / aspect, 1.0)))


func _process(delta: float) -> void:
	# Suit les réglages d'anticrénelage et de résolution des paramètres.
	_vp.msaa_3d = get_viewport().msaa_3d
	_vp.scaling_3d_scale = get_viewport().scaling_3d_scale
	if _step < 0 and not _window_settled():
		return
	if _step <= _slots.size():
		_build_step()
		return
	if _cover != null:
		_warm += 1
		if _warm == WARM_FRAMES:
			var tw := create_tween()
			tw.tween_property(_cover, "modulate:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(_drop_cover)
	for a in _actors:
		a.wait -= delta
		if a.wait <= 0.0:
			_act(a)


## Vrai quand la fenêtre n'a plus changé de taille depuis SETTLE_MS (au retour d'une partie : aussitôt).
func _window_settled() -> bool:
	var s := get_window().size
	if s != _seen_size:
		_seen_size = s
		_resized_at = Time.get_ticks_msec()
	return Time.get_ticks_msec() - _resized_at >= SETTLE_MS


## Une étape par image : la première laisse le menu s'afficher, la suivante monte le décor,
## puis chaque image pose un héros (le chargement d'un modèle est la partie lente).
func _build_step() -> void:
	_step += 1
	if _step == 0:
		return
	if _step == 1:
		_build_set()
		return
	var slot: Dictionary = _slots[_step - 2]
	_add_hero(slot.id, slot.team, slot.pos, _slots[_foe_of(_step - 2)].pos)
	if _step == _slots.size() + 1:
		for i in _actors.size():
			_actors[i].foe = _actors[_foe_of(i)]
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _drop_cover() -> void:
	_cover.queue_free()
	_cover = null


## Lumière du soir, caméra et carte.
func _build_set() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.02, 0.03, 0.1)
	sky_mat.sky_horizon_color = Color(0.2, 0.14, 0.3)
	sky_mat.ground_horizon_color = Color(0.12, 0.09, 0.18)
	sky_mat.ground_bottom_color = Color(0.02, 0.02, 0.05)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	# Mêmes réglages que la partie (main.gd, _setup_environment), ciel et couleurs du soir en plus.
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.82)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.2
	env.ssao_power = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	# Soleil bas et chaud, lumière d'appoint froide en face.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -38, 0)
	sun.light_color = Color(1.0, 0.72, 0.5)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 75.0
	_world.add_child(sun)
	GraphicsSettings.adopt(we, sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 140, 0)
	fill.light_color = Color(0.55, 0.65, 0.95)
	fill.light_energy = 0.18
	_world.add_child(fill)
	# Le rendu Compatibilité (OpenGL) éclaire nettement plus fort : on le ramène à la même pénombre.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		env.ambient_light_energy = 0.32
		sun.light_energy = 0.6
		fill.light_energy = 0.1

	_cam = Camera3D.new()
	_cam.far = 900.0
	_world.add_child(_cam)
	_cam.look_at_from_position(CAM_POS, CAM_LOOK, Vector3.UP)
	_cam.make_current()
	_fit()

	# La carte du jeu, sans maillage de navigation. Son montage inscrit les remparts dans
	# Game.walls (mini-carte) : on rend la liste telle qu'elle était.
	var walls := Game.walls.duplicate()
	var skip := MapBuilder.skip_bake
	MapBuilder.skip_bake = true
	MapBuilder.build(_world)
	MapBuilder.skip_bake = skip
	Game.walls.assign(walls)

	_fx = Node3D.new()
	_world.add_child(_fx)
	_bolt_mesh = SphereMesh.new()
	_bolt_mesh.radius = 0.5
	_bolt_mesh.height = 1.0
	_bolt_mesh.radial_segments = 12
	_bolt_mesh.rings = 6


## Indice du héros d'en face : même place dans l'autre camp (le Dragon et le Druide se visent).
func _foe_of(i: int) -> int:
	var n := BLUE_IDS.size()
	return n * 4 + 1 - i if i >= n * 2 else (i + n) % (n * 2)


## Pose le modèle d'un héros, construit comme en jeu mais sans l'unité (voir HeroPortraits).
func _add_hero(id: String, team: int, pos: Vector3, facing: Vector3) -> void:
	var body := Node3D.new()
	body.position = pos
	var d := facing - pos
	body.rotation.y = atan2(d.x, d.z)
	_world.add_child(body)
	var h := Game.create_hero(id)
	h.team = team
	h.body = body
	h._build_visual()
	body.scale = Vector3.ONE * h.visual_scale
	var model := h.model
	var roles: Array[String] = []
	if model != null:
		for role in ["attack", "cast", "cast_area", "cast_big"]:
			if model.roles.has(role) and not roles.has(role):
				roles.append(role)
	_actors.append({"model": model, "pos": pos, "foe": {}, "wait": randf_range(0.8, 4.0), "roles": roles,
		"ranged": h.attack_range >= RANGED_FROM, "color": h.color, "height": h.height})
	h.free()


## Un geste de combat de temps à autre ; les tireurs envoient un trait sur le héros d'en face.
func _act(a: Dictionary) -> void:
	a.wait = randf_range(2.2, 5.0)
	var model := a.model as CharacterModel
	if model == null or a.roles.is_empty():
		return
	var role: String = a.roles[0] if randf() < 0.6 else a.roles.pick_random()
	model.play_action(role)
	if a.ranged and not a.foe.is_empty():
		get_tree().create_timer(0.35).timeout.connect(_bolt.bind(a))


func _bolt(a: Dictionary) -> void:
	var foe: Dictionary = a.foe
	var from: Vector3 = a.pos + Vector3(0, a.height * 0.6, 0)
	var to: Vector3 = foe.pos + Vector3(0, foe.height * 0.55, 0)
	from += (to - from).normalized() * 1.0
	var tint: Color = (a.color as Color).lerp(Color.WHITE, 0.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = tint * 1.7 # au-dessus du seuil du halo
	mat.albedo_color.a = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = _bolt_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * 0.26
	mi.position = from
	_fx.add_child(mi)
	# vol, puis éclat qui s'élargit en s'éteignant
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", to, from.distance_to(to) / BOLT_SPEED)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.1, 0.22).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.tween_callback(mi.queue_free)


## Voile posé sur la scène : léger assombrissement, bandes sombres en haut (titre) et en bas.
func _draw_veil(veil: Control) -> void:
	var w := veil.size.x
	var h := veil.size.y
	veil.draw_rect(Rect2(Vector2.ZERO, veil.size), Color(0.07, 0.05, 0.04, 0.14))
	var stops := [[0.0, 0.86], [0.34, 0.08], [0.72, 0.08], [1.0, 0.82]]
	for k in stops.size() - 1:
		var y0: float = h * stops[k][0]
		var y1: float = h * stops[k + 1][0]
		var c0 := Color(VEIL, stops[k][1])
		var c1 := Color(VEIL, stops[k + 1][1])
		veil.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]),
			PackedColorArray([c0, c0, c1, c1]))
