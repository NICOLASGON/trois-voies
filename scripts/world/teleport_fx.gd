class_name TeleportFx
extends RefCounted
## Effets des téléportations : briques communes (cercle runique, colonne de lumière, lucioles,
## étincelles), dissolution d'un personnage en lumière, départ et arrivée du rappel,
## Transfert du Mage (image rémanente, traînée, éclats).
## Tout est purement visuel : aucune règle de jeu ne dépend de ces noeuds, qui se libèrent seuls.

const CIRCLE_SHADER := preload("res://shaders/recall_circle.gdshader")
const BEAM_SHADER := preload("res://shaders/light_beam.gdshader")
const DISSOLVE_SHADER := preload("res://shaders/dissolve.gdshader")
const GHOST_SHADER := preload("res://shaders/ghost.gdshader")
const STREAK_SHADER := preload("res://shaders/streak.gdshader")

## Or pâle : coeur des traits et des éclats, commun aux deux équipes.
const HOLY := Color(1.0, 0.93, 0.72)
const META_DISSOLVE := &"tp_dissolve"

static var _dot_tex: GradientTexture2D = null
static var _mote_material: StandardMaterial3D = null
static var _fade_ramp: GradientTexture1D = null
static var _scale_curve: CurveTexture = null


## Suit le brouillard de guerre : l'effet n'est montré que si le joueur voit l'unité.
class FogFollower:
	extends Node3D
	var unit: Unit = null

	func _process(_delta: float) -> void:
		if is_instance_valid(unit):
			visible = not unit.fog_hidden


## Couleur d'équipe éclaircie, pour les lumières et les particules.
static func glow_color(c: Color, amount := 0.35) -> Color:
	return c.lerp(Color(1, 1, 1), amount)


# --- Briques ---------------------------------------------------------------

## Cercle runique posé au sol, de rayon `radius` (voir shaders/recall_circle.gdshader).
static func circle(radius: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0 / 0.92
	mi.mesh = plane
	var m := ShaderMaterial.new()
	m.shader = CIRCLE_SHADER
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("hot", HOLY)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.13
	return mi


## Colonne de lumière (cylindre sans fond) : base au sol, hauteur `height`.
static func beam(radius: float, height: float, color: Color, intensity := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 32
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	mi.mesh = cyl
	var m := ShaderMaterial.new()
	m.shader = BEAM_SHADER
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("intensity", intensity)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(radius, height, radius)
	mi.position.y = height * 0.5 + 0.05
	return mi


static func _dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.45))
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.width = 32
		_dot_tex.height = 32
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
	return _dot_tex


static func _mote_mat() -> StandardMaterial3D:
	if _mote_material == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _dot()
		_mote_material = m
	return _mote_material


## Système de particules lumineuses (points doux additifs). Le réglage du mouvement
## est laissé à l'appelant, via le ParticleProcessMaterial renvoyé dans `process_material`.
static func particles(amount: int, lifetime: float, color: Color, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 14, 12))
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _mote_mat()
	p.draw_pass_1 = q
	if _fade_ramp == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.15, Color(1, 1, 1, 1))
		g.add_point(0.6, Color(1, 1, 1, 0.9))
		_fade_ramp = GradientTexture1D.new()
		_fade_ramp.gradient = g
		var c := Curve.new()
		c.add_point(Vector2(0.0, 0.5))
		c.add_point(Vector2(0.2, 1.0))
		c.add_point(Vector2(1.0, 0.15))
		_scale_curve = CurveTexture.new()
		_scale_curve.curve = c
	var pm := ParticleProcessMaterial.new()
	pm.color = Color(color.r * 2.2, color.g * 2.2, color.b * 2.2, 1.0)
	pm.color_ramp = _fade_ramp
	pm.scale_curve = _scale_curve
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.gravity = Vector3.ZERO
	p.process_material = pm
	return p


## Gerbe d'étincelles, en une fois, ajoutée à `parent` (position locale `pos`).
static func sparks(parent: Node3D, pos: Vector3, color: Color, amount: int, speed: float, lifetime := 0.5,
		dir := Vector3.UP, spread := 180.0, gravity := Vector3(0, -6.0, 0), size := 0.22) -> GPUParticles3D:
	var p := particles(amount, lifetime, color, size)
	p.one_shot = true
	p.explosiveness = 0.92
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed
	pm.damping_min = speed * 0.8
	pm.damping_max = speed * 1.4
	pm.gravity = gravity
	p.position = pos
	parent.add_child(p)
	p.emitting = true
	return p


