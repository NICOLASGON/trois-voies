class_name Effects
extends RefCounted
## Petits effets visuels éphémères (anneaux, éclats, textes flottants…).

const ZONE_SHADER := preload("res://shaders/zone.gdshader")


static func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	return m


static func _spawn(mesh: Mesh, color: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	Game.fx_root.add_child(mi)
	return mi


static func _torus() -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = 0.85
	t.outer_radius = 1.0
	t.rings = 48
	return t


## Matériau lumineux additif (lueur) : la couleur est poussée pour briller sur le décor.
static func _glow(color: Color, alpha := 1.0, boost := 2.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color.r * boost, color.g * boost, color.b * boost, alpha)
	return m


## Couleur d'une unité pour ses effets (celle du héros, blanc sinon).
static func _unit_color(u: Unit) -> Color:
	return (u as Hero).color if u is Hero else Color(1, 1, 1)


## Nœud porteur d'un effet, libéré après `life` secondes.
static func _holder(pos: Vector3, life: float) -> Node3D:
	var n := Node3D.new()
	Game.fx_root.add_child(n)
	n.position = pos
	var tw := n.create_tween()
	tw.tween_interval(life)
	tw.tween_callback(n.queue_free)
	return n


## Lucioles qui montent d'un disque de rayon `radius` (émission continue : à arrêter par l'appelant).
static func _motes(parent: Node3D, radius: float, color: Color, amount: int, lifetime := 1.1, speed := 1.3, size := 0.17) -> GPUParticles3D:
	var p := TeleportFx.particles(amount, lifetime, TeleportFx.glow_color(color, 0.4), size)
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = 0.0
	pm.emission_ring_height = 0.1
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = speed * 0.5
	pm.initial_velocity_max = speed
	p.position.y = 0.15
	parent.add_child(p)
	return p


## Lame de lumière en arc (éventail) : transparente au centre, vive sur le bord, effilée aux extrémités.
static func _arc_mesh(angle_deg: float, inner: float, outer: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := 20
	for k in steps + 1:
		var t := float(k) / steps
		var a := deg_to_rad(-angle_deg / 2.0 + angle_deg * t)
		var taper := sin(t * PI)
		st.set_color(Color(1, 1, 1, 0))
		st.add_vertex(Vector3(sin(a) * inner, 0, cos(a) * inner))
		st.set_color(Color(1, 1, 1, taper))
		st.add_vertex(Vector3(sin(a) * outer, 0, cos(a) * outer))
	return st.commit()


## Anneau qui s'élargit en s'estompant.
static func ring(pos: Vector3, radius: float, color: Color, duration := 0.4) -> void:
	NetEvents.fx("ring", [pos, radius, color, duration])
	var mi := _spawn(_torus(), color, Vector3(pos.x, 0.2, pos.z))
	mi.scale = Vector3(radius * 0.3, 0.2, radius * 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.2, radius), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)
	# Liseré lumineux en tête de l'onde, puis un écho plus lent.
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration * 1.5 + 0.2)
	TeleportFx.ring(n, TeleportFx.glow_color(color), radius * 0.3, radius * 1.02, duration)
	TeleportFx.ring(n, color, radius * 0.15, radius * 0.8, duration * 1.4)


