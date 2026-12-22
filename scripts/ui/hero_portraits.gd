class_name HeroPortraits
extends Node
## Portraits des héros : le vrai modèle 3D de chaque héros (même modèle, même équipement et
## même teinte qu'en jeu) est photographié en buste dans un petit studio hors écran
## (SubViewport à monde séparé : lumière principale chaude, contre-jour à la couleur du héros),
## une seule fois, puis gardé en texture. Aucun SubViewport ne tourne ensuite.
##
## Usage : `HeroPortraits.prepare(noeud)` au démarrage d'un écran, puis les fonctions `draw_*`
## dans un `_draw`. Tant que le portrait n'est pas prêt la niche reste vide ; si le rendu est
## impossible (mode sans affichage), l'emblème héraldique du héros le remplace.
##
## Mise au point : `-- --dump-portraits=dossier` enregistre les portraits en PNG,
## `-- --no-portraits` force le repli sur les emblèmes.

const BAKE_SIZE := Vector2i(640, 800)   ## image maîtresse (buste, format 4:5)
const ROUND_SPAN := 0.8                 ## largeur d'image couverte par un médaillon rond
const FOV := 20.0

## Cadrage propre à chaque héros : angle de trois quarts (degrés, positif : regarde vers la
## droite de l'image), instant de la pose dans l'animation de repos (ou dans l'animation `anim`), hauteur visée au-dessus
## de l'os de la tête, hauteur de scène couverte par l'image (pour un modèle d'échelle 1) et
## centre de la tête dans l'image (pour le recadrage des médaillons ronds).
const FRAMING := {
	"archer": {"yaw": 24.0, "pose": 0.3, "anim": "1H_Ranged_Aiming", "lift": 0.34, "span": 1.9, "face": Vector2(0.44, 0.47)},
	"mage": {"yaw": -22.0, "pose": 0.6, "anim": "2H_Melee_Idle", "lift": 0.46, "span": 2.2, "face": Vector2(0.52, 0.5)},
	"barbarian": {"yaw": -24.0, "pose": 0.4, "lift": 0.36, "span": 1.95, "face": Vector2(0.56, 0.44)},
	"hunter": {"yaw": -26.0, "pose": 0.3, "anim": "2H_Ranged_Aiming", "lift": 0.34, "span": 1.9, "face": Vector2(0.5, 0.47)},
	"sniper": {"yaw": -26.0, "pose": 0.3, "lift": 0.3, "span": 2.5, "face": Vector2(0.5, 0.46)},
	"soldier": {"yaw": 22.0, "pose": 0.3, "lift": 0.36, "span": 1.95, "face": Vector2(0.46, 0.44)},
	"engineer": {"yaw": 30.0, "pose": 0.3, "anim": "1H_Ranged_Aiming", "lift": 0.34, "span": 1.9, "face": Vector2(0.47, 0.44)},
	"mech": {"yaw": 24.0, "pose": 0.3, "anim": "1H_Ranged_Aiming", "lift": 0.36, "span": 2.0, "face": Vector2(0.48, 0.45)},
	"clanker": {"yaw": -20.0, "pose": 0.3, "lift": -0.2, "span": 2.0, "face": Vector2(0.5, 0.45)},
	"golem": {"yaw": -22.0, "pose": 0.3, "lift": -0.25, "span": 2.3, "face": Vector2(0.5, 0.45)},
	"demon": {"yaw": -22.0, "pose": 0.3, "lift": 0.3, "span": 3.7, "face": Vector2(0.5, 0.52)},
	"dragon": {"yaw": -22.0, "pose": 0.0, "lift": 0.28, "span": 2.7, "face": Vector2(0.5, 0.5)},
	"druid": {"yaw": -22.0, "pose": 0.3, "lift": 0.5, "span": 2.6, "face": Vector2(0.5, 0.55)},
	"hiker": {"yaw": -20.0, "pose": 0.3, "lift": 0.0, "span": 2.0, "face": Vector2(0.5, 0.45)},
	"elf": {"yaw": -18.0, "pose": 0.3, "lift": 0.0, "span": 2.0, "face": Vector2(0.5, 0.45)},
	"blackknight": {"yaw": -20.0, "pose": 0.3, "lift": -0.1, "span": 2.6, "face": Vector2(0.5, 0.42)},
	"caveman": {"yaw": -22.0, "pose": 0.3, "lift": 0.38, "span": 2.0, "face": Vector2(0.5, 0.46)},
	"tiefling": {"yaw": 24.0, "pose": 0.3, "lift": 0.42, "span": 2.05, "face": Vector2(0.48, 0.5)},
	"witch": {"yaw": 22.0, "pose": 0.3, "lift": 0.5, "span": 2.25, "face": Vector2(0.48, 0.52)},
	"vampire": {"yaw": -22.0, "pose": 0.3, "lift": 0.36, "span": 1.95, "face": Vector2(0.5, 0.44)},
}

