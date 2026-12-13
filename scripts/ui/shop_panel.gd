class_name ShopPanel
extends Control
## Boutique, présentée comme le registre d'un marchand : une feuille de parchemin encadrée.
##   - À gauche, les articles rangés par onglets : Composants (par palier de prix), puis les objets
##     assemblés pour les héros de Force, d'Agilité et d'Intelligence, et les Divers.
##   - À droite, la besace du héros (clic droit : revendre) et la notice de l'article choisi : stats,
##     passif ou actif, recette (composants déjà possédés cochés, parchemin de recette), objets
##     que l'article sert à assembler.
## Un clic choisit un article, un double-clic ou un clic droit l'achète. Acheter un objet assemblé
## paie sa recette et les composants qui manquent ; si l'or ne suffit pas, on achète le prochain
## composant abordable. Les achats ne sont possibles qu'à l'église de sa base (ou en étant mort).

signal close_requested

const PANEL_SIZE := Vector2(1080, 690)
const LIST_X := 40.0
const LIST_W := 660.0
const TAB_Y := 96.0
const TAB_H := 34.0
const LIST_Y := 142.0
const SIDE_X := 734.0
const SIDE_W := 306.0
const INV_SLOT := 44.0
const INV_GAP := 8.0
const INV_Y := 76.0
const GREEN_INK := Color("2f5a1f")
const GOLD_INK := Color("7a5510")

var _cards: Array[ShopCard] = []
var _tabs: Array[TabButton] = []
var _slots: Array[InvSlot] = []
var _action: ActionButton
var _tab := ""
var _sel: Dictionary = {}   ## article dont la notice est affichée
var _sel_slot := -1         ## emplacement de la besace choisi (-1 : article du registre)
var _refresh := 0.0
var _status := ""
var _status_until := 0.0
var _can_shop := true
var _links: Array = []      ## zones cliquables de la notice : [Rect2, id d'objet]
var _hover_link := ""


func _ready() -> void:
	Net.command_result.connect(_on_command_result)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	# onglets
	var tab_w := (LIST_W - 4.0 * 5.0) / 5.0
	for k in Items.CATEGORIES.size():
		var tab := TabButton.new()
		tab.cat = Items.CATEGORIES[k]
		tab.position = Vector2(LIST_X + k * (tab_w + 5.0), TAB_Y)
		tab.size = Vector2(tab_w, TAB_H)
		tab.pressed.connect(_set_tab.bind(tab.cat))
		add_child(tab)
		_tabs.append(tab)
	# cartes : toutes créées, seules celles de l'onglet courant sont visibles
	var comp_w := floorf((LIST_W - 2.0 * 8.0) / 3.0)
	for tier in [1, 2, 3]:
		var n := 0
		for it in Items.in_category("comp"):
			if int(it.tier) != tier:
				continue
			var pos := Vector2(LIST_X + (n % 3) * (comp_w + 8.0), _tier_y(tier) + 26.0 + (n / 3) * 68.0)
			_add_card(it, pos, Vector2(comp_w, 62), false)
			n += 1
	for cat in ["str", "agi", "int", "misc"]:
		var n := 0
		# Les consommables tiennent sur une rangée de petites cartes sous les autres, qui se
		# resserrent alors pour laisser la place.
		var small: Array[Dictionary] = Items.in_category(cat).filter(func(it: Dictionary) -> bool: return it.has("charges"))
		var tight := not small.is_empty()
		for it in Items.in_category(cat):
			if it.has("charges"):
				continue
			_add_card(it, Vector2(LIST_X, LIST_Y + 4.0 + n * (82.0 if tight else 97.0)), Vector2(LIST_W, 76 if tight else 88), true)
			n += 1
		for k in small.size():
			_add_card(small[k], Vector2(LIST_X + k * (comp_w + 8.0), LIST_Y + 8.0 + n * 82.0), Vector2(comp_w, 62), false)
	# besace
	for k in Hero.MAX_ITEMS:
		var slot := InvSlot.new()
		slot.index = k
		slot.position = Vector2(SIDE_X + 1.0 + k * (INV_SLOT + INV_GAP), INV_Y)
		slot.size = Vector2(INV_SLOT, INV_SLOT)
		slot.pressed.connect(_select_slot.bind(k))
		slot.sell_requested.connect(_sell)
		add_child(slot)
		_slots.append(slot)
	_action = ActionButton.new()
	_action.position = Vector2(SIDE_X + 23.0, PANEL_SIZE.y - 98.0)
	_action.size = Vector2(SIDE_W - 46.0, 38.0)
	_action.pressed.connect(_on_action)
	add_child(_action)
	var seal := SealButton.new()
	seal.position = Vector2(PANEL_SIZE.x - 62, 14)
	seal.size = Vector2(46, 46)
	seal.tooltip_text = "Fermer le registre"
	seal.pressed.connect(func() -> void: close_requested.emit())
	add_child(seal)
	visibility_changed.connect(func() -> void: _refresh = 0.0)
	_set_tab("comp")


func _tier_y(tier: int) -> float:
	return LIST_Y + (tier - 1) * 164.0