## Disque de zone dessiné par shaders/zone.gdshader (mode 0 : annonce, 1 : zone persistante).
static func zone_disc(radius: float, color: Color, mode: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	mi.mesh = plane
	var m := ShaderMaterial.new()
	m.shader = ZONE_SHADER
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("radius", radius)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.13
	return mi


## Zone d'impact annoncée au sol pendant `duration` secondes : le remplissage gagne le bord
## jusqu'à l'impact, des lucioles montent de la zone.
static func telegraph(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("telegraph", [pos, radius, color, duration])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 0.6)
	var disc := zone_disc(radius, color, 0)
	n.add_child(disc)
	var tw := disc.create_tween()
	TeleportFx.tween_param(tw, disc.material_override, "progress", 0.0, 1.0, duration)
	TeleportFx.tween_param(tw, disc.material_override, "fade", 1.0, 0.0, 0.25)
	var motes := _motes(n, radius * 0.9, color, clampi(int(radius * 5.0), 6, 30), 0.8, 1.6)
	motes.emitting = true
	var mt := motes.create_tween()
	mt.tween_interval(duration)
	mt.tween_callback(func() -> void: motes.emitting = false)


## Éclat sphérique bref.
static func burst(pos: Vector3, color: Color, size := 1.0) -> void:
	NetEvents.fx("burst", [pos, color, size])
	var mi := _spawn(Unit.sphere_mesh(0.5), Color(color.r, color.g, color.b, 0.8), pos)
	mi.scale = Vector3.ONE * size * 0.3
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size * 1.5, 0.25)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(mi.queue_free)
	# Cœur incandescent et gerbe d'étincelles.
	var n := _holder(pos, 0.9)
	var core := MeshInstance3D.new()
	core.mesh = Unit.sphere_mesh(0.5)
	core.material_override = _glow(TeleportFx.glow_color(color, 0.6), 0.9)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.scale = Vector3.ONE * size * 0.15
	n.add_child(core)
	var ct := core.create_tween().set_parallel(true)
	ct.tween_property(core, "scale", Vector3.ONE * size * 0.85, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ct.tween_property(core.material_override, "albedo_color:a", 0.0, 0.2)
	TeleportFx.sparks(n, Vector3.ZERO, TeleportFx.glow_color(color), clampi(int(7.0 * size), 5, 20), 2.5 + 2.5 * size, 0.45)


## Repère du clic de déplacement (retour local au joueur : jamais diffusé).
static func click_marker(pos: Vector3, color: Color) -> void:
	var mi := _spawn(_torus(), color, Vector3(pos.x, 0.2, pos.z))
	FogOfWar.always_show(mi)
	mi.scale = Vector3(0.8, 0.2, 0.8)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.15, 0.2, 0.15), 0.3)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(mi.queue_free)


## Flèche qui tombe du ciel (Pluie de flèches).
static func falling_arrow(pos: Vector3, color: Color) -> void:
	NetEvents.fx("falling_arrow", [pos, color])
	var mi := _spawn(Unit.box_mesh(Vector3(0.08, 0.9, 0.08)), color, pos + Vector3(randf_range(-1, 1), 12.0, randf_range(-1, 1)))
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", Vector3(pos.x, 0.4, pos.z), 0.25).set_ease(Tween.EASE_IN)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(mi.queue_free)


## Texte qui monte et s'efface (or gagné…).
static func floating_text(pos: Vector3, text: String, color: Color) -> void:
	NetEvents.fx("floating_text", [pos, text, color])
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.font_size = 48
	l.outline_size = 10
	l.pixel_size = 0.01
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos + Vector3(0, 2.2, 0)
	Game.fx_root.add_child(l)
	var tw := l.create_tween().set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.5, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


## Sphère qui tombe du ciel puis s'écrase (Météore, obus d'artillerie).
static func falling_orb(pos: Vector3, color: Color, size: float, fall_time: float) -> void:
	NetEvents.fx("falling_orb", [pos, color, size, fall_time])
	var mi := _spawn(Unit.sphere_mesh(0.5), color, pos + Vector3(-4.0, 16.0, 4.0))
	mi.material_override = Unit.make_mat(color, 3.0)
	mi.scale = Vector3.ONE * size
	var trail := TeleportFx.particles(36, 0.5, TeleportFx.glow_color(color), 0.5 * size)
	trail.local_coords = false
	mi.add_child(trail)
	var halo := MeshInstance3D.new()
	halo.mesh = Unit.sphere_mesh(0.5)
	halo.material_override = _glow(color, 0.18, 1.2)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.scale = Vector3.ONE * 1.5
	mi.add_child(halo)
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", Vector3(pos.x, 0.5, pos.z), fall_time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


