class_name Lobby
extends CanvasLayer
## Salon d'avant-partie (v3) : deux colonnes (Bleue, Rouge), une case par place (portrait, nom,
## héros, voie, sceau « Prêt », ping ; places libres tenues par un bot), grille des héros (les
## cartouches de HeroSelect, un héros déjà pris par un coéquipier est voilé), discussion, et les
## actions : Changer d'équipe, Voie, Prêt, Lancer (hôte, quand tous sont prêts), Quitter.
## L'hôte a aussi « Réglages de la partie » (format et bots en renfort) et « Expulser » sur la case
## de chaque joueur (v4). Sur un serveur en ligne, personne ne lance : la partie part seule après un
## compte à rebours quand tous sont prêts (voir NetLobby.countdown_left).
## Tout l'état vient de Net.lobby (NetLobby), que l'hôte tient à jour chez tous.

const CARD_SCALE := 0.56
const GRID_COLS := 3
const GRID_SEP := 14.0
const CARD_SIZE := Vector2(350, 208) * CARD_SCALE

var _cols: Array[TeamColumn] = []
var _cards := {} ## identifiant du héros -> CardOverlay
var _status: Label
var _ready_btn: OrnateButton
var _launch_btn: OrnateButton
var _team_btn: OrnateButton
var _lane_btn: OrnateButton
var _subtitle := ""
var _banner: MenuKit.StatusBanner
var _header: Control
var _settings_btn: OrnateButton
var _settings_panel: Control
var _format: MenuKit.Choice
var _bots: MenuKit.Seal
static var _colors := {}


## Couleur caractéristique d'un héros (lue une fois par héros).
static func hero_color(id: String) -> Color:
	if not _colors.has(id):
		_colors[id] = Game.create_hero_color(id)
	return _colors[id]


func _ready() -> void:
	layer = 10
	HeroPortraits.prepare(self)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	add_child(root)
	root.add_child(MenuBackdrop.new(false))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 34)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 34)
	root.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	_header = Control.new()
	_header.custom_minimum_size = Vector2(0, 104)
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.draw.connect(_draw_header.bind(_header))
	col.add_child(_header)

	# Colonnes des équipes et grille des héros
	var mid := HBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 22)
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(mid)
	_cols.append(TeamColumn.new(Game.BLUE))
	mid.add_child(_cols[0])
	mid.add_child(_build_grid())
	_cols.append(TeamColumn.new(Game.RED))
	mid.add_child(_cols[1])

	# Discussion et actions
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 22)
	col.add_child(bottom)
	var chat_panel := OrnatePanel.new(false, 22)
	chat_panel.ornament = 14.0
	chat_panel.custom_minimum_size = Vector2(800, 224)
	bottom.add_child(chat_panel)
	var chat := ChatBox.new(false)
	chat.custom_minimum_size = Vector2(740, 170)
	chat_panel.add_child(chat)
	bottom.add_child(_build_actions())

	_banner = MenuKit.StatusBanner.new(520.0)
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -260
	_banner.offset_right = 260
	_banner.offset_top = 128
	_banner.offset_bottom = 174
	root.add_child(_banner)

	_settings_panel = _build_settings()
	root.add_child(_settings_panel)

	Net.lobby.changed.connect(_refresh)
	Net.connection_failed.connect(_on_connection_failed)
	_refresh()


func _process(_delta: float) -> void:
	if Net.lobby.countdown_left() >= 0.0:
		_update_status() # décompte affiché seconde par seconde


func _on_connection_failed(reason: String) -> void:
	_banner.show_message(reason, true)


func _draw_header(h: Control) -> void:
	var w := h.size.x
	UiStyle.draw_text(h, Vector2(0, 58), "Salon de guerre", 50, UiStyle.GOLD, w, HORIZONTAL_ALIGNMENT_CENTER, 8, UiStyle.title())
	UiStyle.draw_divider(h, Vector2(w * 0.5, 76), 250.0, UiStyle.GOLD, 5.0)
	UiStyle.draw_text(h, Vector2(0, 100), _subtitle, 19, UiStyle.MUTED, w, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.italic())


