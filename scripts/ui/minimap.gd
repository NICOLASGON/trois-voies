class_name Minimap
extends Control
## Mini-carte : clic gauche pour déplacer la caméra, clic droit pour déplacer le héros,
## Cmd (ou Alt) + clic gauche pour envoyer un signal à l'équipe.
## La jungle (forêt, crêtes, rochers, hautes terres) vient d'une image tirée de JungleLayout.

var _jungle: ImageTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true # le champ de la caméra ne déborde plus du cadre
	_jungle = ImageTexture.create_from_image(JungleLayout.minimap_image())


func _process(_delta: float) -> void:
	queue_redraw()


func to_map(p: Vector3) -> Vector2:
	var h := Game.MAP_HALF
	return Vector2((p.x + h) / (2.0 * h) * size.x, (p.z + h) / (2.0 * h) * size.y)


func to_world(v: Vector2) -> Vector3:
	var h := Game.MAP_HALF
	return Vector3(v.x / size.x * 2.0 * h - h, 0.0, v.y / size.y * 2.0 * h - h)


func _draw() -> void:
	var s := size.x / (2.0 * Game.MAP_HALF)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.27, 0.17, 0.98))
	# Bases
	for team in 2:
		var c: Color = Game.TEAM_COLORS[team]
		var center := MapBuilder.base_center(team)
		draw_rect(Rect2(to_map(center) - Vector2(21, 21) * s, Vector2(42, 42) * s), Color(c.r, c.g, c.b, 0.25))
	# Rivière et voies
	draw_line(to_map(Vector3(-80, 0, -80)), to_map(Vector3(80, 0, 80)), MapBuilder.RIVER, 10.0 * s)
	for lane in Game.LANE_NAMES:
		var pts := PackedVector2Array()
		for p in Game.LANE_PATHS[lane]:
			pts.append(to_map(p))
		draw_polyline(pts, MapBuilder.LANE, 7.0 * s)
	# Jungle : massifs de forêt, crêtes rocheuses et hautes terres
	draw_texture_rect(_jungle, Rect2(Vector2.ZERO, size), false)
	# Murs et bâtiments des bases
	for w in Game.walls:
		draw_rect(Rect2(to_map(Vector3(w.position.x, 0, w.position.y)), w.size * s), Color(0.06, 0.1, 0.06))
	# Bâtiments
	for t in Game.towers:
		var c: Color = Color(0.35, 0.35, 0.35) if t.dead else Game.TEAM_COLORS[t.team]
		var p := to_map(t.global_position)
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color.BLACK)
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), c)
	for n in Game.nexuses:
		var c: Color = Color(0.35, 0.35, 0.35) if n.dead else Game.TEAM_COLORS[n.team]
		var p := to_map(n.global_position)
		draw_circle(p, 7.0, Color.BLACK)
		draw_circle(p, 5.5, c)
	# Brouillard de guerre
	if Game.fog != null:
		draw_texture_rect(Game.fog.texture, Rect2(Vector2.ZERO, size), false, Color(0, 0, 0, 0.6))
	# Unités
	for u in Game.units:
		if u.dead or u.fog_hidden:
			continue
		var p := to_map(u.global_position)
		match u.kind:
			Unit.Kind.MINION:
				draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Game.TEAM_COLORS[u.team])
			Unit.Kind.WARD:
				draw_circle(p, 3.5, UiStyle.INK)
				draw_circle(p, 2.5, Color(0.55, 0.75, 1.0) if (u as Ward).sentry else Color(1.0, 0.85, 0.45))
			Unit.Kind.MONSTER:
				draw_circle(p, 2.5 if u.radius < 1.5 else 5.0, Game.TEAM_COLORS[Game.NEUTRAL])
			Unit.Kind.HERO:
				draw_circle(p, 6.5, UiStyle.CREAM if u == Game.local_hero else UiStyle.INK)
				draw_circle(p, 5.0, Game.TEAM_COLORS[u.team])
	# Champ de la caméra
	var vp := get_viewport_rect().size
	var corners := [Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]
	var poly := PackedVector2Array()
	for c in corners:
		var g = Game.screen_to_ground(c)
		if g == null:
			poly.clear()
			break
		poly.append(to_map(g))
	if poly.size() == 4:
		poly.append(poly[0])
		draw_polyline(poly, Color(UiStyle.CREAM, 0.85), 1.2, true)
	# Signaux de l'équipe : ondes qui s'élargissent autour du point, trois fois de suite.
	var now := Time.get_ticks_msec()
	for p in Effects.pings:
		var age := (now - int(p.at)) / 1000.0
		if age > Effects.PING_TIME:
			continue
		var c: Color = p.color
		# Signal accroché à une unité : il la suit tant qu'on la voit.
		var marked: Variant = p.get("unit")
		if marked != null and is_instance_valid(marked) and not (marked as Unit).dead and not (marked as Unit).fog_hidden:
			p.pos = (marked as Unit).global_position
		var at := to_map(p.pos)
		var phase := fmod(age, 0.75) / 0.75
		draw_arc(at, 3.0 + 13.0 * phase, 0.0, TAU, 24, Color(c.r, c.g, c.b, 1.0 - phase), 2.0, true)
		if bool(p.get("attack", false)):
			draw_line(at + Vector2(-6, -6), at + Vector2(6, 6), c, 2.5, true)
			draw_line(at + Vector2(-6, 6), at + Vector2(6, -6), c, 2.5, true)
		draw_circle(at, 3.2, Color(0, 0, 0, 0.6))
		draw_circle(at, 2.4, c.lerp(Color(1, 1, 1), 0.3))
	# Cadre : bande de fer entre deux filets d'or, cabochons aux coins et au milieu des côtés
	var r := Rect2(Vector2.ZERO, size)
	UiStyle.draw_edge_shade(self, r, 26.0, Color(0, 0, 0, 0.35))
	draw_rect(r.grow(-3.5), UiStyle.IRON, false, 7.0)
	draw_rect(r.grow(-0.5), UiStyle.INK, false, 1.0)
	draw_rect(r.grow(-2.0), UiStyle.GOLD, false, 1.5)
	draw_rect(r.grow(-6.5), UiStyle.GOLD_DARK, false, 1.0)
	draw_rect(r.grow(-7.5), UiStyle.INK, false, 1.0)
	for c in [Vector2(6, 6), Vector2(size.x - 6, 6), size - Vector2(6, 6), Vector2(6, size.y - 6)]:
		UiStyle.draw_diamond(self, c, 5.0, UiStyle.GOLD)
	for c in [Vector2(size.x * 0.5, 4), Vector2(size.x - 4, size.y * 0.5), Vector2(size.x * 0.5, size.y - 4), Vector2(4, size.y * 0.5)]:
		UiStyle.draw_diamond(self, c, 3.0, UiStyle.GOLD_LIGHT)