func _add_card(it: Dictionary, pos: Vector2, card_size: Vector2, wide: bool) -> void:
	var card := ShopCard.new()
	card.item = it
	card.wide = wide
	card.position = pos
	card.size = card_size
	card.pressed.connect(_select.bind(it))
	card.buy_requested.connect(_acquire.bind(it))
	add_child(card)
	_cards.append(card)


func _set_tab(cat: String) -> void:
	_tab = cat
	for tab in _tabs:
		tab.active = tab.cat == cat
		tab.queue_redraw()
	for card in _cards:
		card.visible = card.item.cat == cat
	queue_redraw()


## Montre l'onglet `cat` et, s'il est donné, la notice de l'objet `id` (captures de test).
func show_item(cat: String, id := "") -> void:
	if Items.CATEGORIES.has(cat):
		_set_tab(cat)
	var it := Items.get_item(id)
	if id.begins_with("@"):
		_select_slot(id.substr(1).to_int() - 1) # « @2 » : deuxième emplacement de la besace
	elif not it.is_empty():
		_select(it)


func _select(it: Dictionary) -> void:
	_sel = it
	_sel_slot = -1
	if it.cat != _tab:
		_set_tab(it.cat)
	_refresh = 0.0


func _select_slot(k: int) -> void:
	var h := Game.local_hero
	if h == null or k >= h.items.size():
		return
	_sel = Items.get_item(String(h.items[k].id))
	_sel_slot = k
	_refresh = 0.0


func _say(text: String) -> void:
	_status = text
	_status_until = Time.get_ticks_msec() / 1000.0 + 3.5
	_refresh = 0.0


## Achat « au mieux » : l'article entier si l'or suffit, sinon son prochain composant abordable
## (commande « buy », voir HeroCommands ; le message arrive avec le résultat).
func _acquire(it: Dictionary) -> void:
	var h := Game.local_hero
	if h == null:
		return
	_select(it)
	if not h.can_shop():
		return
	Net.send_command(h, HeroCommands.buy(String(it.id)))


func _sell(k: int) -> void:
	var h := Game.local_hero
	if h == null or k >= h.items.size():
		return
	Net.send_command(h, HeroCommands.sell(k))


## Résultat d'un achat ou d'une revente : message de la notice, sélection de la besace recalée.
func _on_command_result(cmd: Dictionary, result: Dictionary) -> void:
	var t := String(cmd.get("t", ""))
	if t != "buy" and t != "sell":
		return
	if String(result.get("msg", "")) != "":
		_say(String(result.msg))
	if t == "sell" and bool(result.get("ok", false)):
		var k := int(cmd.slot)
		if _sel_slot == k:
			_sel_slot = -1
		elif _sel_slot > k:
			_sel_slot -= 1


func _on_action() -> void:
	if _sel.is_empty():
		return
	if _sel_slot >= 0:
		_sell(_sel_slot)
	else:
		_acquire(_sel)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := ""
		for l in _links:
			if (l[0] as Rect2).has_point(event.position):
				over = l[1]
		if over != _hover_link:
			_hover_link = over
			queue_redraw()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if over != "" else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed:
		for l in _links:
			if (l[0] as Rect2).has_point(event.position):
				var it := Items.get_item(String(l[1]))
				if event.button_index == MOUSE_BUTTON_RIGHT or event.double_click:
					_acquire(it)
				elif event.button_index == MOUSE_BUTTON_LEFT:
					_select(it)
				accept_event()
				return


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.15
	var h := Game.local_hero
	if h == null:
		return
	_can_shop = h.can_shop()
	if _sel_slot >= h.items.size():
		_sel_slot = -1
	if _status != "" and Time.get_ticks_msec() / 1000.0 > _status_until:
		_status = ""
	for tab in _tabs:
		if tab.suited != (tab.cat == h.primary):
			tab.suited = tab.cat == h.primary
			tab.queue_redraw()
	var owned_ids := h.owned_ids()
	for card in _cards:
		if not card.visible:
			continue
		var it := card.item
		var plan := Items.purchase_plan(it, owned_ids)
		card.owned = h.count_item(String(it.id))
		card.price = int(plan.price)
		card.have = (plan.use as Array).size()
		card.missing = maxi(int(ceil(plan.price - h.gold)), 0)
		card.full = plan.slots > Hero.MAX_ITEMS
		card.closed = not _can_shop or card.full
		card.buyable = not card.closed and card.missing == 0
		card.suited = Items.attribute_of(it) == h.primary
		card.selected = _sel_slot < 0 and not _sel.is_empty() and _sel.id == it.id
		card.owned_ids = owned_ids
		card.queue_redraw()
	for slot in _slots:
		slot.item = h.items[slot.index] if slot.index < h.items.size() else {}
		slot.selected = slot.index == _sel_slot
		slot.can_sell = _can_shop
		slot.queue_redraw()
	_update_action(h)
	queue_redraw()