static var _cache := {}                 ## clé « id:équipe » -> {"color": Texture2D, "grey": Texture2D}
static var _queue: Array[String] = []
static var _baker: HeroPortraits = null
static var _disabled := false
static var _dump_dir := ""

var _busy := false


# --- Interface publique --------------------------------------------------------------------------

## Lance (une fois) la préparation des portraits de l'équipe bleue. `host` : un nœud de la scène.
static func prepare(host: Node) -> void:
	if _disabled or host == null or not host.is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		_disabled = true # pas de rendu : les écrans retombent sur les emblèmes
		return
	if not is_instance_valid(_baker):
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--dump-portraits="):
				_dump_dir = a.get_slice("=", 1)
			elif a == "--no-portraits":
				_disabled = true
				return
		_baker = HeroPortraits.new()
		_baker.name = "HeroPortraits"
		_baker.process_mode = Node.PROCESS_MODE_ALWAYS
		host.get_tree().root.add_child.call_deferred(_baker)
	for info in Game.HEROES:
		_request("%s:%d" % [String(info.id), Game.BLUE])


## Portrait du héros `id` pour l'équipe `team` (version grisée si `grey`), ou null s'il n'est
## pas (encore) disponible. Un portrait manquant est mis en file de préparation.
static func texture(id: String, team: int, grey := false) -> Texture2D:
	var key := "%s:%d" % [id, team]
	if _cache.has(key):
		return _cache[key].grey if grey else _cache[key].color
	_request(key)
	return null


## Vrai tant qu'un portrait peut encore arriver (préparation en cours).
static func pending(id: String, team: int) -> bool:
	return not _disabled and is_instance_valid(_baker) and not _cache.has("%s:%d" % [id, team])


static func _request(key: String) -> void:
	if _disabled or _cache.has(key) or _queue.has(key) or not is_instance_valid(_baker):
		return
	_queue.append(key)
	_baker.set_process(true)


# --- Dessin ---------------------------------------------------------------------------------------