func _gui_input(event: InputEvent) -> void:
	var rig := Game.camera.get_parent() as CameraRig if Game.camera != null else null
	if event is InputEventMouseButton and event.pressed:
		# Clic reçu hors de la mini-carte (capture de la souris restée sur elle) : on l'ignore
		# plutôt que d'envoyer le héros ou la caméra vers un point extrapolé hors carte.
		if not Rect2(Vector2.ZERO, size).has_point(event.position):
			InputTrace.log("MINI-CARTE : clic %d reçu hors cadre à %s (capture de la souris), ignoré" % [event.button_index, InputTrace.v(event.position)])
			return
		if event.button_index == MOUSE_BUTTON_LEFT and (event.meta_pressed or event.alt_pressed) and Game.local_hero != null:
			Net.send_command(Game.local_hero, HeroCommands.ping(to_world(event.position)))
		elif event.button_index == MOUSE_BUTTON_LEFT and rig != null:
			rig.locked = false
			rig.focus(to_world(event.position))
		elif event.button_index == MOUSE_BUTTON_RIGHT and Game.local_hero != null:
			InputTrace.log("ordre move %s | source mini-carte" % InputTrace.v(to_world(event.position)))
			Net.send_command(Game.local_hero, HeroCommands.move(to_world(event.position)))
		accept_event()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and rig != null:
		rig.focus(to_world(event.position))
		accept_event()
