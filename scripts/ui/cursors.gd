class_name Cursors
extends RefCounted
## Curseurs de souris dessinés dans le code : une pointe d'ivoire bordée d'or par défaut, une épée
## d'armes effilée au survol d'une cible. La pointe, en haut à gauche, est le point actif.

## Chaque dessin est confié une seule fois au système, sur sa propre forme de curseur ; passer de
## l'un à l'autre ne change ensuite que la forme en cours. Remplacer l'image d'une même forme à
## chaque survol faisait reconstruire le curseur, et relire la texture depuis la carte graphique
## dans un jeu exporté (le rendu attend alors la fin des images en cours : un à-coup).

const SIZE := 40
const HOTSPOT := Vector2(3, 3)
const ATTACK_SHAPE := Input.CURSOR_CROSS ## forme qu'aucun contrôle de l'interface ne demande
## Périphérique des mouvements de souris fictifs que le moteur injecte à chaque changement de forme
## (InputEvent::DEVICE_ID_INTERNAL, non exposé aux scripts).
const ENGINE_DEVICE := -2

static var _registered := false
static var _current := ""


static func apply_default() -> void:
	set_mode("normal")


## "normal" ou "attack". Au-dessus de l'interface, les contrôles gardent leur propre forme.
static func set_mode(mode: String) -> void:
	if mode == _current or DisplayServer.get_name() == "headless":
		return
	_ensure()
	_current = mode
	Input.set_default_cursor_shape(ATTACK_SHAPE if mode == "attack" else Input.CURSOR_ARROW)


## Rend les curseurs du système (à la fermeture).
static func release() -> void:
	if _registered and DisplayServer.get_name() != "headless":
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
		Input.set_custom_mouse_cursor(null, ATTACK_SHAPE)
	_registered = false
	_current = ""


static func _ensure() -> void:
	if _registered:
		return
	_registered = true
	# Palette de l'interface : ivoire et or par défaut, acier et or au survol d'une cible.
	# Des images et non des textures : le système les copie sans passer par la carte graphique.
	Input.set_custom_mouse_cursor(_draw_pointer(), Input.CURSOR_ARROW, HOTSPOT)
	Input.set_custom_mouse_cursor(_draw_sword(Color(0.9, 0.93, 0.97), Color(0.6, 0.66, 0.75)), ATTACK_SHAPE, HOTSPOT)


## Pointeur générique : flèche effilée, ivoire côté lumière et or côté ombre, contour encre et ombre.
static func _draw_pointer() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var light := UiStyle.CREAM
	var dark := UiStyle.GOLD
	var outline := UiStyle.INK
	var poly := PackedVector2Array([
		Vector2(0, 0), Vector2(0, 22), Vector2(5.2, 17.0), Vector2(9.0, 25.5),
		Vector2(12.2, 24.0), Vector2(8.6, 15.6), Vector2(15.5, 15.2)])
	var origin := Vector2(3.2, 3.2)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var d := _poly_sdf(p - origin, poly) - 0.35 # angles à peine adoucis
			var c := Color(0, 0, 0, 0)
			var ds := _poly_sdf(p - origin - Vector2(1.6, 2.0), poly) - 0.35
			if ds < 1.0:
				c = Color(0, 0, 0, 0.3 * clampf(1.0 - ds, 0.0, 1.0))
			if d < 1.0:
				var q := p - origin
				var fill := light if q.x < q.y * 0.42 + 1.5 else dark # face éclairée à gauche
				var body := outline.lerp(fill, clampf(-d - 0.7, 0.0, 1.0))
				body.a = clampf(1.0 - d, 0.0, 1.0)
				c = c.blend(body) if c.a > 0.0 else body
			if c.a > 0.0:
				img.set_pixel(x, y, c)
	return img


## Distance signée à un polygone (négatif à l'intérieur).
static func _poly_sdf(p: Vector2, poly: PackedVector2Array) -> float:
	var d := INF
	var inside := false
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
		if (a.y > p.y) != (b.y > p.y) and p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x:
			inside = not inside
	return -d if inside else d


## Épée d'armes : lame effilée à gouttière, longue garde droite dorée, fusée de cuir, pommeau rond ;
## deux tons par pièce, contour encre et petite ombre portée.
static func _draw_sword(blade_light: Color, blade_dark: Color) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var brass := UiStyle.GOLD
	var brass_dark := UiStyle.GOLD_DARK
	var leather := Color(0.5, 0.3, 0.18)
	var leather_dark := Color(0.34, 0.2, 0.11)
	var outline := UiStyle.INK
	var shadow := Color(0.0, 0.0, 0.0, 0.3)
	var axis := Vector2(1, 1).normalized()
	var perp := Vector2(-1, 1).normalized()
	var tip := Vector2(2.5, 2.5)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var info := _sword_sdf(p - tip, axis, perp)
			var d: float = info[0]
			var c := Color(0, 0, 0, 0)
			# Ombre portée (même forme, décalée vers le bas à droite)
			var ds: float = _sword_sdf(p - tip - Vector2(1.6, 2.0), axis, perp)[0]
			if ds < 1.0:
				c = Color(shadow.r, shadow.g, shadow.b, shadow.a * clampf(1.0 - ds, 0.0, 1.0))
			if d < 1.0:
				var part: int = info[1]
				var v: float = info[2]
				var u: float = info[3]
				var fill: Color
				match part:
					0: # lame : face éclairée, face ombrée, reflet le long de l'arête
						fill = blade_light if v < 0.3 else blade_dark
						if absf(v) < 0.45 and u > 6.0 and u < 22.0:
							fill = fill.lightened(0.45)
					1:
						fill = brass if v < 0.0 else brass_dark
					2:
						fill = leather if int(u * 0.9) % 2 == 0 else leather_dark
					_:
						fill = brass.lightened(0.15) if v < -0.5 and u < 38.0 else brass
				var body := outline.lerp(fill, clampf(-d - 0.5, 0.0, 1.0))
				body.a = clampf(1.0 - d, 0.0, 1.0)
				c = c.blend(body) if c.a > 0.0 else body
			if c.a > 0.0:
				img.set_pixel(x, y, c)
	return img


## Distance signée à l'épée et pièce la plus proche : [distance, pièce, v, u].
## Pièces : 0 lame, 1 garde, 2 poignée, 3 pommeau.
static func _sword_sdf(q: Vector2, axis: Vector2, perp: Vector2) -> Array:
	var u := q.dot(axis)
	var v := q.dot(perp)
	var w := minf(2.7, maxf(u, 0.0) * 0.45)                            # pointe longue
	var d_blade := maxf(maxf(absf(v) - w, -u), u - 26.0) - 0.3
	var d_guard := _box(u - 27.0, v, 0.9, 8.6) - 0.6                   # longue garde droite
	var d_grip := _box(u - 31.8, v, 3.4, 1.3) - 0.4
	var d_pommel := Vector2(u - 37.2, v).length() - 2.6
	var d := d_blade
	var part := 0
	for pair in [[d_guard, 1], [d_grip, 2], [d_pommel, 3]]:
		if pair[0] < d:
			d = pair[0]
			part = pair[1]
	return [d, part, v, u]


static func _box(du: float, dv: float, hu: float, hv: float) -> float:
	var qx := absf(du) - hu
	var qy := absf(dv) - hv
	return Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0)