static func light(color: Color, light_range: float, energy: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = light_range
	l.light_energy = energy
	l.shadow_enabled = false
	l.position.y = 1.4
	return l


## Anneau lumineux au sol qui passe du rayon `from` au rayon `to` en s'effaçant.
static func ring(parent: Node3D, color: Color, from: float, to: float, duration: float) -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.94
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = t
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(color.r * 2.5, color.g * 2.5, color.b * 2.5, 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.18
	mi.scale = Vector3(from, 0.15, from)
	parent.add_child(mi)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(to, 0.15, to), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


static func _fx_node(pos: Vector3, lifetime: float, follow: Unit = null) -> Node3D:
	var n: Node3D
	if follow != null:
		var f := FogFollower.new()
		f.unit = follow
		f.visible = not follow.fog_hidden
		n = f
	else:
		n = Node3D.new()
	Game.fx_root.add_child(n)
	n.global_position = Vector3(pos.x, 0.0, pos.z)
	var tw := n.create_tween()
	tw.tween_interval(lifetime)
	tw.tween_callback(n.queue_free)
	return n


## Anime un paramètre de shader de `from` à `to` (les paramètres jamais écrits n'existent pas
## encore comme propriétés du matériau : on passe donc par set_shader_parameter).
static func tween_param(tw: Tween, mat: Material, param: String, from: float, to: float, duration: float) -> MethodTweener:
	var sm := mat as ShaderMaterial
	return tw.tween_method(func(v: float) -> void: sm.set_shader_parameter(param, v), from, to, duration)


# --- Dissolution d'un personnage ---------------------------------------------

## Règle la dissolution d'une unité : 0 = intacte, 1 = entièrement changée en lumière.
## Le premier appel remplace ses matériaux par le shader de dissolution ; `dissolve_stop` les rend.
static func dissolve_set(u: Unit, amount: float, color: Color) -> void:
	NetEvents.fx("tp.dissolve_set", [u, amount, color])
	if u.body == null:
		return
	if not u.body.has_meta(META_DISSOLVE):
		_dissolve_begin(u, color)
	var st: Dictionary = u.body.get_meta(META_DISSOLVE)
	for m: ShaderMaterial in st.mats:
		m.set_shader_parameter("progress", amount)
		m.set_shader_parameter("base_y", u.body.global_position.y)


static func _dissolve_material(src: Material, color: Color, h: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = DISSOLVE_SHADER
	m.set_shader_parameter("edge_color", glow_color(color, 0.3))
	m.set_shader_parameter("height", h)
	var base := src as BaseMaterial3D
	if base != null:
		m.set_shader_parameter("albedo", base.albedo_color)
		if base.albedo_texture != null:
			m.set_shader_parameter("albedo_tex", base.albedo_texture)
		if base.emission_enabled:
			m.set_shader_parameter("emission", base.emission * base.emission_energy_multiplier)
	return m


static func _dissolve_begin(u: Unit, color: Color) -> void:
	var mats: Array[ShaderMaterial] = []
	var saved: Array = [] # [maillage, indice de surface (-1 : material_override), matériau d'origine, surcouche]
	for node in u.body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.visible or mi.mesh == null:
			continue
		if mi.material_override != null:
			var m := _dissolve_material(mi.material_override, color, u.height)
			saved.append([mi, -1, mi.material_override, mi.material_overlay])
			mi.material_override = m
			mats.append(m)
		else:
			for s in mi.mesh.get_surface_count():
				var m := _dissolve_material(mi.get_active_material(s), color, u.height)
				saved.append([mi, s, mi.get_surface_override_material(s), mi.material_overlay])
				mi.set_surface_override_material(s, m)
				mats.append(m)
		# La teinte d'équipe (surcouche) redessinerait la silhouette dissoute.
		mi.material_overlay = null
	u.body.set_meta(META_DISSOLVE, {"mats": mats, "saved": saved, "tween": null})


## Rend à l'unité ses matériaux d'origine.
static func dissolve_stop(u: Unit) -> void:
	NetEvents.fx("tp.dissolve_stop", [u])
	if u.body == null or not u.body.has_meta(META_DISSOLVE):
		return
	var st: Dictionary = u.body.get_meta(META_DISSOLVE)
	u.body.remove_meta(META_DISSOLVE)
	var tw := st.tween as Tween
	if tw != null and tw.is_valid():
		tw.kill()
	for e: Array in st.saved:
		# Un décor éphémère du corps (éclat, plaque…) a pu disparaître entre-temps : à vérifier avant le cast.
		if not is_instance_valid(e[0]):
			continue
		var mi := e[0] as MeshInstance3D
		if e[1] < 0:
			mi.material_override = e[2]
		else:
			mi.set_surface_override_material(e[1], e[2])
		mi.material_overlay = e[3]


## Annule une dissolution restée sans suite, sauf si l'unité est en train de se matérialiser. Un client
## ne reçoit pas la fin d'un rappel ennemi dont l'arrivée est hors de sa vue : sans cela, le héros
## reviendrait avec un corps invisible sous sa barre de vie. Local : rien n'est diffusé.
static func dissolve_abandon(u: Unit) -> void:
	if u.body == null or not u.body.has_meta(META_DISSOLVE):
		return
	var tw := (u.body.get_meta(META_DISSOLVE) as Dictionary).tween as Tween
	if tw != null and tw.is_valid():
		return
	NetEvents.mute()
	dissolve_stop(u)
	NetEvents.unmute()


## L'unité se matérialise (de la tête vers les pieds) en `duration` secondes.
static func materialise(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("tp.materialise", [u, color, duration])
	if u.body == null:
		return
	NetEvents.mute()
	dissolve_set(u, 1.0, color)
	NetEvents.unmute()
	var st: Dictionary = u.body.get_meta(META_DISSOLVE)
	var old := st.tween as Tween
	if old != null and old.is_valid():
		old.kill()
	var tw := u.create_tween()
	tw.tween_method(func(v: float) -> void: TeleportFx.dissolve_set(u, v, color), 1.0, 0.0, duration)
	tw.tween_callback(func() -> void: TeleportFx.dissolve_stop(u))
	st.tween = tw


# --- Rappel ------------------------------------------------------------------

## Départ du rappel : implosion à l'endroit que le héros quitte, et trait de lumière vers le ciel.
static func recall_depart(pos: Vector3, color: Color, shown: bool) -> void:
	NetEvents.fx("tp.recall_depart", [pos, color, shown])
	var n := _fx_node(pos, 1.3)
	n.visible = shown
	var bright := glow_color(color, 0.45)
	# Trait de lumière qui s'affine en montant
	var shaft := beam(0.9, 14.0, bright, 1.6)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("streaks", 0.25)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("top_fade", 0.7)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("speed", 5.0)
	n.add_child(shaft)
	var tw := shaft.create_tween().set_parallel(true)
	tw.tween_property(shaft, "scale", Vector3(0.05, 14.0, 0.05), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween_param(tw, shaft.material_override, "intensity", 1.6, 0.0, 0.5).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(shaft.queue_free)
	# Implosion : un anneau se referme sur le héros, puis l'onde repart
	ring(n, HOLY, 2.9, 0.15, 0.28)
	var back := n.create_tween()
	back.tween_interval(0.22)
	back.tween_callback(func() -> void: TeleportFx.ring(n, bright, 0.3, 3.6, 0.5))
	sparks(n, Vector3(0, 1.2, 0), bright, 36, 13.0, 0.9, Vector3.UP, 28.0, Vector3(0, 3.0, 0), 0.26)
	sparks(n, Vector3(0, 0.4, 0), HOLY, 20, 6.0, 0.6, Vector3.UP, 85.0, Vector3(0, -3.0, 0), 0.18)
	var l := light(bright, 9.0, 7.0)
	n.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.45)


## Arrivée du rappel devant l'église : la lumière descend, le cercle s'imprime une dernière fois
## et le héros se matérialise.
static func recall_arrive(hero: Unit, color: Color) -> void:
	NetEvents.fx("tp.recall_arrive", [hero, color])
	var n := _fx_node(hero.global_position, 1.9, hero)
	var bright := glow_color(color, 0.45)
	# Colonne large qui se resserre sur le héros
	var shaft := beam(1.5, 13.0, glow_color(color, 0.25), 1.1)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("streaks", 0.45)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("top_fade", 0.6)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("speed", -4.0)
	n.add_child(shaft)
	var tw := shaft.create_tween().set_parallel(true)
	tw.tween_property(shaft, "scale", Vector3(0.1, 13.0, 0.1), 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween_param(tw, shaft.material_override, "intensity", 1.1, 0.0, 0.8).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(shaft.queue_free)
	# Le cercle complet, qui s'éteint doucement
	var c := circle(RecallFx.RADIUS, color)
	(c.material_override as ShaderMaterial).set_shader_parameter("progress", 1.0)
	(c.material_override as ShaderMaterial).set_shader_parameter("flash", 0.6)
	c.scale = Vector3.ONE * 0.55
	n.add_child(c)
	var tc := c.create_tween().set_parallel(true)
	tc.tween_property(c, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween_param(tc, c.material_override, "flash", 0.6, 0.0, 0.5)
	tween_param(tc, c.material_override, "fade", 1.0, 0.0, 0.9).set_delay(0.6)
	ring(n, HOLY, 0.4, 4.2, 0.6)
	# Lucioles qui retombent autour du héros
	var motes := sparks(n, Vector3(0, 3.4, 0), bright, 30, 4.0, 1.2, Vector3.DOWN, 70.0, Vector3(0, -2.5, 0), 0.2)
	(motes.process_material as ParticleProcessMaterial).emission_sphere_radius = 1.2
	var l := light(bright, 9.0, 6.0)
	n.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.8)
	NetEvents.mute()
	materialise(hero, color, 0.55)
	NetEvents.unmute()


# --- Transfert du Mage ---------------------------------------------------------

## Image rémanente : copie figée du modèle, en silhouette lumineuse qui s'efface.
static func ghost(u: Unit, color: Color, duration: float, parent: Node3D = null) -> void:
	NetEvents.fx("tp.ghost", [u, color, duration, parent])
	if u.model == null or u.model.get_child_count() == 0:
		return
	var src := u.model.get_child(0) as Node3D
	if src == null:
		return
	var g := src.duplicate() as Node3D
	for ap in g.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.free()
	# La pose de l'instant est recopiée os par os.
	var from_sk := u.model.skeleton
	var to_sk := g.find_child("Skeleton3D", true, false) as Skeleton3D
	if from_sk != null and to_sk != null and to_sk.get_bone_count() == from_sk.get_bone_count():
		for b in from_sk.get_bone_count():
			to_sk.set_bone_pose(b, from_sk.get_bone_pose(b))
	var m := ShaderMaterial.new()
	m.shader = GHOST_SHADER
	m.set_shader_parameter("tint", color)
	for node in g.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		mi.material_override = m
		mi.material_overlay = null
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.get_surface_override_material_count():
			mi.set_surface_override_material(s, null)
	var xf := src.global_transform
	(parent if parent != null else Game.fx_root).add_child(g)
	g.global_transform = xf
	var tw := g.create_tween().set_parallel(true)
	tween_param(tw, m, "alpha", 1.0, 0.0, duration).set_ease(Tween.EASE_IN)
	tw.tween_property(g, "scale", g.scale * Vector3(1.12, 1.04, 1.12), duration)
	tw.chain().tween_callback(g.queue_free)


## Départ du Transfert (à appeler avant de déplacer le héros) : silhouette rémanente et gerbe d'étincelles.
static func blink_out(u: Unit, color: Color) -> void:
	NetEvents.fx("tp.blink_out", [u, color])
	var n := _fx_node(u.global_position, 0.9)
	n.visible = not u.fog_hidden
	NetEvents.mute()
	ghost(u, color, 0.36, n)
	NetEvents.unmute()
	var bright := glow_color(color, 0.3)
	sparks(n, Vector3(0, 1.4, 0), bright, 26, 7.0, 0.38, Vector3.UP, 180.0, Vector3(0, -2.0, 0), 0.2)
	ring(n, bright, 1.6, 0.2, 0.2)
	var l := light(bright, 6.0, 4.0)
	n.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.25)


## Arrivée du Transfert (héros déjà déplacé) : traînée depuis `from`, éclat, anneau et matérialisation.
static func blink_in(u: Unit, from: Vector3, color: Color) -> void:
	NetEvents.fx("tp.blink_in", [u, from, color])
	var to := u.global_position
	var n := _fx_node(to, 0.9)
	n.visible = not u.fog_hidden
	var bright := glow_color(color, 0.3)
	var d := Vector3(from.x - to.x, 0.0, from.z - to.z)
	var dist := d.length()
	if dist > 0.5:
		# Ruban entre les deux points, à hauteur de poitrine
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(dist, 1.5)
		mi.mesh = plane
		var m := ShaderMaterial.new()
		m.shader = STREAK_SHADER
		m.set_shader_parameter("tint", bright)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		# L'axe X local du plan (UV.x croissant) pointe du départ vers l'arrivée.
		var x := -d / dist
		mi.global_transform = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), to + d * 0.5 + Vector3(0, 1.3, 0))
		var tw := mi.create_tween()
		tween_param(tw, m, "t", 0.0, 1.0, 0.3)
		tw.tween_callback(mi.queue_free)
		# Poussières d'arcane semées le long du trajet
		var dust := particles(22, 0.4, bright, 0.16)
		dust.one_shot = true
		dust.explosiveness = 1.0
		var pm := dust.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(dist * 0.5, 0.5, 0.3)
		pm.direction = Vector3.UP
		pm.spread = 60.0
		pm.initial_velocity_min = 0.3
		pm.initial_velocity_max = 1.4
		n.add_child(dust)
		dust.global_transform = mi.global_transform
		dust.emitting = true
	# Éclat d'arrivée
	var shaft := beam(0.8, 5.0, bright, 1.1)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("streaks", 0.3)
	(shaft.material_override as ShaderMaterial).set_shader_parameter("speed", 6.0)
	n.add_child(shaft)
	var ts := shaft.create_tween().set_parallel(true)
	ts.tween_property(shaft, "scale", Vector3(0.1, 5.0, 0.1), 0.28).set_ease(Tween.EASE_IN)
	tween_param(ts, shaft.material_override, "intensity", 1.1, 0.0, 0.28)
	ts.chain().tween_callback(shaft.queue_free)
	ring(n, bright, 0.4, 2.6, 0.32)
	sparks(n, Vector3(0, 1.4, 0), bright, 30, 8.0, 0.38, Vector3.UP, 180.0, Vector3(0, -2.0, 0), 0.2)
	var l := light(bright, 7.0, 5.0)
	n.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.3)
	NetEvents.mute()
	materialise(u, color, 0.22)
	NetEvents.unmute()


# --- Démonstration (captures de test) -------------------------------------------

## Arguments de lancement (après `--`), pour les captures :
##   --demo-recall=T          le héros du joueur lance son rappel à l'instant T (secondes de jeu)
##   --demo-recall-cancel=T   il l'annule à l'instant T
##   --demo-blink=T           le Mage du joueur lance son Transfert à l'instant T
static func setup_demo(host: Node, hero: Hero) -> void:
	var demo := TeleportDemo.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--demo-recall="):
			demo.recall_at = a.get_slice("=", 1).to_float()
		elif a.begins_with("--demo-recall-cancel="):
			demo.cancel_at = a.get_slice("=", 1).to_float()
		elif a.begins_with("--demo-blink="):
			demo.blink_at = a.get_slice("=", 1).to_float()
	if demo.recall_at < 0.0 and demo.cancel_at < 0.0 and demo.blink_at < 0.0:
		demo.free()
		return
	demo.hero = hero
	host.add_child(demo)


class TeleportDemo:
	extends Node
	var hero: Hero = null
	var recall_at := -1.0
	var cancel_at := -1.0
	var blink_at := -1.0

	func _physics_process(_delta: float) -> void:
		if not is_instance_valid(hero):
			return
		if recall_at >= 0.0 and Game.time >= recall_at:
			recall_at = -1.0
			hero.start_recall()
		if cancel_at >= 0.0 and Game.time >= cancel_at:
			cancel_at = -1.0
			hero.cancel_recall()
		if blink_at >= 0.0 and Game.time >= blink_at:
			blink_at = -1.0
			hero.cast_id("e", hero.global_position + Vector3(6.0, 0.0, -3.0))
