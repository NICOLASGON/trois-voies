class_name MenuKit
extends RefCounted
## Petits éléments communs aux écrans hors partie (menu, salon, chargement), dans le style de
## UiStyle : libellés, filets, sélecteur à plaques, sceau à cocher, bandeau d'état.


static func label(text: String, size: int, color := UiStyle.CREAM, f: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = UiStyle.label_settings(size, color, outline, f)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Filet orné centré.
static func divider(width: float, color := UiStyle.GOLD, height := 18.0) -> Control:
	var d := Control.new()
	d.custom_minimum_size = Vector2(width, height)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	d.draw.connect(func() -> void: UiStyle.draw_divider(d, d.size * 0.5, width * 0.5, color, 5.0))
	return d


## Rubrique : petites capitales espacées, filet effilé dessous.
static func rubric(text: String, width: float, color := UiStyle.GOLD) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 30)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		UiStyle.draw_text(c, Vector2(0, 18), text.to_upper(), 14, color, c.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3)
		UiStyle.draw_divider(c, Vector2(c.size.x * 0.5, 26), minf(c.size.x * 0.4, 140.0), Color(UiStyle.GOLD_DARK, 0.9), 3.0))
	return c


static func spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Bouton orné de taille donnée.
static func button(text: String, action: Callable, primary := false, width := 290.0, height := 48.0) -> OrnateButton:
	var b := OrnateButton.new(text, primary)
	b.custom_minimum_size = Vector2(width, height)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(action)
	return b


## Champ de saisie au style du jeu.
static func field(placeholder: String, width := 290.0) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(width, 44)
	e.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.context_menu_enabled = false
	return e


## Une plaque d'un sélecteur (voir Choice).
class ChoicePlate extends BaseButton:
	var text := ""
	var on := false

	func _init(t: String) -> void:
		text = t
		# Plaque élargie pour les libellés longs (« Moyennes », « Illimité »…).
		custom_minimum_size = Vector2(maxf(70.0, UiStyle.text_width(t, 18, UiStyle.numeric()) + 28.0), 44)
		focus_mode = Control.FOCUS_NONE
		pressed.connect(func() -> void: Sfx.ui("switch"))

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var hover := is_hovered()
		var top := Color("8e2a25") if on else (Color("3e3530") if hover else Color("2f2824"))
		var bottom := UiStyle.OXBLOOD.darkened(0.25) if on else UiStyle.IRON_DEEP
		UiStyle.draw_plate(self, r, top, bottom, 6.0, UiStyle.GOLD if on else (UiStyle.GOLD_LIGHT if hover else UiStyle.GOLD_DARK), 2.0, true)
		UiStyle.draw_text(self, Vector2(0, size.y * 0.5 + 6.5), text, 18, UiStyle.GOLD_LIGHT if on else UiStyle.CREAM, size.x,
			HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.numeric())


## Sélecteur à plaques (un seul choix) : format de partie…
class Choice extends HBoxContainer:
	signal selected(index: int)
	var plates: Array[ChoicePlate] = []
	var index := 0

	func _init(options: Array, start := 0) -> void:
		alignment = BoxContainer.ALIGNMENT_CENTER
		add_theme_constant_override("separation", 8)
		for k in options.size():
			var p := ChoicePlate.new(String(options[k]))
			p.pressed.connect(select.bind(k))
			plates.append(p)
			add_child(p)
		select(start, false)

	func select(k: int, emit := true) -> void:
		index = k
		for i in plates.size():
			plates[i].on = i == k
			plates[i].queue_redraw()
		if emit:
			selected.emit(k)


## Case à cocher en sceau de cire, suivie de son libellé.
class Seal extends BaseButton:
	var text := ""

	func _init(t: String, start := true) -> void:
		text = t
		toggle_mode = true
		button_pressed = start
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(UiStyle.text_width(t, 20, UiStyle.body()) + 64, 44)
		toggled.connect(func(_on: bool) -> void:
			queue_redraw()
			Sfx.ui("switch"))

	func _draw() -> void:
		var c := Vector2(20, size.y * 0.5)
		var hover := is_hovered()
		MenuKit.draw_seal(self, c, 15.0, button_pressed, hover)
		UiStyle.draw_text(self, Vector2(46, size.y * 0.5 + 7), text, 20, UiStyle.GOLD_LIGHT if hover else UiStyle.CREAM, -1,
			HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.body())