## Balayage en éventail devant une unité (coup de hache, coup de bouclier).
static func sweep(origin: Vector3, dir: Vector3, reach: float, angle_deg: float, color: Color) -> void:
	NetEvents.fx("sweep", [origin, dir, reach, angle_deg, color])
	dir.y = 0.0
	dir = dir.normalized()
	var n := _holder(Vector3(origin.x, 0.0, origin.z), 0.9)
	n.rotation.y = atan2(dir.x, dir.z)
	var half := deg_to_rad(angle_deg) / 2.0
	# Deux lames : une large à la couleur du sort, un fil blanc sur le tranchant ; elles balaient l'arc.
	for layer in 2:
		var blade := MeshInstance3D.new()
		blade.mesh = _arc_mesh(angle_deg, reach * (0.35 if layer == 0 else 0.82), reach)
		var m := _glow(color if layer == 0 else TeleportFx.glow_color(color, 0.75), 0.95, 2.0 if layer == 0 else 2.6)
		m.vertex_color_use_as_albedo = true
		blade.material_override = m
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blade.position.y = 0.9 + 0.05 * layer
		blade.rotation.y = -half * 0.7
		blade.scale = Vector3.ONE * 0.75
		n.add_child(blade)
		var tw := blade.create_tween().set_parallel(true)
		tw.tween_property(blade, "rotation:y", half * 0.25, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(blade, "scale", Vector3.ONE * 1.06, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.32).set_ease(Tween.EASE_IN)
	# Étincelles arrachées le long du tranchant.
	for k in 3:
		var a := -half * 0.7 + half * 1.4 * k / 2.0
		TeleportFx.sparks(n, Vector3(sin(a), 0, cos(a)) * reach * 0.9 + Vector3(0, 0.9, 0), TeleportFx.glow_color(color), 6, 4.0, 0.4)


## Projectile lancé en cloche (grenade de l'Ingénieur), visuel seulement.
static func lob(from: Vector3, to: Vector3, duration: float, color := Color(0.25, 0.27, 0.22)) -> void:
	NetEvents.fx("lob", [from, to, duration, color])
	var g := MeshInstance3D.new()
	g.mesh = Unit.sphere_mesh(0.22)
	g.material_override = Unit.make_mat(color)
	g.position = from
	Game.fx_root.add_child(g)
	var trail := TeleportFx.particles(18, 0.45, TeleportFx.glow_color(color, 0.5), 0.2)
	trail.local_coords = false
	g.add_child(trail)
	var tw := g.create_tween()
	tw.tween_method(func(t: float) -> void:
		g.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 3.0, 0)
		g.rotate_x(0.35), 0.0, 1.0, duration)
	tw.tween_callback(g.queue_free)


## Saut d'une unité : son corps monte puis redescend (Bond du Barbare), visuel seulement.
static func hop(u: Unit, height: float, duration: float) -> void:
	NetEvents.fx("hop", [u, height, duration])
	if u.body == null:
		return
	var tw := u.body.create_tween()
	tw.tween_property(u.body, "position:y", height, duration * 0.49).set_ease(Tween.EASE_OUT)
	tw.tween_property(u.body, "position:y", 0.0, duration * 0.51).set_ease(Tween.EASE_IN)
	# Sillage de lumière pendant le saut.
	var trail := TeleportFx.particles(16, 0.5, TeleportFx.glow_color(_unit_color(u), 0.5), 0.2)
	trail.local_coords = false
	trail.position.y = u.height * 0.3
	u.body.add_child(trail)
	var tt := trail.create_tween()
	tt.tween_interval(duration)
	tt.tween_callback(func() -> void: trail.emitting = false)
	tt.tween_interval(0.6)
	tt.tween_callback(trail.queue_free)


## Grandit une unité de `factor` pendant `duration` secondes, puis la ramène à sa taille.
static func grow(u: Unit, factor: float, duration: float) -> void:
	NetEvents.fx("grow", [u, factor, duration])
	if u.body == null:
		return
	var base := Vector3.ONE * u.visual_scale
	var tw := u.body.create_tween()
	tw.tween_property(u.body, "scale", base * factor, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(duration - 0.7, 0.0))
	tw.tween_property(u.body, "scale", base, 0.35).set_ease(Tween.EASE_IN_OUT)
	var n := _holder(u.global_position, 1.0)
	TeleportFx.sparks(n, Vector3(0, u.height * 0.5, 0), TeleportFx.glow_color(_unit_color(u), 0.5), 26, 5.0, 0.7)


