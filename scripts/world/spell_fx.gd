class_name SpellFx
extends RefCounted
## Effets de sort « en matière » : flammes, glace, roche, vapeur, liquides, feuilles, ombres…
## Chaque sort y prend ce qui correspond à son thème, plutôt qu'un cercle au sol.
## Purement visuel et rejoué chez les clients (NetEvents.fx, préfixe "sp.").

const ARROW := preload("res://assets/props/arrow.gltf")
const STAR_SHADER := preload("res://shaders/star.gdshader")
const DOME_SHADER := preload("res://shaders/dome.gdshader")

static var _smoke_material: StandardMaterial3D = null
static var _star_material: ShaderMaterial = null


# --- Briques ---------------------------------------------------------------

static func _holder(pos: Vector3, life: float) -> Node3D:
	return Effects._holder(pos, life)


static func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for s: Array in stops:
		g.add_point(float(s[0]), s[1])
	# Gradient.new() a deux points par défaut : on ne garde que les nôtres.
	while g.get_point_count() > stops.size():
		g.remove_point(0)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


static func _smoke_mat() -> StandardMaterial3D:
	if _smoke_material == null:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = TeleportFx._dot()
		_smoke_material = m
	return _smoke_material


## Particules : `kind` = "glow" (points lumineux additifs), "smoke" (volutes opaques) ou "star" (étoiles).
static func _ps(kind: String, amount: int, lifetime: float, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 24, 20))
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	match kind:
		"smoke":
			q.material = _smoke_mat()
		"star":
			if _star_material == null:
				_star_material = ShaderMaterial.new()
				_star_material.shader = STAR_SHADER
			q.material = _star_material
		_:
			q.material = TeleportFx._mote_mat()
	p.draw_pass_1 = q
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	p.process_material = pm
	return p


static func _pm(p: GPUParticles3D) -> ParticleProcessMaterial:
	return p.process_material as ParticleProcessMaterial


## Arrête l'émission après `duration`, puis libère le système une fois les particules éteintes.
static func _stop_after(p: GPUParticles3D, duration: float) -> void:
	var tw := p.create_tween()
	tw.tween_interval(maxf(duration, 0.01))
	tw.tween_callback(func() -> void: p.emitting = false)
	tw.tween_interval(p.lifetime + 0.1)
	tw.tween_callback(p.queue_free)


static func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _flash(parent: Node3D, color: Color, light_range: float, energy: float, duration: float) -> void:
	var l := TeleportFx.light(color, light_range, energy)
	parent.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, duration)
	tw.tween_callback(l.queue_free)


## Langues de feu qui montent d'un disque (flammes additives : cœur clair, pointes sombres).
static func _fire(parent: Node3D, radius: float, color: Color, amount: int, height := 2.4, size := 0.9) -> GPUParticles3D:
	var p := _ps("glow", amount, 0.7, size)
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = 0.0
	pm.emission_ring_height = 0.2
	pm.direction = Vector3.UP
	pm.spread = 14.0
	pm.initial_velocity_min = height * 0.9
	pm.initial_velocity_max = height * 1.8
	pm.gravity = Vector3(0, 1.5, 0)
	pm.scale_curve = _curve([Vector2(0, 0.5), Vector2(0.2, 1.0), Vector2(1, 0.1)])
	var hot := color.lerp(Color(1, 1, 0.85), 0.75)
	pm.color_ramp = _ramp([[0.0, Color(hot.r, hot.g, hot.b, 0.0)], [0.12, Color(hot.r * 1.6, hot.g * 1.6, hot.b * 1.4, 1.0)],
		[0.45, Color(color.r * 1.8, color.g * 1.5, color.b * 1.5, 0.9)], [0.8, Color(color.r * 0.8, color.g * 0.3, color.b * 0.3, 0.5)],
		[1.0, Color(0.2, 0.05, 0.05, 0.0)]])
	p.position.y = 0.2
	parent.add_child(p)
	return p


## Volutes de fumée ou de vapeur.
static func _smoke(parent: Node3D, radius: float, color: Color, amount: int, rise := 1.8, size := 1.4, lifetime := 1.2) -> GPUParticles3D:
	var p := _ps("smoke", amount, lifetime, size)
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = maxf(radius, 0.05)
	pm.direction = Vector3.UP
	pm.spread = 35.0
	pm.initial_velocity_min = rise * 0.5
	pm.initial_velocity_max = rise
	pm.damping_min = 0.6
	pm.damping_max = 1.2
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.scale_curve = _curve([Vector2(0, 0.35), Vector2(0.4, 0.9), Vector2(1, 1.4)])
	pm.color_ramp = _ramp([[0.0, Color(color.r, color.g, color.b, 0.0)], [0.15, Color(color.r, color.g, color.b, 0.55 * color.a)],
		[0.6, Color(color.r, color.g, color.b, 0.3 * color.a)], [1.0, Color(color.r, color.g, color.b, 0.0)]])
	parent.add_child(p)
	return p


const ROCK_VARIANTS := 6
const SPIKES_TRAVEL := 0.22 ## durée de la vague de rock_spikes, du premier au dernier pic (s)
static var _rocks := {}


static func _stone(color: Color) -> StandardMaterial3D:
	var m := Unit.make_mat(color)
	m.roughness = 1.0
	return m


