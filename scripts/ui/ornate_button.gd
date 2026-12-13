class_name OrnateButton
extends BaseButton
## Bouton en plaque de fer chanfreinée, liseré d'or, texte en capitales gravées.
## `primary` : plaque émaillée sang-de-bœuf pour l'action principale.

var label := ""
var primary := false
var font_size := 16


func _init(text := "", is_primary := false) -> void:
	label = text
	primary = is_primary
	custom_minimum_size = Vector2(290, 48)
	focus_mode = Control.FOCUS_NONE
	pressed.connect(func() -> void: Sfx.ui("click"))


func _draw() -> void:
	var mode := get_draw_mode()
	var hover := mode == DRAW_HOVER or mode == DRAW_HOVER_PRESSED
	var down := mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
	var r := Rect2(Vector2.ZERO, size)
	var top := Color("8e2a25") if primary else Color("362f2a")
	var bottom := UiStyle.OXBLOOD.darkened(0.25) if primary else UiStyle.IRON_DEEP
	var rim := UiStyle.GOLD if primary else UiStyle.GOLD_DARK
	var text_color := UiStyle.GOLD_LIGHT if primary else UiStyle.CREAM
	if disabled:
		top = Color("26221f")
		bottom = Color("1a1715")
		rim = UiStyle.IRON_LIGHT
		text_color = Color(UiStyle.MUTED, 0.5)
	elif down:
		top = top.darkened(0.3)
		rim = UiStyle.GOLD
		text_color = UiStyle.GOLD
	elif hover:
		top = top.lightened(0.12)
		bottom = bottom.lightened(0.06)
		rim = UiStyle.GOLD_LIGHT
		text_color = Color.WHITE if primary else UiStyle.GOLD_LIGHT
		UiStyle.fill_chamfer(self, r.grow(3.0), 10.0, Color(UiStyle.GOLD, 0.2), Color(UiStyle.GOLD, 0.2))
	UiStyle.draw_plate(self, r, top, bottom, 8.0, rim, 2.0, not down)
	# filet intérieur et losanges de part et d'autre du texte
	var inner := r.grow(-6.5)
	draw_rect(inner, Color(rim, 0.22), false, 1.0)
	var off := Vector2(0, 1) if down else Vector2.ZERO
	var tw := UiStyle.text_width(label.to_upper(), font_size)
	var cy := size.y * 0.5
	if size.x > tw + 56.0 and not disabled:
		for sgn in [-1.0, 1.0]:
			UiStyle.draw_diamond(self, Vector2(size.x * 0.5 + sgn * (tw * 0.5 + 14.0), cy) + off, 3.0, Color(rim, 0.9), false)
	UiStyle.draw_text(self, Vector2(0, cy + font_size * 0.36) + off, label.to_upper(), font_size, text_color, size.x, HORIZONTAL_ALIGNMENT_CENTER, 3)