## Libellé et état du bouton d'action de la notice.
func _update_action(h: Hero) -> void:
	_action.visible = not _sel.is_empty()
	if _sel.is_empty():
		return
	_action.note = ""
	_action.sell = _sel_slot >= 0
	if _sel_slot >= 0:
		_action.text = "Revendre"
		_action.amount = Items.sell_price(_sel)
		_action.disabled = not _can_shop
		_action.note = "" if _can_shop else "Revente à l'église seulement"
	else:
		var plan := h.purchase_plan(_sel)
		var lack := int(ceil(plan.price - h.gold))
		_action.text = "Acquérir" if Items.is_component(_sel) else "Assembler"
		_action.amount = int(plan.price)
		# Un seul changement d'état par passe : désactiver puis réactiver le bouton à chaque
		# rafraîchissement annulait le clic en cours (il fallait cliquer entre deux passes).
		var locked := true
		if not _can_shop:
			_action.note = "En vente à l'église de votre base"
		elif plan.slots > Hero.MAX_ITEMS:
			_action.note = "Besace pleine : revendez un objet"
		elif lack <= 0:
			locked = false
			if not Items.is_component(_sel) and not (plan.missing as Array).is_empty():
				_action.note = "Recette et %d composant(s) manquant(s)" % (plan.missing as Array).size()
		else:
			var piece := h.next_piece(_sel)
			if not piece.is_empty():
				_action.text = "Acheter : %s" % piece.name
				_action.amount = int(piece.cost)
				locked = false
				_action.note = "Il manque %d pièces pour tout assembler" % lack
			elif h.items.size() >= Hero.MAX_ITEMS and not Items.is_component(_sel):
				_action.note = "Besace pleine, il manque %d pièces" % lack
			else:
				_action.note = "Il vous manque %d pièces d'or" % lack
		_action.disabled = locked
	_action.queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	UiStyle.draw_parchment_panel(self, r, 26.0)
	var h := Game.local_hero
	_links.clear()
	# --- En-tête : lettrine rouge, titre à l'encre, filet
	var f := UiStyle.title()
	var title := "Registre du Marchand"
	var tw := UiStyle.text_width(title, 30, f)
	var tx := LIST_X + LIST_W * 0.5 - tw * 0.5
	draw_string(f, Vector2(tx, 62), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UiStyle.INK_TEXT)
	draw_string(f, Vector2(tx, 62), "R", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UiStyle.CRIMSON)
	UiStyle.draw_divider(self, Vector2(tx + tw * 0.5, 80), 250.0, UiStyle.SEPIA, 4.0)
	# ligne de base des onglets
	draw_line(Vector2(LIST_X, TAB_Y + TAB_H), Vector2(LIST_X + LIST_W, TAB_Y + TAB_H), Color(UiStyle.SEPIA, 0.8), 1.5)

	# --- Onglet des composants : intertitres des paliers
	if _tab == "comp":
		for tier in [1, 2, 3]:
			var y := _tier_y(tier) + 16.0
			var label := "%s" % String(Items.TIER_NAMES[tier]).to_upper()
			UiStyle.draw_engraved(self, Vector2(LIST_X + 2.0, y), label, 13, UiStyle.CRIMSON)
			var lw := UiStyle.text_width(label, 13, UiStyle.display())
			draw_line(Vector2(LIST_X + lw + 14.0, y - 5.0), Vector2(LIST_X + LIST_W, y - 5.0), Color(UiStyle.SEPIA, 0.4), 1.0)
			UiStyle.draw_diamond(self, Vector2(LIST_X + lw + 10.0, y - 5.0), 3.0, UiStyle.SEPIA, false)

	# --- Reliure : filet vertical entre les deux colonnes
	var rule_x := SIDE_X - 17.0
	draw_line(Vector2(rule_x, 44), Vector2(rule_x, size.y - 44), Color(UiStyle.SEPIA, 0.5), 1.0)
	draw_line(Vector2(rule_x + 3, 44), Vector2(rule_x + 3, size.y - 44), Color(UiStyle.CRIMSON, 0.3), 1.0)
	UiStyle.draw_diamond(self, Vector2(rule_x + 1.5, size.y * 0.5), 5.0, UiStyle.SEPIA, false)

	# --- Colonne de droite : besace, bourse, notice
	var cx := SIDE_X + SIDE_W * 0.5
	UiStyle.draw_engraved(self, Vector2(SIDE_X, 62), "VOTRE BESACE", 15, UiStyle.CRIMSON, SIDE_W, HORIZONTAL_ALIGNMENT_CENTER)
	if h != null:
		var gold_text := "%d" % int(h.gold)
		var gw := UiStyle.text_width(gold_text, 24, UiStyle.numeric())
		var caption := "pièces d'or"
		var cw := UiStyle.text_width(caption, 17, UiStyle.italic())
		var gx := cx - (26.0 + gw + 8.0 + cw) * 0.5
		UiStyle.draw_coin(self, Vector2(gx + 10, 142), 9.5)
		UiStyle.draw_engraved(self, Vector2(gx + 26, 150), gold_text, 24, GOLD_INK, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.numeric())
		UiStyle.draw_engraved(self, Vector2(gx + 34 + gw, 149), caption, 17, UiStyle.SEPIA, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.italic())
	UiStyle.draw_divider(self, Vector2(cx, 168), SIDE_W * 0.5 - 6.0, UiStyle.SEPIA, 3.5)
	_draw_detail(h)

	# --- Pied de page
	var foot := "Clic : lire la notice   ·   Double-clic ou clic droit : acquérir   ·   Clic droit sur la besace : revendre à moitié prix"
	var foot_color := UiStyle.SEPIA
	if not _can_shop:
		foot = "Regagnez l'église de votre base pour commercer (rappel : %s)" % HeroPanel.key_label(KEY_B)
		foot_color = UiStyle.CRIMSON
	if _status != "":
		foot = _status
		foot_color = UiStyle.CRIMSON
	UiStyle.draw_engraved(self, Vector2(LIST_X, size.y - 36), foot, 16, foot_color, LIST_W, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.italic())


