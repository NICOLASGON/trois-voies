class_name HeroPanel
extends Control
## Panneau du héros en bas de l'écran, façon pupitre de cuir et de bronze : portrait du héros en médaillon
## cerclé de l'expérience, sorts dans des alvéoles dorées, jauges émaillées de vie et de mana,
## statistiques, besace d'objets et bourse (un clic sur la bourse ouvre la boutique).
## Sous chaque sort, les rangs appris (4 pour les sorts de base, 3 pour l'ultime) ; à côté, l'alvéole du
## bonus d'attributs (10 rangs). Quand un point de compétence est disponible, un « + » doré luit sur
## chaque ligne qui peut le recevoir (clic, ou Ctrl + touche du sort, Ctrl + T pour les attributs).

signal shop_requested

const KEYS: Array[Key] = [KEY_Q, KEY_W, KEY_E, KEY_R]
const PANEL_SIZE := Vector2(840, 166)
const BODY_TOP := 36.0                 ## le médaillon dépasse au-dessus du pupitre
const MEDAL_C := Vector2(72, 82)
const MEDAL_R := 52.0
const SPELL_POS := Vector2(240, 46)
const SPELL_SIZE := 60.0
const SPELL_GAP := 12.0
## Alvéole du bonus d'attributs, à droite des sorts (indice Hero.STAT_SLOT).
const ATTR_RECT := Rect2(530, 58, 48, 48)
const PIP_Y := 113.0                   ## rangée des rangs, sous les alvéoles
const PLUS_R := 9.5                    ## rayon du bouton « + » d'apprentissage
const RIGHT_X := 602.0
const ITEM_Y := 97.0
const ITEM_SIZE := 31.0
const GOLD_RECT := Rect2(602, 130, 224, 26)
## Insigne du don inné (Hero.innate), accroché en bas à gauche du médaillon.
const INNATE_C := Vector2(33, 119)
const INNATE_R := 14.0

var _hovered_ability := -1 ## 0 à 3 : sorts, Hero.STAT_SLOT : bonus d'attributs
var _hovered_plus := -1
var _hovered_item := -1
var _hover_gold := false
var _hover_innate := false
var _gold_pulse := 0.0
var _level_flash := 0.0 ## éclat doré des « + » au passage d'un niveau
var _seen_level := -1
var _learn_flash: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0] ## éclat du rang tout juste appris, par ligne
var _seen_ranks: Array[int] = [-1, -1, -1, -1, -1]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	HeroPortraits.setup_canvas(self)


func _process(_delta: float) -> void:
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hovered_ability = -1
		_hovered_plus = -1
		_hovered_item = -1
		_hover_gold = false
		_hover_innate = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hovered_ability = -1
		_hovered_plus = -1
		_hovered_item = -1
		for i in Hero.STAT_SLOT + 1:
			if _ability_rect(i).has_point(event.position):
				_hovered_ability = i
			if _plus_visible(i) and _plus_center(i).distance_to(event.position) <= PLUS_R + 3.0:
				_hovered_plus = i
				_hovered_ability = i
		for k in Hero.MAX_ITEMS:
			if _item_rect(k).has_point(event.position):
				_hovered_item = k
		_hover_gold = GOLD_RECT.has_point(event.position)
		_hover_innate = INNATE_C.distance_to(event.position) <= INNATE_R + 2.0
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in Hero.STAT_SLOT + 1:
			if _plus_visible(i) and _plus_center(i).distance_to(event.position) <= PLUS_R + 3.0:
				Net.send_command(Game.local_hero, HeroCommands.learn(i))
				accept_event()
				return
		if GOLD_RECT.has_point(event.position):
			shop_requested.emit()
			accept_event()


func _ability_rect(i: int) -> Rect2:
	if i == Hero.STAT_SLOT:
		return ATTR_RECT
	return Rect2(SPELL_POS.x + i * (SPELL_SIZE + SPELL_GAP), SPELL_POS.y, SPELL_SIZE, SPELL_SIZE)


## Bouton « + » : médaillon doré accroché au milieu du bord haut de l'alvéole.
func _plus_center(i: int) -> Vector2:
	var r := _ability_rect(i)
	return Vector2(r.get_center().x + 6.0, r.position.y - 2.0)


func _plus_visible(i: int) -> bool:
	return Game.local_hero != null and Game.local_hero.can_learn(i)


func _item_rect(k: int) -> Rect2:
	return Rect2(RIGHT_X + 2.0 + k * (ITEM_SIZE + 7.0), ITEM_Y, ITEM_SIZE, ITEM_SIZE)


static func key_label(physical: Key) -> String:
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physical)
	var s := OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(physical))
	return s if s != "" else OS.get_keycode_string(physical)


## Montre l'infobulle de la ligne `i` (captures de test, voir --open=spell:N ; 5 : don inné).
func show_tip(i: int) -> void:
	_hover_innate = i == Hero.STAT_SLOT + 1
	_hovered_ability = -1 if _hover_innate else i


## Fait « pulser » le compteur d'or (arrivée des pièces d'une élimination).
func pulse_gold() -> void:
	_gold_pulse = 1.0


## Position (locale) du compteur d'or, cible des pièces.
func gold_anchor() -> Vector2:
	return Vector2(GOLD_RECT.position.x + 17.0, GOLD_RECT.get_center().y)


func _draw() -> void:
	var h := Game.local_hero
	if h == null:
		return
	var dt := get_process_delta_time()
	_gold_pulse = maxf(_gold_pulse - dt * 2.5, 0.0)
	_level_flash = maxf(_level_flash - dt * 0.9, 0.0)
	if _seen_level >= 0 and h.level > _seen_level:
		_level_flash = 1.0
	_seen_level = h.level
	for i in Hero.STAT_SLOT + 1:
		_learn_flash[i] = maxf(_learn_flash[i] - dt * 1.6, 0.0)
		var rk := h.rank_of(i)
		if _seen_ranks[i] >= 0 and rk > _seen_ranks[i]:
			_learn_flash[i] = 1.0
		_seen_ranks[i] = rk
	var body := Rect2(0, BODY_TOP, size.x, size.y - BODY_TOP)
	UiStyle.draw_dark_panel(self, body, 13.0)
	var mid_y := body.get_center().y
	UiStyle.draw_vdivider(self, Vector2(228, mid_y), 46.0, Color(UiStyle.GOLD_DARK, 0.95))
	UiStyle.draw_vdivider(self, Vector2(RIGHT_X - 13.0, mid_y), 46.0, Color(UiStyle.GOLD_DARK, 0.95))

	_draw_identity(h)
	if not h.innate.is_empty():
		_draw_innate(h)
	for i in 4:
		_draw_ability(h, i)
	_draw_attr_socket(h)
	for i in Hero.STAT_SLOT + 1:
		_draw_pips(h, i)
	for i in Hero.STAT_SLOT + 1:
		if h.can_learn(i):
			_draw_plus(_plus_center(i), _hovered_plus == i)
	_draw_gauges(h)
	_draw_stats(h)
	_draw_items(h)
	_draw_purse(h)

	if _hover_innate and not h.innate.is_empty():
		_draw_innate_tip(h)
	elif _hovered_ability == Hero.STAT_SLOT:
		_draw_attr_tip(h)
	elif _hovered_ability >= 0:
		_draw_ability_tip(h, _hovered_ability)
	elif _hovered_item >= 0 and _hovered_item < h.items.size():
		_draw_item_tip(h, _hovered_item)


# --- Identité : portrait en médaillon, niveau, bilan ------------------------------------------------

