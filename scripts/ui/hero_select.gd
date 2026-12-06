class_name HeroSelect
extends CanvasLayer
## Écran de choix du héros, affiché avant la partie, mis en scène comme une salle d'armes :
## fond de cuir sombre à croisillons, bannières des deux camps, un cartouche armorié par héros.
## Émet `chosen(hero_id, enemy_id)`. L'adversaire est tiré au hasard, ou choisi dans la liste.

signal chosen(hero_id: String, enemy_id: String)

var _enemy_pick: OptionButton


func _ready() -> void:
	layer = 10
	HeroPortraits.prepare(self)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	root.theme = UiStyle.theme() # le thème de la fenêtre ne traverse pas un CanvasLayer
	root.draw.connect(_draw_backdrop.bind(root))
	add_child(root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	center.add_child(box)

	var header := Control.new()
	header.custom_minimum_size = Vector2(900, 132)
	header.draw.connect(_draw_header.bind(header))
	box.add_child(header)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	box.add_child(grid)
	for info in Game.HEROES:
		var card := HeroCard.new(info)
		card.pressed.connect(_pick.bind(String(info.id)))
		grid.add_child(card)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var lbl := Label.new()
	lbl.text = "Champion adverse"
	lbl.label_settings = UiStyle.label_settings(20, UiStyle.MUTED, 4, UiStyle.italic())
	row.add_child(lbl)
	_enemy_pick = OptionButton.new()
	_enemy_pick.add_item("Au hasard")
	for info in Game.HEROES:
		_enemy_pick.add_item(info.name)
	_enemy_pick.custom_minimum_size = Vector2(230, 42)
	_enemy_pick.focus_mode = Control.FOCUS_NONE
	row.add_child(_enemy_pick)


func _draw_backdrop(root: Control) -> void:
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
	# bannières des deux camps
	_draw_banner(root, Vector2(maxf(r.size.x * 0.5 - 690.0, 20.0), 0), UiStyle.LAPIS, UiStyle.ROYAL)
	_draw_banner(root, Vector2(minf(r.size.x * 0.5 + 690.0, r.size.x - 20.0) - 110.0, 0), UiStyle.OXBLOOD, UiStyle.CRIMSON)
	# filets haut et bas
	for y in [26.0, r.size.y - 26.0]:
		UiStyle.draw_divider(root, Vector2(r.size.x * 0.5, y), r.size.x * 0.5 - 180.0, Color(UiStyle.GOLD_DARK, 0.9), 5.0)


## Bannière pendante à queue d'aronde, frappée de deux épées croisées.
func _draw_banner(root: Control, p: Vector2, deep: Color, bright: Color) -> void:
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


func _draw_header(header: Control) -> void:
	var cx := header.size.x * 0.5
	UiStyle.draw_text(header, Vector2(0, 30), "TROIS VOIES  ·  UN DONJON À ABATTRE", 14, UiStyle.MUTED, header.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3)
	UiStyle.draw_text(header, Vector2(0, 88), "Choisissez votre héros", 52, UiStyle.GOLD, header.size.x, HORIZONTAL_ALIGNMENT_CENTER, 8, UiStyle.title())
	UiStyle.draw_divider(header, Vector2(cx, 116), 300.0, UiStyle.GOLD, 6.0)


func _pick(hero_id: String) -> void:
	var idx := _enemy_pick.selected
	var enemy_id := Game.random_hero_id() if idx <= 0 else String(Game.HEROES[idx - 1].id)
	chosen.emit(hero_id, enemy_id)
	queue_free()


## Cartouche d'un héros : portrait en niche cintrée, écu de classe en insigne, nom, rôle en rubrique, résumé et sorts.
class HeroCard extends BaseButton:
	var info: Dictionary
	var color := Color.WHITE
	var spells := ""

	func _init(hero_info: Dictionary) -> void:
		info = hero_info
		custom_minimum_size = Vector2(350, 208)
		focus_mode = Control.FOCUS_NONE
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		HeroPortraits.setup_canvas(self)
		# Couleur et sorts lus sur une instance jetable du héros.
		var h := Game.create_hero(String(info.id))
		color = h.color
		var names: Array[String] = []
		for a in h.abilities:
			names.append(String(a.name))
		# deux lignes équilibrées : Q · W puis E · R
		spells = "  ·  ".join(names.slice(0, 2)) + "\n" + "  ·  ".join(names.slice(2))
		h.free()

	func _process(_delta: float) -> void:
		# redessine à l'arrivée du portrait, puis s'arrête
		if not HeroPortraits.pending(String(info.id), Game.BLUE):
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		var mode := get_draw_mode()
		var hover := is_hovered()
		var down := mode == DRAW_PRESSED or mode == DRAW_HOVER_PRESSED
		var r := Rect2(Vector2.ZERO, size)
		if hover:
			UiStyle.fill_chamfer(self, r.grow(4.0), 12.0, Color(UiStyle.GOLD, 0.22), Color(UiStyle.GOLD, 0.22))
		UiStyle.draw_dark_panel(self, r, 15.0, 1.0, 8.0)
		var inner := r.grow(-9.0)
		# voile à la couleur du héros, plus vif au survol
		var tint := Color(color, 0.34 if hover else 0.2)
		var clear := Color(color, 0.0)
		draw_polygon(PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), Vector2(inner.end.x, inner.position.y + 120), Vector2(inner.position.x, inner.position.y + 120)]),
			PackedColorArray([tint, tint, clear, clear]))
		if hover:
			draw_rect(r.grow(-7.5), UiStyle.GOLD_LIGHT, false, 1.0)
		var off := Vector2(0, 1) if down else Vector2.ZERO
		# portrait en niche cintrée, écu de classe en insigne sur le coin du cadre
		var id := String(info.id)
		var rim := UiStyle.GOLD_LIGHT if hover else UiStyle.GOLD
		HeroPortraits.draw_niche(self, id, Game.BLUE, Rect2(Vector2(24, 24) + off, Vector2(98, 122)), color, rim)
		HeroPortraits.draw_badge(self, id, Vector2(116, 132) + off, 30.0, color.darkened(0.3), rim)
		var x := 138.0
		var w := size.x - x - 24.0
		UiStyle.draw_text(self, Vector2(x, 58) + off, String(info.name).to_upper(), 23, UiStyle.GOLD_LIGHT if hover else UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 4)
		UiStyle.draw_text(self, Vector2(x, 80) + off, String(info.role).to_upper(), 12, UiStyle.RED.lightened(0.15), -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
		draw_polygon(PackedVector2Array([Vector2(x, 89), Vector2(x + w, 89.4), Vector2(x + w, 89.6), Vector2(x, 90.6)]),
			PackedColorArray([UiStyle.GOLD_DARK, Color(UiStyle.GOLD_DARK, 0.0), Color(UiStyle.GOLD_DARK, 0.0), UiStyle.GOLD_DARK]))
		draw_multiline_string(UiStyle.body(), Vector2(x, 112) + off, String(info.desc), HORIZONTAL_ALIGNMENT_LEFT, w, 17, 3, UiStyle.CREAM)
		draw_line(Vector2(24, 158), Vector2(size.x - 24, 158), Color(UiStyle.GOLD_DARK, 0.4), 1.0)
		draw_multiline_string(UiStyle.italic(), Vector2(22, 177) + off, spells, HORIZONTAL_ALIGNMENT_CENTER, size.x - 44, 14, 2, UiStyle.GOLD_LIGHT if hover else UiStyle.MUTED)