## Paragraphe à la largeur de la colonne ; renvoie sa hauteur.
func _para(font: Font, pos: Vector2, text: String, fs: int, color: Color, width := SIDE_W, align := HORIZONTAL_ALIGNMENT_LEFT) -> float:
	draw_multiline_string(font, pos + Vector2(0, font.get_ascent(fs)), text, align, width, fs, -1, color)
	return font.get_multiline_string_size(text, align, width, fs).y


## Notice de l'article choisi (ou conseil d'usage).
func _draw_detail(h: Hero) -> void:
	var x := SIDE_X
	if _sel.is_empty() or h == null:
		var advice := "Choisissez un article pour en lire la notice."
		if h != null:
			advice += "\n\nLes objets de l'onglet %s conviennent à votre héros : chaque point de %s lui donne aussi +1 dégât." % [
				String(Items.CATEGORY_NAMES[h.primary]), String(Items.ATTR_NAMES[h.primary])]
		advice += "\n\nUn objet assemblé se paie pièce par pièce : ses composants d'abord, puis sa recette. Six objets au plus tiennent dans la besace."
		_para(UiStyle.italic(), Vector2(x + 8, 196), advice, 17, Color(UiStyle.SEPIA, 0.95), SIDE_W - 16, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var it := _sel
	var attr := Items.attribute_of(it)
	var comp := Items.is_component(it)
	# icône, nom, famille, prix
	var ir := Rect2(x + 1, 182, 62, 62)
	UiIcons.draw_socket(self, ir, true, true)
	UiIcons.draw_item(self, String(it.id), ir.grow(-6.0))
	var nx := x + 74.0
	var nw := SIDE_W - 74.0
	var name_h := _para(UiStyle.display(), Vector2(nx, 180), String(it.name).to_upper(), 14, UiStyle.INK_TEXT, nw)
	var family := "Consommable" if it.has("charges") else ("Composant, %s" % String(Items.TIER_NAMES[int(it.tier)]).to_lower()) if comp else "Objet assemblé, %s" % String(Items.CATEGORY_NAMES[it.cat])
	UiStyle.draw_engraved(self, Vector2(nx, 196 + name_h), family, 15, UiStyle.attr_color(attr, false) if attr != "" else UiStyle.SEPIA, nw, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.italic())
	UiStyle.draw_coin(self, Vector2(nx + 8, 210 + name_h), 7.0)
	UiStyle.draw_engraved(self, Vector2(nx + 20, 216 + name_h), "%d" % int(it.cost), 18, GOLD_INK, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.numeric())
	var y := maxf(254.0, 226.0 + name_h)
	# stats
	var stats := String(it.desc)
	if _sel_slot >= 0 and it.has("toggle_attr"):
		stats += " (%s)" % String(Items.ATTR_NAMES[Items.ATTRS[int(h.items[_sel_slot].mode)]])
	y += _para(UiStyle.body_bold(), Vector2(x, y), stats, 17, GREEN_INK) + 6.0
	# passif, actif
	if it.has("passive"):
		y += _effect_block(Vector2(x, y), "Passif unique", String(it.passive.name), String(it.passive.text), "", UiStyle.CRIMSON)
	if it.has("active"):
		var a: Dictionary = it.active
		var cost := "recharge %d s, %d mana" % [int(a.cooldown), int(a.mana)] if float(a.cooldown) > 0.0 else "sans recharge"
		y += _effect_block(Vector2(x, y), "Actif", String(a.name), String(a.text), cost, UiStyle.attr_color("int", false))
	# recette
	if not comp:
		y += 4.0
		y += _heading(Vector2(x, y), "Recette")
		var plan := h.purchase_plan(it)
		var used: Array = plan.use
		var owned_ids := h.owned_ids()
		var marked: Array[int] = []
		var px := x + 1.0
		for cid: String in it.recipe:
			# coche le composant s'il est dans la besace (un exemplaire par pièce de la recette)
			var have := false
			for k: int in used:
				if owned_ids[k] == cid and not marked.has(k):
					marked.append(k)
					have = true
					break
			var cr := Rect2(px, y, 44, 44)
			_piece(cr, cid, have, int(Items.get_item(cid).cost))
			px += 54.0
			UiStyle.draw_text(self, Vector2(px - 12.0, y + 28.0), "+", 16, UiStyle.SEPIA, 12.0, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())
			px += 2.0
		var sr := Rect2(px, y, 44, 44)
		UiIcons.draw_socket(self, sr, true)
		UiIcons.draw_recette(self, sr.grow(-5.0))
		UiStyle.draw_engraved(self, Vector2(sr.position.x - 6.0, sr.end.y + 15.0), "%d" % int(it.recette), 14, GOLD_INK, sr.size.x + 12.0, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.numeric())
		y += 66.0
	# usages
	var uses := Items.used_in(String(it.id))
	if not uses.is_empty():
		y += 4.0
		y += _heading(Vector2(x, y), "Utilisé dans")
		var per_row := 7
		for k in uses.size():
			var ur := Rect2(x + 1.0 + (k % per_row) * 44.0, y + (k / per_row) * 44.0, 38, 38)
			var uid := String(uses[k])
			var hot := _hover_link == uid
			UiIcons.draw_socket(self, ur, true, hot)
			UiIcons.draw_item(self, uid, ur.grow(-4.0))
			if Items.attribute_of(Items.get_item(uid)) == h.primary:
				UiStyle.draw_diamond(self, ur.position + Vector2(ur.size.x - 3.0, 3.0), 4.0, UiStyle.attr_color(h.primary, false))
			_links.append([ur, uid])
		y += ceilf(uses.size() / float(per_row)) * 44.0 + 2.0
		if _hover_link != "" and uses.has(_hover_link):
			UiStyle.draw_engraved(self, Vector2(x, y + 12.0), String(Items.get_item(_hover_link).name), 15, UiStyle.INK_TEXT, SIDE_W, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.italic())
		y += 18.0
	# texte d'ambiance, s'il reste de la place au-dessus du bouton
	var lore := "« %s »" % String(it.get("lore", ""))
	var lore_h := UiStyle.italic().get_multiline_string_size(lore, HORIZONTAL_ALIGNMENT_CENTER, SIDE_W - 12.0, 16).y
	var limit := _action.position.y - 8.0
	if y + lore_h <= limit:
		_para(UiStyle.italic(), Vector2(x + 6, maxf(y, limit - lore_h - 4.0)), lore, 16, UiStyle.SEPIA, SIDE_W - 12.0, HORIZONTAL_ALIGNMENT_CENTER)
	# note sous le bouton
	if _action.note != "":
		UiStyle.draw_engraved(self, Vector2(x, _action.position.y + _action.size.y + 18.0), _action.note, 15,
			UiStyle.CRIMSON if _action.disabled else UiStyle.SEPIA, SIDE_W, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.italic())


## Intertitre de la notice (petites capitales rouges et filet). Renvoie sa hauteur.
func _heading(pos: Vector2, text: String) -> float:
	UiStyle.draw_engraved(self, pos + Vector2(0, 12), text.to_upper(), 12, UiStyle.CRIMSON)
	var w := UiStyle.text_width(text.to_upper(), 12, UiStyle.display())
	draw_line(pos + Vector2(w + 8.0, 8.0), pos + Vector2(SIDE_W, 8.0), Color(UiStyle.SEPIA, 0.4), 1.0)
	return 20.0


## Bloc « Passif » ou « Actif » : étiquette, nom, coût éventuel, texte. Renvoie sa hauteur.
func _effect_block(pos: Vector2, kind: String, effect_name: String, text: String, cost: String, color: Color) -> float:
	var y := 0.0
	UiStyle.draw_diamond(self, pos + Vector2(4.0, 9.0), 3.5, color, false)
	var head := "%s · %s" % [kind.to_upper(), effect_name.to_upper()]
	UiStyle.draw_engraved(self, pos + Vector2(12, 13), head, 12, color)
	y += 18.0
	y += _para(UiStyle.body(), pos + Vector2(0, y), text, 16, UiStyle.INK_TEXT)
	if cost != "":
		y += _para(UiStyle.italic(), pos + Vector2(0, y), cost, 15, UiStyle.SEPIA)
	return y + 6.0


## Pièce d'une recette : icône du composant, coche si on le possède, prix sinon.
func _piece(r: Rect2, id: String, have: bool, cost: int) -> void:
	UiIcons.draw_socket(self, r, true, _hover_link == id)
	UiIcons.draw_item(self, id, r.grow(-5.0), not have)
	if have:
		var c := r.position + Vector2(r.size.x - 5.0, r.size.y - 5.0)
		draw_circle(c, 8.5, UiStyle.INK, true, -1.0, true)
		draw_circle(c, 7.0, Color("3f8a3a"), true, -1.0, true)
		draw_polyline(PackedVector2Array([c + Vector2(-3.5, 0), c + Vector2(-1, 3), c + Vector2(4, -3)]), UiStyle.CREAM, 2.0, true)
		UiStyle.draw_engraved(self, Vector2(r.position.x - 6.0, r.end.y + 15.0), "acquis", 14, GREEN_INK, r.size.x + 12.0, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.italic())
	else:
		UiStyle.draw_engraved(self, Vector2(r.position.x - 6.0, r.end.y + 15.0), "%d" % cost, 14, GOLD_INK, r.size.x + 12.0, HORIZONTAL_ALIGNMENT_CENTER, UiStyle.numeric())
	_links.append([r, id])


## Carte d'un article du registre : étroite pour un composant, large pour un objet assemblé.
class ShopCard extends BaseButton:
	signal buy_requested

	var item: Dictionary = {}
	var wide := false
	var owned := 0       ## exemplaires déjà dans la besace
	var price := 0       ## somme à payer maintenant (recette et pièces manquantes)
	var have := 0        ## composants de la recette déjà possédés
	var missing := 0     ## pièces d'or manquantes (0 : abordable)
	var closed := false  ## boutique inaccessible (hors de l'église) ou besace pleine
	var full := false    ## pas de place dans la besace pour cet article
	var buyable := false
	var suited := false  ## sert l'attribut principal du héros
	var selected := false
	var owned_ids: Array = []

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT or (event.button_index == MOUSE_BUTTON_LEFT and event.double_click):
				buy_requested.emit()
				accept_event()

	func _draw() -> void:
		var hover := is_hovered()
		var r := Rect2(Vector2.ZERO, size)
		var attr := Items.attribute_of(item)
		var tint := UiStyle.attr_color(attr, false)
		# fond : vélin plus clair, bordure à l'encre ; liseré d'or pour l'article choisi
		if hover and not selected:
			draw_rect(Rect2(r.position + Vector2(0, 3), r.size).grow(1.0), Color(0.25, 0.14, 0.04, 0.2))
		var fill := Color(1.0, 0.97, 0.86, 0.5 if buyable else 0.28)
		if hover or selected:
			fill = Color(1.0, 0.98, 0.9, 0.9)
		draw_rect(r, fill)
		if selected:
			draw_rect(r.grow(-1.0), UiStyle.GOLD_DARK, false, 2.5)
			draw_rect(r.grow(-4.5), Color(UiStyle.GOLD_DARK, 0.5), false, 1.0)
		else:
			draw_rect(r.grow(-0.5), Color(UiStyle.SEPIA, 0.8 if buyable or hover else 0.45), false, 1.0)
			draw_rect(r.grow(-3.5), Color(UiStyle.SEPIA, 0.22), false, 1.0)
		# liseré de la famille (Force, Agilité, Intelligence), plus marqué si elle sert le héros
		if attr != "":
			draw_rect(Rect2(2.0, 2.0, 4.0 if suited else 3.0, size.y - 4.0), Color(tint, 0.95 if suited else 0.5))
		var isz := 64.0 if wide else 46.0
		var ir := Rect2(Vector2(14, (size.y - isz) * 0.5), Vector2(isz, isz))
		UiIcons.draw_socket(self, ir, true, hover or selected)
		UiIcons.draw_item(self, String(item.id), ir.grow(-5.0 if wide else -4.0), not buyable and owned == 0 and have == 0)
		var x := ir.end.x + 12.0
		var dim := 1.0 if buyable or have > 0 else 0.7
		if wide:
			_draw_wide(x, dim, tint, attr)
		else:
			UiStyle.draw_engraved(self, Vector2(x, 20), String(item.name).to_upper(), 11, Color(UiStyle.INK_TEXT, dim))
			UiStyle.draw_engraved(self, Vector2(x, 36), String(item.desc), 15, Color(ShopPanel.GREEN_INK if buyable else UiStyle.SEPIA, dim + 0.15), size.x - x - 6.0, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.body_bold())
			_draw_price(Vector2(x, 55), 16)
		if suited:
			# écoinçon : l'article convient au héros
			var c := Vector2(size.x - 11.0, 11.0)
			UiStyle.draw_diamond(self, c, 5.5, tint)
			UiStyle.draw_diamond(self, c, 2.2, UiStyle.GOLD_LIGHT, false)
		# sceau « acquis »
		if owned > 0:
			var c := ir.position + Vector2(3.0, 4.0)
			SealButton.draw_wax(self, c, 12.0, UiStyle.CRIMSON)
			UiStyle.draw_text(self, Vector2(c.x - 20, c.y + 4.5), "×%d" % owned, 12, UiStyle.GOLD_LIGHT, 40, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())

	func _draw_wide(x: float, dim: float, tint: Color, attr: String) -> void:
		var right_w := 150.0
		var text_w := size.x - x - right_w - 10.0
		var up := 6.0 if size.y < 86.0 else 0.0 # carte resserrée : tout remonte un peu
		UiStyle.draw_engraved(self, Vector2(x, 26 - up * 0.7), String(item.name).to_upper(), 14, Color(UiStyle.INK_TEXT, dim))
		UiStyle.draw_engraved(self, Vector2(x, 48 - up), String(item.desc), 16, Color(ShopPanel.GREEN_INK, dim), text_w, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.body_bold())
		var effects: PackedStringArray = []
		if item.has("passive"):
			effects.append("Passif : %s" % String(item.passive.name))
		if item.has("active"):
			effects.append("Actif : %s" % String(item.active.name))
		if effects.is_empty():
			effects.append("Sans effet particulier")
		UiStyle.draw_engraved(self, Vector2(x, 70 - up * 1.3), "   ·   ".join(effects), 16, Color(tint if attr != "" else UiStyle.SEPIA, dim), text_w, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.italic())
		# à droite : la recette en miniature (pièces possédées en clair), puis le prix
		var rx := size.x - right_w
		draw_line(Vector2(rx - 6.0, 12.0), Vector2(rx - 6.0, size.y - 12.0), Color(UiStyle.SEPIA, 0.3), 1.0)
		var marked: Array[int] = []
		var px := rx + 2.0
		for cid: String in item.get("recipe", []):
			var got := false
			for k in owned_ids.size():
				if owned_ids[k] == cid and not marked.has(k):
					marked.append(k)
					got = true
					break
			var mr := Rect2(px, 12 - up * 0.7, 30, 30)
			UiIcons.draw_socket(self, mr, true)
			UiIcons.draw_item(self, cid, mr.grow(-3.0), not got)
			if got:
				draw_rect(mr.grow(1.0), Color("3f8a3a"), false, 1.5)
			px += 34.0
		if item.has("recipe"):
			var sr := Rect2(px, 12 - up * 0.7, 30, 30)
			UiIcons.draw_recette(self, sr.grow(-1.0))
		_draw_price(Vector2(rx + 2.0, 68 - up * 1.3), 18)

	## Prix à payer maintenant ; le prix total barré d'une mention si des pièces sont déjà là.
	func _draw_price(pos: Vector2, fs: int) -> void:
		UiStyle.draw_coin(self, pos + Vector2(7, -5.5), 6.5 if wide else 5.5, 1.0 if missing == 0 else 0.7)
		var cost_color := ShopPanel.GOLD_INK if missing == 0 else UiStyle.CRIMSON
		var text := "%d" % price
		UiStyle.draw_engraved(self, pos + Vector2(19, 0), text, fs, cost_color, -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.numeric())
		var w := UiStyle.text_width(text, fs, UiStyle.numeric())
		var note := ""
		if full:
			note = "besace pleine" if wide else "pleine"
			cost_color = UiStyle.CRIMSON
		elif have > 0:
			note = "reste à payer" if missing == 0 else "manque %d" % missing
		elif missing > 0 and wide:
			note = "manque %d" % missing
		if note != "":
			UiStyle.draw_engraved(self, pos + Vector2(26 + w, 0), note, 14, Color(cost_color, 0.9), -1, HORIZONTAL_ALIGNMENT_LEFT, UiStyle.italic())


## Onglet du registre.
class TabButton extends BaseButton:
	var cat := ""
	var active := false
	var suited := false ## onglet de l'attribut principal du héros

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		var hover := is_hovered()
		var r := Rect2(0, 0 if active else 4, size.x, size.y - (0 if active else 4))
		var pts := PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y + 7), Vector2(r.position.x + 7, r.position.y),
			Vector2(r.end.x - 7, r.position.y), Vector2(r.end.x, r.position.y + 7), Vector2(r.end.x, r.end.y)])
		var tint := UiStyle.attr_color(cat, false) if Items.ATTRS.has(cat) else UiStyle.SEPIA
		draw_colored_polygon(pts, Color(1.0, 0.98, 0.9, 0.95) if active else Color(0.55, 0.42, 0.25, 0.3 if hover else 0.18))
		draw_polyline(pts, Color(UiStyle.SEPIA, 0.9 if active else 0.55), 1.5, true)
		if active:
			draw_line(Vector2(r.position.x + 8, r.position.y + 2.5), Vector2(r.end.x - 8, r.position.y + 2.5), tint, 3.0)
			draw_line(Vector2(1, r.end.y), Vector2(r.end.x - 1, r.end.y), Color(1.0, 0.98, 0.9), 2.5)
		var label := String(Items.CATEGORY_NAMES[cat]).to_upper()
		var fs := 12
		var lw := UiStyle.text_width(label, fs, UiStyle.display())
		var gem := 16.0 if Items.ATTRS.has(cat) else 0.0
		var x0 := (size.x - lw - gem) * 0.5
		var base := r.position.y + r.size.y * 0.5 + 5.0
		if gem > 0.0:
			UiIcons.draw_attr(self, cat, Rect2(x0 - 2.0, base - 13.0, 14, 14), tint)
		UiStyle.draw_engraved(self, Vector2(x0 + gem, base), label, fs, UiStyle.INK_TEXT if active else Color(UiStyle.INK_TEXT, 0.75))
		if suited:
			var c := Vector2(size.x - 10.0, r.position.y + 9.0)
			UiStyle.draw_diamond(self, c, 5.0, tint)
			UiStyle.draw_diamond(self, c, 2.0, UiStyle.GOLD_LIGHT, false)


