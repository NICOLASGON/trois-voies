class_name TopBanner
extends Control
## Bandeau héraldique du haut de l'écran : chronomètre dans un cartouche central,
## éliminations de chaque équipe sur deux plaques émaillées (lapis et sang-de-bœuf) flanquées d'écus.

const BANNER_SIZE := Vector2(460, 70)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = BANNER_SIZE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cx := size.x * 0.5
	var wing_w := 150.0
	var wing_h := 36.0
	var y := 8.0
	# ailes émaillées
	var left := Rect2(cx - 52.0 - wing_w, y, wing_w, wing_h)
	var right := Rect2(cx + 52.0, y, wing_w, wing_h)
	UiStyle.draw_plate(self, left, UiStyle.LAPIS.lightened(0.08), UiStyle.LAPIS.darkened(0.55), 6.0, UiStyle.GOLD_DARK, 2.0)
	UiStyle.draw_plate(self, right, UiStyle.OXBLOOD.lightened(0.1), UiStyle.OXBLOOD.darkened(0.55), 6.0, UiStyle.GOLD_DARK, 2.0)
	UiStyle.draw_text(self, Vector2(left.position.x + 34, left.end.y - 12), "BLEUE", 13, Color(UiStyle.BLUE.lightened(0.45), 0.95), -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	UiStyle.draw_text(self, Vector2(right.position.x, right.end.y - 12), "ROUGE", 13, Color(UiStyle.RED.lightened(0.45), 0.95), right.size.x - 34, HORIZONTAL_ALIGNMENT_RIGHT, 3)
	UiStyle.draw_text(self, Vector2(left.position.x, left.end.y - 9), str(Game.kills[0]), 22, Color.WHITE, left.size.x - 14, HORIZONTAL_ALIGNMENT_RIGHT, 5, UiStyle.numeric())
	UiStyle.draw_text(self, Vector2(right.position.x + 14, right.end.y - 9), str(Game.kills[1]), 22, Color.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, 5, UiStyle.numeric())
	# écus aux extrémités
	UiStyle.draw_shield(self, Rect2(left.position.x - 12, y - 4, 36, 44), UiStyle.ROYAL.darkened(0.15), UiStyle.GOLD, 2.0)
	UiStyle.draw_shield(self, Rect2(right.end.x - 24, y - 4, 36, 44), UiStyle.CRIMSON.darkened(0.1), UiStyle.GOLD, 2.0)
	UiStyle.draw_crossed_swords(self, Vector2(left.position.x + 6, y + 16), 9.0, UiStyle.GOLD_LIGHT)
	UiStyle.draw_crossed_swords(self, Vector2(right.end.x - 6, y + 16), 9.0, UiStyle.GOLD_LIGHT)
	# cartouche central du chronomètre, en pointe vers le bas
	var cw := 62.0
	var pts := PackedVector2Array([Vector2(cx - cw, 0), Vector2(cx + cw, 0), Vector2(cx + cw, 40), Vector2(cx + cw - 16, 54), Vector2(cx, 62), Vector2(cx - cw + 16, 54), Vector2(cx - cw, 40)])
	_poly(pts, 0.0, Vector2(0, 3), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35))
	_poly(pts, 0.0, Vector2.ZERO, UiStyle.INK, UiStyle.INK)
	_poly(pts, 1.2, Vector2.ZERO, UiStyle.GOLD_LIGHT, UiStyle.GOLD_DARK)
	_poly(pts, 3.4, Vector2.ZERO, UiStyle.INK, UiStyle.INK)
	_poly(pts, 4.6, Vector2.ZERO, Color("3a2b20"), UiStyle.LEATHER_DEEP)
	var t := int(Game.time)
	UiStyle.draw_text(self, Vector2(cx - cw, 34), "%02d:%02d" % [t / 60, t % 60], 24, UiStyle.CREAM, cw * 2.0, HORIZONTAL_ALIGNMENT_CENTER, 4, UiStyle.numeric())
	UiStyle.draw_divider(self, Vector2(cx, 45), 34.0, UiStyle.GOLD, 3.0)


## Polygone rétréci de `inset` vers son centre, en dégradé vertical.
func _poly(pts: PackedVector2Array, inset: float, offset: Vector2, top: Color, bottom: Color) -> void:
	var c := Vector2(size.x * 0.5, 28.0)
	var out := PackedVector2Array()
	var cols := PackedColorArray()
	for p in pts:
		var d := p - c
		var q := c + Vector2(d.x - signf(d.x) * inset, d.y - signf(d.y) * inset * (0.6 if d.y > 20.0 else 1.0)) + offset
		out.append(q)
		cols.append(top.lerp(bottom, clampf(q.y / 62.0, 0.0, 1.0)))
	draw_polygon(out, cols)
