class_name Effects
extends RefCounted
## Petits effets visuels éphémères (anneaux, éclats, textes flottants…).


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


## Anneau qui s'élargit en s'estompant.
static func ring(pos: Vector3, radius: float, color: Color, duration := 0.4) -> void:
	NetEvents.fx("ring", [pos, radius, color, duration])
	var mi := _spawn(_torus(), color, Vector3(pos.x, 0.2, pos.z))
	mi.scale = Vector3(radius * 0.3, 0.2, radius * 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.2, radius), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, duration)
	tw.chain().tween_callback(mi.queue_free)


## Zone d'impact annoncée au sol pendant `duration` secondes.
static func telegraph(pos: Vector3, radius: float, color: Color, duration: float) -> void:
	NetEvents.fx("telegraph", [pos, radius, color, duration])
	var disc := _spawn(Unit.cyl_mesh(1.0, 1.0, 0.02, 48), Color(color.r, color.g, color.b, 0.18), Vector3(pos.x, 0.12, pos.z))
	disc.scale = Vector3(radius, 1, radius)
	var edge := _spawn(_torus(), Color(color.r, color.g, color.b, 0.8), Vector3(pos.x, 0.14, pos.z))
	edge.scale = Vector3(radius, 0.1, radius)
	var tw := disc.create_tween()
	tw.tween_interval(duration)
	tw.tween_property(disc.material_override, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(disc.queue_free)
	tw.tween_callback(edge.queue_free)


## Éclat sphérique bref.
static func burst(pos: Vector3, color: Color, size := 1.0) -> void:
	NetEvents.fx("burst", [pos, color, size])
	var mi := _spawn(Unit.sphere_mesh(0.5), Color(color.r, color.g, color.b, 0.8), pos)
	mi.scale = Vector3.ONE * size * 0.3
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * size * 1.5, 0.25)
	tw.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(mi.queue_free)


## Repère du clic de déplacement (retour local au joueur : jamais diffusé).
static func click_marker(pos: Vector3, color: Color) -> void:
	var mi := _spawn(_torus(), color, Vector3(pos.x, 0.2, pos.z))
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
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", Vector3(pos.x, 0.5, pos.z), fall_time).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


## Balayage en éventail devant une unité (coup de hache, coup de bouclier).
static func sweep(origin: Vector3, dir: Vector3, reach: float, angle_deg: float, color: Color) -> void:
	NetEvents.fx("sweep", [origin, dir, reach, angle_deg, color])
	var steps := 7
	for k in steps:
		var a := deg_to_rad(-angle_deg / 2.0 + angle_deg * k / (steps - 1))
		var d := dir.rotated(Vector3.UP, a)
		NetEvents.mute()
		burst(origin + d * reach * 0.75 + Vector3(0, 1.0, 0), color, 0.7)
		NetEvents.unmute()


## Projectile lancé en cloche (grenade de l'Ingénieur), visuel seulement.
static func lob(from: Vector3, to: Vector3, duration: float, color := Color(0.25, 0.27, 0.22)) -> void:
	NetEvents.fx("lob", [from, to, duration, color])
	var g := MeshInstance3D.new()
	g.mesh = Unit.sphere_mesh(0.22)
	g.material_override = Unit.make_mat(color)
	g.position = from
	Game.fx_root.add_child(g)
	var tw := g.create_tween()
	tw.tween_method(func(t: float) -> void:
		g.position = from.lerp(to, t) + Vector3(0, sin(t * PI) * 3.0, 0), 0.0, 1.0, duration)
	tw.tween_callback(g.queue_free)


## Saut d'une unité : son corps monte puis redescend (Bond du Barbare), visuel seulement.
static func hop(u: Unit, height: float, duration: float) -> void:
	NetEvents.fx("hop", [u, height, duration])
	if u.body == null:
		return
	var tw := u.body.create_tween()
	tw.tween_property(u.body, "position:y", height, duration * 0.49).set_ease(Tween.EASE_OUT)
	tw.tween_property(u.body, "position:y", 0.0, duration * 0.51).set_ease(Tween.EASE_IN)


## Explosion au sol : éclat + anneau.
static func explosion(pos: Vector3, radius: float, color: Color) -> void:
	NetEvents.fx("explosion", [pos, radius, color])
	NetEvents.mute()
	burst(Vector3(pos.x, 0.8, pos.z), color, radius * 0.8)
	ring(pos, radius, color, 0.45)
	NetEvents.unmute()


## Halo au sol qui suit une unité pendant `duration` secondes (Frénésie du Masque du loup).
static func aura(u: Unit, color: Color, duration: float) -> void:
	NetEvents.fx("aura", [u, color, duration])
	if u.body == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _torus()
	mi.material_override = _mat(Color(color.r, color.g, color.b, 0.85))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 0.1
	mi.scale = Vector3(0.75, 0.25, 0.75)
	u.body.add_child(mi) # dans le corps : caché avec lui par le brouillard
	var pulses := maxi(int(duration / 0.5), 1)
	var tw := mi.create_tween()
	for k in pulses:
		tw.tween_property(mi, "scale", Vector3(0.95, 0.25, 0.95), duration / pulses * 0.5)
		tw.tween_property(mi, "scale", Vector3(0.75, 0.25, 0.75), duration / pulses * 0.5)
	tw.tween_callback(mi.queue_free)
	NetEvents.mute()
	burst(u.global_position + Vector3(0, u.height * 0.5, 0), color, 1.6)
	NetEvents.unmute()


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