## Emplacement de la besace : clic pour lire la notice, clic droit pour revendre.
class InvSlot extends BaseButton:
	signal sell_requested(index: int)

	var index := 0
	var item: Dictionary = {}
	var selected := false
	var can_sell := true

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not item.is_empty():
			sell_requested.emit(index)
			accept_event()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var has := not item.is_empty()
		UiIcons.draw_socket(self, r, has, has and (is_hovered() or selected))
		if not has:
			return
		UiIcons.draw_item(self, String(item.id), r.grow(-5.0))
		if item.has("toggle_attr"):
			draw_circle(r.end - Vector2(7, 7), 6.0, UiStyle.INK, true, -1.0, true)
			draw_circle(r.end - Vector2(7, 7), 4.5, UiStyle.attr_color(Items.ATTRS[int(item.mode)]), true, -1.0, true)
		if selected:
			draw_rect(r.grow(2.0), UiStyle.CRIMSON, false, 2.0)
		if is_hovered() and can_sell:
			# prix de revente au survol
			var text := "%d" % Items.sell_price(item)
			draw_rect(Rect2(0, size.y - 15, size.x, 15), Color(UiStyle.INK, 0.8))
			UiStyle.draw_coin(self, Vector2(8, size.y - 7.5), 4.5)
			UiStyle.draw_text(self, Vector2(14, size.y - 3.0), text, 12, UiStyle.GOLD_LIGHT, size.x - 16, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())