## Sceau de cire : rouge frappé d'une croix d'or s'il est apposé, alvéole de fer vide sinon.
static func draw_seal(ci: CanvasItem, c: Vector2, r: float, on: bool, hover := false) -> void:
	ci.draw_circle(c + Vector2(0, 2), r + 2.0, Color(0, 0, 0, 0.4), true, -1.0, true)
	if not on:
		ci.draw_circle(c, r, UiStyle.INK, true, -1.0, true)
		ci.draw_circle(c, r - 1.5, UiStyle.GOLD_LIGHT if hover else UiStyle.GOLD_DARK, true, -1.0, true)
		ci.draw_circle(c, r - 3.5, UiStyle.IRON_DEEP, true, -1.0, true)
		return
	# cire écrasée : festons autour du disque
	var pts := PackedVector2Array()
	for k in 18:
		var a := TAU * k / 18.0
		pts.append(c + Vector2.from_angle(a) * (r + (1.8 if k % 2 == 0 else 0.0)))
	ci.draw_colored_polygon(pts, UiStyle.OXBLOOD.darkened(0.2))
	ci.draw_circle(c, r - 2.0, UiStyle.CRIMSON.darkened(0.1), true, -1.0, true)
	ci.draw_circle(c, r - 5.0, UiStyle.OXBLOOD, true, -1.0, true)
	ci.draw_arc(c, r - 3.0, PI * 1.05, PI * 1.6, 10, Color(1, 0.75, 0.6, 0.35), 1.5, true)
	# coche d'or
	var k := r * 0.42
	ci.draw_polyline(PackedVector2Array([c + Vector2(-k, 0), c + Vector2(-k * 0.25, k * 0.7), c + Vector2(k, -k * 0.65)]), UiStyle.INK, 4.5, true)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-k, 0), c + Vector2(-k * 0.25, k * 0.7), c + Vector2(k, -k * 0.65)]), UiStyle.GOLD_LIGHT, 2.5, true)


## Petites barres de réception et ping (ms) ; gris si inconnu.
static func draw_ping(ci: CanvasItem, pos: Vector2, ms: int, size := 13) -> void:
	var col := UiStyle.MUTED
	var bars := 0
	if ms >= 0:
		bars = 3 if ms < 60 else (2 if ms < 150 else 1)
		col = UiStyle.HP.lightened(0.2) if bars == 3 else (UiStyle.GOLD if bars == 2 else UiStyle.RED)
	for k in 3:
		var h := 4.0 + k * 3.5
		var r := Rect2(pos.x + k * 5.0, pos.y - h, 3.5, h)
		ci.draw_rect(r.grow(1.0), UiStyle.INK)
		ci.draw_rect(r, col if k < bars else Color(UiStyle.IRON_LIGHT, 0.8))
	var txt := ("%d ms" % ms) if ms >= 0 else "…"
	UiStyle.draw_text(ci, pos + Vector2(19, 0), txt, size, col.lightened(0.1), -1, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.numeric())


## Bandeau d'état : message sur une plaque (or : information ; sang-de-bœuf : erreur).
class StatusBanner extends Control:
	var text := ""
	var error := false

	func _init(width := 560.0) -> void:
		custom_minimum_size = Vector2(width, 46)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func show_message(t: String, is_error := false) -> void:
		text = t
		error = is_error
		visible = t != ""
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if error:
			UiStyle.draw_plate(self, r, UiStyle.OXBLOOD.lightened(0.05), UiStyle.OXBLOOD.darkened(0.5), 7.0, UiStyle.GOLD_DARK, 2.0)
		else:
			UiStyle.draw_plate(self, r, Color("3a2b20"), UiStyle.LEATHER_DEEP, 7.0, UiStyle.GOLD_DARK, 2.0)
		UiStyle.draw_diamond(self, Vector2(22, size.y * 0.5), 4.0, UiStyle.GOLD)
		UiStyle.draw_diamond(self, Vector2(size.x - 22, size.y * 0.5), 4.0, UiStyle.GOLD)
		UiStyle.draw_text(self, Vector2(34, size.y * 0.5 + 7), text, 19, UiStyle.GOLD_LIGHT if not error else Color("ffd9c8"),
			size.x - 68, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.body_bold())