func _build_grid() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var grid_w := CARD_SIZE.x * GRID_COLS + GRID_SEP * (GRID_COLS - 1)
	box.add_child(MenuKit.rubric("Choisissez votre héros", grid_w))
	var grid := GridContainer.new()
	grid.columns = GRID_COLS
	grid.add_theme_constant_override("h_separation", int(GRID_SEP))
	grid.add_theme_constant_override("v_separation", 12)
	# La grille défile : tous les héros ne tiennent pas entre l'en-tête et la discussion.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(grid_w + 16.0, CARD_SIZE.y)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	box.add_child(scroll)
	for info in Game.HEROES:
		var holder := Control.new()
		holder.custom_minimum_size = CARD_SIZE
		var card := HeroSelect.HeroCard.new(info)
		card.scale = Vector2.ONE * CARD_SCALE
		card.size = Vector2(350, 208)
		card.pressed.connect(func() -> void: Net.lobby.action("hero", String(info.id)))
		holder.add_child(card)
		var ov := CardOverlay.new()
		ov.size = CARD_SIZE
		holder.add_child(ov)
		_cards[String(info.id)] = [card, ov]
		grid.add_child(holder)
	return box


func _build_actions() -> Control:
	var panel := OrnatePanel.new(false, 22)
	panel.ornament = 14.0
	panel.custom_minimum_size = Vector2(620, 224)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_status = MenuKit.label("", 19, UiStyle.GOLD_LIGHT, UiStyle.body_bold(), HORIZONTAL_ALIGNMENT_CENTER, 3)
	box.add_child(_status)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	_team_btn = MenuKit.button("Changer d'équipe", func() -> void: Net.lobby.action("team"), false, 270, 46)
	_lane_btn = MenuKit.button("Voie : milieu", func() -> void: Net.lobby.action("lane"), false, 270, 46)
	_ready_btn = MenuKit.button("Prêt", _toggle_ready, true, 270, 50)
	_launch_btn = MenuKit.button("Lancer la partie", _launch, true, 270, 50)
	grid.add_child(_team_btn)
	grid.add_child(_lane_btn)
	grid.add_child(_ready_btn)
	grid.add_child(_launch_btn)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_settings_btn = MenuKit.button("Réglages de la partie", open_settings, false, 270, 40)
	row.add_child(_settings_btn)
	row.add_child(MenuKit.button("Quitter le salon", func() -> void: Net.leave(), false, 270, 40))
	return panel