## Buste dans un disque (sans cadre) : fond en dégradé à la couleur `tone`, portrait, ombre de
## bord. Le contrôle appelant doit filtrer ses textures avec mipmaps (voir `setup_canvas`).
static func draw_round(ci: CanvasItem, id: String, team: int, c: Vector2, r: float, tone: Color, grey := false, alpha := 1.0) -> void:
	if grey:
		tone = Color(0.3, 0.29, 0.28)
	var n := 48
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var aspect := float(BAKE_SIZE.x) / BAKE_SIZE.y
	var face: Vector2 = FRAMING.get(id, FRAMING.archer).face
	for k in n:
		var d := Vector2.from_angle(TAU * k / n)
		pts.append(c + d * r)
		uvs.append(face + Vector2(d.x, d.y * aspect) * ROUND_SPAN * 0.5)
	# fond : lueur derrière la tête, bords sombres
	var glow := c + Vector2(0, -r * 0.15)
	var bg_in := Color(tone.darkened(0.42), alpha)
	var bg_out := Color(tone.darkened(0.88), alpha)
	for k in n:
		ci.draw_polygon(PackedVector2Array([glow, pts[k], pts[(k + 1) % n]]), PackedColorArray([bg_in, bg_out, bg_out]))
	var tex := texture(id, team, grey)
	if tex != null:
		ci.draw_colored_polygon(pts, Color(1, 1, 1, alpha), uvs, tex)
	elif not pending(id, team):
		var e := r * 1.1
		UiIcons.draw_emblem(ci, id, Rect2(c - Vector2(e, e) * 0.5, Vector2(e, e)), Color(UiStyle.GOLD_LIGHT if not grey else UiStyle.MUTED, alpha))
	# ombre de bord, plus marquée en bas (le buste se fond dans le cadre)
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var s0 := Color(0, 0, 0, (0.38 + 0.3 * maxf(sin(a0), 0.0)) * alpha)
		var s1 := Color(0, 0, 0, (0.38 + 0.3 * maxf(sin(a1), 0.0)) * alpha)
		var q0 := c + Vector2.from_angle(a0) * r * 0.74
		var q1 := c + Vector2.from_angle(a1) * r * 0.74
		ci.draw_polygon(PackedVector2Array([q0, pts[k], pts[(k + 1) % n], q1]), PackedColorArray([Color(0, 0, 0, 0), s0, s1, Color(0, 0, 0, 0)]))


## Médaillon complet : anneau de métal biseauté (`rim`), buste, cabochons.
static func draw_medallion(ci: CanvasItem, id: String, team: int, c: Vector2, r: float, tone: Color, rim := UiStyle.GOLD, grey := false, alpha := 1.0) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.06), r + 2.0, Color(0, 0, 0, 0.4 * alpha), true, -1.0, true)
	ci.draw_circle(c, r, Color(UiStyle.INK, alpha), true, -1.0, true)
	var w := maxf(r * 0.09, 2.0)
	ci.draw_circle(c, r - 1.2, Color(rim.darkened(0.42), alpha), true, -1.0, true)
	ci.draw_arc(c, r - 1.2 - w * 0.5, PI * 0.95, PI * 1.8, 32, Color(rim.lightened(0.35), alpha), w * 0.55, true)
	ci.draw_arc(c, r - 1.2 - w * 0.5, PI * 1.8, PI * 2.2, 16, Color(rim, alpha), w * 0.55, true)
	ci.draw_circle(c, r - 1.2 - w, Color(UiStyle.INK, alpha), true, -1.0, true)
	draw_round(ci, id, team, c, r - 2.2 - w, tone, grey, alpha)


## Portrait en niche cintrée (grand format) : fond, buste, cadre de bronze à double filet doré.
static func draw_niche(ci: CanvasItem, id: String, team: int, r: Rect2, tone: Color, rim := UiStyle.GOLD, grey := false) -> void:
	if grey:
		tone = Color(0.3, 0.29, 0.28)
	var arch := _arch_points(r, 0.0)
	var shadow := PackedVector2Array()
	for p in _arch_points(r, -4.0):
		shadow.append(p + Vector2(0, 3))
	ci.draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	# fond : dégradé vertical, lueur derrière la tête
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	for p in arch:
		var t := clampf((p.y - r.position.y) / r.size.y, 0.0, 1.0)
		cols.append(tone.darkened(0.42).lerp(tone.darkened(0.9), clampf(absf(t - 0.36) * 1.6, 0.0, 1.0)))
		uvs.append((p - r.position) / r.size)
	ci.draw_polygon(arch, cols)
	var tex := texture(id, team, grey)
	if tex != null:
		ci.draw_colored_polygon(arch, Color.WHITE, uvs, tex)
	elif not pending(id, team):
		var e := r.size.x * 0.6
		UiIcons.draw_emblem(ci, id, Rect2(r.get_center() - Vector2(e, e) * 0.5, Vector2(e, e)), UiStyle.GOLD_LIGHT)
	# voile sombre au pied du buste
	var base_h := r.size.y * 0.3
	ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y - base_h), Vector2(r.end.x, r.end.y - base_h), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.6)]))
	# cadre : bronze sombre, filet d'or, liseré clair
	var outer := _arch_points(r, -1.5)
	outer.append(outer[0])
	ci.draw_polyline(outer, UiStyle.INK, 7.0, true)
	ci.draw_polyline(outer, rim.darkened(0.45), 4.6, true)
	var line := _arch_points(r, -2.4)
	line.append(line[0])
	ci.draw_polyline(line, rim, 1.6, true)
	var fine := _arch_points(r, 2.6)
	fine.append(fine[0])
	ci.draw_polyline(fine, Color(rim.lightened(0.3), 0.55), 1.0, true)
	# clé de voûte et pieds
	UiStyle.draw_diamond(ci, Vector2(r.get_center().x, r.position.y - 1.5), 5.0, rim)
	for x in [r.position.x - 1.5, r.end.x + 1.5]:
		UiStyle.draw_diamond(ci, Vector2(x, r.end.y + 1.5), 3.4, rim)