func _draw_identity(h: Hero) -> void:
	var c := MEDAL_C
	var r := MEDAL_R
	draw_circle(c + Vector2(0, 3), r + 3.0, Color(0, 0, 0, 0.4), true, -1.0, true)
	draw_circle(c, r, UiStyle.INK, true, -1.0, true)
	# anneau d'or biseauté
	draw_circle(c, r - 1.5, UiStyle.GOLD_DARK, true, -1.0, true)
	draw_arc(c, r - 3.2, PI * 0.95, PI * 1.8, 32, UiStyle.GOLD_LIGHT, 2.2, true)
	draw_arc(c, r - 3.2, PI * 1.8, PI * 2.2, 16, UiStyle.GOLD, 2.2, true)
	draw_circle(c, r - 5.5, UiStyle.INK, true, -1.0, true)
	# gorge de l'expérience
	draw_circle(c, r - 6.5, Color("0d0a09"), true, -1.0, true)
	var xp_frac := clampf(h.xp / h.xp_to_next(), 0.0, 1.0) if h.level < Hero.MAX_LEVEL else 1.0
	if xp_frac > 0.0:
		draw_arc(c, r - 9.5, -PI * 0.5, -PI * 0.5 + TAU * xp_frac, 64, UiStyle.XP, 4.5, true)
		draw_arc(c, r - 8.2, -PI * 0.5, -PI * 0.5 + TAU * xp_frac, 64, Color(1, 1, 1, 0.3), 1.0, true)
	draw_circle(c, r - 12.5, UiStyle.INK, true, -1.0, true)
	draw_circle(c, r - 13.5, UiStyle.GOLD_DARK, true, -1.0, true)
	# portrait du héros (grisé pendant la réapparition)
	var id := UiIcons.hero_id(h)
	HeroPortraits.draw_round(self, id, h.team, c, r - 14.8, h.color, h.dead)
	draw_arc(c, r - 17.5, PI * 1.05, PI * 1.6, 16, Color(1, 1, 1, 0.12), 2.0, true)
	if h.dead:
		draw_circle(c, r - 14.8, Color(UiStyle.INK, 0.35), true, -1.0, true)
		UiStyle.draw_text(self, Vector2(c.x - 40, c.y + 11), "%d" % ceili(h.respawn_left), 30, UiStyle.CREAM, 80, HORIZONTAL_ALIGNMENT_CENTER, 6, UiStyle.numeric())
	# cabochons sur l'anneau
	for a in [PI, -PI * 0.5, 0.0]:
		UiStyle.draw_diamond(self, c + Vector2.from_angle(a) * (r - 3.0), 3.6, UiStyle.GOLD)
	# écu de classe en insigne sur l'anneau
	HeroPortraits.draw_badge(self, id, c + Vector2(r * 0.74, -r * 0.7), 23.0, h.color.darkened(0.45))
	# cartouche du niveau
	var lr := Rect2(c.x - 15, c.y + r - 13, 30, 24)
	UiStyle.draw_plate(self, lr, UiStyle.IRON, UiStyle.IRON_DEEP, 8.0, UiStyle.GOLD, 1.5, false)
	UiStyle.draw_text(self, Vector2(lr.position.x, lr.end.y - 6.5), str(h.level), 16, UiStyle.CREAM, lr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.numeric())
	if h.skill_points > 0:
		_draw_points_badge(Vector2(lr.end.x + 9.0, lr.position.y + 4.0), h.skill_points)

	var x := 136.0
	var name_len := h.display_name.length()
	var name_size := 17 if name_len <= 7 else (15 if name_len <= 9 else (13 if name_len <= 14 else 11))
	UiStyle.draw_text(self, Vector2(x, 67), h.display_name.to_upper(), name_size, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
	draw_polygon(PackedVector2Array([Vector2(x, 73), Vector2(x + 84, 73.4), Vector2(x + 84, 73.6), Vector2(x, 75)]),
		PackedColorArray([UiStyle.GOLD_DARK, Color(UiStyle.GOLD_DARK, 0.0), Color(UiStyle.GOLD_DARK, 0.0), UiStyle.GOLD_DARK]))
	UiStyle.draw_crossed_swords(self, Vector2(x + 7, 89), 8.0, UiIcons.STEEL)
	UiStyle.draw_text(self, Vector2(x + 20, 95), "%d / %d / %d" % [h.kills, h.deaths, h.assists], 16, UiStyle.CREAM, -1, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.numeric())
	UiStyle.draw_text(self, Vector2(x, 116), "Sbires", 15, UiStyle.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, 2, UiStyle.italic())
	UiStyle.draw_text(self, Vector2(x + 44, 116), str(h.cs), 16, UiStyle.CREAM, -1, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.numeric())
	var xp_text := "Niveau maximal" if h.level >= Hero.MAX_LEVEL else "Exp. %d / %d" % [int(h.xp), int(h.xp_to_next())]
	var xp_col := Color(UiStyle.XP.lightened(0.25), 0.9)
	if h.skill_points > 0:
		xp_text = "%d point%s à dépenser" % [h.skill_points, "s" if h.skill_points > 1 else ""]
		xp_col = UiStyle.GOLD_LIGHT.lerp(UiStyle.GOLD, 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0))
	UiStyle.draw_text(self, Vector2(x, 136), xp_text, 13, xp_col, -1, HORIZONTAL_ALIGNMENT_LEFT, 2, UiStyle.italic())