## Réglages de l'hôte : format (1 contre 1 à 5 contre 5) et bots en renfort.
func _build_settings() -> Control:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.visible = false
	holder.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, holder.size)
		holder.draw_rect(r, Color(0.04, 0.03, 0.02, 0.62))
		UiStyle.draw_edge_shade(holder, r, 260.0, Color(0, 0, 0, 0.55)))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(center)
	var panel := OrnatePanel.new(false, 40)
	panel.custom_minimum_size.x = 560
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	box.add_child(MenuKit.label("Réglages de la partie", 38, UiStyle.GOLD, UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, 6))
	box.add_child(MenuKit.divider(300.0))
	box.add_child(MenuKit.rubric("Format", 460))
	_format = MenuKit.Choice.new(["1 c. 1", "2 c. 2", "3 c. 3", "4 c. 4", "5 c. 5"], Net.lobby.team_size - 1)
	_format.selected.connect(func(k: int) -> void: _apply_settings(k + 1, _bots.button_pressed))
	box.add_child(_format)
	box.add_child(MenuKit.rubric("Places libres", 460))
	_bots = MenuKit.Seal.new("Compléter avec des bots", Net.lobby.fill_bots)
	_bots.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bots.toggled.connect(func(on: bool) -> void: _apply_settings(_format.index + 1, on))
	box.add_child(_bots)
	box.add_child(MenuKit.label("Changer un réglage retire le sceau « Prêt » de chacun.", 16, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	box.add_child(MenuKit.button("Fermer", func() -> void: holder.visible = false, true, 260, 46))
	return holder


func open_settings() -> void:
	_format.select(Net.lobby.team_size - 1, false)
	_bots.set_pressed_no_signal(Net.lobby.fill_bots)
	_bots.queue_redraw()
	_settings_panel.visible = true


func _apply_settings(size: int, bots: bool) -> void:
	var lb := Net.lobby
	if lb.count(Game.BLUE) > size or lb.count(Game.RED) > size:
		_banner.show_message("Trop de joueurs dans une équipe pour %d contre %d" % [size, size], true)
		_format.select(lb.team_size - 1, false)
		return
	lb.action("settings", [size, bots])


func _me() -> Dictionary:
	return Net.lobby.player(Net.local_peer_id())


func _toggle_ready() -> void:
	var me := _me()
	if me.is_empty():
		return
	if String(me.hero) == "":
		_banner.show_message("Choisissez d'abord un héros", true)
		return
	Net.lobby.action("ready", not bool(me.ready))


func _launch() -> void:
	var why := Net.begin_game()
	if why != "":
		_banner.show_message("Lancement impossible : " + why, true)


func _refresh() -> void:
	var lb := Net.lobby
	var where := lb.lobby_name if lb.lobby_name != "" else "Salon de %s" % lb.host_name
	if lb.online:
		where += "  ·  serveur en ligne"
	_subtitle = "%s  ·  %d contre %d  ·  %s  ·  %d / %d joueurs" % [where, lb.team_size, lb.team_size,
		"bots en renfort" if lb.fill_bots else "sans bots", lb.players.size(), lb.capacity()]
	for c in _cols:
		c.queue_redraw()
	var me := _me()
	var my_team := int(me.get("team", Game.BLUE))
	var taken := lb.taken_heroes(my_team, Net.local_peer_id())
	for id in _cards:
		var card: BaseButton = _cards[id][0]
		var ov: CardOverlay = _cards[id][1]
		ov.taken_by = String(taken.get(id, ""))
		ov.mine = String(me.get("hero", "")) == id
		ov.locked = bool(me.get("ready", false))
		card.disabled = ov.taken_by != "" or ov.locked
		ov.queue_redraw()
	if not me.is_empty():
		_lane_btn.label = "Voie : %s" % NetLobby.LANE_NAMES.get(String(me.lane), "?")
		_ready_btn.label = "Plus prêt" if bool(me.ready) else "Prêt"
		_ready_btn.disabled = String(me.hero) == ""
		_team_btn.disabled = lb.count(1 - my_team) >= lb.team_size or bool(me.ready)
		_lane_btn.disabled = bool(me.ready)
	var host := Net.mode == Net.Mode.HOST
	_launch_btn.visible = host
	_settings_btn.visible = host
	_launch_btn.disabled = lb.launch_blocker() != ""
	_update_status()
	for b in [_lane_btn, _ready_btn, _team_btn, _launch_btn]:
		b.queue_redraw()
	_header.queue_redraw()


## Texte d'état : décompte du départ (serveur), joueurs attendus, ou qui lance.
func _update_status() -> void:
	var lb := Net.lobby
	var left := lb.countdown_left()
	var why := lb.launch_blocker()
	var text := ""
	var color := UiStyle.GOLD_LIGHT
	if left >= 0.0:
		text = "La partie commence dans %d s" % maxi(ceili(left), 1)
		color = UiStyle.GOLD
	elif why != "":
		text = "En attente : " + why
		color = UiStyle.MUTED
	elif lb.online:
		text = "Tous les joueurs sont prêts : la partie va commencer"
	else:
		text = "Tous les joueurs sont prêts" + (" : à vous de lancer !" if Net.mode == Net.Mode.HOST else " : l'hôte va lancer la partie")
	if _status.text != text:
		_status.text = text
	_status.label_settings.font_color = color
	_status.label_settings.font_size = 24 if left >= 0.0 else 19


## Voile d'un cartouche : héros pris par un coéquipier, ou choisi par le joueur.
class CardOverlay extends Control:
	var taken_by := ""
	var mine := false
	var locked := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if mine:
			draw_rect(r.grow(2.0), UiStyle.GOLD, false, 2.5)
			draw_rect(r.grow(-4.0), Color(UiStyle.GOLD_LIGHT, 0.6), false, 1.0)
			var tag := Rect2(r.end.x - 118, r.position.y - 9, 112, 22)
			UiStyle.draw_plate(self, tag, Color("8e2a25"), UiStyle.OXBLOOD.darkened(0.3), 4.0, UiStyle.GOLD, 1.5)
			UiStyle.draw_text(self, Vector2(tag.position.x, tag.end.y - 6), "VOTRE CHOIX", 11, UiStyle.GOLD_LIGHT, tag.size.x, HORIZONTAL_ALIGNMENT_CENTER, 2)
		elif taken_by != "":
			draw_rect(r.grow(-2.0), Color(0.05, 0.04, 0.03, 0.72))
			UiStyle.draw_text(self, Vector2(0, r.size.y * 0.5 - 2), "PRIS PAR", 12, UiStyle.MUTED, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3)
			UiStyle.draw_text(self, Vector2(0, r.size.y * 0.5 + 20), taken_by, 18, UiStyle.CREAM, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, 3)
		elif locked:
			draw_rect(r.grow(-2.0), Color(0.05, 0.04, 0.03, 0.35))


## Colonne d'une équipe : bandeau émaillé, puis une case par place.
class TeamColumn extends Control:
	const W := 420.0
	const ROW_H := 76.0
	var team := 0
	var _kick_rects := {} ## pair -> zone du bouton « Expulser » (hôte)
	var _hover := Vector2(-1, -1)

	func _init(t: int) -> void:
		team = t
		custom_minimum_size = Vector2(W, 64 + ROW_H * 5 + 10)
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		HeroPortraits.setup_canvas(self)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _process(_delta: float) -> void:
		queue_redraw() # portraits qui arrivent, pings

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			_hover = (event as InputEventMouseMotion).position
		elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			for peer: int in _kick_rects:
				if (_kick_rects[peer] as Rect2).has_point((event as InputEventMouseButton).position):
					Net.kick(peer)
					accept_event()
					return

	func _draw() -> void:
		var lb := Net.lobby
		var deep := UiStyle.LAPIS if team == Game.BLUE else UiStyle.OXBLOOD
		var bright := UiStyle.ROYAL if team == Game.BLUE else UiStyle.CRIMSON
		var head := Rect2(0, 0, size.x, 52)
		UiStyle.draw_plate(self, head, deep.lightened(0.1), deep.darkened(0.55), 7.0, UiStyle.GOLD_DARK, 2.0)
		UiStyle.draw_shield(self, Rect2(14, 6, 32, 40), bright.darkened(0.1), UiStyle.GOLD, 2.0)
		UiStyle.draw_crossed_swords(self, Vector2(30, 23), 8.0, UiStyle.GOLD_LIGHT)
		UiStyle.draw_text(self, Vector2(58, 35), "ÉQUIPE " + String(Game.TEAM_NAMES[team]).to_upper(), 21, Color.WHITE, -1, HORIZONTAL_ALIGNMENT_LEFT, 4)
		UiStyle.draw_text(self, Vector2(0, 34), "%d / %d" % [lb.count(team), lb.team_size], 20, UiStyle.GOLD_LIGHT, size.x - 18, HORIZONTAL_ALIGNMENT_RIGHT, 3, UiStyle.numeric())
		var humans := lb.team_players(team)
		var lanes := lb.bot_lanes(team)
		_kick_rects.clear()
		for k in lb.team_size:
			var r := Rect2(0, 62 + k * ROW_H, size.x, ROW_H - 8)
			if k < humans.size():
				_draw_player(r, humans[k], bright)
			else:
				var j := k - humans.size()
				_draw_empty(r, lanes[j] if j < lanes.size() else "mid", lb.fill_bots)

	func _draw_player(r: Rect2, p: Dictionary, _bright: Color) -> void:
		var mine := int(p.peer) == Net.local_peer_id()
		UiStyle.draw_plate(self, r, Color("332820") if mine else Color("2a221d"), UiStyle.LEATHER_DEEP, 6.0,
			UiStyle.GOLD if mine else UiStyle.GOLD_DARK, 2.0 if mine else 1.5)
		var id := String(p.hero)
		var c := r.position + Vector2(40, r.size.y * 0.5)
		if id != "":
			HeroPortraits.draw_medallion(self, id, team, c, 27.0, Lobby.hero_color(id), UiStyle.GOLD if mine else UiStyle.GOLD_DARK)
		else:
			_draw_blank_medallion(c, 27.0, "?")
		var x := r.position.x + 80
		# Colonne de droite (ping, Expulser) : elle commence à `side`, les deux lignes de texte s'arrêtent avant.
		var side := r.end.x - 130.0
		var text_w := side - 10.0 - x
		var font := UiStyle.display()
		# VOUS et HÔTE suivent le nom sur sa ligne, pour ne jamais le chevaucher.
		var tags: Array[String] = []
		if mine:
			tags.append("VOUS")
		if int(p.peer) == 1:
			tags.append("HÔTE")
		var tag := "  ·  ".join(tags)
		var tag_w := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0 if tag != "" else 0.0
		var shown := _fit(String(p.name), font, 19, text_w - tag_w)
		UiStyle.draw_text(self, Vector2(x, r.position.y + 29), shown, 19, UiStyle.GOLD_LIGHT if mine else UiStyle.CREAM, -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
		if tag != "":
			var name_end := x + font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
			UiStyle.draw_text(self, Vector2(name_end + 12.0, r.position.y + 27), tag, 10, UiStyle.GOLD, -1, HORIZONTAL_ALIGNMENT_LEFT, 2)
		var hero_name := String(Game.hero_info(id).name) if id != "" else "Héros à choisir"
		var lane := "voie du " + String(NetLobby.LANE_NAMES.get(String(p.lane), "?"))
		UiStyle.draw_text(self, Vector2(x, r.position.y + 52), _fit("%s  ·  %s" % [hero_name, lane], UiStyle.italic(), 15, text_w), 15,
			UiStyle.MUTED if id != "" else Color(UiStyle.MUTED, 0.6), -1, HORIZONTAL_ALIGNMENT_LEFT, 2, UiStyle.italic())
		if int(p.peer) != 1:
			MenuKit.draw_ping(self, Vector2(side, r.end.y - 14), int(Net.lobby.pings.get(int(p.peer), -1)), 12)
			if Net.mode == Net.Mode.HOST:
				# Expulser (hôte) : petite plaque sang-de-bœuf en haut de la case
				var kr := Rect2(side, r.position.y + 5, 74, 18)
				_kick_rects[int(p.peer)] = kr
				var hot := kr.has_point(_hover)
				UiStyle.draw_plate(self, kr, UiStyle.OXBLOOD.lightened(0.15 if hot else 0.0), UiStyle.OXBLOOD.darkened(0.5), 3.0,
					UiStyle.GOLD if hot else UiStyle.GOLD_DARK, 1.0)
				UiStyle.draw_text(self, Vector2(kr.position.x, kr.end.y - 5), "EXPULSER", 9, UiStyle.GOLD_LIGHT, kr.size.x, HORIZONTAL_ALIGNMENT_CENTER, 2)
		MenuKit.draw_seal(self, Vector2(r.end.x - 34, r.get_center().y), 16.0, bool(p.ready))
		UiStyle.draw_text(self, Vector2(r.end.x - 70, r.end.y - 2), "PRÊT" if bool(p.ready) else "", 9, UiStyle.GOLD_LIGHT, 72, HORIZONTAL_ALIGNMENT_CENTER, 2)

	## Raccourcit un texte avec « … » pour qu'il tienne dans `w` pixels.
	func _fit(text: String, font: Font, font_size: int, w: float) -> String:
		while text.length() > 1 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > w:
			text = text.left(text.length() - 2).strip_edges() + "…"
		return text

	func _draw_empty(r: Rect2, lane: String, bots: bool) -> void:
		UiStyle.draw_plate(self, r, Color("1f1a17"), Color("161210"), 6.0, Color(UiStyle.BRONZE, 0.8), 1.0, false, 0.85)
		var c := r.position + Vector2(40, r.size.y * 0.5)
		_draw_blank_medallion(c, 24.0, "")
		if bots:
			UiIcons.draw_emblem(self, "soldier", Rect2(c - Vector2(13, 13), Vector2(26, 26)), Color(UiStyle.MUTED, 0.5))
		UiStyle.draw_text(self, Vector2(r.position.x + 80, r.position.y + 30), "Bot" if bots else "Place libre", 18, Color(UiStyle.MUTED, 0.85), -1, HORIZONTAL_ALIGNMENT_LEFT, 3)
		UiStyle.draw_text(self, Vector2(r.position.x + 80, r.position.y + 52), ("L'IA tiendra la voie du %s" % NetLobby.LANE_NAMES[lane]) if bots else "En attente d'un joueur",
			14, Color(UiStyle.MUTED, 0.6), 300, HORIZONTAL_ALIGNMENT_LEFT, 2, UiStyle.italic())

	func _draw_blank_medallion(c: Vector2, rad: float, mark: String) -> void:
		draw_circle(c, rad + 1.5, UiStyle.INK, true, -1.0, true)
		draw_circle(c, rad, UiStyle.BRONZE.darkened(0.2), true, -1.0, true)
		draw_circle(c, rad - 3.0, UiStyle.IRON_DEEP, true, -1.0, true)
		if mark != "":
			UiStyle.draw_text(self, c + Vector2(-rad, 9), mark, 24, Color(UiStyle.GOLD, 0.6), rad * 2.0, HORIZONTAL_ALIGNMENT_CENTER, 3)