## Explosion au sol : éclat + anneau.
static func explosion(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("explosion", [pos, radius, color])
	NetEvents.mute()
	burst(Vector3(pos.x, 0.8, pos.z), color, radius * 0.8)
	ring(pos, radius, color, 0.45)
	NetEvents.unmute()
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 1.2)
	# Fontaine d'étincelles, éclair de lumière et sol embrasé un instant.
	TeleportFx.sparks(n, Vector3(0, 0.4, 0), TeleportFx.glow_color(color), clampi(int(radius * 10.0), 12, 48), 5.0 + radius, 0.75,
		Vector3.UP, 65.0, Vector3(0, -9.0, 0), 0.26)
	var flash := TeleportFx.light(color, radius * 2.5 + 2.0, 3.5)
	n.add_child(flash)
	flash.create_tween().tween_property(flash, "light_energy", 0.0, 0.4)
	var scorch := MeshInstance3D.new()
	scorch.mesh = Unit.cyl_mesh(1.0, 1.0, 0.02, 40)
	scorch.material_override = _glow(color, 0.4, 1.6)
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scorch.scale = Vector3(radius * 0.5, 1, radius * 0.5)
	scorch.position.y = 0.16
	n.add_child(scorch)
	var st := scorch.create_tween().set_parallel(true)
	st.tween_property(scorch, "scale", Vector3(radius, 1, radius), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	st.tween_property(scorch.material_override, "albedo_color:a", 0.0, 0.45)


## Halo au sol qui suit une unité pendant `duration` secondes (Frénésie du Masque du loup).
static func aura(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("aura", [u, color, duration])
	if u.body == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _torus()
	mi.material_override = _glow(color, 0.9, 1.8)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.1
	mi.scale = Vector3(0.75, 0.25, 0.75)
	u.body.add_child(mi) # dans le corps : caché avec lui par le brouillard
	# Lucioles qui s'élèvent autour de l'unité tant que l'effet dure.
	var motes := _motes(mi, 0.9, color, 12, 1.0, 1.4, 0.15)
	motes.scale = Vector3(1.0 / 0.75, 4.0, 1.0 / 0.75)
	motes.emitting = true
	var pulses := maxi(int(duration / 0.5), 1)
	var tw := mi.create_tween()
	for k in pulses:
		tw.tween_property(mi, "scale", Vector3(0.95, 0.25, 0.95), duration / pulses * 0.5)
		tw.tween_property(mi, "scale", Vector3(0.75, 0.25, 0.75), duration / pulses * 0.5)
	tw.tween_callback(mi.queue_free)
	NetEvents.mute()
	burst(u.global_position + Vector3(0, u.height * 0.5, 0), color, 1.6)
	NetEvents.unmute()


## Colonne de lumière qui jaillit du sol puis s'affine, avec ses lucioles (soins, bénédictions, ultimes).
static func pillar(pos: Vector3, color: Color, radius: float, duration: float) -> void:
	NetEvents.fx("pillar", [pos, color, radius, duration])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 1.2)
	var shaft := TeleportFx.beam(radius, 7.0, TeleportFx.glow_color(color, 0.3), 1.5)
	n.add_child(shaft)
	shaft.scale = Vector3(radius * 0.3, 7.0, radius * 0.3)
	var tw := shaft.create_tween()
	tw.tween_property(shaft, "scale", Vector3(radius, 7.0, radius), 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(duration - 0.18, 0.0))
	tw.tween_property(shaft, "scale", Vector3(radius * 0.05, 7.0, radius * 0.05), 0.35).set_ease(Tween.EASE_IN)
	TeleportFx.tween_param(tw.parallel(), shaft.material_override, "intensity", 1.5, 0.0, 0.35)
	tw.tween_callback(shaft.queue_free)
	var motes := _motes(n, radius, color, 16, 0.9, 3.0)
	motes.emitting = true
	var mt := motes.create_tween()
	mt.tween_interval(duration)
	mt.tween_callback(func() -> void: motes.emitting = false)


## Sillage de lumière qui suit une unité pendant `duration` secondes (ruées, charges).
static func trail(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("trail", [u, color, duration])
	if u.body == null:
		return
	var p := TeleportFx.particles(28, 0.45, TeleportFx.glow_color(color, 0.4), 0.3)
	p.local_coords = false
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45
	p.position.y = u.height * 0.45
	u.body.add_child(p)
	var tw := p.create_tween()
	tw.tween_interval(duration)
	tw.tween_callback(func() -> void: p.emitting = false)
	tw.tween_interval(0.6)
	tw.tween_callback(p.queue_free)


## Nuée de lucioles qui s'élèvent d'une zone pendant `duration` secondes (soins de zone, enchantements).
static func motes(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("motes", [pos, radius, color, duration])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 1.6)
	var p := _motes(n, radius, color, clampi(int(radius * 8.0), 10, 40), 1.4, 1.5, 0.2)
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(duration)
	tw.tween_callback(func() -> void: p.emitting = false)


## Signaux récents, pour la mini-carte : {"pos", "color", "at" (ms)}.
static var pings: Array[Dictionary] = []
const PING_TIME := 3.5


## Signal d'un joueur à son équipe : balise qui rebondit, colonne de lumière et ondes au sol.
## N'est montré qu'à l'équipe concernée (voir HeroCommands "ping") : pas de diffusion ici.
static func ping(pos: Vector3, color: Color, who: String) -> void:
	var tint := color.lerp(Color(1.0, 0.85, 0.3), 0.45)
	pings.append({"pos": pos, "color": tint, "at": Time.get_ticks_msec()})
	while pings.size() > 12:
		pings.pop_front()
	if Game.fx_root == null:
		return
	var n := _holder(Vector3(pos.x, 0.0, pos.z), PING_TIME + 0.4)
	FogOfWar.always_show(n)
	var shaft := TeleportFx.beam(0.22, 9.0, TeleportFx.glow_color(tint, 0.4), 1.6)
	n.add_child(shaft)
	var st := shaft.create_tween()
	st.tween_interval(PING_TIME - 0.5)
	TeleportFx.tween_param(st, shaft.material_override, "intensity", 1.6, 0.0, 0.5)
	# Trois ondes successives.
	var waves := n.create_tween()
	for k in 3:
		waves.tween_callback(func() -> void: TeleportFx.ring(n, tint, 0.3, 2.6, 0.7))
		waves.tween_interval(0.75)
	# Balise : pointe tournée vers le sol, qui rebondit au-dessus du point.
	var marker := MeshInstance3D.new()
	marker.mesh = Unit.cyl_mesh(0.55, 0.0, 1.1, 4)
	var mat := Unit.make_mat(tint, 2.2)
	mat.no_depth_test = true
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position.y = 6.0
	n.add_child(marker)
	var mt := marker.create_tween()
	mt.tween_property(marker, "position:y", 2.6, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for k in 5:
		mt.tween_property(marker, "position:y", 3.3, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		mt.tween_property(marker, "position:y", 2.6, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	mt.tween_property(marker, "scale", Vector3.ONE * 0.01, 0.25)
	marker.create_tween().tween_property(marker, "rotation:y", TAU * 2.0, PING_TIME)
	var label := Label3D.new()
	label.text = who
	label.modulate = tint.lerp(Color(1, 1, 1), 0.4)
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 4.6
	n.add_child(label)
	var lt := label.create_tween()
	lt.tween_interval(PING_TIME - 0.6)
	lt.tween_property(label, "modulate:a", 0.0, 0.5)
	TeleportFx.sparks(n, Vector3(0, 0.4, 0), tint, 20, 5.0, 0.6)


const PING_ATTACK := Color(1.0, 0.25, 0.2)
const PING_PROTECT := Color(0.35, 0.9, 0.45)


## Porte un signal accroché à une unité : la suit, se cache avec elle dans le brouillard,
## et disparaît si elle meurt.
class UnitMarker:
	extends Node3D
	var unit: Unit = null

	func _process(_delta: float) -> void:
		if not is_instance_valid(unit) or unit.dead:
			queue_free()
			return
		global_position = Vector3(unit.global_position.x, 0.0, unit.global_position.z)
		visible = not unit.fog_hidden


## Signal posé sur une unité, un héros ou un bâtiment, qui suit sa cible : épées croisées rouges
## et « Attaquez » sur un ennemi ou un monstre, écu vert et « Protégez » sur un allié.
## `team` : équipe du joueur qui signale. Montré à cette équipe seulement (voir HeroCommands "ping").
static func ping_unit(u: Unit, team: int, who: String) -> void:
	if u == null or not is_instance_valid(u) or Game.fx_root == null:
		return
	var attack := u.team != team
	var tint := PING_ATTACK if attack else PING_PROTECT
	pings.append({"pos": u.global_position, "unit": u, "attack": attack, "color": tint, "at": Time.get_ticks_msec()})
	while pings.size() > 12:
		pings.pop_front()
	var n := UnitMarker.new()
	n.unit = u
	FogOfWar.always_show(n) # se masque lui-même avec son unité ; un bâtiment reste signalé dans le brouillard
	Game.fx_root.add_child(n)
	n.global_position = Vector3(u.global_position.x, 0.0, u.global_position.z)
	var life := n.create_tween()
	life.tween_interval(PING_TIME + 1.0)
	life.tween_callback(n.queue_free)
	var top := u.height + 1.5
	# Cercle de visée qui se resserre autour de la cible, puis pulse.
	var r := maxf(u.radius * 1.5, 1.1)
	var ring_mesh := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 40
	ring_mesh.mesh = torus
	ring_mesh.material_override = _glow(tint, 0.95, 2.2)
	ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mesh.position.y = 0.2
	ring_mesh.scale = Vector3(r * 2.4, 0.2, r * 2.4)
	n.add_child(ring_mesh)
	var rt := ring_mesh.create_tween()
	rt.tween_property(ring_mesh, "scale", Vector3(r, 0.2, r), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for k in 5:
		rt.tween_property(ring_mesh, "scale", Vector3(r * 1.18, 0.2, r * 1.18), 0.4)
		rt.tween_property(ring_mesh, "scale", Vector3(r, 0.2, r), 0.4)
	rt.tween_property(ring_mesh.material_override, "albedo_color:a", 0.0, 0.4)
	# Emblème au-dessus de la tête : deux épées croisées (attaque) ou un écu (protection).
	var emblem := Node3D.new()
	emblem.position.y = top + 3.0
	emblem.scale = Vector3.ONE * 1.5
	n.add_child(emblem)
	var mat := Unit.make_mat(tint, 2.4)
	mat.no_depth_test = true
	if attack:
		for sgn in [-1.0, 1.0]:
			var sword := Node3D.new()
			sword.rotation.z = sgn * 0.7
			emblem.add_child(sword)
			for part: Array in [[Vector3(0.14, 1.5, 0.06), Vector3(0, 0.25, 0)], [Vector3(0.5, 0.12, 0.1), Vector3(0, -0.45, 0)], [Vector3(0.1, 0.34, 0.08), Vector3(0, -0.68, 0)]]:
				var piece := MeshInstance3D.new()
				piece.mesh = Unit.box_mesh(part[0])
				piece.material_override = mat
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				piece.position = part[1]
				sword.add_child(piece)
	else:
		var shield := MeshInstance3D.new()
		shield.mesh = Unit.cyl_mesh(0.65, 0.0, 1.2, 4)
		shield.material_override = mat
		shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shield.scale = Vector3(1.0, 1.0, 0.25)
		emblem.add_child(shield)
	var et := emblem.create_tween()
	et.tween_property(emblem, "position:y", top, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	for k in 5:
		et.tween_property(emblem, "position:y", top + 0.5, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		et.tween_property(emblem, "position:y", top, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	et.tween_property(emblem, "scale", Vector3.ONE * 0.01, 0.25)
	emblem.create_tween().tween_property(emblem, "rotation:y", TAU * 2.0, PING_TIME + 0.6)
	var label := Label3D.new()
	label.text = "%s\n%s" % ["Attaquez !" if attack else "Protégez !", who]
	label.modulate = tint.lerp(Color(1, 1, 1), 0.35)
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = top + 1.9
	n.add_child(label)
	var lt := label.create_tween()
	lt.tween_interval(PING_TIME)
	lt.tween_property(label, "modulate:a", 0.0, 0.5)
	TeleportFx.sparks(n, Vector3(0, u.height * 0.5, 0), tint, 18, 5.0, 0.6)


## Colonne de lumière dorée brève sur un héros soigné (Bénédiction du Reliquaire).
static func blessing(pos: Vector3) -> void:
	NetEvents.fx("blessing", [pos])
	var gold := Color(1.0, 0.9, 0.5, 0.55)
	var mi := _spawn(Unit.cyl_mesh(0.9, 0.9, 5.0, 20), gold, Vector3(pos.x, 2.5, pos.z))
	mi.scale = Vector3(0.3, 1.0, 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.6)
	tw.chain().tween_callback(mi.queue_free)
	NetEvents.mute()
	ring(pos, 1.8, Color(1.0, 0.9, 0.5), 0.5)
	pillar(pos, Color(1.0, 0.9, 0.5), 0.9, 0.7)
	NetEvents.unmute()


## Couronne de ronces qui jaillit du sol et tient `duration` secondes (Entrave du Sceptre des ronces).
static func thorns(pos: Vector3, radius: float, duration: float) -> void:
	NetEvents.fx("thorns", [pos, radius, duration])
	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.0, pos.z)
	Game.fx_root.add_child(root)
	var bramble := Unit.make_mat(Color(0.26, 0.55, 0.2), 0.35)
	var count := 11
	for k in count:
		var a := TAU * k / count + randf_range(-0.15, 0.15)
		var spike := MeshInstance3D.new()
		spike.mesh = Unit.cyl_mesh(0.0, 0.3, randf_range(2.4, 3.4), 5)
		spike.material_override = bramble
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spike.position = Vector3(cos(a), 0.0, sin(a)) * radius
		# penchée vers le centre : la cage se referme sur la victime
		spike.rotation = Vector3(0.0, -a, 0.0)
		spike.rotate_object_local(Vector3(0, 0, 1), 0.5)
		root.add_child(spike)
		spike.scale = Vector3(1.0, 0.05, 1.0)
		var grow := spike.create_tween()
		grow.tween_property(spike, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.02 * k)
	NetEvents.mute()
	ring(pos, radius * 1.4, Color(0.35, 0.75, 0.3), 0.4)
	NetEvents.unmute()
	var tw := root.create_tween()
	tw.tween_interval(duration)
	tw.tween_property(root, "scale", Vector3(1.0, 0.01, 1.0), 0.25)
	tw.tween_callback(root.queue_free)


## Giclée de sang (Morsure du Vampire) : gouttes projetées dans la direction `dir` qui retombent,
## puis tache sombre au sol qui s'estompe.
static func blood_splash(pos: Vector3, dir: Vector3) -> void:
	NetEvents.fx("blood_splash", [pos, dir])
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.FORWARD
	var side := flat.cross(Vector3.UP)
	var ground := Vector3(pos.x, 0.0, pos.z)
	for k in 18:
		var drop := _spawn(Unit.sphere_mesh(0.5), Color(0.8, 0.02, 0.07, 1.0), pos)
		drop.scale = Vector3.ONE * randf_range(0.16, 0.34)
		var land := ground + flat * randf_range(0.6, 2.4) + side * randf_range(-1.2, 1.2)
		var peak := randf_range(0.7, 1.5)
		var t_fly := randf_range(0.3, 0.48)
		var tw := drop.create_tween()
		tw.tween_method(func(t: float) -> void:
			drop.position = pos.lerp(land, t) + Vector3(0, sin(t * PI) * peak, 0), 0.0, 1.0, t_fly)
		tw.tween_property(drop, "scale:y", 0.02, 0.06)
		tw.tween_property(drop.material_override, "albedo_color:a", 0.0, 0.5)
		tw.tween_callback(drop.queue_free)
	# Flaque irrégulière : une tache centrale et quelques éclaboussures autour.
	var splat := Node3D.new()
	splat.position = ground + flat * 1.0 + Vector3(0, 0.07, 0)
	Game.fx_root.add_child(splat)
	var blood := _mat(Color(0.5, 0.0, 0.05, 0.0))
	var blobs := [[Vector3.ZERO, 1.0]]
	for k in 6:
		var off := flat * randf_range(-0.2, 1.3) + side * randf_range(-1.0, 1.0)
		blobs.append([off, randf_range(0.18, 0.4)])
	for b in blobs:
		var mi := MeshInstance3D.new()
		mi.mesh = Unit.cyl_mesh(1.0, 1.0, 0.02, 14)
		mi.material_override = blood
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = b[0]
		mi.scale = Vector3(b[1] * randf_range(0.8, 1.2), 1.0, b[1] * randf_range(0.6, 1.0))
		mi.rotation.y = randf() * TAU
		splat.add_child(mi)
	splat.scale = Vector3(0.3, 1.0, 0.3)
	var tw2 := splat.create_tween()
	tw2.tween_interval(0.08)
	tw2.set_parallel(true)
	tw2.tween_property(splat, "scale", Vector3(1.1, 1.0, 1.1), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw2.tween_property(blood, "albedo_color:a", 0.85, 0.15)
	tw2.set_parallel(false)
	tw2.tween_interval(1.4)
	tw2.tween_property(blood, "albedo_color:a", 0.0, 0.8)
	tw2.tween_callback(splat.queue_free)
	NetEvents.mute()
	burst(pos, Color(0.85, 0.03, 0.08), 1.5)
	NetEvents.unmute()


## Nuée de chauves-souris (Nuée du Vampire) : un essaim aux ailes battantes vole de `from` à `to`
## en ondulant, puis se disperse autour du point d'arrivée.
static func bat_swarm(from: Vector3, to: Vector3, color := Color(0.1, 0.06, 0.12)) -> void:
	NetEvents.fx("bat_swarm", [from, to, color])
	var mat := _mat(color)
	var eye := _mat(Color(1.0, 0.2, 0.2))
	var travel := to - from
	travel.y = 0.0
	var side := travel.normalized().cross(Vector3.UP) if travel.length() > 0.01 else Vector3.RIGHT
	for k in 16:
		var bat := Node3D.new()
		Game.fx_root.add_child(bat)
		var body := MeshInstance3D.new()
		body.mesh = Unit.sphere_mesh(0.12)
		body.material_override = mat
		body.scale = Vector3(1.0, 0.9, 1.4)
		bat.add_child(body)
		var glint := MeshInstance3D.new()
		glint.mesh = Unit.sphere_mesh(0.03)
		glint.material_override = eye
		glint.position = Vector3(0, 0.05, -0.15)
		bat.add_child(glint)
		for sgn in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(sgn * 0.08, 0, 0)
			bat.add_child(pivot)
			var wing := MeshInstance3D.new()
			var shape := PrismMesh.new()
			shape.size = Vector3(0.42, 0.26, 0.02)
			wing.mesh = shape
			wing.material_override = mat
			wing.position = Vector3(sgn * 0.2, 0, 0.02)
			wing.rotation = Vector3(-PI / 2.0, 0, 0)
			pivot.add_child(wing)
			var flap := pivot.create_tween().set_loops()
			var period := randf_range(0.07, 0.11)
			flap.tween_property(pivot, "rotation:z", sgn * 0.9, period)
			flap.tween_property(pivot, "rotation:z", -sgn * 0.5, period)
		for mi in bat.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var start := from + Vector3(randf_range(-0.6, 0.6), randf_range(0.8, 1.8), randf_range(-0.6, 0.6))
		var mid_end := to + Vector3(randf_range(-0.7, 0.7), randf_range(1.0, 2.0), randf_range(-0.7, 0.7))
		var wobble := randf_range(0.4, 1.2) * (1.0 if k % 2 == 0 else -1.0)
		var phase := randf() * TAU
		var scatter := to + Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0)).normalized() * randf_range(2.0, 3.5) \
			+ Vector3(0, randf_range(2.5, 4.0), 0)
		bat.position = start
		bat.scale = Vector3.ONE * randf_range(1.15, 1.8)
		var t_fly := randf_range(0.32, 0.45)
		var tw := bat.create_tween()
		tw.tween_interval(randf_range(0.0, 0.08))
		tw.tween_method(func(t: float) -> void:
			var p := start.lerp(mid_end, t) + side * sin(t * PI * 2.0 + phase) * wobble * (1.0 - t)
			var d := p - bat.position
			bat.position = p
			if d.length_squared() > 1e-6 and absf(d.normalized().y) < 0.95:
				bat.look_at(p + d, Vector3.UP), 0.0, 1.0, t_fly)
		tw.tween_property(bat, "position", scatter, randf_range(0.5, 0.8)).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(bat, "scale", Vector3.ONE * 0.05, 0.7).set_ease(Tween.EASE_IN)
		tw.tween_callback(bat.queue_free)


## Rayon de lumière sacrée de l'église vers une cible : faisceau doré qui s'amincit et s'estompe.
static func light_beam(from: Vector3, to: Vector3) -> void:
	NetEvents.fx("light_beam", [from, to])
	var span := to - from
	var length := span.length()
	if length < 0.1:
		return
	var orient := Basis(Quaternion(Vector3.UP, span / length))
	var mid := from + span * 0.5
	var glow := _spawn(Unit.cyl_mesh(1.0, 1.0, 1.0, 12), Color(1.0, 0.88, 0.45, 0.45), mid)
	glow.basis = orient * Basis.from_scale(Vector3(1.0, length, 1.0))
	var core := _spawn(Unit.cyl_mesh(1.0, 1.0, 1.0, 8), Color(1.0, 0.98, 0.85, 0.95), mid)
	core.basis = orient * Basis.from_scale(Vector3(0.35, length, 0.35))
	for mi in [glow, core]:
		var tw := (mi as MeshInstance3D).create_tween().set_parallel(true)
		tw.tween_property(mi, "basis", orient * Basis.from_scale(Vector3(0.02, length, 0.02)), 0.35).set_ease(Tween.EASE_IN)
		tw.tween_property((mi as MeshInstance3D).material_override, "albedo_color:a", 0.0, 0.35)
		tw.chain().tween_callback(mi.queue_free)
	NetEvents.mute()
	ring(to, 1.4, Color(1.0, 0.9, 0.5), 0.35)
	NetEvents.unmute()