## Insigne du don inné : petit médaillon de bronze, qui s'allume tant que le don agit.
func _draw_innate(h: Hero) -> void:
	var c := INNATE_C
	var on := h.innate_active() and not h.dead
	draw_circle(c + Vector2(0, 1.5), INNATE_R + 1.5, Color(0, 0, 0, 0.4), true, -1.0, true)
	if on:
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 320.0)
		draw_circle(c, INNATE_R + 3.0, Color(UiStyle.GOLD_LIGHT, 0.16 + 0.14 * pulse), true, -1.0, true)
	draw_circle(c, INNATE_R, UiStyle.INK, true, -1.0, true)
	draw_circle(c, INNATE_R - 1.2, UiStyle.GOLD_LIGHT if (on or _hover_innate) else UiStyle.BRONZE, true, -1.0, true)
	draw_circle(c, INNATE_R - 2.8, h.color.darkened(0.45 if on else 0.75), true, -1.0, true)
	var icon_col := UiStyle.CREAM if on else Color(0.6, 0.57, 0.53)
	draw_set_transform(c, 0.0, Vector2(0.4, 0.4))
	_draw_icon(String(h.innate.get("icon", "")), Rect2(-32, -32, 64, 64), icon_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_innate_tip(h: Hero) -> void:
	var w := 430.0
	var inner_w := w - 36.0
	var f := UiStyle.body()
	var desc := String(h.innate.get("desc", ""))
	var desc_h := f.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, 15).y
	var height := 50.0 + desc_h + 14.0
	var tip := Rect2(8.0, BODY_TOP - height - 28.0, w, height)
	UiStyle.draw_dark_panel(self, tip, 8.0)
	var p := tip.position + Vector2(18, 0)
	UiStyle.draw_text(self, p + Vector2(0, 30), String(h.innate.get("name", "")).to_upper(), 15, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	var state := "Don inné   ·   actif" if h.innate_active() else "Don inné"
	UiStyle.draw_text(self, p + Vector2(0, 30), state, 14, UiStyle.MUTED, inner_w, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.italic())
	draw_line(p + Vector2(0, 38), p + Vector2(inner_w, 38), Color(UiStyle.GOLD_DARK, 0.6), 1.0)
	draw_multiline_string(f, p + Vector2(0, 42 + f.get_ascent(15)), desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, 15, -1, UiStyle.CREAM)


# --- Sorts -----------------------------------------------------------------------------------

func _draw_ability(h: Hero, i: int) -> void:
	var a: Dictionary = h.abilities[i]
	var r := _ability_rect(i)
	var rank := h.rank_of(i)
	var locked := rank == 0 ## pas encore appris : alvéole grisée
	var ready := h.can_cast(i)
	var passive := bool(a.get("passive", false))
	var engaged := not locked and h.ability_engaged(i) ## bascule en cours (position couchée…)
	var cd: float = a.cd
	var hot := _hovered_ability == i
	var top := h.color.darkened(0.5)
	var bottom := h.color.darkened(0.78)
	var rim := UiStyle.GOLD if ready else UiStyle.BRONZE
	if engaged:
		top = h.color.darkened(0.22)
		bottom = h.color.darkened(0.6)
		rim = UiStyle.GOLD_LIGHT
	if locked:
		top = Color("2a2623")
		bottom = Color("171412")
		rim = UiStyle.IRON_LIGHT
	var cooling := cd > 0.0 and not locked ## en recharge : alvéole et icône grisées
	if cooling:
		top = Color("35312e")
		bottom = Color("1c1917")
		rim = UiStyle.IRON_LIGHT
	if hot and not locked:
		rim = UiStyle.GOLD_LIGHT
	if ready:
		# lueur dorée : le sort est prêt
		UiStyle.fill_chamfer(self, r.grow(3.0), 10.0, Color(UiStyle.GOLD, 0.16), Color(UiStyle.GOLD, 0.16))
	UiStyle.draw_plate(self, r, top, bottom, 8.0, rim, 2.0)
	var inner := r.grow(-4.0)
	# ombre intérieure : alvéole creusée
	draw_polygon(PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), Vector2(inner.end.x, inner.position.y + 16), Vector2(inner.position.x, inner.position.y + 16)]),
		PackedColorArray([Color(0, 0, 0, 0.4), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
	var icon_r := Rect2(r.position + Vector2(-2, -2), Vector2(64, 64))
	_draw_icon(String(a.get("icon", "")), Rect2(icon_r.position + Vector2(0, 2), icon_r.size), Color(UiStyle.INK, 0.6))
	var icon_col := UiStyle.CREAM
	if locked:
		icon_col = Color(0.42, 0.39, 0.36)
	elif cooling:
		icon_col = Color(0.55, 0.53, 0.5)
	_draw_icon(String(a.get("icon", "")), icon_r, icon_col)
	if cd > 0.0:
		# voile de recharge : secteur qui se referme dans le sens des aiguilles d'une montre
		var frac := clampf(cd / float(a.cooldown), 0.0, 1.0)
		var a0 := -PI * 0.5 + TAU * (1.0 - frac)
		var a1 := PI * 1.5
		draw_colored_polygon(_sector(inner.get_center(), inner.size.x * 0.5, a0, a1), Color(0.04, 0.03, 0.02, 0.74))
		var c := inner.get_center()
		draw_line(c, _on_square(c, inner.size.x * 0.5, a0), Color(UiStyle.GOLD_LIGHT, 0.85), 1.5, true)
		draw_line(c, _on_square(c, inner.size.x * 0.5, a1), Color(UiStyle.GOLD_LIGHT, 0.3), 1.0, true)
		var txt := "%d" % ceili(cd) if cd >= 1.0 else "%.1f" % cd
		UiStyle.draw_text(self, Vector2(r.position.x, r.position.y + 40), txt, 24, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 6, UiStyle.numeric())
	elif not locked and h.mana < float(a.mana):
		UiStyle.fill_chamfer(self, inner, 5.0, Color(0.1, 0.22, 0.6, 0.55), Color(0.05, 0.1, 0.35, 0.7))
	if locked:
		var need := h.required_level(i, 1)
		if h.level < need:
			draw_rect(Rect2(inner.position.x, inner.end.y - 17, inner.size.x, 17), Color(0, 0, 0, 0.6))
			UiStyle.draw_text(self, Vector2(r.position.x, r.end.y - 8), "NIV. %d" % need, 11, UiStyle.MUTED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 2)
	else:
		if float(a.mana) > 0.0:
			UiStyle.draw_text(self, Vector2(r.end.x - 36, r.end.y - 6), "%d" % int(a.mana), 14, Color(0.62, 0.8, 1.0), 30, HORIZONTAL_ALIGNMENT_RIGHT, 3, UiStyle.numeric())
		# repère propre au sort (chance en cours d'un passif…)
		var badge := h.ability_badge(i)
		if badge != "":
			draw_rect(Rect2(inner.position.x, inner.end.y - 17, inner.size.x, 17), Color(0, 0, 0, 0.55))
			UiStyle.draw_text(self, Vector2(r.position.x, r.end.y - 8), badge, 13, UiStyle.GOLD_LIGHT, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.numeric())
	if passive:
		# sort passif : pas de touche, un simple « P » sur le cartouche
		var pr := Rect2(r.position + Vector2(-6, -8), Vector2(22, 21))
		UiStyle.draw_plate(self, pr, UiStyle.IRON, UiStyle.IRON_DEEP, 5.0, UiStyle.BRONZE, 1.0, false)
		UiStyle.draw_text(self, Vector2(pr.position.x, pr.end.y - 5.5), "P", 13, UiStyle.MUTED, pr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())
		return
	# touche : petit cartouche de parchemin accroché au coin
	var kr := Rect2(r.position + Vector2(-6, -8), Vector2(22, 21))
	UiStyle.draw_plate(self, kr, UiStyle.PARCHMENT, UiStyle.PARCHMENT_DARK, 5.0, UiStyle.GOLD_DARK, 1.0, false)
	UiStyle.draw_text(self, Vector2(kr.position.x, kr.end.y - 5.5), key_label(KEYS[i]), 13, UiStyle.INK_TEXT, kr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())


## Alvéole du bonus d'attributs : trois losanges aux couleurs des attributs et « +2 ».
func _draw_attr_socket(h: Hero) -> void:
	var r := ATTR_RECT
	var learned := h.stat_rank > 0
	var hot := _hovered_ability == Hero.STAT_SLOT
	var rim := UiStyle.GOLD_LIGHT if hot else (UiStyle.BRONZE if learned else UiStyle.IRON_LIGHT)
	var top := Color("3a2d22") if learned else Color("2a2623")
	var bottom := Color("1e1712") if learned else Color("171412")
	UiStyle.draw_plate(self, r, top, bottom, 7.0, rim, 2.0)
	var c := r.get_center() + Vector2(0, -5)
	var attrs := ["str", "agi", "int"]
	for k in 3:
		var col := UiStyle.attr_color(attrs[k])
		if not learned:
			col = col.lerp(Color(0.42, 0.39, 0.36), 0.65)
		UiStyle.draw_diamond(self, c + Vector2((k - 1) * 11.0, 0.0 if k == 1 else 3.0), 4.6, col)
	UiStyle.draw_text(self, Vector2(r.position.x, r.end.y - 8.0), "+2", 14, UiStyle.GOLD_LIGHT if learned else UiStyle.MUTED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.numeric())


## Rangs appris sous l'alvéole : losanges (sorts) ou fines barrettes (attributs, 10 rangs).
func _draw_pips(h: Hero, i: int) -> void:
	var r := _ability_rect(i)
	var n := h.max_rank(i)
	var rk := h.rank_of(i)
	var learnable := h.can_learn(i)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 180.0)
	var flash := _learn_flash[i]
	if i == Hero.STAT_SLOT:
		var bw := 3.0
		var gap := (r.size.x - n * bw) / (n - 1)
		for k in n:
			var br := Rect2(r.position.x + k * (bw + gap), PIP_Y - 4.0, bw, 8.0)
			draw_rect(br.grow(1.0), UiStyle.INK)
			if k < rk:
				var col := UiStyle.GOLD.lerp(Color.WHITE, flash if k == rk - 1 else 0.0)
				draw_rect(br, col)
				draw_rect(Rect2(br.position, Vector2(bw, 3.0)), UiStyle.GOLD_LIGHT)
			else:
				draw_rect(br, UiStyle.IRON_DEEP)
				if k == rk and learnable:
					draw_rect(br.grow(0.5), Color(UiStyle.GOLD, 0.4 + 0.5 * pulse), false, 1.0)
		return
	var step := 11.0
	var x0 := r.get_center().x - (n - 1) * step * 0.5
	for k in n:
		var c := Vector2(x0 + k * step, PIP_Y)
		if k < rk:
			if flash > 0.0 and k == rk - 1:
				draw_circle(c, 4.0 + 6.0 * (1.0 - flash), Color(UiStyle.GOLD_LIGHT, 0.5 * flash), true, -1.0, true)
			UiStyle.draw_diamond(self, c, 3.6, UiStyle.GOLD.lerp(Color.WHITE, flash if k == rk - 1 else 0.0))
		else:
			UiStyle.draw_diamond(self, c, 3.6, UiStyle.IRON_DEEP)
			var edge := UiStyle.BRONZE
			if k == rk and learnable:
				edge = Color(UiStyle.GOLD, 0.45 + 0.55 * pulse)
			draw_polyline(PackedVector2Array([c + Vector2(0, -3.6), c + Vector2(3.6, 0), c + Vector2(0, 3.6), c + Vector2(-3.6, 0), c + Vector2(0, -3.6)]), edge, 1.0, true)


## Médaillon « + » d'apprentissage : bouton d'or bosselé qui luit doucement, et éclate au passage d'un niveau.
func _draw_plus(c: Vector2, hot: bool) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
	var halo := 0.22 + 0.18 * pulse + 0.4 * _level_flash
	draw_circle(c, PLUS_R + 5.0 + 2.0 * pulse, Color(UiStyle.GOLD, halo * 0.35), true, -1.0, true)
	draw_circle(c, PLUS_R + 2.5, Color(UiStyle.GOLD, halo * 0.5), true, -1.0, true)
	if _level_flash > 0.0:
		var k := 1.0 - _level_flash
		draw_arc(c, PLUS_R + 4.0 + 16.0 * k, 0.0, TAU, 32, Color(UiStyle.GOLD_LIGHT, _level_flash), 2.0, true)
	draw_circle(c + Vector2(0, 1.5), PLUS_R + 1.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	draw_circle(c, PLUS_R + 1.0, UiStyle.INK, true, -1.0, true)
	draw_circle(c, PLUS_R, UiStyle.GOLD_DARK, true, -1.0, true)
	draw_circle(c + Vector2(0, -0.8), PLUS_R - 1.2, UiStyle.GOLD_LIGHT if hot else UiStyle.GOLD, true, -1.0, true)
	draw_arc(c, PLUS_R - 2.5, PI * 1.1, PI * 1.75, 12, Color(1, 1, 1, 0.55), 1.4, true)
	var ink := UiStyle.INK
	draw_rect(Rect2(c + Vector2(-5.0, -1.4), Vector2(10.0, 2.8)), ink)
	draw_rect(Rect2(c + Vector2(-1.4, -5.0), Vector2(2.8, 10.0)), ink)


## Pastille des points à dépenser, accrochée au cartouche du niveau.
func _draw_points_badge(c: Vector2, n: int) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
	draw_circle(c, 13.0 + 2.0 * pulse, Color(UiStyle.GOLD, 0.18 + 0.25 * _level_flash), true, -1.0, true)
	draw_circle(c, 10.0, UiStyle.INK, true, -1.0, true)
	draw_circle(c, 9.0, UiStyle.GOLD_DARK, true, -1.0, true)
	draw_circle(c + Vector2(0, -0.6), 7.8, UiStyle.GOLD.lerp(UiStyle.GOLD_LIGHT, pulse * 0.6), true, -1.0, true)
	UiStyle.draw_engraved(self, Vector2(c.x - 10.0, c.y + 5.0), str(n), 14, UiStyle.INK_TEXT, 20.0, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.numeric(), Color(1, 1, 1, 0.3))


## Point du bord d'un carré de demi-côté `half` dans la direction `angle`.
func _on_square(c: Vector2, half: float, angle: float) -> Vector2:
	var d := Vector2.from_angle(angle)
	return c + d * (half / maxf(absf(d.x), absf(d.y)))


## Secteur angulaire découpé dans un carré (voile de recharge).
func _sector(c: Vector2, half: float, a0: float, a1: float) -> PackedVector2Array:
	var pts := PackedVector2Array([c])
	var steps := maxi(int(ceil((a1 - a0) / 0.1)), 2)
	for k in steps + 1:
		pts.append(_on_square(c, half, lerpf(a0, a1, float(k) / steps)))
	return pts


# --- Jauges ----------------------------------------------------------------------------------

func _draw_gauges(h: Hero) -> void:
	var x := SPELL_POS.x + 6.0
	var w := ATTR_RECT.end.x - SPELL_POS.x - 12.0
	var hp_r := Rect2(x, 120, w, 18)
	UiStyle.draw_gauge(self, hp_r, h.hp / h.max_hp, UiStyle.HP)
	if h.shield > 0.0:
		var sw := minf(w - 4.0, (w - 4.0) * h.shield / h.max_hp)
		draw_rect(Rect2(hp_r.end.x - 2.0 - sw, hp_r.position.y + 2.0, sw, 4.0), Color(0.95, 0.95, 1.0, 0.85))
	UiStyle.draw_text(self, Vector2(hp_r.position.x, hp_r.end.y - 4.5), "%d / %d" % [int(h.hp), int(h.max_hp)], 15, Color.WHITE, w, HORIZONTAL_ALIGNMENT_CENTER, 4, UiStyle.numeric())
	var mp_r := Rect2(x, 141, w, 17)
	UiStyle.draw_gauge(self, mp_r, h.mana / h.max_mana if h.max_mana > 0.0 else 0.0, UiStyle.MANA)
	UiStyle.draw_text(self, Vector2(mp_r.position.x, mp_r.end.y - 4.0), "%d / %d" % [int(h.mana), int(h.max_mana)], 15, Color.WHITE, w, HORIZONTAL_ALIGNMENT_CENTER, 4, UiStyle.numeric())


# --- Statistiques, objets, bourse --------------------------------------------------------------

func _draw_stats(h: Hero) -> void:
	# attributs : l'attribut principal est rehaussé d'or
	var values := {"str": h.strength, "agi": h.agility, "int": h.intellect}
	for k in Items.ATTRS.size():
		var attr := Items.ATTRS[k]
		var x := RIGHT_X + 3.0 + k * 74.0
		var main := attr == h.primary
		var col := UiStyle.attr_color(attr)
		if main:
			var pr := Rect2(x - 5.0, 45.5, 71.0, 16.5)
			UiStyle.fill_chamfer(self, pr, 4.0, Color(UiStyle.GOLD, 0.2), Color(UiStyle.GOLD, 0.08))
			draw_polyline(_closed(UiStyle.chamfer_poly(pr, 4.0)), Color(UiStyle.GOLD, 0.8), 1.0, true)
		UiStyle.draw_diamond(self, Vector2(x + 2.0, 53.0), 3.2, col, false)
		UiStyle.draw_text(self, Vector2(x + 9.0, 58.0), String(Items.ATTR_SHORT[attr]), 13, col if main else col.darkened(0.12), -1, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.body_bold())
		UiStyle.draw_text(self, Vector2(x, 58.0), "%d" % int(values[attr]), 15, UiStyle.GOLD_LIGHT if main else UiStyle.CREAM, 61.0, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.numeric())
	var stats := [
		["Dégâts", "%d" % int(h.get_attack_damage())],
		["Armure", "%d" % int(h.armor)],
		["Cadence", "%.2f" % h.get_attack_speed()],
		["Vitesse", "%.1f" % h.get_move_speed()],
	]
	for k in stats.size():
		var x := RIGHT_X + (k / 2) * 118.0
		var y := 75.0 + (k % 2) * 15.0
		var cw := 106.0
		UiStyle.draw_text(self, Vector2(x, y), stats[k][0], 13, UiStyle.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.body())
		UiStyle.draw_text(self, Vector2(x, y), stats[k][1], 14, UiStyle.CREAM, cw, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.numeric())


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var loop := pts.duplicate()
	loop.append(pts[0])
	return loop


func _draw_items(h: Hero) -> void:
	for k in Hero.MAX_ITEMS:
		var r := _item_rect(k)
		var has := k < h.items.size()
		UiIcons.draw_socket(self, r, has, has and _hovered_item == k)
		if not has:
			continue
		var it: Dictionary = h.items[k]
		UiIcons.draw_item(self, String(it.id), r.grow(-4.0))
		if it.has("toggle_attr"):
			# attribut choisi des Bottes de l'errant
			var attr := Items.ATTRS[int(it.mode)]
			draw_circle(Vector2(r.end.x - 6.0, r.end.y - 6.0), 5.5, UiStyle.INK, true, -1.0, true)
			draw_circle(Vector2(r.end.x - 6.0, r.end.y - 6.0), 4.0, UiStyle.attr_color(attr), true, -1.0, true)
		if it.has("charges"):
			# usages restants d'un consommable
			UiStyle.draw_text(self, Vector2(r.position.x, r.end.y - 4.0), "%d" % int(it.charges), 14, Color.WHITE, r.size.x - 4.0, HORIZONTAL_ALIGNMENT_RIGHT, 4, UiStyle.numeric())
		if not it.has("active"):
			continue
		var cd := float(it.cd)
		var inner := r.grow(-3.0)
		var c := inner.get_center()
		if cd > 0.0:
			# voile de recharge, comme pour les sorts
			draw_rect(inner, Color(0.3, 0.29, 0.28, 0.72)) # objet grisé tant qu'il recharge
			var frac := clampf(cd / maxf(float(it.cd_max), 0.01), 0.0, 1.0)
			var a0 := -PI * 0.5 + TAU * (1.0 - frac)
			draw_colored_polygon(_sector(c, inner.size.x * 0.5, a0, PI * 1.5), Color(0.04, 0.03, 0.02, 0.6))
			draw_line(c, _on_square(c, inner.size.x * 0.5, a0), Color(UiStyle.GOLD_LIGHT, 0.85), 1.2, true)
			var txt := "%d" % ceili(cd) if cd >= 1.0 else "%.1f" % cd
			UiStyle.draw_text(self, Vector2(r.position.x, r.position.y + 21.0), txt, 15, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 4, UiStyle.numeric())
		elif not h.can_use_item(k):
			draw_rect(inner, Color(0.05, 0.1, 0.35, 0.5) if h.mana < float(it.active.mana) else Color(0.04, 0.03, 0.02, 0.5))
		else:
			draw_rect(r.grow(1.0), Color(UiStyle.GOLD_LIGHT, 0.55), false, 1.0)
		# touche de l'actif : le chiffre de l'emplacement (rangée des chiffres, sans Maj sur AZERTY)
		var kr := Rect2(r.position + Vector2(-5, -4), Vector2(13, 13))
		UiStyle.draw_plate(self, kr, UiStyle.PARCHMENT, UiStyle.PARCHMENT_DARK, 3.0, UiStyle.GOLD_DARK, 1.0, false)
		UiStyle.draw_text(self, Vector2(kr.position.x, kr.end.y - 3.0), str(k + 1), 11, UiStyle.INK_TEXT, kr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())


func _draw_purse(h: Hero) -> void:
	var r := GOLD_RECT
	UiStyle.draw_plate(self, r, Color("3a2d1f") if _hover_gold else UiStyle.IRON, UiStyle.IRON_DEEP, 5.0, UiStyle.GOLD if _hover_gold else UiStyle.GOLD_DARK, 1.5, false)
	var gc := UiStyle.GOLD.lerp(Color(1, 1, 0.85), _gold_pulse)
	UiStyle.draw_coin(self, gold_anchor(), 7.5 + 2.5 * _gold_pulse)
	UiStyle.draw_text(self, Vector2(r.position.x + 32, r.end.y - 7.0 + 1.5 * _gold_pulse), "%d" % int(h.gold), int(19 + 6 * _gold_pulse), gc, -1, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.numeric())
	var key := key_label(KEY_P)
	var kr := Rect2(r.end.x - 26, r.position.y + 4, 19, 18)
	UiStyle.draw_plate(self, kr, UiStyle.PARCHMENT, UiStyle.PARCHMENT_DARK, 4.0, UiStyle.GOLD_DARK, 1.0, false)
	UiStyle.draw_text(self, Vector2(kr.position.x, kr.end.y - 4.5), key, 12, UiStyle.INK_TEXT, kr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())
	UiStyle.draw_text(self, Vector2(r.position.x, r.end.y - 8.0), "Boutique", 15, UiStyle.CREAM if _hover_gold else UiStyle.MUTED, r.size.x - 32.0, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.italic())


# --- Infobulles ------------------------------------------------------------------------------

func _draw_ability_tip(h: Hero, i: int) -> void:
	var a: Dictionary = h.abilities[i]
	var n := h.max_rank(i)
	var rk := h.rank_of(i)
	var w := 470.0
	var inner_w := w - 36.0
	var f := UiStyle.body()
	var desc := String(a.desc)
	var desc_h := f.get_multiline_string_size(desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, 15).y
	var rows: Array = [] # [libellé, valeurs par rang, format]
	for t in a.get("tip", []):
		rows.append([String(t[0]), _rank_values(h, a, String(t[1]), n), String(t[2])])
	var passive := bool(a.get("passive", false))
	if not passive:
		rows.append(["Mana", _rank_values(h, a, "mana", n), ""])
		rows.append(["Recharge", _rank_values(h, a, "cooldown", n), "s"])
	var height := 50.0 + desc_h + 8.0 + rows.size() * 19.0 + 38.0
	var tip := Rect2(SPELL_POS.x - 12, BODY_TOP - height - 8.0, w, height)
	UiStyle.draw_dark_panel(self, tip, 8.0)
	var p := tip.position + Vector2(18, 0)
	UiStyle.draw_text(self, p + Vector2(0, 30), String(a.name).to_upper(), 15, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	var head := "Rang %d / %d   ·   %s" % [rk, n, "Passif" if passive else "Touche %s" % key_label(KEYS[i])]
	UiStyle.draw_text(self, p + Vector2(0, 30), head, 14, UiStyle.MUTED, inner_w, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.italic())
	draw_line(p + Vector2(0, 38), p + Vector2(inner_w, 38), Color(UiStyle.GOLD_DARK, 0.6), 1.0)
	draw_multiline_string(f, p + Vector2(0, 42 + f.get_ascent(15)), desc, HORIZONTAL_ALIGNMENT_LEFT, inner_w, 15, -1, UiStyle.CREAM)
	var y := 50.0 + desc_h + 8.0
	for row in rows:
		_draw_rank_row(p + Vector2(0, y + 12.0), String(row[0]), row[1], String(row[2]), rk)
		y += 19.0
	draw_line(p + Vector2(0, y + 2), p + Vector2(inner_w, y + 2), Color(UiStyle.GOLD_DARK, 0.35), 1.0)
	_draw_learn_status(h, i, p + Vector2(0, y + 21.0), "Ctrl + %s" % key_label(KEYS[i]))


## Bonus d'attributs : effet par rang, total acquis, état de l'apprentissage.
func _draw_attr_tip(h: Hero) -> void:
	var w := 400.0
	var inner_w := w - 36.0
	var height := 136.0
	var tip := Rect2(ATTR_RECT.position.x - 160.0, BODY_TOP - height - 8.0, w, height)
	UiStyle.draw_dark_panel(self, tip, 8.0)
	var p := tip.position + Vector2(18, 0)
	UiStyle.draw_text(self, p + Vector2(0, 30), "BONUS D'ATTRIBUTS", 15, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	UiStyle.draw_text(self, p + Vector2(0, 30), "Rang %d / %d" % [h.stat_rank, Hero.STAT_MAX_RANK], 14, UiStyle.MUTED, inner_w, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.italic())
	draw_line(p + Vector2(0, 38), p + Vector2(inner_w, 38), Color(UiStyle.GOLD_DARK, 0.6), 1.0)
	var per := int(Hero.STAT_PER_RANK)
	UiStyle.draw_text(self, p + Vector2(0, 58), "Chaque rang : +%d Force, +%d Agilité, +%d Intelligence." % [per, per, per], 15, UiStyle.CREAM, inner_w, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.body())
	var total := int(Hero.STAT_PER_RANK * h.stat_rank)
	var x := 0.0
	UiStyle.draw_text(self, p + Vector2(x, 80), "Acquis :", 14, UiStyle.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.body())
	x += 64.0
	for attr in Items.ATTRS:
		var txt := "+%d %s" % [total, String(Items.ATTR_SHORT[attr])]
		UiStyle.draw_text(self, p + Vector2(x, 80), txt, 14, UiStyle.attr_color(attr), -1, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.body_bold())
		x += UiStyle.text_width(txt, 14, UiStyle.body_bold()) + 16.0
	draw_line(p + Vector2(0, 92), p + Vector2(inner_w, 92), Color(UiStyle.GOLD_DARK, 0.35), 1.0)
	_draw_learn_status(h, Hero.STAT_SLOT, p + Vector2(0, 113), "Ctrl + %s" % key_label(KEY_T))


## Valeurs de `key` à chaque rang (au niveau et avec l'équipement actuels).
func _rank_values(h: Hero, a: Dictionary, key: String, n: int) -> Array[float]:
	var out: Array[float] = []
	for r in range(1, n + 1):
		out.append(h.ability_value(a, key, r))
	return out


## Ligne de l'infobulle : libellé, puis les valeurs de tous les rangs ; le rang actuel en or,
## le rang suivant en clair, les autres en retrait. Valeurs identiques à tous les rangs : une seule.
func _draw_rank_row(pos: Vector2, label: String, values: Array[float], fmt: String, rk: int) -> void:
	var f := UiStyle.body()
	var fb := UiStyle.body_bold()
	UiStyle.draw_text(self, pos, label, 14, UiStyle.MUTED, -1, HORIZONTAL_ALIGNMENT_LEFT, 0, f)
	var x := pos.x + 168.0
	var same := true
	for v in values:
		if not is_equal_approx(v, values[0]):
			same = false
	var shown: Array[float] = values
	if same:
		shown = [values[0]]
	for k in shown.size():
		var current := (same and rk > 0) or k == rk - 1
		var next := not same and k == rk
		var col := UiStyle.GOLD_LIGHT if current else (UiStyle.CREAM if next else Color(UiStyle.MUTED, 0.62))
		var font := fb if current else f
		var txt := _fmt_value(shown[k], fmt)
		if k > 0:
			UiStyle.draw_text(self, Vector2(x, pos.y), "/", 14, Color(UiStyle.MUTED, 0.5), -1, HORIZONTAL_ALIGNMENT_LEFT, 0, f)
			x += 12.0
		UiStyle.draw_text(self, Vector2(x, pos.y), txt, 14, col, -1, HORIZONTAL_ALIGNMENT_LEFT, 0, font)
		if current and not same:
			var tw := UiStyle.text_width(txt, 14, font)
			draw_line(Vector2(x, pos.y + 3.0), Vector2(x + tw, pos.y + 3.0), Color(UiStyle.GOLD, 0.7), 1.0)
		x += UiStyle.text_width(txt, 14, font) + 6.0
	var unit := _fmt_unit(fmt)
	if unit != "":
		UiStyle.draw_text(self, Vector2(x, pos.y), unit, 13, Color(UiStyle.MUTED, 0.8), -1, HORIZONTAL_ALIGNMENT_LEFT, 0, f)


## Dernière ligne d'une infobulle : comment et quand apprendre le rang suivant.
func _draw_learn_status(h: Hero, i: int, pos: Vector2, keys: String) -> void:
	var rk := h.rank_of(i)
	var txt := ""
	var col := UiStyle.MUTED
	if rk >= h.max_rank(i):
		txt = "Rang maximal atteint"
	elif h.level < h.required_level(i, rk + 1):
		txt = "Rang %d au niveau %d" % [rk + 1, h.required_level(i, rk + 1)]
	elif h.skill_points > 0:
		txt = "Apprendre le rang %d : %s, ou clic sur le +" % [rk + 1, keys]
		col = UiStyle.GOLD_LIGHT
	else:
		txt = "Rang %d disponible au prochain point de compétence (%s)" % [rk + 1, keys]
	if rk == 0 and i != Hero.STAT_SLOT:
		txt = "Pas encore appris.   " + txt
	UiStyle.draw_text(self, pos, txt, 13, col, -1, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.italic())


## Nombre selon le format d'une ligne de l'infobulle (voir Hero.abilities, champ "tip").
func _fmt_value(v: float, fmt: String) -> String:
	match fmt:
		"%":
			return "%d" % roundi(v * 100.0)
		"+%":
			return "+%d" % roundi(v * 100.0)
		"x":
			return "+%d" % roundi((v - 1.0) * 100.0)
		"+":
			return "+%d" % roundi(v)
		"s", "m":
			var t := ("%.2f" % v).rstrip("0").rstrip(".")
			return t.replace(".", ",")
	return "%d" % roundi(v)


func _fmt_unit(fmt: String) -> String:
	match fmt:
		"%", "+%", "x":
			return "%"
		"s":
			return "s"
		"m":
			return "m"
	return ""


func _draw_item_tip(h: Hero, slot: int) -> void:
	var it: Dictionary = h.items[slot]
	var w := 400.0
	var inner_w := w - 36.0
	var f := UiStyle.body()
	# hauteur selon le contenu : stats, passif, actif, texte d'ambiance
	var blocks: Array = [] # [texte, couleur, police, taille]
	var stats := String(it.desc)
	if it.has("toggle_attr"):
		stats += "   (%s)" % String(Items.ATTR_NAMES[Items.ATTRS[int(it.mode)]])
	if it.has("charges"):
		stats = "Consommable, %d usage%s" % [int(it.charges), "s" if int(it.charges) > 1 else ""]
	blocks.append([stats, UiStyle.CREAM, UiStyle.body_bold(), 15])
	if it.has("passive"):
		blocks.append(["Passif, %s : %s" % [String(it.passive.name), String(it.passive.text)], Color("f0d9a0"), f, 14])
	if it.has("active"):
		var a: Dictionary = it.active
		var cost := ""
		if float(a.cooldown) > 0.0:
			cost = "  (recharge %d s, %d mana)" % [int(a.cooldown), int(a.mana)]
		blocks.append(["Actif [%s], %s : %s%s" % [str(slot + 1), String(a.name), String(a.text), cost], Color(0.66, 0.84, 1.0), f, 14])
	blocks.append([String(it.get("lore", "")), UiStyle.MUTED, UiStyle.italic(), 14])
	var height := 50.0
	for b in blocks:
		height += (b[2] as Font).get_multiline_string_size(String(b[0]), HORIZONTAL_ALIGNMENT_LEFT, inner_w, int(b[3])).y + 5.0
	var tip := Rect2(size.x - w, BODY_TOP - height - 8.0, w, height)
	UiStyle.draw_dark_panel(self, tip, 8.0)
	var p := tip.position + Vector2(18, 0)
	var attr := Items.attribute_of(it)
	UiStyle.draw_text(self, p + Vector2(0, 30), String(it.name).to_upper(), 15, UiStyle.attr_color(attr) if attr != "" else UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
	UiStyle.draw_text(self, p + Vector2(0, 30), "Revente %d" % Items.sell_price(it), 13, UiStyle.MUTED, inner_w, HORIZONTAL_ALIGNMENT_RIGHT, 0, UiStyle.italic())
	draw_line(p + Vector2(0, 38), p + Vector2(inner_w, 38), Color(UiStyle.GOLD_DARK, 0.6), 1.0)
	var y := 42.0
	for b in blocks:
		var font := b[2] as Font
		var fs := int(b[3])
		draw_multiline_string(font, p + Vector2(0, y + font.get_ascent(fs)), String(b[0]), HORIZONTAL_ALIGNMENT_LEFT, inner_w, fs, -1, b[1])
		y += font.get_multiline_string_size(String(b[0]), HORIZONTAL_ALIGNMENT_LEFT, inner_w, fs).y + 5.0


## Pictogrammes simples dessinés à la main, désignés par le champ "icon" du sort.
func _draw_icon(icon: String, r: Rect2, c: Color) -> void:
	var cx := r.get_center()
	match icon:
		"arrow", "bolt": # flèche / carreau
			var w := 3.0 if icon == "arrow" else 5.0
			draw_line(cx + Vector2(-20, 14), cx + Vector2(18, -16), c, w)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(22, -20), cx + Vector2(9, -16), cx + Vector2(18, -7)]), c)
		"volley":
			for k in 5:
				var ang := -PI / 2.0 + (k - 2) * 0.32
				draw_line(cx + Vector2(0, 16), cx + Vector2(0, 16) + Vector2(cos(ang), sin(ang)) * 30.0, c, 2.0)
		"roll":
			draw_arc(cx, 14.0, PI * 0.2, PI * 1.6, 24, c, 3.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(10, -16), cx + Vector2(18, -4), cx + Vector2(4, -6)]), c)
		"rain":
			for k in 4:
				var x := cx.x - 15 + k * 10
				draw_line(Vector2(x, cx.y - 18 + (k % 2) * 6), Vector2(x, cx.y + 10 + (k % 2) * 6), c, 2.0)
			draw_line(cx + Vector2(-22, 20), cx + Vector2(22, 20), c, 2.0)
		"fireball":
			draw_circle(cx + Vector2(6, -6), 11.0, c)
			for k in 3:
				draw_line(cx + Vector2(-2 - k * 4, 2 + k * 4), cx + Vector2(-20 + k * 2, 18 - k * 2), c, 2.0)
		"frost":
			for k in 3:
				var d := Vector2.from_angle(k * PI / 3.0) * 20.0
				draw_line(cx - d, cx + d, c, 2.5)
		"blink":
			draw_arc(cx + Vector2(-10, 6), 8.0, 0, TAU, 20, c, 2.0)
			draw_circle(cx + Vector2(12, -10), 7.0, c)
			draw_dashed_line(cx + Vector2(-4, 0), cx + Vector2(6, -6), c, 2.0, 3.0)
		"meteor":
			draw_circle(cx + Vector2(8, 8), 12.0, c)
			draw_line(cx + Vector2(0, 0), cx + Vector2(-20, -20), c, 4.0)
		"cleave":
			draw_arc(cx + Vector2(0, 14), 24.0, -PI * 0.85, -PI * 0.15, 20, c, 4.0)
		"shout":
			draw_arc(cx + Vector2(-12, 0), 10.0, -0.7, 0.7, 10, c, 2.0)
			draw_arc(cx + Vector2(-12, 0), 20.0, -0.6, 0.6, 12, c, 2.0)
			draw_arc(cx + Vector2(-12, 0), 30.0, -0.5, 0.5, 14, c, 2.0)
		"leap":
			draw_arc(cx + Vector2(0, 14), 20.0, -PI, 0, 20, c, 3.0)
			draw_circle(cx + Vector2(20, 14), 4.0, c)
		"whirl":
			draw_arc(cx, 18.0, 0, PI * 1.5, 24, c, 3.0)
			draw_arc(cx, 9.0, PI, PI * 2.4, 16, c, 3.0)
		"instinct":
			draw_colored_polygon(PackedVector2Array([cx + Vector2(4, -22), cx + Vector2(-10, 4), cx + Vector2(0, 4), cx + Vector2(-4, 22), cx + Vector2(10, -4), cx + Vector2(0, -4)]), c)
		"net":
			for k in 4:
				draw_line(cx + Vector2(-18 + k * 12, -18), cx + Vector2(-18 + k * 12, 18), c, 1.5)
				draw_line(cx + Vector2(-18, -18 + k * 12), cx + Vector2(18, -18 + k * 12), c, 1.5)
		"snipe":
			draw_arc(cx, 16.0, 0, TAU, 24, c, 2.0)
			draw_line(cx + Vector2(-22, 0), cx + Vector2(22, 0), c, 1.5)
			draw_line(cx + Vector2(0, -22), cx + Vector2(0, 22), c, 1.5)
		"bash":
			draw_arc(cx, 16.0, PI * 0.5, PI * 1.5, 16, c, 5.0)
			draw_line(cx + Vector2(4, 0), cx + Vector2(22, 0), c, 2.0)
			draw_line(cx + Vector2(6, -10), cx + Vector2(20, -16), c, 2.0)
			draw_line(cx + Vector2(6, 10), cx + Vector2(20, 16), c, 2.0)
		"bulwark":
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-16, -18), cx + Vector2(16, -18), cx + Vector2(16, 2), cx + Vector2(0, 20), cx + Vector2(-16, 2)]), c)
		"charge":
			for k in 3:
				draw_line(cx + Vector2(-22, -8 + k * 8), cx + Vector2(-4, -8 + k * 8), c, 2.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -14), cx + Vector2(22, 0), cx + Vector2(0, 14)]), c)
		"banner":
			draw_line(cx + Vector2(-12, -22), cx + Vector2(-12, 22), c, 3.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-10, -20), cx + Vector2(18, -14), cx + Vector2(-10, -4)]), c)
		"turret":
			draw_rect(Rect2(cx + Vector2(-10, -8), Vector2(20, 14)), c)
			draw_line(cx + Vector2(8, -2), cx + Vector2(22, -2), c, 4.0)
			draw_line(cx + Vector2(0, 6), cx + Vector2(-12, 20), c, 2.0)
			draw_line(cx + Vector2(0, 6), cx + Vector2(12, 20), c, 2.0)
		"trap":
			draw_arc(cx + Vector2(0, 6), 18.0, PI, TAU, 16, c, 2.5)
			for k in 5:
				var x := -14.0 + k * 7.0
				draw_line(cx + Vector2(x, 6), cx + Vector2(x + 3, -4), c, 2.0)
			draw_line(cx + Vector2(-20, 6), cx + Vector2(20, 6), c, 2.5)
		"grenade":
			draw_circle(cx + Vector2(0, 4), 13.0, c)
			draw_rect(Rect2(cx + Vector2(-4, -16), Vector2(8, 6)), c)
			draw_arc(cx + Vector2(8, -16), 6.0, PI, TAU * 0.9, 10, c, 2.0)
		"cannon":
			draw_circle(cx + Vector2(-6, 10), 9.0, c)
			draw_line(cx + Vector2(-6, 6), cx + Vector2(20, -16), c, 7.0)
		"bite": # deux crocs
			for sx in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([cx + Vector2(sx * 14 - 7, -14), cx + Vector2(sx * 14 + 7, -14), cx + Vector2(sx * 12, 18)]), c)
			draw_arc(cx + Vector2(0, -30), 26.0, PI * 0.25, PI * 0.75, 16, c, 3.0)
		"bloodlust": # goutte de sang
			var drop := PackedVector2Array([cx + Vector2(0, -22)])
			for k in 13:
				var a := lerpf(-PI * 0.15, PI * 1.15, k / 12.0)
				drop.append(cx + Vector2(cos(a) * 13.0, 6.0 + sin(a) * 13.0))
			draw_colored_polygon(drop, c)
		"bats": # trois chauves-souris
			for k in 3:
				var o := cx + Vector2(-12 + k * 12, 10 - k * 12)
				draw_colored_polygon(PackedVector2Array([o + Vector2(0, -2), o + Vector2(8, -6), o + Vector2(11, 1), o + Vector2(4, 0), o + Vector2(0, 5), o + Vector2(-4, 0), o + Vector2(-11, 1), o + Vector2(-8, -6)]), c)
		"potion": # fiole ronde au long col
			draw_circle(cx + Vector2(0, 8), 13.0, c)
			draw_rect(Rect2(cx + Vector2(-4, -18), Vector2(8, 14)), c)
			draw_rect(Rect2(cx + Vector2(-7, -22), Vector2(14, 5)), c)
		"elixir": # croix de soin entourée de bulles
			draw_rect(Rect2(cx + Vector2(-5, -16), Vector2(10, 32)), c)
			draw_rect(Rect2(cx + Vector2(-16, -5), Vector2(32, 10)), c)
			draw_arc(cx + Vector2(16, -16), 4.0, 0, TAU, 10, c, 1.5)
			draw_arc(cx + Vector2(-17, 15), 3.0, 0, TAU, 10, c, 1.5)
		"broom": # balai en diagonale
			draw_line(cx + Vector2(-20, 20), cx + Vector2(10, -10), c, 3.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(6, -6), cx + Vector2(24, -20), cx + Vector2(22, -6), cx + Vector2(14, 4)]), c)
		"cauldron": # chaudron et vapeurs
			draw_arc(cx + Vector2(0, 2), 16.0, 0, PI, 16, c, 4.0)
			draw_line(cx + Vector2(-20, 2), cx + Vector2(20, 2), c, 3.0)
			draw_circle(cx + Vector2(-6, -8), 4.0, c)
			draw_circle(cx + Vector2(5, -14), 5.0, c)
		"hellslash": # entaille enflammée
			draw_arc(cx + Vector2(-6, 10), 24.0, -PI * 0.6, PI * 0.05, 18, c, 5.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(10, -18), cx + Vector2(16, -6), cx + Vector2(10, -2), cx + Vector2(5, -8)]), c)
		"emberskin": # écu entouré de flammèches
			draw_arc(cx, 16.0, 0, TAU, 28, c, 3.0)
			for k in 6:
				var a := TAU * k / 6.0
				draw_line(cx + Vector2.from_angle(a) * 19.0, cx + Vector2.from_angle(a + 0.25) * 25.0, c, 2.5)
		"ashveil": # silhouette encapuchonnée qui s'efface en volutes
			draw_arc(cx + Vector2(0, -6), 11.0, PI, TAU, 14, c, 3.5)
			draw_line(cx + Vector2(-11, -6), cx + Vector2(-15, 16), c, 3.5)
			draw_line(cx + Vector2(11, -6), cx + Vector2(13, 6), Color(c, 0.6), 3.0)
			for k in 3:
				draw_arc(cx + Vector2(10 + k * 5, 12 - k * 7), 4.0, PI * 0.3, PI * 1.5, 8, Color(c, 0.75 - k * 0.2), 2.0)
			draw_circle(cx + Vector2(-3, -5), 2.0, c)
		"firedash": # ruée et traînée de feu
			draw_colored_polygon(PackedVector2Array([cx + Vector2(4, -12), cx + Vector2(22, 0), cx + Vector2(4, 12)]), c)
			for k in 3:
				draw_line(cx + Vector2(-22, -9 + k * 9), cx + Vector2(-2 - k * 3, -6 + k * 6), c, 2.5)
		"execute": # épée plantée vers le bas
			draw_line(cx + Vector2(0, -22), cx + Vector2(0, 12), c, 5.0)
			draw_line(cx + Vector2(-12, -10), cx + Vector2(12, -10), c, 4.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-5, 12), cx + Vector2(5, 12), cx + Vector2(0, 22)]), c)
		"club": # massue
			draw_line(cx + Vector2(-18, 20), cx + Vector2(4, -2), c, 5.0)
			draw_circle(cx + Vector2(9, -9), 11.0, c)
		"rock": # pierre lancée
			draw_colored_polygon(PackedVector2Array([cx + Vector2(2, -10), cx + Vector2(16, -6), cx + Vector2(20, 8), cx + Vector2(8, 16), cx + Vector2(-4, 8)]), c)
			for k in 3:
				draw_line(cx + Vector2(-22, -6 + k * 7), cx + Vector2(-8, -4 + k * 5), c, 2.0)
		"campfire": # bûches croisées et flamme
			draw_line(cx + Vector2(-18, 18), cx + Vector2(18, 8), c, 4.0)
			draw_line(cx + Vector2(-18, 8), cx + Vector2(18, 18), c, 4.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -22), cx + Vector2(10, -4), cx + Vector2(6, 8), cx + Vector2(-6, 8), cx + Vector2(-10, -4)]), c)
		"quake": # sol fendu
			draw_line(cx + Vector2(-22, 10), cx + Vector2(22, 10), c, 3.0)
			draw_polyline(PackedVector2Array([cx + Vector2(0, 10), cx + Vector2(-5, 0), cx + Vector2(4, -8), cx + Vector2(-2, -20)]), c, 3.0)
			draw_line(cx + Vector2(-16, 4), cx + Vector2(-20, -6), c, 2.0)
			draw_line(cx + Vector2(16, 4), cx + Vector2(20, -6), c, 2.0)
		"spikes": # rangée de pics qui grandit le long d'une ligne de sol
			draw_line(cx + Vector2(-22, 16), cx + Vector2(22, 16), c, 3.0)
			for k in 3:
				var x := -16.0 + k * 15.0
				var h := 14.0 + k * 9.0
				draw_colored_polygon(PackedVector2Array([cx + Vector2(x - 6, 16), cx + Vector2(x + 3, 16 - h), cx + Vector2(x + 8, 16)]), c)
		"granite": # bloc taillé, fendu d'une veine
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-12, -20), cx + Vector2(10, -20), cx + Vector2(20, -6), cx + Vector2(16, 16), cx + Vector2(-8, 20), cx + Vector2(-20, 4)]), c)
			draw_polyline(PackedVector2Array([cx + Vector2(-2, -18), cx + Vector2(4, -6), cx + Vector2(-4, 2), cx + Vector2(2, 16)]), Color(UiStyle.INK, 0.7 * c.a), 2.5)
		"boulder": # rocher qui roule : traits de vitesse et sol
			draw_circle(cx + Vector2(6, -2), 14.0, c)
			draw_arc(cx + Vector2(6, -2), 7.0, PI * 0.9, PI * 1.9, 10, Color(UiStyle.INK, 0.6 * c.a), 2.5)
			for k in 3:
				draw_line(cx + Vector2(-24, -10 + k * 8), cx + Vector2(-13, -10 + k * 8), c, 2.0)
			draw_line(cx + Vector2(-20, 16), cx + Vector2(22, 16), c, 2.0)
		"rockfall": # trois blocs qui tombent
			for p in [Vector2(-12, -12), Vector2(10, -4), Vector2(-4, 10)]:
				var o: Vector2 = cx + p
				draw_colored_polygon(PackedVector2Array([o + Vector2(-7, -5), o + Vector2(3, -8), o + Vector2(9, 0), o + Vector2(4, 8), o + Vector2(-6, 6)]), c)
				draw_line(o + Vector2(0, -12), o + Vector2(0, -20), c, 2.0)
		"ignite": # silhouette prise dans une flamme
			draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -24), cx + Vector2(8, -9), cx + Vector2(16, -13), cx + Vector2(18, 8),
				cx + Vector2(9, 21), cx + Vector2(-9, 21), cx + Vector2(-18, 8), cx + Vector2(-15, -9), cx + Vector2(-8, -5)]), c)
			var char_ink := Color(UiStyle.INK, 0.7 * c.a)
			draw_circle(cx + Vector2(0, 1), 4.5, char_ink)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-5, 8), cx + Vector2(5, 8), cx + Vector2(7, 20), cx + Vector2(-7, 20)]), char_ink)
		"firebreath": # gueule ouverte à gauche, cône de flammes qui s'élargit
			draw_arc(cx + Vector2(-17, 0), 7.0, PI * 0.35, PI * 1.65, 12, c, 3.5)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-12, -3), cx + Vector2(23, -18), cx + Vector2(14, -6), cx + Vector2(25, 0),
				cx + Vector2(14, 6), cx + Vector2(23, 18), cx + Vector2(-12, 3)]), c)
		"ember": # braise au bout d'une suite de rebonds
			for k in 3:
				draw_arc(cx + Vector2(-19 + k * 13, 14), 6.5, PI, TAU, 10, Color(c, 0.45 + 0.2 * k), 2.5)
			draw_circle(cx + Vector2(15, -4), 8.0, c)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(8, -7), cx + Vector2(9, -24), cx + Vector2(16, -15), cx + Vector2(22, -20), cx + Vector2(22, -6)]), c)
		"gust": # trois filets de vent qui s'enroulent
			for k in 3:
				var y := -13.0 + k * 13.0
				var x := 6.0 + (8.0 if k == 1 else 0.0)
				draw_line(cx + Vector2(-23, y), cx + Vector2(x, y), c, 3.0)
				draw_arc(cx + Vector2(x, y - 5), 5.0, -PI, PI * 0.5, 12, c, 3.0)
		"soar": # ailes déployées au-dessus des cimes
			for sgn in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -6), cx + Vector2(sgn * 10, -20), cx + Vector2(sgn * 25, -16),
					cx + Vector2(sgn * 18, -7), cx + Vector2(sgn * 11, -8), cx + Vector2(sgn * 6, 0)]), c)
			draw_circle(cx + Vector2(0, -7), 5.0, c)
			for k in 3:
				var o := cx + Vector2(-15 + k * 15, 22)
				draw_colored_polygon(PackedVector2Array([o + Vector2(-7, 0), o + Vector2(0, -14), o + Vector2(7, 0)]), Color(c, 0.6 * c.a))
		"dragonbreath": # souffle qui tombe du ciel et court sur le sol en flammes
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-25, -22), cx + Vector2(-13, -24), cx + Vector2(12, 8), cx + Vector2(-6, 10)]), c)
			for k in 4:
				var o := cx + Vector2(-18 + k * 12, 21)
				draw_colored_polygon(PackedVector2Array([o + Vector2(-6, 0), o + Vector2(-5, -8), o + Vector2(0, -19 + (k % 2) * 5), o + Vector2(5, -8), o + Vector2(6, 0)]), c)
		"druidthorns": # ronces recourbées qui percent le sol
			draw_line(cx + Vector2(-23, 18), cx + Vector2(23, 18), c, 3.0)
			for k in 3:
				var o := cx + Vector2(-14 + k * 14, 18)
				var lean := (k - 1) * 7.0
				var top := -38.0 if k == 1 else -28.0
				draw_colored_polygon(PackedVector2Array([o + Vector2(-5, 0), o + Vector2(-4 - lean * 0.4, top * 0.55), o + Vector2(lean, top), o + Vector2(4 - lean * 0.2, top * 0.5), o + Vector2(5, 0)]), c)
		"sap": # goutte de sève dans une feuille
			draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -24), cx + Vector2(15, -8), cx + Vector2(16, 8), cx + Vector2(0, 23), cx + Vector2(-16, 8), cx + Vector2(-15, -8)]), c)
			var vein := Color(UiStyle.INK, 0.7 * c.a)
			draw_line(cx + Vector2(-8, 2), cx + Vector2(8, 2), vein, 5.0)
			draw_line(cx + Vector2(0, -6), cx + Vector2(0, 10), vein, 5.0)
		"bark": # écu d'écorce veiné
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-17, -20), cx + Vector2(0, -24), cx + Vector2(17, -20), cx + Vector2(16, 4), cx + Vector2(0, 23), cx + Vector2(-16, 4)]), c)
			for k in 3:
				var x := -8.0 + k * 8.0
				draw_polyline(PackedVector2Array([cx + Vector2(x, -16), cx + Vector2(x + 3, -6), cx + Vector2(x - 2, 2), cx + Vector2(x * 0.6, 11)]), Color(UiStyle.INK, 0.65 * c.a), 2.5)
		"bearform": # patte d'ours
			draw_circle(cx + Vector2(0, 9), 12.0, c)
			for k in 4:
				var a := -PI * 0.5 + (k - 1.5) * 0.52
				var o := cx + Vector2(0, 9) + Vector2.from_angle(a) * 20.0
				draw_circle(o, 5.0, c)
				draw_line(o, o + Vector2.from_angle(a) * 11.0, c, 3.0)
		"bearclaws": # quatre entailles
			for k in 4:
				var o := cx + Vector2(-17 + k * 11, 0)
				draw_colored_polygon(PackedVector2Array([o + Vector2(9, -22), o + Vector2(5, 2), o + Vector2(-8, 22), o + Vector2(-1, -1)]), c)
		"bearroar": # gueule ouverte et ondes
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-23, -14), cx + Vector2(-4, -16), cx + Vector2(3, -5), cx + Vector2(-9, 0), cx + Vector2(1, 8), cx + Vector2(-6, 17), cx + Vector2(-23, 14)]), c)
			for k in 3:
				draw_arc(cx + Vector2(-6, 0), 14.0 + k * 7.5, -0.6, 0.6, 12, Color(c, 1.0 - 0.2 * k), 3.0)
		"bearcharge": # patte lancée, traits de vitesse
			draw_circle(cx + Vector2(9, 0), 10.0, c)
			for k in 3:
				var a := (k - 1) * 0.6
				draw_circle(cx + Vector2(9, 0) + Vector2.from_angle(a) * 14.0, 4.0, c)
				draw_line(cx + Vector2(-24, -10 + k * 10), cx + Vector2(-6, -10 + k * 10), c, 3.0)
		"eruption": # sol fendu d'où jaillit une colonne de lave
			draw_line(cx + Vector2(-23, 18), cx + Vector2(-7, 18), c, 3.0)
			draw_line(cx + Vector2(7, 18), cx + Vector2(23, 18), c, 3.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-7, 18), cx + Vector2(-5, -6), cx + Vector2(-11, -12), cx + Vector2(-3, -14),
				cx + Vector2(0, -24), cx + Vector2(3, -14), cx + Vector2(11, -12), cx + Vector2(5, -6), cx + Vector2(7, 18)]), c)
			for sgn in [-1.0, 1.0]:
				draw_circle(cx + Vector2(sgn * 15, -3), 2.5, c)
				draw_circle(cx + Vector2(sgn * 19, 8), 2.0, c)
		"claymore": # mine cintrée sur ses pattes, éclats vers l'avant
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-18, -2), cx + Vector2(-8, -8), cx + Vector2(8, -8), cx + Vector2(18, -2),
				cx + Vector2(18, 8), cx + Vector2(-18, 8)]), c)
			for sgn in [-1.0, 1.0]:
				draw_line(cx + Vector2(sgn * 10, 8), cx + Vector2(sgn * 16, 20), c, 2.5)
				draw_line(cx + Vector2(sgn * 10, 8), cx + Vector2(sgn * 4, 20), c, 2.5)
			for k in 3:
				var a := -PI * 0.5 + (k - 1) * 0.5
				draw_line(cx + Vector2(0, -6) + Vector2.from_angle(a) * 8.0, cx + Vector2(0, -6) + Vector2.from_angle(a) * 16.0, c, 2.0)
		"prone": # tireur couché derrière son fusil, sur une ligne de sol
			draw_line(cx + Vector2(-24, 14), cx + Vector2(24, 14), c, 2.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-22, 12), cx + Vector2(-20, 4), cx + Vector2(-2, 0), cx + Vector2(4, 12)]), c)
			draw_circle(cx + Vector2(2, -4), 7.0, c)
			draw_line(cx + Vector2(4, 4), cx + Vector2(24, 0), c, 3.0)
			draw_line(cx + Vector2(14, 2), cx + Vector2(16, 12), c, 2.0)
		"crosshair": # réticule de lunette
			draw_arc(cx, 16.0, 0, TAU, 32, c, 2.5)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				draw_line(cx + d * 8.0, cx + d * 23.0, c, 2.5)
			draw_circle(cx, 3.0, c)
		"laser": # rayon tendu vers une cible cerclée
			draw_line(cx + Vector2(-24, 16), cx + Vector2(6, -6), c, 2.0)
			draw_arc(cx + Vector2(10, -9), 11.0, 0, TAU, 24, c, 2.5)
			draw_circle(cx + Vector2(10, -9), 4.0, c)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-24, 20), cx + Vector2(-26, 12), cx + Vector2(-18, 14)]), c)
		"ghillie": # capuche hérissée de feuilles
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-18, 20), cx + Vector2(-20, 0), cx + Vector2(-10, -16), cx + Vector2(8, -18),
				cx + Vector2(20, -2), cx + Vector2(18, 20), cx + Vector2(8, 8), cx + Vector2(-8, 8)]), c)
			for p in [Vector2(-18, -14), Vector2(0, -24), Vector2(18, -14)]:
				var o: Vector2 = cx + p
				var out := (p as Vector2).normalized()
				var side := Vector2(-out.y, out.x)
				draw_colored_polygon(PackedVector2Array([o - out * 6.0, o + side * 5.0, o + out * 8.0, o - side * 5.0]), c)
		"hook": # poing au bout d'une chaîne
			draw_dashed_line(cx + Vector2(-22, 18), cx + Vector2(4, -4), c, 2.0, 4.0)
			draw_rect(Rect2(cx + Vector2(2, -18), Vector2(18, 16)), c)
		"gear": # engrenage
			for k in 8:
				var a := TAU * k / 8.0
				draw_line(cx + Vector2.from_angle(a) * 12.0, cx + Vector2.from_angle(a) * 21.0, c, 6.0)
			draw_arc(cx, 13.0, 0, TAU, 24, c, 5.0)
		"thrust": # réacteur et jets
			draw_rect(Rect2(cx + Vector2(-2, -12), Vector2(20, 24)), c)
			for k in 3:
				draw_line(cx + Vector2(-6, -8 + k * 8), cx + Vector2(-22, -10 + k * 10), c, 3.0)
		"magnet": # aimant en fer à cheval, pôles vers le bas, et traits d'attraction
			draw_arc(cx + Vector2(0, -6), 13.0, PI, TAU, 20, c, 8.0)
			for sgn in [-1.0, 1.0]:
				draw_line(cx + Vector2(sgn * 13, -6), cx + Vector2(sgn * 13, 4), c, 8.0)
				draw_line(cx + Vector2(sgn * 13, 7), cx + Vector2(sgn * 13, 12), c, 8.0)
				draw_line(cx + Vector2(sgn * 13, 16), cx + Vector2(sgn * 13, 22), c, 2.0)
			draw_line(cx + Vector2(0, 8), cx + Vector2(0, 20), c, 2.0)
		"burst": # trois traits de tir
			for k in 3:
				draw_line(cx + Vector2(-20 + k * 4, -10 + k * 10), cx + Vector2(4 + k * 6, -10 + k * 10), c, 3.0)
				draw_circle(cx + Vector2(10 + k * 6, -10 + k * 10), 3.5, c)
		"missiles": # roquettes en pluie
			for k in 3:
				var o := cx + Vector2(-14 + k * 14, -6 + (k % 2) * 8)
				draw_line(o + Vector2(-6, -12), o, c, 3.0)
				draw_circle(o, 4.0, c)
			draw_line(cx + Vector2(-22, 20), cx + Vector2(22, 20), c, 2.0)
		"jets": # silhouette qui s'élève sur deux flammes
			draw_rect(Rect2(cx + Vector2(-8, -18), Vector2(16, 18)), c)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-8, 2), cx + Vector2(-2, 2), cx + Vector2(-5, 20)]), c)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(2, 2), cx + Vector2(8, 2), cx + Vector2(5, 20)]), c)
		"barrage": # éventail de tirs
			for k in 5:
				var a := -PI * 0.5 + (k - 2) * 0.35
				draw_line(cx + Vector2(0, 18), cx + Vector2(0, 18) + Vector2.from_angle(a) * 32.0, c, 2.0)
				draw_circle(cx + Vector2(0, 18) + Vector2.from_angle(a) * 34.0, 2.5, c)
		"hatchet": # hachette
			draw_line(cx + Vector2(-14, 18), cx + Vector2(8, -10), c, 4.0)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(2, -16), cx + Vector2(18, -18), cx + Vector2(20, -2), cx + Vector2(10, -4)]), c)
		"bottle": # gourde
			draw_rect(Rect2(cx + Vector2(-10, -8), Vector2(20, 26)), c)
			draw_rect(Rect2(cx + Vector2(-4, -16), Vector2(8, 8)), c)
			draw_line(cx + Vector2(-10, 4), cx + Vector2(10, 4), Color(UiStyle.INK, 0.7), 2.0)
		"tent": # tente canadienne
			draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -18), cx + Vector2(22, 16), cx + Vector2(-22, 16)]), c)
			draw_colored_polygon(PackedVector2Array([cx + Vector2(0, -2), cx + Vector2(7, 16), cx + Vector2(-7, 16)]), Color(UiStyle.INK, 0.7))
		"hunt": # empreinte de patte
			draw_circle(cx + Vector2(0, 8), 9.0, c)
			for k in 4:
				draw_circle(cx + Vector2(-13 + k * 8.7, -6 - (6.0 if k in [1, 2] else 0.0)), 4.5, c)
		"candycane": # sucre d'orge rayé
			var cane := PackedVector2Array()
			for k in 9:
				var a := PI + PI * k / 8.0
				cane.append(cx + Vector2(4, -8) + Vector2(cos(a), sin(a)) * 10.0)
			cane.append(cx + Vector2(14, 20))
			draw_polyline(cane, c, 6.0)
			for k in 3:
				draw_line(cx + Vector2(10, -2 + k * 8), cx + Vector2(18, -6 + k * 8), Color(UiStyle.INK, 0.7), 2.0)
		"glue": # pot de colle et coulure
			draw_rect(Rect2(cx + Vector2(-12, -6), Vector2(24, 22)), c)
			draw_rect(Rect2(cx + Vector2(-8, -14), Vector2(16, 8)), c)
			draw_circle(cx + Vector2(-14, 20), 4.0, c)
			draw_line(cx + Vector2(-12, 8), cx + Vector2(-14, 18), c, 3.0)
		"elfhop": # arc de saut
			draw_arc(cx + Vector2(0, 14), 18.0, PI, TAU, 16, c, 3.0)
			draw_circle(cx + Vector2(18, 14), 5.0, c)
			draw_line(cx + Vector2(-24, 18), cx + Vector2(-12, 18), c, 3.0)
		"toytrain": # locomotive jouet
			draw_rect(Rect2(cx + Vector2(-20, -4), Vector2(30, 14)), c)
			draw_rect(Rect2(cx + Vector2(2, -16), Vector2(10, 12)), c)
			draw_rect(Rect2(cx + Vector2(-16, -12), Vector2(6, 8)), c)
			for k in 3:
				draw_circle(cx + Vector2(-14 + k * 11, 14), 4.5, c)
		"darkthrust": # lame pointée vers l'avant, sillage d'ombre
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-20, 6), cx + Vector2(14, -2), cx + Vector2(24, 2), cx + Vector2(14, 6)]), c)
			draw_line(cx + Vector2(-20, -2), cx + Vector2(-20, 14), c, 4.0)
			for k in 3:
				draw_line(cx + Vector2(-24 + k * 6, -14 + k * 4), cx + Vector2(-4 + k * 6, -14 + k * 4), c, 1.5)
		"darkward": # écu frappé d'une fente, entouré d'éclats
			draw_colored_polygon(PackedVector2Array([cx + Vector2(-14, -16), cx + Vector2(14, -16), cx + Vector2(14, 2), cx + Vector2(0, 18), cx + Vector2(-14, 2)]), c)
			for k in 6:
				var a := TAU * k / 6.0 + 0.3
				draw_line(cx + Vector2.from_angle(a) * 20.0, cx + Vector2.from_angle(a) * 26.0, c, 2.5)
		"darkcharge": # chevalier lancé : chevron et traits de vitesse
			draw_polyline(PackedVector2Array([cx + Vector2(0, -16), cx + Vector2(18, 0), cx + Vector2(0, 16)]), c, 6.0)
			for k in 3:
				draw_line(cx + Vector2(-24, -8 + k * 8), cx + Vector2(-4, -8 + k * 8), c, 3.0)
		"oath": # épée dressée dans un cercle de serment
			draw_arc(cx, 21.0, 0, TAU, 32, c, 2.0)
			draw_line(cx + Vector2(0, -16), cx + Vector2(0, 14), c, 4.0)
			draw_line(cx + Vector2(-8, 6), cx + Vector2(8, 6), c, 4.0)
		"feast": # goutte entourée d'un cercle de drain
			draw_arc(cx, 21.0, 0, TAU, 32, c, 2.0)
			var core := PackedVector2Array([cx + Vector2(0, -13)])
			for k in 11:
				var a := lerpf(-PI * 0.15, PI * 1.15, k / 10.0)
				core.append(cx + Vector2(cos(a) * 8.0, 4.0 + sin(a) * 8.0))
			draw_colored_polygon(core, c)
		_:
			draw_circle(cx, 10.0, c)
