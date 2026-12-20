class_name MenuBackdrop
extends Control
## Fond commun des écrans hors partie (salon, chargement, choix du héros) : cuir sombre à
## croisillons dorés, vignettage, bannières des deux camps, filets haut et bas. Le menu principal
## le montre le temps de monter sa scène 3D (MenuScene), ou seul quand il n'y a pas d'affichage.
## S'utilise comme contrôle plein écran (premier enfant d'un écran) ou par `MenuBackdrop.draw`.

var banners := true


func _init(with_banners := true) -> void:
	banners = with_banners
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _draw() -> void:
	MenuBackdrop.draw(self, banners)


static func draw(root: Control, banners := true) -> void:
	var r := Rect2(Vector2.ZERO, root.size)
	root.draw_rect(r, Color("15100c"))
	root.draw_texture_rect_region(UiStyle.grain(), r, r, Color(0.5, 0.36, 0.26, 0.3))
	# croisillons dorés, à peine visibles (fond « diapré » des enluminures)
	var step := 56.0
	var lattice := Color(UiStyle.GOLD, 0.045)
	var n := int((r.size.x + r.size.y) / step) + 2
	for k in n:
		var d := k * step
		root.draw_line(Vector2(d, 0), Vector2(d - r.size.y, r.size.y), lattice, 1.0, true)
		root.draw_line(Vector2(d - r.size.y, 0), Vector2(d, r.size.y), lattice, 1.0, true)
	UiStyle.draw_edge_shade(root, r, minf(r.size.x, r.size.y) * 0.45, Color(0, 0, 0, 0.75))
	if banners:
		# bannières des deux camps
		draw_banner(root, Vector2(maxf(r.size.x * 0.5 - 690.0, 20.0), 0), UiStyle.LAPIS, UiStyle.ROYAL)
		draw_banner(root, Vector2(minf(r.size.x * 0.5 + 690.0, r.size.x - 20.0) - 110.0, 0), UiStyle.OXBLOOD, UiStyle.CRIMSON)
	# filets haut et bas
	for y in [26.0, r.size.y - 26.0]:
		UiStyle.draw_divider(root, Vector2(r.size.x * 0.5, y), r.size.x * 0.5 - 180.0, Color(UiStyle.GOLD_DARK, 0.9), 5.0)


## Bannière pendante à queue d'aronde, frappée de deux épées croisées.
static func draw_banner(root: Control, p: Vector2, deep: Color, bright: Color) -> void:
	var w := 110.0
	var h := minf(root.size.y * 0.62, 560.0)
	var pts := PackedVector2Array([p, p + Vector2(w, 0), p + Vector2(w, h), p + Vector2(w * 0.5, h - 46.0), p + Vector2(0, h)])
	var shadow := PackedVector2Array()
	for q in pts:
		shadow.append(q + Vector2(5, 6))
	root.draw_colored_polygon(shadow, Color(0, 0, 0, 0.4))
	root.draw_polygon(pts, PackedColorArray([deep.darkened(0.35), deep.darkened(0.35), bright.darkened(0.25), bright.darkened(0.1), bright.darkened(0.25)]))
	# plis verticaux
	for k in 4:
		var x := p.x + w * (0.14 + 0.24 * k)
		root.draw_line(Vector2(x, 0), Vector2(x, h - 40.0), Color(0, 0, 0, 0.12), 6.0)
		root.draw_line(Vector2(x + 7, 0), Vector2(x + 7, h - 44.0), Color(1, 1, 1, 0.04), 4.0)
	# galon doré
	var inner := PackedVector2Array([p + Vector2(8, 0), p + Vector2(w - 8, 0), p + Vector2(w - 8, h - 17.0), p + Vector2(w * 0.5, h - 58.0), p + Vector2(8, h - 17.0), p + Vector2(8, 0)])
	root.draw_polyline(inner, Color(UiStyle.GOLD, 0.85), 2.0, true)
	var outer := pts.duplicate()
	outer.append(pts[0])
	root.draw_polyline(outer, UiStyle.INK, 2.0, true)
	var c := p + Vector2(w * 0.5, h * 0.42)
	root.draw_arc(c, 34.0, 0, TAU, 40, Color(UiStyle.GOLD, 0.85), 2.0, true)
	UiStyle.draw_crossed_swords(root, c, 22.0, UiStyle.GOLD_LIGHT)
	for sgn in [-1.0, 1.0]:
		UiStyle.draw_diamond(root, c + Vector2(0, sgn * 62.0), 6.0, UiStyle.GOLD)