## Bouton d'action de la notice : plaque de bronze, libellé et somme en pièces d'or.
class ActionButton extends BaseButton:
	var text := ""
	var amount := 0
	var note := ""
	var sell := false

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var hover := is_hovered() and not disabled
		var down := get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED
		var top := Color("3a2d1f") if hover else UiStyle.IRON
		var rim := UiStyle.GOLD if hover else UiStyle.GOLD_DARK
		if disabled:
			top = Color("3b342e")
			rim = UiStyle.BRONZE
		UiStyle.draw_plate(self, r, top, UiStyle.IRON_DEEP, 7.0, rim, 2.0)
		var off := Vector2(0, 1) if down and not disabled else Vector2.ZERO
		var num := ("+%d" if sell else "%d") % amount
		var fs := 13
		var label := text.to_upper()
		var nw := UiStyle.text_width(num, 17, UiStyle.numeric())
		var room := size.x - 24.0 - nw - 34.0
		while fs > 9 and UiStyle.text_width(label, fs, UiStyle.display()) > room:
			fs -= 1
		var lw := UiStyle.text_width(label, fs, UiStyle.display())
		var total := lw + 14.0 + 16.0 + 6.0 + nw
		var x := (size.x - total) * 0.5
		var base := size.y * 0.5 + 5.0
		var col := UiStyle.CREAM if not disabled else Color(UiStyle.MUTED, 0.6)
		UiStyle.draw_text(self, Vector2(x, base) + off, label, fs, UiStyle.GOLD_LIGHT if hover else col, -1, HORIZONTAL_ALIGNMENT_LEFT, 0)
		UiStyle.draw_coin(self, Vector2(x + lw + 14.0 + 8.0, size.y * 0.5) + off, 7.0, 1.0 if not disabled else 0.5)
		UiStyle.draw_text(self, Vector2(x + lw + 14.0 + 22.0, base + 1.0) + off, num, 17, UiStyle.GOLD if not disabled else Color(UiStyle.MUTED, 0.6), -1, HORIZONTAL_ALIGNMENT_LEFT, 0, UiStyle.numeric())