## Petit écu armorié (emblème de classe) à poser en insigne sur un coin de cadre.
static func draw_badge(ci: CanvasItem, id: String, c: Vector2, w: float, field: Color, rim := UiStyle.GOLD) -> void:
	var r := Rect2(c.x - w * 0.5, c.y - w * 0.6, w, w * 1.2)
	ci.draw_circle(c + Vector2(0, 1.5), w * 0.6, Color(0, 0, 0, 0.3), true, -1.0, true)
	UiIcons.draw_crest(ci, id, r, field, rim)


## Règle le filtrage des textures d'un contrôle qui dessine des portraits (réduction nette).
static func setup_canvas(ci: CanvasItem) -> void:
	ci.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Contour d'une niche cintrée (arc en plein cintre), rétréci de `inset` (négatif : agrandi).
static func _arch_points(r: Rect2, inset: float) -> PackedVector2Array:
	var q := r.grow(-inset)
	var rad := q.size.x * 0.5
	var pts := PackedVector2Array([Vector2(q.position.x, q.end.y), Vector2(q.position.x, q.position.y + rad)])
	var cc := Vector2(q.get_center().x, q.position.y + rad)
	for k in range(1, 24):
		pts.append(cc + Vector2.from_angle(PI + PI * k / 24.0) * rad)
	pts.append(Vector2(q.end.x, q.position.y + rad))
	pts.append(q.end)
	return pts


# --- Préparation (studio hors écran) ----------------------------------------------------------------

func _process(_delta: float) -> void:
	if _busy:
		return
	if _queue.is_empty():
		set_process(false)
		return
	_bake(_queue.duplicate())


func _bake(keys: Array[String]) -> void:
	_busy = true
	var t0 := Time.get_ticks_msec()
	var stages: Array[Dictionary] = []
	for key in keys:
		stages.append(_build_stage(key))
	await get_tree().process_frame # les modèles sont prêts, les squelettes posés
	for st in stages:
		_pose_and_frame(st)
		(st.vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for st in stages:
		st.color = (st.vp as SubViewport).get_texture().get_image()
		# seconde prise, grisée (héros mort, défaite)
		var env := st.env as Environment
		env.adjustment_saturation = 0.08
		env.adjustment_brightness = 0.72
		(st.vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for st in stages:
		var grey: Image = (st.vp as SubViewport).get_texture().get_image()
		var entry := {"color": _to_texture(st.color), "grey": _to_texture(grey)}
		if entry.color != null and entry.grey != null:
			_cache[st.key] = entry
			if _dump_dir != "":
				(st.color as Image).save_png(_dump_dir.path_join("portrait_%s.png" % String(st.key).replace(":", "_")))
		_queue.erase(st.key)
		(st.vp as SubViewport).queue_free()
	if _dump_dir != "":
		print("[portraits] %d portraits en %d ms" % [stages.size(), Time.get_ticks_msec() - t0])
	_busy = false


func _to_texture(img: Image) -> Texture2D:
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Monte le studio d'un portrait : SubViewport à monde séparé, modèle du héros, lumières.
func _build_stage(key: String) -> Dictionary:
	var id := key.get_slice(":", 0)
	var team := key.get_slice(":", 1).to_int()
	var vp := SubViewport.new()
	vp.size = BAKE_SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.positional_shadow_atlas_size = 2048
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)

	# Le héros construit son visuel exactement comme en jeu, dans un corps posé dans le studio.
	var body := Node3D.new()
	vp.add_child(body)
	var h := Game.create_hero(id)
	h.team = team
	h.body = body
	h._build_visual()
	var model := h.model
	var tone := h.color if team == Game.BLUE else Color(0.95, 0.4, 0.32)
	h.free()
	for child in body.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is TorusMesh:
			(child as MeshInstance3D).visible = false # anneau d'équipe au sol

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.5, 0.42)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	var cam := Camera3D.new()
	cam.fov = FOV
	cam.environment = env
	cam.near = 0.5
	cam.far = 40.0
	vp.add_child(cam)
	return {"key": key, "id": id, "vp": vp, "model": model, "cam": cam, "env": env, "tone": tone}