## Roche à facettes, irrégulière (cache de quelques variantes). `spike` : éclat pointu, base en bas ;
## sinon un bloc trapu. Taille unité : à mettre à l'échelle.
static func _rock_mesh(variant: int, spike: bool) -> ArrayMesh:
	var key := variant * 2 + (1 if spike else 0)
	if _rocks.has(key):
		return _rocks[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (key + 1)
	var src: PrimitiveMesh
	if spike:
		var c := CylinderMesh.new()
		c.top_radius = 0.08
		c.bottom_radius = 1.0
		c.height = 1.0
		c.radial_segments = 6
		c.rings = 2
		src = c
	else:
		var sp := SphereMesh.new()
		sp.radius = 1.0
		sp.height = 2.0
		sp.radial_segments = 7
		sp.rings = 4
		src = sp
	var arrays := src.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Même décalage pour les sommets confondus : la roche reste fermée.
	var moved := {}
	var out := PackedVector3Array()
	out.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var id := Vector3i(roundi(v.x * 50.0), roundi(v.y * 50.0), roundi(v.z * 50.0))
		if not moved.has(id):
			var amount := 0.3 if spike else 0.28
			moved[id] = v + Vector3(rng.randf_range(-amount, amount), rng.randf_range(-amount, amount) * (0.35 if spike else 1.0), rng.randf_range(-amount, amount))
		out[i] = moved[id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in index:
		st.add_vertex(out[i])
	st.generate_normals()
	var mesh := st.commit()
	_rocks[key] = mesh
	return mesh


## Lézarde en zigzag qui part du centre dans la direction `angle` et s'ouvre en `delay` + 0,15 s.
static func _crack(parent: Node3D, mat: Material, angle: float, length: float, width: float, delay: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := 9
	var side := 0.0
	for k in steps + 1:
		var t := float(k) / steps
		if k > 0 and k < steps:
			side = clampf(side + randf_range(-0.22, 0.22), -0.3, 0.3)
		var w := width * (1.0 - t * 0.85) * randf_range(0.6, 1.2)
		st.add_vertex(Vector3(side * length * 0.35 - w, 0, t))
		st.add_vertex(Vector3(side * length * 0.35 + w, 0, t))
	var line := _mesh(parent, st.commit(), mat, Vector3(0, 0.115, 0))
	line.rotation.y = angle
	line.scale = Vector3(1.0, 1.0, 0.02)
	var tw := line.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(line, "scale:z", length, 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(line, "scale:x", 0.01, 1.0)
	tw.tween_callback(line.queue_free)
	return line


## Morceaux solides (roche, glace, bois…) projetés en cloche depuis `pos`, qui roulent puis s'effacent.
static func _chunks(parent: Node3D, count: int, color: Color, reach: float, size: float, emission := 0.0) -> void:
	var mat := Unit.make_mat(color, emission)
	mat.roughness = 1.0
	for k in count:
		var mi := _mesh(parent, _rock_mesh(k % ROCK_VARIANTS, false), mat, Vector3(0, 0.3, 0))
		var sz := size * randf_range(0.35, 0.75)
		mi.scale = Vector3(sz * randf_range(0.8, 1.3), sz * randf_range(0.6, 1.0), sz * randf_range(0.8, 1.3))
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var a := randf() * TAU
		var d := reach * randf_range(0.45, 1.0)
		var land := Vector3(cos(a) * d, size * 0.3, sin(a) * d)
		var apex := randf_range(1.2, 3.0)
		var dur := randf_range(0.45, 0.75)
		var spin := Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		var tw := mi.create_tween()
		tw.tween_method(func(t: float) -> void:
			mi.position = Vector3(0, 0.3, 0).lerp(land, t) + Vector3(0, sin(t * PI) * apex, 0)
			mi.rotation = spin * t, 0.0, 1.0, dur)
		# Un petit rebond, puis la pierre s'enfonce.
		tw.tween_property(mi, "position:y", land.y + apex * 0.12, 0.09).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "position:y", land.y, 0.09).set_ease(Tween.EASE_IN)
		tw.tween_interval(randf_range(0.9, 1.6))
		tw.tween_property(mi, "position:y", -sz, 0.6)
		tw.tween_callback(mi.queue_free)


## Étoiles scintillantes qui dérivent vers le haut.
static func _stars(parent: Node3D, radius: float, color: Color, amount: int, lifetime := 1.2, size := 0.45) -> GPUParticles3D:
	var p := _ps("star", amount, lifetime, size)
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = maxf(radius, 0.05)
	pm.direction = Vector3.UP
	pm.spread = 60.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.6
	pm.scale_curve = _curve([Vector2(0, 0.0), Vector2(0.25, 1.0), Vector2(0.7, 0.8), Vector2(1, 0.0)])
	var c := color.lerp(Color(1, 1, 1), 0.35)
	pm.color = c
	pm.hue_variation_min = -0.06
	pm.hue_variation_max = 0.06
	parent.add_child(p)
	return p


# --- Feu ---------------------------------------------------------------------

## Brasier : flammes, braises et fumée sur `duration` secondes (explosion de feu si la durée est courte).
static func flames(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("sp.flames", [pos, radius, color, duration])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 2.2)
	var fire := _fire(n, radius * 0.7, color, clampi(int(radius * 26.0), 16, 90), 1.6 + radius * 0.5, 0.6 + radius * 0.22)
	fire.emitting = true
	_stop_after(fire, duration)
	var smoke := _smoke(n, radius * 0.5, Color(0.12, 0.1, 0.1, 0.8), clampi(int(radius * 6.0), 5, 20), 2.6, 1.2 + radius * 0.3, 1.5)
	smoke.position.y = 1.4
	smoke.emitting = true
	_stop_after(smoke, duration)
	TeleportFx.sparks(n, Vector3(0, 0.5, 0), color.lerp(Color(1, 0.9, 0.5), 0.5), clampi(int(radius * 9.0), 8, 36), 4.5, 1.0,
		Vector3.UP, 50.0, Vector3(0, -2.5, 0), 0.14)
	_flash(n, color, radius * 3.0 + 2.0, 4.0, maxf(duration, 0.45))


# Sorts du Démon de feu : scènes animées sorties de Blender, jouées par DemonFx.

## Embrasement : l'unité `u` prend feu et se consume pendant `duration` secondes.
static func ignite(u: Unit, duration: float) -> void:
	NetEvents.fx("sp.ignite", [u, duration])
	DemonFx.ignite(u, duration)


## Souffle infernal : `u` crache un cône de flammes sur `reach` mètres pendant `duration` secondes.
static func fire_breath(u: Unit, reach: float, duration: float) -> void:
	NetEvents.fx("sp.fire_breath", [u, reach, duration])
	DemonFx.breath(u, reach, duration)


## Éruption : le sol s'ouvre en `pos` et une colonne de lave jaillit sur un disque de rayon `radius`.
static func eruption(pos: Vector3, radius: float) -> void:
	NetEvents.fx("sp.eruption", [pos, radius])
	DemonFx.eruption(pos, radius)


## Explosion de la boule de feu du Démon en `pos`, sur un rayon `radius`.
static func fire_blast(pos: Vector3, radius: float) -> void:
	NetEvents.fx("sp.fire_blast", [pos, radius])
	DemonFx.blast(pos, radius)


# --- Dragon --------------------------------------------------------------------

const SCORCH_SHADER := preload("res://shaders/scorch.gdshader")


## Braise bondissante : partie de la gueule (`mouth`), elle retombe tous les `step` mètres depuis
## `from` dans la direction `dir`, `hops` fois, et explose à chaque rebond.
static func ember_bounce(mouth: Vector3, from: Vector3, dir: Vector3, step: float, hops: int, hop_time: float, radius: float, color: Color) -> void:
	NetEvents.fx("sp.ember_bounce", [mouth, from, dir, step, hops, hop_time, radius, color])
	var n := _holder(Vector3(from.x, 0.0, from.z), hop_time * hops + 1.6)
	var ball := Node3D.new()
	ball.position = mouth - n.position
	ball.rotation.y = atan2(dir.x, dir.z)
	n.add_child(ball)
	ball.add_child(DemonFx.fireball(1.1))
	var tw := ball.create_tween()
	var a := ball.position
	for k in hops:
		var start := a
		var land := dir * step * (k + 1) + Vector3(0, 0.35, 0)
		var arc := 0.6 if k == 0 else 2.0
		tw.tween_method(func(t: float) -> void:
			ball.position = start.lerp(land, t) + Vector3(0, 4.0 * arc * t * (1.0 - t), 0), 0.0, 1.0, hop_time)
		tw.tween_callback(func() -> void: _ember_pop(n, land, radius, color))
		a = land
	tw.tween_callback(ball.queue_free)


static func _ember_pop(n: Node3D, at: Vector3, radius: float, color: Color) -> void:
	Sfx.play("explosion", n.global_position + at, -9.0, 1.5)
	var hub := Node3D.new()
	hub.position = Vector3(at.x, 0.0, at.z)
	n.add_child(hub)
	TeleportFx.ring(hub, color, radius * 0.25, radius, 0.28)
	NetEvents.mute() # déjà compris dans ember_bounce, que les clients rejouent
	DemonFx.blast(hub.global_position + Vector3(0, 0.4, 0), radius)
	NetEvents.unmute()
	TeleportFx.sparks(hub, Vector3(0, 0.4, 0), color.lerp(Color(1, 0.9, 0.5), 0.5), 12, 5.0, 0.6, Vector3.UP, 60.0, Vector3(0, -7, 0), 0.13)
	_flash(hub, color, radius * 2.5, 3.0, 0.3)


## Bourrasque : rafale soufflée en cône devant `pos`, poussière et filets d'air.
static func gust(pos: Vector3, dir: Vector3, reach: float, angle_deg: float, color: Color) -> void:
	NetEvents.fx("sp.gust", [pos, dir, reach, angle_deg, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 1.6)
	var dust := _smoke(n, 0.6, Color(0.86, 0.87, 0.8, 0.9), 34, 1.0, 1.7, 0.7)
	var streaks := _ps("glow", 44, 0.45, 0.3)
	n.add_child(streaks)
	for p: GPUParticles3D in [dust, streaks]:
		var pm := _pm(p)
		pm.direction = dir
		pm.flatness = 0.85
		pm.spread = angle_deg * 0.5
		var v := reach / p.lifetime
		pm.initial_velocity_min = v * 0.7
		pm.initial_velocity_max = v * (1.35 if p == dust else 1.05)
		pm.damping_min = v * 0.5 if p == dust else 0.0
		pm.damping_max = v * 0.9 if p == dust else 0.0
		p.position = Vector3(0, 0.9, 0) + dir * 0.8
		p.one_shot = true
		p.explosiveness = 0.8
		p.emitting = true
	var sm := _pm(streaks)
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sm.emission_sphere_radius = 0.7
	sm.color_ramp = _ramp([[0.0, Color(color, 0.0)], [0.2, Color(color, 0.8)], [1.0, Color(color, 0.0)]])
	# Trois fronts d'air courbes qui s'élargissent en avançant.
	for k in 3:
		var front := _mesh(n, Effects._arc_mesh(angle_deg, 0.93, 1.0), Effects._glow(color, 0.0, 1.3), Vector3(0, 0.35 + 0.35 * k, 0))
		front.rotation.y = atan2(dir.x, dir.z)
		front.scale = Vector3.ONE
		var tw := front.create_tween()
		tw.tween_interval(0.05 * k)
		tw.tween_property(front.material_override, "albedo_color:a", 0.6, 0.03)
		tw.tween_property(front, "scale", Vector3(reach, 1.0, reach), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(front.material_override, "albedo_color:a", 0.0, 0.3)
		tw.tween_callback(front.queue_free)


## Couronne de poussière chassée par un battement d'ailes (envol, atterrissage).
static func wing_dust(pos: Vector3, color: Color) -> void:
	NetEvents.fx("sp.wing_dust", [pos, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 1.6)
	TeleportFx.ring(n, color, 0.5, 2.8, 0.4)
	var dust := _smoke(n, 0.7, Color(0.8, 0.78, 0.7, 0.8), 18, 1.0, 1.2, 0.8)
	var pm := _pm(dust)
	pm.direction = Vector3.RIGHT
	pm.spread = 180.0
	pm.flatness = 0.9
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 5.0
	pm.damping_min = 4.0
	pm.damping_max = 6.0
	dust.position.y = 0.3
	dust.one_shot = true
	dust.explosiveness = 0.95
	dust.emitting = true


## Bande au sol annoncée pendant `duration` secondes, depuis `from` dans la direction `dir`.
static func strip_telegraph(from: Vector3, dir: Vector3, length: float, width: float, color: Color, duration: float) -> void:
	NetEvents.fx("sp.strip_telegraph", [from, dir, length, width, color, duration])
	var n := _holder(Vector3(from.x, 0.0, from.z), duration + 0.4)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = AimIndicator.AIM_SHADER
	m.set_shader_parameter("mode", 0)
	m.set_shader_parameter("tint", color)
	var mi := _mesh(n, plane, m, Vector3(0, 0.15, 0))
	mi.rotation.y = atan2(dir.x, dir.z)
	mi.create_tween().tween_method(func(t: float) -> void:
		var l := maxf(length * t, 0.5)
		mi.scale = Vector3(width, 1.0, l)
		mi.position = dir * l * 0.5 + Vector3(0, 0.15, 0)
		m.set_shader_parameter("size", Vector2(width, l)), 0.0, 1.0, duration * 0.6)
	mi.create_tween().tween_callback(mi.queue_free).set_delay(duration + 0.1)


## Souffle du dragon : jet de flammes de la gueule de `u`, dont le point de chute court de `from` à `to`.
static func dragon_jet(u: Unit, from: Vector3, to: Vector3, duration: float, color: Color) -> void:
	NetEvents.fx("sp.dragon_jet", [u, from, to, duration, color])
	if u == null or not is_instance_valid(u) or u.body == null:
		return
	var n := _holder(u.global_position, duration + 1.2)
	var mouth: Node3D = u.model.get_slot("Sort_Bouche") if u.model != null else null
	var jet := DemonFx.free_breath(duration)
	n.add_child(jet)
	var l := TeleportFx.light(color, 9.0, 4.0)
	n.add_child(l)
	var tw := n.create_tween()
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(jet):
			return
		if not is_instance_valid(u) or u.dead or u.stun_time > 0.0:
			jet.visible = false
			l.visible = false
			return
		var start := mouth.global_position if is_instance_valid(mouth) else u.global_position + Vector3(0, u.height * 0.7, 0)
		var hit := from.lerp(to, t) + Vector3(0, 0.2, 0)
		var reach := start.distance_to(hit)
		# Le cône s'allonge jusqu'au sol sans s'élargir d'autant : il reste un jet.
		var girth := minf(reach, 9.0) / DemonFx.BREATH_REACH
		jet.global_transform = Transform3D(Basis.looking_at(start - hit).scaled_local(Vector3(girth, girth, reach / DemonFx.BREATH_REACH)), start)
		l.global_position = hit + Vector3(0, 1.2, 0), 0.0, 1.0, duration)
	tw.tween_property(l, "light_energy", 0.0, 0.3)


## Tronçon de sol en feu, centré en `pos`, long de `length` selon `dir` et large de `width`.
static func fire_strip(pos: Vector3, dir: Vector3, length: float, width: float, duration: float, color: Color) -> void:
	NetEvents.fx("sp.fire_strip", [pos, dir, length, width, duration, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 1.6)
	n.rotation.y = atan2(dir.x, dir.z)
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	var m := ShaderMaterial.new()
	m.shader = SCORCH_SHADER
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("size", Vector2(width, length))
	var ground := _mesh(n, plane, m, Vector3(0, 0.11, 0))
	var tw := ground.create_tween()
	TeleportFx.tween_param(tw, m, "fade", 0.0, 1.0, 0.12)
	tw.parallel().tween_method(func(v: float) -> void: m.set_shader_parameter("heat", v), 0.0, 1.0, 0.12)
	tw.tween_interval(maxf(duration - 0.5, 0.1))
	TeleportFx.tween_param(tw, m, "heat", 1.0, 0.0, 0.5)
	TeleportFx.tween_param(tw, m, "fade", 1.0, 0.0, 0.9)
	# Brasiers en volume, en quinconce, et braises qui montent de tout le tronçon.
	for k in 4:
		var side := (float(k) - 1.5) / 4.0
		var fire := DemonFx.ground_fire(randf_range(1.5, 2.1), duration - randf_range(0.0, 0.5))
		fire.position = Vector3(side * width + randf_range(-0.2, 0.2), 0.0, length * (0.24 if k % 2 == 0 else -0.24) + randf_range(-0.3, 0.3))
		fire.rotation.y = randf() * TAU
		n.add_child(fire)
	var embers := _fire(n, 1.0, color, 30, 1.6, 0.28)
	embers.lifetime = 1.1
	var pm := _pm(embers)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.45, 0.1, length * 0.5)
	embers.emitting = true
	_stop_after(embers, duration - 0.3)
	var l := TeleportFx.light(color, width * 1.1, 3.5)
	l.position = Vector3(0, 1.3, 0)
	n.add_child(l)
	var lt := l.create_tween()
	lt.tween_property(l, "light_energy", 1.6, 0.5)
	lt.tween_interval(maxf(duration - 1.0, 0.1))
	lt.tween_property(l, "light_energy", 0.0, 0.5)


## Météorite : rocher en fusion qui tombe en biais en laissant flammes et fumée, puis s'écrase
## au bout de `fall_time` (souffle de feu, éclats de roche incandescents, cratère fumant).
static func meteor(pos: Vector3, radius: float, fall_time: float) -> void:
	NetEvents.fx("sp.meteor", [pos, radius, fall_time])
	var ground := Vector3(pos.x, 0.0, pos.z)
	var n := _holder(ground, fall_time + 5.0)
	var rock := Node3D.new()
	n.add_child(rock)
	var start := Vector3(-11.0, 24.0, 5.0)
	rock.position = start
	# Rocher bosselé : un bloc sombre, des excroissances, des veines de lave qui rougeoient.
	var stone := Unit.make_mat(Color(0.16, 0.11, 0.09))
	stone.roughness = 1.0
	var lava := Unit.make_mat(Color(1.0, 0.45, 0.1), 5.0)
	var core := SphereMesh.new()
	core.radius = 1.0
	core.height = 1.9
	core.radial_segments = 7
	core.rings = 4
	_mesh(rock, core, stone).scale = Vector3(1.0, 0.85, 1.1)
	for k in 7:
		var lump := SphereMesh.new()
		lump.radius = randf_range(0.35, 0.6)
		lump.height = lump.radius * 2.0
		lump.radial_segments = 6
		lump.rings = 3
		var dir := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized()
		_mesh(rock, lump, lava if k % 3 == 0 else stone, dir * 0.75)
	var ember := SphereMesh.new()
	ember.radius = 0.93
	ember.height = 1.86
	ember.radial_segments = 9
	ember.rings = 5
	_mesh(rock, ember, lava).rotation = Vector3(0.6, 0.4, 0.2)
	var glow := _mesh(rock, Unit.sphere_mesh(1.0), Effects._glow(Color(1.0, 0.5, 0.15), 0.22, 1.6))
	glow.scale = Vector3.ONE * 1.9
	rock.scale = Vector3.ONE * radius * 0.42
	# Sillage : flammes vives près du rocher, fumée noire derrière.
	var flame := _ps("glow", 70, 0.55, radius * 0.55)
	flame.local_coords = false
	var fm := _pm(flame)
	fm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fm.emission_sphere_radius = radius * 0.3
	fm.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.15)])
	fm.color_ramp = _ramp([[0.0, Color(2.0, 1.8, 1.2, 1.0)], [0.3, Color(2.0, 1.0, 0.25, 0.95)], [0.7, Color(1.2, 0.25, 0.05, 0.6)],
		[1.0, Color(0.3, 0.05, 0.02, 0.0)]])
	rock.add_child(flame)
	var smoke := _smoke(rock, radius * 0.2, Color(0.1, 0.08, 0.08, 1.0), 40, 0.5, radius * 0.6, 1.3)
	smoke.local_coords = false
	var light := TeleportFx.light(Color(1.0, 0.5, 0.2), radius * 3.0, 3.0)
	light.position = Vector3.ZERO
	rock.add_child(light)
	var spin := Vector3(randf_range(3, 5), randf_range(2, 4), randf_range(3, 5))
	var tw := rock.create_tween()
	tw.tween_method(func(t: float) -> void:
		rock.position = start.lerp(Vector3(0, radius * 0.3, 0), t * t)
		rock.rotation = spin * t, 0.0, 1.0, fall_time)
	tw.tween_callback(func() -> void:
		flame.emitting = false
		smoke.emitting = false
		for c in rock.get_children():
			if c is MeshInstance3D or c is OmniLight3D:
				c.queue_free()
		_meteor_impact(n, radius))


static func _meteor_impact(n: Node3D, radius: float) -> void:
	var fire := Color(1.0, 0.5, 0.15)
	# Boule de feu qui gonfle, colonne de flammes, pluie de roche incandescente.
	var ball := _mesh(n, Unit.sphere_mesh(1.0), Effects._glow(Color(1.0, 0.75, 0.4), 0.95, 2.4), Vector3(0, 0.6, 0))
	ball.scale = Vector3.ONE * radius * 0.2
	var bt := ball.create_tween().set_parallel(true)
	bt.tween_property(ball, "scale", Vector3(radius * 0.95, radius * 0.6, radius * 0.95), 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	bt.tween_property(ball.material_override, "albedo_color:a", 0.0, 0.34).set_ease(Tween.EASE_IN)
	bt.chain().tween_callback(ball.queue_free)
	var blaze := _fire(n, radius * 0.6, fire, 110, 4.5, radius * 0.4)
	blaze.emitting = true
	_stop_after(blaze, 0.5)
	var after := _fire(n, radius * 0.35, fire, 30, 1.4, 0.8)
	after.emitting = true
	_stop_after(after, 2.2)
	_chunks(n, 16, Color(0.2, 0.13, 0.1), radius * 1.25, 0.5)
	_chunks(n, 8, Color(1.0, 0.45, 0.1), radius * 1.1, 0.3, 4.0)
	var dust := _smoke(n, radius * 0.6, Color(0.14, 0.11, 0.1, 1.0), 26, 3.2, radius * 0.55, 2.0)
	dust.position.y = 0.8
	dust.emitting = true
	_stop_after(dust, 1.6)
	TeleportFx.sparks(n, Vector3(0, 0.6, 0), Color(1.0, 0.75, 0.35), 70, 11.0, 1.1, Vector3.UP, 75.0, Vector3(0, -10.0, 0), 0.2)
	_flash(n, fire, radius * 4.0, 7.0, 0.7)
	# Cratère : sol calciné et braises, qui s'efface doucement.
	var crater := _mesh(n, Unit.cyl_mesh(1.0, 1.0, 0.02, 24), Effects._mat(Color(0.06, 0.04, 0.03, 0.75)), Vector3(0, 0.11, 0))
	crater.scale = Vector3(radius * 0.75, 1, radius * 0.75)
	var embers := _mesh(n, Unit.cyl_mesh(1.0, 1.0, 0.02, 24), Effects._glow(fire, 0.5, 1.6), Vector3(0, 0.12, 0))
	embers.scale = Vector3(radius * 0.45, 1, radius * 0.45)
	var ct := crater.create_tween()
	ct.tween_interval(2.6)
	ct.tween_property(crater.material_override, "albedo_color:a", 0.0, 1.6)
	ct.parallel().tween_property(embers.material_override, "albedo_color:a", 0.0, 1.2)


# --- Glace -------------------------------------------------------------------

## Cristaux de glace qui jaillissent du sol, tiennent `duration` secondes, puis volent en éclats.
static func ice_spikes(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("sp.ice_spikes", [pos, radius, color, duration])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 2.0)
	var ice := Unit.make_mat(Color(color.r, color.g, color.b, 0.78), 0.9)
	ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ice.roughness = 0.15
	ice.metallic = 0.3
	var count := clampi(int(radius * 5.0), 8, 18)
	for k in count:
		var ring_r := radius * (0.85 if k % 3 != 0 else 0.4)
		var a := TAU * k / count + randf_range(-0.2, 0.2)
		var h := randf_range(1.6, 3.0) * (1.25 if k % 3 == 0 else 1.0)
		var spike := _mesh(n, Unit.cyl_mesh(0.0, randf_range(0.3, 0.5), h, 5), ice, Vector3(cos(a) * ring_r, 0.0, sin(a) * ring_r))
		spike.rotation = Vector3(randf_range(-0.35, 0.35), randf() * TAU, randf_range(-0.35, 0.35))
		spike.scale = Vector3(1.0, 0.02, 1.0)
		var tw := spike.create_tween()
		tw.tween_interval(0.025 * k)
		tw.tween_property(spike, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(spike, "position:y", h * 0.5, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(maxf(duration - 0.3, 0.1))
		tw.tween_property(spike, "scale", Vector3(0.01, 1.0, 0.01), 0.12)
		tw.tween_callback(spike.queue_free)
	var mist := _smoke(n, radius * 0.7, Color(0.85, 0.95, 1.0, 0.7), 14, 0.5, 1.6, 1.4)
	mist.position.y = 0.4
	mist.emitting = true
	_stop_after(mist, duration)
	var flakes := _stars(n, radius * 0.8, Color(0.8, 0.95, 1.0), 16, 1.2, 0.3)
	flakes.position.y = 1.0
	flakes.emitting = true
	_stop_after(flakes, duration)
	_flash(n, color, radius * 2.5, 2.5, 0.5)
	# Les cristaux éclatent : éclats de glace et poudre de givre.
	var st := n.create_tween()
	st.tween_interval(maxf(duration - 0.05, 0.1))
	st.tween_callback(func() -> void:
		_chunks(n, 14, Color(0.75, 0.92, 1.0), radius * 1.2, 0.28, 0.8)
		TeleportFx.sparks(n, Vector3(0, 1.0, 0), Color(0.8, 0.95, 1.0), 40, 6.0, 0.7))


# --- Terre et roche ----------------------------------------------------------

## Le sol se soulève (charges, séismes, atterrissages) : onde de poussière qui court au ras du sol,
## pics de roche taillée qui jaillissent en vague depuis le centre, lézardes ramifiées d'où monte
## la poussière, pierres projetées qui retombent et roulent. `cracks` faux : sans lézardes (Golem).
static func ground_slam(pos: Vector3, radius: float, color: Color, cracks := true) -> void:
	# Le paramètre n'est envoyé que s'il sert : les clients 1.0.8 ne le connaissent pas.
	NetEvents.fx("sp.ground_slam", [pos, radius, color] if cracks else [pos, radius, color, cracks])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 4.2)
	n.rotation.y = randf() * TAU
	var dark := _stone(color.darkened(0.45))
	var mid := _stone(color.darkened(0.25))
	# Pics : un cœur serré de grands éclats, une couronne plus basse, tous penchés vers l'extérieur.
	var spikes := clampi(int(radius * 5.0), 7, 22)
	for k in spikes:
		var inner := k % 3 == 0
		var a := TAU * k / spikes + randf_range(-0.2, 0.2)
		var d := radius * (randf_range(0.2, 0.42) if inner else randf_range(0.6, 0.88))
		var h := (randf_range(1.1, 1.7) if inner else randf_range(0.6, 1.1)) * (0.7 + radius * 0.16)
		var spike := _mesh(n, _rock_mesh(k % ROCK_VARIANTS, true), dark if k % 2 == 0 else mid, Vector3(cos(a) * d, -h, sin(a) * d))
		spike.scale = Vector3(h * randf_range(0.28, 0.42), h, h * randf_range(0.28, 0.42))
		spike.rotation = Vector3(0, -a + PI * 0.5, 0)
		spike.rotate_object_local(Vector3(1, 0, 0), randf_range(0.25, 0.6))
		spike.rotate_object_local(Vector3(0, 1, 0), randf() * TAU)
		var tw := spike.create_tween()
		tw.tween_interval(d / maxf(radius, 0.1) * 0.14)
		tw.tween_property(spike, "position:y", h * 0.32, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(randf_range(0.9, 1.3))
		tw.tween_property(spike, "position:y", -h * 1.1, randf_range(0.6, 0.9)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(spike.queue_free)
	# Mottes de terre retournée au pied des pics.
	for k in clampi(int(radius * 4.0), 6, 18):
		var a := randf() * TAU
		var d := radius * randf_range(0.25, 0.95)
		var clod := _mesh(n, _rock_mesh(k % ROCK_VARIANTS, false), mid, Vector3(cos(a) * d, -0.3, sin(a) * d))
		var size := randf_range(0.25, 0.5) * (0.7 + radius * 0.1)
		clod.scale = Vector3(size * 1.5, size * 0.6, size * 1.2)
		clod.rotation.y = randf() * TAU
		var tw := clod.create_tween()
		tw.tween_interval(d / maxf(radius, 0.1) * 0.14)
		tw.tween_property(clod, "position:y", 0.05, 0.1).set_ease(Tween.EASE_OUT)
		tw.tween_interval(randf_range(1.6, 2.2))
		tw.tween_property(clod, "position:y", -0.5, 0.8)
		tw.tween_callback(clod.queue_free)
	# Lézardes en zigzag, avec des branches, qui s'ouvrent du centre vers le bord.
	var crevice := Effects._mat(Color(0.035, 0.025, 0.02, 0.9))
	for k in 6 if cracks else 0:
		var a := TAU * k / 6.0 + randf_range(-0.3, 0.3)
		var length := radius * randf_range(0.7, 1.05)
		_crack(n, crevice, a, length, 0.16 + radius * 0.02, 0.0)
		if randf() < 0.8:
			var at := length * randf_range(0.35, 0.6)
			var branch := _crack(n, crevice, a + randf_range(0.5, 0.9) * (1.0 if randf() < 0.5 else -1.0), length * 0.45, 0.1, at / maxf(radius, 0.1) * 0.14)
			branch.position = Vector3(sin(a), 0, cos(a)) * at + Vector3(0, 0.115, 0)
	# Pierres projetées.
	_chunks(n, clampi(int(radius * 4.0), 6, 18), color.darkened(0.3), radius * 1.15, 0.22 + radius * 0.05)
	# Poussière : une onde qui rase le sol, puis un panache qui s'élève et retombe.
	var dust_col := Color(color.r * 0.6 + 0.3, color.g * 0.6 + 0.28, color.b * 0.6 + 0.24, 1.0)
	var wave := _smoke(n, 0.5, dust_col, clampi(int(radius * 12.0), 14, 60), 0.4, 0.9 + radius * 0.2, 1.0)
	var wm := _pm(wave)
	wm.direction = Vector3(1, 0.05, 0)
	wm.flatness = 0.95
	wm.spread = 180.0
	wm.initial_velocity_min = radius * 1.9
	wm.initial_velocity_max = radius * 2.6
	wm.damping_min = radius * 2.4
	wm.damping_max = radius * 3.2
	wave.position.y = 0.35
	wave.one_shot = true
	wave.explosiveness = 0.95
	wave.emitting = true
	var plume := _smoke(n, radius * 0.5, dust_col, clampi(int(radius * 6.0), 8, 28), 2.4, 1.1 + radius * 0.25, 1.8)
	_pm(plume).gravity = Vector3(0, -1.6, 0)
	plume.position.y = 0.5
	plume.one_shot = true
	plume.explosiveness = 0.8
	plume.emitting = true


## Rangée de pics de roche qui jaillissent l'un après l'autre de `from` vers `dir` sur `length` mètres
## (Pointes de roche du Golem), tiennent un instant puis s'enfoncent.
static func rock_spikes(from: Vector3, dir: Vector3, length: float, color: Color, width := 1.8) -> void:
	NetEvents.fx("sp.rock_spikes", [from, dir, length, color, width])
	dir.y = 0.0
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	var n := _holder(Vector3(from.x, 0.0, from.z), 4.2)
	n.rotation.y = atan2(dir.x, dir.z) # l'axe z du support suit la ligne
	var dark := _stone(color.darkened(0.4))
	var mid := _stone(color.darkened(0.18))
	var travel := SPIKES_TRAVEL
	var half := width * 0.5
	var count := clampi(int(length * width * 1.35), 8, 160)
	for k in count:
		var t := (k + 0.5) / count
		var big := k % 2 == 0
		# Grands éclats dans l'axe, penchés vers l'avant ; petits pics de part et d'autre.
		var h := (randf_range(1.5, 2.1) if big else randf_range(0.8, 1.25)) * (0.75 + 0.45 * sin(t * PI))
		var off := randf_range(-0.35, 0.35) * half if big else randf_range(0.45, 0.85) * half * (1.0 if k % 4 == 1 else -1.0)
		var spike := _mesh(n, _rock_mesh(k % ROCK_VARIANTS, true), dark if big else mid, Vector3(off, -h, length * t))
		spike.scale = Vector3(h * randf_range(0.3, 0.42), h, h * randf_range(0.3, 0.42))
		spike.rotation = Vector3(randf_range(0.2, 0.5), 0.0, -off / half * randf_range(0.4, 0.65))
		spike.rotate_object_local(Vector3.UP, randf() * TAU)
		var tw := spike.create_tween()
		tw.tween_interval(t * travel)
		tw.tween_property(spike, "position:y", h * 0.32, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(randf_range(1.0, 1.3))
		tw.tween_property(spike, "position:y", -h * 1.1, randf_range(0.6, 0.9)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(spike.queue_free)
	# Des pierres sautent et la poussière suit la vague.
	var dust_col := Color(color.r * 0.6 + 0.3, color.g * 0.6 + 0.28, color.b * 0.6 + 0.24, 1.0)
	var puffs := clampi(int(length / 2.0), 2, 9)
	for k in puffs:
		var t := (k + 0.5) / puffs
		var spot := Node3D.new()
		spot.position = Vector3(0, 0, length * t)
		n.add_child(spot)
		var tw := spot.create_tween()
		tw.tween_interval(t * travel)
		tw.tween_callback(func() -> void:
			_chunks(spot, 4, color.darkened(0.3), 1.5, 0.26)
			var dust := _smoke(spot, half * 0.8, dust_col, clampi(int(width * 5.0), 6, 18), 2.0, 1.2, 1.3)
			dust.position.y = 0.4
			dust.one_shot = true
			dust.explosiveness = 0.85
			dust.emitting = true)


## Unité projetée en l'air après `delay` secondes : son corps monte puis retombe dans la poussière.
## Visuel seulement ; sans effet sur une unité déjà en l'air.
static func toss(u: Unit, height: float, duration: float, delay := 0.0) -> void:
	NetEvents.fx("sp.toss", [u, height, duration, delay])
	if u.body == null or u.body.position.y > 0.05:
		return
	var body := u.body
	var tw := body.create_tween()
	tw.tween_interval(maxf(delay, 0.01))
	tw.tween_property(body, "position:y", height, duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(body, "position:y", 0.0, duration * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if not body.is_visible_in_tree():
			return
		var n := _holder(Vector3(u.global_position.x, 0.0, u.global_position.z), 1.6)
		var dust := _smoke(n, u.radius, Color(0.67, 0.63, 0.55, 0.8), 6, 0.8, 0.8, 0.8)
		dust.position.y = 0.2
		dust.one_shot = true
		dust.explosiveness = 0.9
		dust.emitting = true)


## Bloc de roche qui tombe du ciel sur `pos` en `fall_time` secondes et s'y fracasse.
## `size` : rayon du bloc. Sans diffusion : appelé par rockfall, ou encadré par l'appelant.
static func _boulder(n: Node3D, at: Vector3, size: float, fall_time: float, color: Color) -> void:
	var rock := _mesh(n, _rock_mesh(randi() % ROCK_VARIANTS, false), _stone(color.darkened(randf_range(0.15, 0.4))), at + Vector3(randf_range(-1.5, 1.5), 15.0, randf_range(-1.5, 1.5)))
	rock.scale = Vector3(size * randf_range(0.85, 1.2), size * randf_range(0.75, 1.0), size * randf_range(0.85, 1.2))
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Ombre qui grossit là où le bloc va tomber.
	var shadow := _mesh(n, Unit.cyl_mesh(1.0, 1.0, 0.02, 16), Effects._mat(Color(0.0, 0.0, 0.0, 0.0)), at + Vector3(0, 0.1, 0))
	shadow.scale = Vector3(size * 0.4, 1.0, size * 0.4)
	var sh := shadow.create_tween().set_parallel(true)
	sh.tween_property(shadow, "scale", Vector3(size * 1.1, 1.0, size * 1.1), fall_time)
	sh.tween_property(shadow.material_override, "albedo_color:a", 0.4, fall_time)
	sh.chain().tween_callback(shadow.queue_free)
	var spin := Vector3(randf_range(-5, 5), randf_range(-5, 5), randf_range(-5, 5))
	var tw := rock.create_tween().set_parallel(true)
	tw.tween_property(rock, "position", at + Vector3(0, size * 0.5, 0), fall_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(rock, "rotation", spin, fall_time)
	tw.chain().tween_callback(func() -> void:
		rock.queue_free()
		var spot := Node3D.new()
		spot.position = at
		n.add_child(spot)
		_chunks(spot, clampi(int(size * 9.0), 4, 14), color.darkened(0.3), size * 2.6, size * 0.55)
		var dust := _smoke(spot, size * 0.8, Color(color.r * 0.6 + 0.3, color.g * 0.6 + 0.28, color.b * 0.6 + 0.24, 1.0), clampi(int(size * 12.0), 6, 22), 2.2, 0.9 + size * 0.7, 1.3)
		dust.position.y = 0.4
		dust.one_shot = true
		dust.explosiveness = 0.9
		dust.emitting = true)


## Éboulement : pendant `duration` secondes, des blocs de roche tombent du ciel un peu partout
## dans le disque de rayon `radius` (Éboulement du Golem).
static func rockfall(pos: Vector3, radius: float, duration: float, color: Color) -> void:
	NetEvents.fx("sp.rockfall", [pos, radius, duration, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 4.5)
	var fall := minf(0.35, duration * 0.5)
	var count := clampi(int(radius * radius * 0.56), 6, 36)
	var tw := n.create_tween()
	tw.tween_interval(0.01)
	for k in count:
		# Répartition en spirale (angle d'or) : le disque est couvert sans amas.
		var a := k * 2.39996 + randf_range(-0.3, 0.3)
		var d := radius * 0.92 * sqrt(fposmod(k * 0.618034, 1.0))
		var at := Vector3(cos(a) * d, 0.0, sin(a) * d)
		tw.tween_callback(func() -> void: _boulder(n, at, randf_range(0.4, 0.75), fall, color))
		tw.tween_interval(maxf(duration - fall, 0.1) / count)


## Gros bloc qui s'écrase sur `pos` après `fall_time` secondes : le sol se soulève sur `radius`.
static func boulder(pos: Vector3, radius: float, fall_time: float, color: Color) -> void:
	NetEvents.fx("sp.boulder", [pos, radius, fall_time, color])
	var ground := Vector3(pos.x, 0.0, pos.z)
	var n := _holder(ground, fall_time + 4.5)
	_boulder(n, Vector3.ZERO, radius * 0.42, fall_time, color)
	var tw := n.create_tween()
	tw.tween_interval(fall_time)
	tw.tween_callback(func() -> void:
		NetEvents.mute()
		ground_slam(ground, radius, color, false)
		NetEvents.unmute())


# --- Vapeur et fumée ---------------------------------------------------------

## Jets de vapeur sous pression qui fusent en couronne (ou vers le haut si `radial` est faux).
static func steam(pos: Vector3, radius: float, color: Color, duration: float, radial := true) -> void:
	NetEvents.fx("sp.steam", [pos, radius, color, duration, radial])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 2.4)
	var p := _ps("smoke", clampi(int(radius * 22.0), 20, 110), 0.9, 0.9 + radius * 0.22)
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	if radial:
		pm.direction = Vector3(1, 0.12, 0)
		pm.flatness = 0.85
		pm.spread = 180.0
		pm.initial_velocity_min = radius * 1.5
		pm.initial_velocity_max = radius * 2.4
		pm.damping_min = radius * 1.6
		pm.damping_max = radius * 2.6
	else:
		pm.direction = Vector3.UP
		pm.spread = 16.0
		pm.initial_velocity_min = 4.0
		pm.initial_velocity_max = 8.0
		pm.damping_min = 3.0
		pm.damping_max = 5.0
	pm.gravity = Vector3(0, 1.2, 0)
	pm.angle_max = 360.0
	pm.scale_curve = _curve([Vector2(0, 0.25), Vector2(0.35, 0.9), Vector2(1, 1.5)])
	pm.color_ramp = _ramp([[0.0, Color(1, 1, 1, 0.0)], [0.1, Color(color.r, color.g, color.b, 0.75)],
		[0.6, Color(color.r, color.g, color.b, 0.35)], [1.0, Color(color.r, color.g, color.b, 0.0)]])
	p.position.y = 1.0
	n.add_child(p)
	p.emitting = true
	_stop_after(p, duration)


## Souffle de réacteur : flamme et fumée qui partent dans la direction `dir` (décollage, propulsion).
static func thrust(pos: Vector3, dir: Vector3, color: Color, duration: float) -> void:
	NetEvents.fx("sp.thrust", [pos, dir, color, duration])
	var n := _holder(pos, duration + 2.0)
	var jet := _ps("glow", 50, 0.35, 0.7)
	var jm := _pm(jet)
	jm.direction = dir.normalized()
	jm.spread = 14.0
	jm.initial_velocity_min = 7.0
	jm.initial_velocity_max = 13.0
	jm.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.1)])
	jm.color_ramp = _ramp([[0.0, Color(2.0, 2.0, 2.0, 1.0)], [0.3, Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, 0.9)],
		[1.0, Color(color.r, color.g, color.b, 0.0)]])
	n.add_child(jet)
	jet.emitting = true
	_stop_after(jet, duration)
	var smoke := _smoke(n, 0.5, Color(0.8, 0.8, 0.82, 0.8), 18, 1.0, 1.3, 1.2)
	_pm(smoke).direction = (dir.normalized() + Vector3(0, 0.3, 0)).normalized()
	_pm(smoke).initial_velocity_max = 3.5
	smoke.emitting = true
	_stop_after(smoke, duration)
	_flash(n, color, 5.0, 3.0, duration + 0.2)


## Flash de bouche d'une arme à feu : cône de flamme, étincelles et filet de fumée.
static func muzzle(pos: Vector3, dir: Vector3, color: Color) -> void:
	NetEvents.fx("sp.muzzle", [pos, dir, color])
	var n := _holder(pos, 1.0)
	dir = dir.normalized()
	var cone := _mesh(n, Unit.cyl_mesh(0.0, 0.32, 1.1, 6), Effects._glow(color.lerp(Color(1, 1, 0.8), 0.5), 0.95, 2.6))
	cone.basis = Basis(Quaternion(Vector3.UP, -dir)) if absf(dir.y) < 0.999 else Basis()
	cone.position = dir * 0.55
	cone.scale = Vector3(0.5, 0.5, 0.5)
	var tw := cone.create_tween().set_parallel(true)
	tw.tween_property(cone, "scale", Vector3(1.2, 1.0, 1.2), 0.07)
	tw.tween_property(cone.material_override, "albedo_color:a", 0.0, 0.1)
	tw.chain().tween_callback(cone.queue_free)
	TeleportFx.sparks(n, dir * 0.4, color, 6, 7.0, 0.25, dir, 22.0, Vector3(0, -4, 0), 0.12)
	var smoke := _smoke(n, 0.08, Color(0.75, 0.75, 0.75, 0.6), 4, 0.8, 0.5, 0.6)
	smoke.one_shot = true
	smoke.emitting = true
	_flash(n, color, 3.5, 2.0, 0.1)


# --- Liquides ----------------------------------------------------------------

## Éclaboussure : gouttes projetées en couronne et flaque qui s'étale (potions, colle, eau).
static func splash(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("sp.splash", [pos, radius, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 3.0)
	var wet := Unit.make_mat(color, 0.6)
	wet.roughness = 0.15
	for k in clampi(int(radius * 9.0), 10, 30):
		var drop := _mesh(n, Unit.sphere_mesh(randf_range(0.07, 0.16)), wet, Vector3(0, 0.3, 0))
		var a := randf() * TAU
		var d := radius * randf_range(0.3, 1.05)
		var land := Vector3(cos(a) * d, 0.05, sin(a) * d)
		var apex := randf_range(0.8, 2.2)
		var tw := drop.create_tween()
		tw.tween_method(func(t: float) -> void:
			drop.position = Vector3(0, 0.3, 0).lerp(land, t) + Vector3(0, sin(t * PI) * apex, 0), 0.0, 1.0, randf_range(0.35, 0.6))
		tw.tween_property(drop, "scale", Vector3(2.2, 0.15, 2.2), 0.1)
		tw.tween_interval(0.5)
		tw.tween_property(drop, "scale", Vector3(0.01, 0.01, 0.01), 0.5)
		tw.tween_callback(drop.queue_free)
	# Flaque irrégulière : quelques galets liquides qui s'étalent.
	var pool := Effects._mat(Color(color.r, color.g, color.b, 0.55))
	for k in 6:
		var a := TAU * k / 6.0 + randf()
		var blob := _mesh(n, Unit.cyl_mesh(1.0, 1.0, 0.02, 14), pool, Vector3(cos(a), 0, sin(a)) * radius * 0.35 * (0.0 if k == 0 else 1.0) + Vector3(0, 0.1, 0))
		var size := radius * (0.7 if k == 0 else randf_range(0.3, 0.5))
		blob.scale = Vector3(0.1, 1, 0.1)
		var tw := blob.create_tween()
		tw.tween_property(blob, "scale", Vector3(size, 1, size * randf_range(0.7, 1.0)), 0.25).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.2)
		tw.tween_property(blob, "scale", Vector3(0.01, 1, 0.01), 0.9)
		tw.tween_callback(blob.queue_free)


## Bulles qui montent et éclatent au-dessus d'une zone pendant `duration` secondes (chaudron, potions).
static func bubbles(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("sp.bubbles", [pos, radius, color, duration])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), duration + 2.0)
	var shell := Unit.make_mat(Color(color.r, color.g, color.b, 0.55), 1.2)
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.roughness = 0.1
	var count := int(duration * radius * 3.0) + 6
	for k in count:
		var a := randf() * TAU
		var d := radius * sqrt(randf()) * 0.9
		var bubble := _mesh(n, Unit.sphere_mesh(randf_range(0.14, 0.34)), shell, Vector3(cos(a) * d, 0.2, sin(a) * d))
		bubble.scale = Vector3.ONE * 0.05
		var tw := bubble.create_tween()
		bubble.visible = false
		tw.tween_interval(randf() * duration)
		tw.tween_callback(func() -> void: bubble.visible = true)
		tw.tween_property(bubble, "position:y", randf_range(1.2, 3.0), randf_range(0.8, 1.3)).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(bubble, "scale", Vector3.ONE, 0.25)
		tw.tween_property(bubble, "scale", Vector3.ONE * 1.7, 0.06)
		tw.tween_callback(bubble.queue_free)
	var fumes := _smoke(n, radius * 0.5, Color(color.r, color.g, color.b, 0.6), 10, 1.4, 1.5, 1.6)
	fumes.position.y = 0.6
	fumes.emitting = true
	_stop_after(fumes, duration)


# --- Féérie, nature ----------------------------------------------------------

## Pluie d'étoiles scintillantes (soins, enchantements, magie des lutins).
static func stars(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("sp.stars", [pos, radius, color, duration])
	var n := _holder(pos, duration + 2.0)
	var p := _stars(n, radius, color, clampi(int(radius * 14.0), 12, 60), 1.3, 0.5)
	p.emitting = true
	_stop_after(p, maxf(duration, 0.15))
	var dust := Effects._motes(n, radius * 0.8, color, 12, 1.1, 1.2, 0.14)
	dust.emitting = true
	_stop_after(dust, maxf(duration, 0.15))


## Vol sur balai (Envol de la Sorcière) : l'unité décolle à `height` mètres, file penchée sur son
## balai en semant des étoiles, puis pique vers le sol. Visuel seulement : le déplacement et la
## pose assise sont l'affaire du lanceur.
static func broom_flight(u: Unit, height: float, duration: float, color: Color) -> void:
	NetEvents.fx("sp.broom_flight", [u, height, duration, color])
	if u.body == null:
		return
	var body := u.body
	# Décollage : anneau soufflé au sol et gerbe d'étoiles.
	_flight_burst(u.global_position, color, 2.6)
	# Le balai tenu en main passe sous la cavalière, couché dans le sens du vol.
	var held: Node3D = null
	if u.model != null:
		var slot := u.model.get_slot("handslot_r")
		if slot != null and slot.get_child_count() > 0:
			held = slot.get_child(0) as Node3D
	if held != null:
		held.visible = false
	var broom := (load(Witch.BROOM) as PackedScene).instantiate() as Node3D
	broom.rotation.x = PI * 0.5
	broom.position = Vector3(0, 0.62, 0.15)
	broom.scale = Vector3.ONE * 1.25
	body.add_child(broom)
	# Sillage : étoiles et poussière lumineuse qui restent dans l'air derrière le balai.
	var wake := Node3D.new()
	wake.position = Vector3(0, 0.6, -0.9)
	body.add_child(wake)
	var stars_p := _stars(wake, 0.25, color, 46, 1.1, 0.5)
	stars_p.local_coords = false
	stars_p.emitting = true
	var dust := TeleportFx.particles(40, 0.7, TeleportFx.glow_color(color, 0.4), 0.3)
	dust.local_coords = false
	wake.add_child(dust)
	var glow := TeleportFx.light(color, 6.0, 2.2)
	glow.position = Vector3(0, 0.8, 0)
	body.add_child(glow)
	# Trajectoire : montée vive et cabrée, croisière penchée en avant, piqué final.
	var up := duration * 0.24
	var down := duration * 0.26
	var cruise := duration - up - down
	var tw := body.create_tween()
	tw.tween_property(body, "position:y", height, up).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(body, "rotation:x", -0.45, up * 0.6).set_ease(Tween.EASE_OUT)
	tw.tween_property(body, "position:y", height * 0.92, cruise).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(body, "rotation:x", 0.16, cruise * 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(body, "position:y", 0.0, down).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(body, "rotation:x", 0.5, down * 0.6)
	tw.tween_callback(func() -> void:
		body.rotation.x = 0.0
		broom.queue_free()
		glow.queue_free()
		if is_instance_valid(held):
			held.visible = true
		stars_p.emitting = false
		dust.emitting = false
		wake.create_tween().tween_callback(wake.queue_free).set_delay(1.4)
		_flight_burst(u.global_position, color, 2.2))


static func _flight_burst(pos: Vector3, color: Color, radius: float) -> void:
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 2.4)
	TeleportFx.ring(n, color, 0.4, radius, 0.45)
	var p := _stars(n, 0.6, color, 22, 1.0, 0.5)
	p.position.y = 0.8
	p.one_shot = true
	p.explosiveness = 0.9
	p.emitting = true
	var puff := _smoke(n, 0.5, Color(0.85, 0.85, 0.8, 0.6), 10, 1.2, 0.9, 0.8)
	puff.one_shot = true
	puff.explosiveness = 0.9
	puff.emitting = true


## Feuilles emportées en tourbillon autour d'une unité pendant `duration` secondes.
static func leaves(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("sp.leaves", [u, color, duration])
	if u.body == null:
		return
	var p := GPUParticles3D.new()
	p.amount = 36
	p.lifetime = 1.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 8, 10))
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.26, 0.14)
	var lm := StandardMaterial3D.new()
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.vertex_color_use_as_albedo = true
	lm.roughness = 0.8
	leaf.material = lm
	p.draw_pass_1 = leaf
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 1.3
	pm.emission_ring_inner_radius = 0.7
	pm.emission_ring_height = 0.3
	pm.direction = Vector3.UP
	pm.spread = 20.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.2
	pm.orbit_velocity_min = 0.7
	pm.orbit_velocity_max = 1.1
	pm.gravity = Vector3.ZERO
	pm.angle_max = 360.0
	pm.angular_velocity_min = -400.0
	pm.angular_velocity_max = 400.0
	pm.particle_flag_rotate_y = true
	pm.color = color
	pm.hue_variation_min = -0.08
	pm.hue_variation_max = 0.1
	pm.scale_curve = _curve([Vector2(0, 0.0), Vector2(0.15, 1.0), Vector2(0.8, 1.0), Vector2(1, 0.0)])
	p.process_material = pm
	p.position.y = 0.2
	u.body.add_child(p)
	_stop_after(p, duration)


## Déflagration arcanique : gerbe de particules irisées qui s'enroulent, étoiles et halo coloré.
static func arcane(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("sp.arcane", [pos, radius, color])
	var n := _holder(pos, 2.4)
	var p := _ps("glow", clampi(int(radius * 30.0), 30, 140), 0.9, 0.34)
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = radius * 1.4
	pm.initial_velocity_max = radius * 3.0
	pm.damping_min = radius * 2.2
	pm.damping_max = radius * 3.6
	pm.orbit_velocity_min = 0.35
	pm.orbit_velocity_max = 0.8
	pm.gravity = Vector3(0, 1.0, 0)
	pm.hue_variation_min = -0.14
	pm.hue_variation_max = 0.14
	pm.scale_curve = _curve([Vector2(0, 0.3), Vector2(0.15, 1.0), Vector2(1, 0.0)])
	var c := TeleportFx.glow_color(color, 0.25)
	pm.color_ramp = _ramp([[0.0, Color(2.4, 2.4, 2.4, 1.0)], [0.25, Color(c.r * 2.4, c.g * 2.4, c.b * 2.4, 1.0)],
		[1.0, Color(color.r, color.g, color.b, 0.0)]])
	p.one_shot = true
	p.explosiveness = 0.9
	n.add_child(p)
	p.emitting = true
	var st := _stars(n, radius * 0.7, color, clampi(int(radius * 10.0), 10, 40), 1.2, 0.55)
	st.one_shot = true
	st.explosiveness = 0.7
	st.emitting = true
	var halo := _mesh(n, Unit.sphere_mesh(1.0), Effects._glow(color, 0.5, 1.8))
	halo.scale = Vector3.ONE * radius * 0.2
	var tw := halo.create_tween().set_parallel(true)
	tw.tween_property(halo, "scale", Vector3.ONE * radius * 0.8, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(halo.material_override, "albedo_color:a", 0.0, 0.32)
	tw.chain().tween_callback(halo.queue_free)
	_flash(n, color, radius * 3.0 + 2.0, 4.0, 0.45)


# --- Enchantements portés par une unité --------------------------------------

## Dôme de bouclier translucide autour d'une unité pendant `duration` secondes.
static func shield_dome(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("sp.shield_dome", [u, color, duration])
	if u.body == null:
		return
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 16
	var m := ShaderMaterial.new()
	m.shader = DOME_SHADER
	m.set_shader_parameter("tint", color)
	var dome := _mesh(u.body, sphere, m, Vector3(0, u.height * 0.5 / maxf(u.visual_scale, 0.01), 0))
	var r := maxf(u.height * 0.62, u.radius * 1.9) / maxf(u.visual_scale, 0.01)
	dome.scale = Vector3.ONE * r * 0.2
	var tw := dome.create_tween()
	tw.tween_property(dome, "scale", Vector3.ONE * r, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	TeleportFx.tween_param(tw.parallel(), m, "hit", 1.0, 0.0, 0.4)
	tw.tween_interval(maxf(duration - 0.65, 0.05))
	tw.tween_property(dome, "scale", Vector3.ONE * r * 1.25, 0.25)
	TeleportFx.tween_param(tw.parallel(), m, "fade", 1.0, 0.0, 0.25)
	tw.tween_callback(dome.queue_free)


## Plaques de stone_guard : [centre, demi-dimensions], dans le repère de l'os « chest » (z vers l'avant).
## Le coeur d'ambre, au milieu du torse, reste découvert.
const GUARD_PLATES := [
	[Vector3(0.45, 0.72, 0.78), Vector3(0.46, 0.36, 0.24)],
	[Vector3(-0.45, 0.72, 0.78), Vector3(0.46, 0.36, 0.24)],
	[Vector3(0.42, 0.02, 0.72), Vector3(0.36, 0.34, 0.22)],
	[Vector3(-0.42, 0.02, 0.72), Vector3(0.36, 0.34, 0.22)],
	[Vector3(0.46, 0.92, -0.82), Vector3(0.46, 0.4, 0.26)],
	[Vector3(-0.46, 0.92, -0.82), Vector3(0.46, 0.4, 0.26)],
	[Vector3(0.42, 0.24, -0.82), Vector3(0.42, 0.38, 0.25)],
	[Vector3(-0.42, 0.24, -0.82), Vector3(0.42, 0.38, 0.25)],
	[Vector3(0.0, 0.58, -0.98), Vector3(0.34, 0.5, 0.26)],
]


## Rochers arrachés au sol qui se plaquent sur le torse et le dos d'une unité (os « chest ») et en
## suivent les mouvements pendant `duration` secondes, puis se décrochent (aussitôt si elle meurt).
static func stone_guard(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("sp.stone_guard", [u, color, duration])
	if u.body == null or u.model == null or u.model.skeleton == null or u.model.skeleton.find_bone("chest") < 0:
		return
	var mount := BoneAttachment3D.new()
	mount.bone_name = "chest"
	u.model.skeleton.add_child(mount)
	var rocks: Array[MeshInstance3D] = []
	var fly := 0.24
	for k in GUARD_PLATES.size():
		var at: Vector3 = GUARD_PLATES[k][0]
		var half: Vector3 = GUARD_PLATES[k][1]
		var out := Vector3(at.x * 0.6, 0.0, at.z).normalized()
		# Du sol, à côté de l'unité, jusqu'à sa place sur le corps.
		var from := Vector3(at.x, -2.1, 0.0) + out * 2.3
		var rock := _mesh(mount, _rock_mesh(k % ROCK_VARIANTS, false), _stone(color.darkened(randf_range(0.0, 0.18))), from)
		rock.scale = half
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var turn := Vector3(0.0, atan2(out.x, out.z), randf_range(-0.25, 0.25))
		rock.rotation = turn + Vector3(randf_range(-2.5, 2.5), randf_range(-2.5, 2.5), 0.0)
		rocks.append(rock)
		var tw := rock.create_tween()
		tw.tween_interval(0.05 + 0.025 * k)
		tw.tween_property(rock, "position", at - out * 0.08, fly).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(rock, "rotation", turn, fly)
		# Le choc : la plaque s'enfonce puis se cale.
		tw.tween_property(rock, "position", at, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var ground := _holder(Vector3(u.global_position.x, 0.0, u.global_position.z), 2.6)
	_chunks(ground, 6, color, u.radius + 1.2, 0.24)
	var dust := _smoke(ground, u.radius + 0.7, Color(0.67, 0.63, 0.55, 1.0), 14, 1.4, 1.1, 1.0)
	dust.position.y = 0.3
	dust.one_shot = true
	dust.explosiveness = 0.85
	dust.emitting = true
	var life := mount.create_tween()
	life.tween_method(func(_t: float) -> void:
		if u.dead:
			_stone_guard_end(u, mount, rocks)
			return
		# Roulade du Golem : les plaques, fixées au torse, traverseraient le sol ; elles se fondent
		# dans le rocher et reparaissent quand il se relève.
		var player := u.model.player
		var rolling := String(player.current_animation).begins_with("Spell_Roll")
		mount.visible = not (rolling and player.current_animation_position > 0.07 and player.current_animation_position < 0.62), 0.0, 1.0, duration)
	life.tween_callback(func() -> void: _stone_guard_end(u, mount, rocks))


## Fin de stone_guard : les plaques se décrochent, tombent et s'enfoncent dans le sol.
static func _stone_guard_end(u: Unit, mount: Node3D, rocks: Array[MeshInstance3D]) -> void:
	if mount.is_queued_for_deletion():
		return
	if u.body.is_visible_in_tree():
		var n := _holder(Vector3(u.global_position.x, 0.0, u.global_position.z), 2.6)
		for rock in rocks:
			rock.reparent(n)
			var size := rock.scale.y
			var land := rock.position + Vector3(rock.position.x, 0.0, rock.position.z).normalized() * randf_range(0.3, 0.7)
			var fall := 0.18 + 0.12 * maxf(rock.position.y, 0.0)
			var tw := rock.create_tween()
			tw.tween_property(rock, "position", Vector3(land.x, size * 0.4, land.z), fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_interval(randf_range(0.5, 0.9))
			tw.tween_property(rock, "position:y", -size * 1.4, 0.6).set_ease(Tween.EASE_IN)
			tw.tween_callback(rock.queue_free)
	mount.queue_free()


## Tornade de lames autour d'une unité qui tournoie pendant `duration` secondes.
static func whirlwind(u: Unit, color: Color, radius: float, duration: float) -> void:
	NetEvents.fx("sp.whirlwind", [u, color, radius, duration])
	if u.body == null:
		return
	var s := maxf(u.visual_scale, 0.01)
	var spinner := Node3D.new()
	u.body.add_child(spinner)
	var mats: Array[StandardMaterial3D] = []
	for k in 6:
		var level := k / 2
		var r := radius * (0.55 + 0.22 * level) / s
		var m := Effects._glow(color if k % 2 == 0 else TeleportFx.glow_color(color, 0.7), 0.0, 2.0)
		m.vertex_color_use_as_albedo = true
		var blade := _mesh(spinner, Effects._arc_mesh(150.0, r * 0.62, r), m, Vector3(0, (0.5 + 0.75 * level) / s, 0))
		blade.rotation = Vector3(0.12 * (1 if k % 2 == 0 else -1), PI * (k % 2) + level * 1.1, 0)
		mats.append(m)
	spinner.create_tween().tween_property(spinner, "rotation:y", -TAU * duration * 2.6, duration + 0.3)
	for m in mats:
		var fade := spinner.create_tween()
		fade.tween_property(m, "albedo_color:a", 0.9, 0.2)
		fade.tween_interval(maxf(duration - 0.45, 0.05))
		fade.tween_property(m, "albedo_color:a", 0.0, 0.25)
	var end := spinner.create_tween()
	end.tween_interval(duration + 0.1)
	end.tween_callback(spinner.queue_free)
	var dust := _smoke(u.body, radius * 0.6 / s, Color(0.75, 0.68, 0.55, 0.7), 16, 1.0, 1.1, 0.8)
	_pm(dust).orbit_velocity_min = 1.0
	_pm(dust).orbit_velocity_max = 1.6
	dust.position.y = 0.3
	_stop_after(dust, duration)
	dust.emitting = true


## Spirale de lumière qui s'enroule en montant autour d'une unité (cris de guerre, enchantements).
static func spiral(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("sp.spiral", [u, color, duration])
	if u.body == null:
		return
	var s := maxf(u.visual_scale, 0.01)
	var p := _ps("glow", 60, 0.9, 0.3 / s)
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 1.0 / s
	pm.emission_ring_inner_radius = 0.9 / s
	pm.emission_ring_height = 0.1
	pm.direction = Vector3.UP
	pm.spread = 2.0
	pm.initial_velocity_min = 2.6 / s
	pm.initial_velocity_max = 3.0 / s
	pm.orbit_velocity_min = 1.3
	pm.orbit_velocity_max = 1.3
	pm.radial_velocity_min = -0.5 / s
	pm.radial_velocity_max = -0.5 / s
	pm.scale_curve = _curve([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 0.0)])
	var c := TeleportFx.glow_color(color, 0.35)
	pm.color_ramp = _ramp([[0.0, Color(c.r * 2.2, c.g * 2.2, c.b * 2.2, 0.0)], [0.15, Color(c.r * 2.2, c.g * 2.2, c.b * 2.2, 1.0)],
		[1.0, Color(color.r, color.g, color.b, 0.0)]])
	p.position.y = 0.1
	u.body.add_child(p)
	_stop_after(p, duration)
	var top := _stars(u.body, 0.5 / s, color, 8, 0.9, 0.35 / s)
	top.position.y = u.height / s
	_stop_after(top, duration)
	top.emitting = true
	p.emitting = true


## Onde de choc sonore : coquille qui gonfle depuis l'unité (cri de guerre, rugissement).
static func shout(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("sp.shout", [pos, radius, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 1.2)
	for k in 3:
		var m := ShaderMaterial.new()
		m.shader = DOME_SHADER
		m.set_shader_parameter("tint", color)
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.is_hemisphere = true
		sphere.radial_segments = 28
		sphere.rings = 10
		var shell := _mesh(n, sphere, m)
		shell.scale = Vector3.ONE * 0.4
		var tw := shell.create_tween()
		shell.visible = false
		tw.tween_interval(0.09 * k)
		tw.tween_callback(func() -> void: shell.visible = true)
		tw.tween_property(shell, "scale", Vector3(radius, radius * 0.55, radius), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		TeleportFx.tween_param(tw.parallel(), m, "fade", 1.0, 0.0, 0.45)
		tw.tween_callback(shell.queue_free)
	var dust := _smoke(n, 0.6, Color(0.8, 0.72, 0.6, 0.6), 18, 0.6, 1.1, 0.7)
	_pm(dust).direction = Vector3(1, 0.1, 0)
	_pm(dust).flatness = 0.9
	_pm(dust).spread = 180.0
	_pm(dust).initial_velocity_min = radius * 1.2
	_pm(dust).initial_velocity_max = radius * 2.0
	_pm(dust).damping_min = radius * 2.0
	_pm(dust).damping_max = radius * 3.0
	dust.position.y = 0.3
	dust.one_shot = true
	dust.explosiveness = 0.9
	dust.emitting = true


# --- Druide ------------------------------------------------------------------

## Métamorphose : bourrasque de feuilles et de brume verte qui cache le changement de corps.
static func shapeshift(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("sp.shapeshift", [pos, radius, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 2.4)
	var mist := _smoke(n, radius * 0.45, Color(0.55, 0.75, 0.4, 1.0), 22, 2.2, radius * 0.75, 0.8)
	mist.position.y = radius * 0.5
	mist.one_shot = true
	mist.explosiveness = 0.95
	mist.emitting = true
	var p := _ps("smoke", 44, 1.1, 0.3)
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.42, 0.22)
	var lm := StandardMaterial3D.new()
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.vertex_color_use_as_albedo = true
	leaf.material = lm
	p.draw_pass_1 = leaf
	var pm := _pm(p)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * 0.3
	pm.direction = Vector3.UP
	pm.spread = 80.0
	pm.initial_velocity_min = radius * 1.5
	pm.initial_velocity_max = radius * 3.2
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.gravity = Vector3(0, -5.0, 0)
	pm.angle_max = 360.0
	pm.angular_velocity_min = -500.0
	pm.angular_velocity_max = 500.0
	pm.particle_flag_rotate_y = true
	pm.color = Color(0.4, 0.72, 0.22)
	pm.hue_variation_min = -0.08
	pm.hue_variation_max = 0.08
	pm.scale_curve = _curve([Vector2(0, 0.6), Vector2(0.7, 1.0), Vector2(1, 0.0)])
	p.one_shot = true
	p.explosiveness = 0.95
	p.position.y = radius * 0.5
	n.add_child(p)
	p.emitting = true
	TeleportFx.ring(n, color, radius * 0.3, radius * 1.3, 0.45)
	_flash(n, color, radius * 3.0, 3.5, 0.4)


## Coup de griffes : quatre entailles parallèles qui balaient l'éventail devant l'ours.
static func claws(pos: Vector3, dir: Vector3, reach: float, angle_deg: float, color: Color) -> void:
	NetEvents.fx("sp.claws", [pos, dir, reach, angle_deg, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 0.9)
	n.rotation.y = atan2(dir.x, dir.z)
	var half := deg_to_rad(angle_deg) * 0.5
	for k in 4:
		var outer := reach * (1.0 - 0.17 * k)
		var m := Effects._glow(color.lerp(Color.WHITE, 0.25), 0.95, 2.2)
		m.vertex_color_use_as_albedo = true
		var cut := _mesh(n, Effects._arc_mesh(angle_deg, outer - reach * 0.075, outer), m, Vector3(0, 1.1 + 0.12 * k, 0))
		cut.rotation.y = half * 0.8
		cut.scale = Vector3.ONE * 0.8
		var tw := cut.create_tween().set_parallel(true)
		tw.tween_property(cut, "rotation:y", 0.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(cut, "scale", Vector3.ONE, 0.2).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.38).set_ease(Tween.EASE_IN)
	TeleportFx.sparks(n, Vector3(0, 1.0, reach * 0.7), color, 14, 5.0, 0.4)


# --- Ombres ------------------------------------------------------------------

## Déflagration d'ombre : volutes noires qui se referment, mèches violettes qui montent.
static func shadow_burst(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("sp.shadow_burst", [pos, radius, color])
	var n := _holder(Vector3(pos.x, 0.0, pos.z), 2.6)
	var dark := _smoke(n, radius * 0.7, Color(0.06, 0.03, 0.09, 1.0), clampi(int(radius * 9.0), 10, 36), 0.6, 1.0 + radius * 0.3, 1.0)
	_pm(dark).radial_velocity_min = -radius * 1.2
	_pm(dark).radial_velocity_max = -radius * 0.6
	dark.position.y = 0.7
	dark.one_shot = true
	dark.explosiveness = 0.8
	dark.emitting = true
	var wisps := _fire(n, radius * 0.6, color, clampi(int(radius * 14.0), 12, 50), 2.6, 0.55)
	wisps.emitting = true
	_stop_after(wisps, 0.35)
	_flash(n, color, radius * 2.5, 2.5, 0.4)


# --- Éclairs -----------------------------------------------------------------

## Arc électrique en zigzag entre deux points, qui crépite un instant.
static func lightning(from: Vector3, to: Vector3, color: Color) -> void:
	NetEvents.fx("sp.lightning", [from, to, color])
	var n := _holder(Vector3.ZERO, 0.6)
	var m := Effects._glow(color.lerp(Color(1, 1, 1), 0.6), 1.0, 3.0)
	m.vertex_color_use_as_albedo = false
	var span := to - from
	var side := span.cross(Vector3.UP).normalized() if absf(span.normalized().y) < 0.95 else Vector3.RIGHT
	for pass_k in 2:
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var steps := 9
		var w := 0.09 if pass_k == 0 else 0.04
		for k in steps + 1:
			var t := float(k) / steps
			var jitter := 0.0 if k == 0 or k == steps else randf_range(-0.45, 0.45)
			var p := from + span * t + side * jitter + Vector3(0, randf_range(-0.25, 0.25) if jitter != 0.0 else 0.0, 0)
			im.surface_add_vertex(p + Vector3(0, w, 0) + side * w)
			im.surface_add_vertex(p - Vector3(0, w, 0) - side * w)
		im.surface_end()
		var bolt := _mesh(n, im, m)
		var tw := bolt.create_tween()
		tw.tween_interval(0.05 + 0.06 * pass_k)
		tw.tween_property(bolt, "visible", false, 0.0)
		tw.tween_interval(0.04)
		tw.tween_property(bolt, "visible", true, 0.0)
		tw.tween_interval(0.08)
		tw.tween_callback(bolt.queue_free)
	TeleportFx.sparks(n, to, color, 10, 4.0, 0.35)
	var l := TeleportFx.light(color, 5.0, 3.0)
	l.position = to
	n.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, 0.25)


# --- Électro-aimant -----------------------------------------------------------

## Champ magnétique porté par `u` pendant `duration` secondes (Électro-aimant du Clanker, voir MagnetFx).
## `surge_radius` : zone de la surtension finale, annoncée à ses pieds.
static func magnet(u: Unit, radius: float, surge_radius: float, duration: float) -> void:
	NetEvents.fx("sp.magnet", [u, radius, surge_radius, duration])
	MagnetFx.start(u, radius, surge_radius, duration)


## Coupe le champ magnétique de `u`.
static func magnet_stop(u: Unit) -> void:
	NetEvents.fx("sp.magnet_stop", [u])
	MagnetFx.stop(u)


## Surtension : onde électrique, ferraille projetée et vapeur (les éclairs sont lancés par le Clanker).
static func magnet_surge(pos: Vector3, radius: float) -> void:
	NetEvents.fx("sp.magnet_surge", [pos, radius])
	var ground := Vector3(pos.x, 0.0, pos.z)
	var n := _holder(ground, 3.0)
	var color := MagnetFx.FIELD
	TeleportFx.ring(n, TeleportFx.glow_color(color), radius * 0.2, radius, 0.3)
	TeleportFx.ring(n, color, radius * 0.1, radius * 0.85, 0.45)
	_chunks(n, 16, MagnetFx.IRON, radius * 1.1, 0.22)
	TeleportFx.sparks(n, Vector3(0, 1.4, 0), color, 40, 9.0, 0.6)
	var mist := _smoke(n, radius * 0.4, Color(0.85, 0.88, 0.9, 0.8), 16, 2.0, 1.6, 1.0)
	mist.position.y = 0.5
	mist.one_shot = true
	mist.explosiveness = 0.9
	mist.emitting = true
	_flash(n, color, radius * 3.0, 5.0, 0.4)


# --- Laser de visée ----------------------------------------------------------

## Laser de visée tendu du tireur `src` vers `target` pendant `duration` s (Ligne de mire du Sniper).
## `from` : bouche du fusil au départ ; `muzzle` : la même dans le repère du corps du tireur, pour
## suivre sa rotation là où il est vu. Montré aux deux équipes, où qu'elles regardent : le laser
## prévient la cible et trahit le tireur (voir LaserSight).
static func laser_sight(target: Unit, src: Unit, from: Vector3, muzzle: Vector3, color: Color, duration: float) -> void:
	var args := [target, src, from, muzzle, color, duration]
	Sfx.on_fx("sp.laser_sight", args)
	for t in 2:
		NetEvents.fx_team("sp.laser_sight", args, t)
	LaserSight.start(target, src, from, muzzle, color, duration)


## Éteint le laser pointé sur `target` (visée rompue, ou coup parti).
static func laser_stop(target: Unit) -> void:
	for t in 2:
		NetEvents.fx_team("sp.laser_stop", [target], t)
	LaserSight.stop(target)


# --- Flèches -----------------------------------------------------------------

## Flèche qui tombe du ciel en biais et se plante dans le sol, où elle reste un instant.
static func arrow_fall(pos: Vector3, color: Color) -> void:
	NetEvents.fx("sp.arrow_fall", [pos, color])
	var land := Vector3(pos.x, 0.0, pos.z)
	var n := _holder(land, 2.6)
	var arrow := ARROW.instantiate() as Node3D
	n.add_child(arrow)
	var lean := Vector3(randf_range(-0.22, 0.22), 0.0, randf_range(-0.22, 0.22))
	var from := Vector3(-3.5 + lean.x * 8.0, 15.0, 2.0 + lean.z * 8.0)
	var stuck := Vector3(0, 0.55, 0)
	# La pointe du modèle est vers -Y : on l'aligne sur sa chute.
	arrow.basis = Basis(Quaternion(Vector3.DOWN, (stuck - from).normalized())).scaled(Vector3.ONE * 2.6)
	arrow.position = from
	var streak := _ps("glow", 10, 0.2, 0.16)
	streak.local_coords = false
	_pm(streak).color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0, 1.0)
	_pm(streak).color_ramp = _ramp([[0.0, Color(1, 1, 1, 0.9)], [1.0, Color(1, 1, 1, 0.0)]])
	arrow.add_child(streak)
	var tw := arrow.create_tween()
	tw.tween_property(arrow, "position", stuck, 0.22).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		streak.emitting = false
		var puff := _smoke(n, 0.15, Color(0.7, 0.62, 0.5, 0.7), 5, 0.7, 0.55, 0.5)
		puff.one_shot = true
		puff.explosiveness = 0.9
		puff.emitting = true)
	tw.tween_interval(1.4)
	tw.tween_property(arrow, "position:y", -1.2, 0.5).set_ease(Tween.EASE_IN)
	tw.tween_callback(arrow.queue_free)