## Sceau de cire rouge qui referme le registre.
class SealButton extends BaseButton:
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE

	## Pastille de cire au bord irrégulier.
	static func draw_wax(ci: CanvasItem, c: Vector2, rad: float, color: Color) -> void:
		var blob := PackedVector2Array()
		var shade := PackedVector2Array()
		for k in 28:
			var a := TAU * k / 28.0
			var wob := 1.0 + 0.07 * sin(a * 5.0 + 0.6) + 0.04 * sin(a * 9.0)
			blob.append(c + Vector2.from_angle(a) * rad * wob)
			shade.append(c + Vector2(0, 2) + Vector2.from_angle(a) * (rad + 1.0) * wob)
		ci.draw_colored_polygon(shade, Color(0.2, 0.05, 0.03, 0.45))
		ci.draw_colored_polygon(blob, color.darkened(0.3))
		ci.draw_circle(c + Vector2(-0.5, -0.8), rad * 0.82, color, true, -1.0, true)
		ci.draw_arc(c, rad * 0.7, 0, TAU, 24, color.darkened(0.25), 1.2, true)
		ci.draw_arc(c, rad * 0.86, PI * 1.05, PI * 1.55, 8, Color(1, 0.8, 0.75, 0.45), 1.6, true)

	func _draw() -> void:
		var c := size * 0.5
		var hover := is_hovered()
		draw_wax(self, c, size.x * 0.46, UiStyle.CRIMSON.lightened(0.12) if hover else UiStyle.CRIMSON)
		var k := size.x * 0.13
		var col := UiStyle.GOLD_LIGHT if hover else Color(0.35, 0.06, 0.05)
		draw_line(c - Vector2(k, k), c + Vector2(k, k), col, 2.6, true)
		draw_line(c + Vector2(-k, k), c + Vector2(k, -k), col, 2.6, true)