## Fige la pose, place la caméra en trois quarts sur le buste et dispose les trois lumières.
func _pose_and_frame(st: Dictionary) -> void:
	var model := st.model as CharacterModel
	var vp := st.vp as SubViewport
	var cam := st.cam as Camera3D
	var f: Dictionary = FRAMING.get(st.id, FRAMING.archer)
	var s := 1.0
	var head := Vector3(0, 1.2, 0)
	if model != null:
		s = model.model_scale
		head *= s
		model.set_process(false)
		var player := model.player
		if player != null:
			var anim: String = f.get("anim", model.roles.get("idle", "Idle"))
			if player.has_animation(anim):
				player.play(anim)
				player.seek(fmod(float(f.pose), player.get_animation(anim).length), true)
				player.speed_scale = 0.0
		var sk := model.skeleton
		if sk != null:
			sk.force_update_all_bone_transforms()
			var bone := sk.find_bone("head")
			if bone >= 0:
				head = sk.global_transform * sk.get_bone_global_pose(bone).origin
	var target := head + Vector3(0, float(f.lift) * s, 0)
	var yaw := deg_to_rad(float(f.yaw))
	var dist := float(f.span) * s * 0.5 / tan(deg_to_rad(FOV * 0.5))
	# le modèle regarde vers +Z ; la caméra tourne autour de lui, un peu au-dessus du regard
	var dir := Vector3(sin(yaw), 0.1, cos(yaw)).normalized()
	cam.position = target + dir * dist
	cam.look_at(target, Vector3.UP)

	var side := -signf(yaw) # la lumière principale éclaire la joue tournée vers la caméra
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.93, 0.8)
	key_light.light_energy = 1.55
	key_light.shadow_enabled = true
	key_light.shadow_blur = 2.5
	key_light.shadow_opacity = 0.5
	key_light.directional_shadow_max_distance = 30.0
	vp.add_child(key_light)
	_aim_light(key_light, Vector3(sin(yaw + side * 0.75), 0.75, cos(yaw + side * 0.75)))
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.7, 0.78, 1.0)
	fill.light_energy = 0.35
	vp.add_child(fill)
	_aim_light(fill, Vector3(sin(yaw - side * 0.9), 0.1, cos(yaw - side * 0.9)))
	var rim := DirectionalLight3D.new()
	rim.light_color = (st.tone as Color).lightened(0.25)
	rim.light_energy = 4.0
	vp.add_child(rim)
	_aim_light(rim, Vector3(sin(yaw - side * 2.1), 0.4, cos(yaw - side * 2.1)))


## Oriente une lumière directionnelle pour qu'elle vienne de la direction `from`.
func _aim_light(light: DirectionalLight3D, from: Vector3) -> void:
	light.look_at_from_position(from.normalized() * 10.0, Vector3.ZERO, Vector3.UP)
