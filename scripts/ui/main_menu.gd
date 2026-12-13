class_name MainMenu
extends CanvasLayer
## Menu principal : nom du joueur (mémorisé dans user://settings.cfg), Solo, Héberger, Rejoindre,
## Paramètres, Quitter. Quatre pages dans un même écran :
##   - accueil ;
##   - Héberger : format (1 contre 1 à 5 contre 5) et bots en renfort, puis ouverture du salon ;
##   - Rejoindre : parties trouvées sur le réseau local (LanDiscovery), adresse IP saisie, Actualiser ;
##   - Paramètres : réglages graphiques (GraphicsSettings) volumes de la musique (Music) et des effets (Sfx),
##     appliqués et enregistrés aussitôt.
## Émet `solo_chosen` (choix du héros puis partie solo) ou `lobby_entered` (salon ouvert ou rejoint).
## Une partie lancée en ligne de commande (--host sans --lobby) peut aussi être rejointe : main.gd
## écoute alors Net.connected.

signal solo_chosen
signal lobby_entered

const PANEL_W := 470.0

var _home: Control
var _host: Control
var _join: Control
var _settings: Control
var _foot: Label ## pied de page (version) : masqué sur la page Paramètres, trop haute pour lui
var _name: LineEdit
var _status: MenuKit.StatusBanner
var _format: MenuKit.Choice
var _bots: MenuKit.Seal
var _list: VBoxContainer
var _empty: Label
var _ip: LineEdit
var _join_btn: OrnateButton
var _connecting := false


func _ready() -> void:
	layer = 10
	HeroPortraits.prepare(self)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	add_child(root)
	root.add_child(MenuBackdrop.new())

	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	root.add_child(col)

	var header := Control.new()
	header.custom_minimum_size = Vector2(900, 150)
	header.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.draw.connect(_draw_header.bind(header))
	col.add_child(header)

	_status = MenuKit.StatusBanner.new(PANEL_W + 160.0)
	col.add_child(_status)

	_home = _build_home()
	col.add_child(_home)
	_host = _build_host()
	col.add_child(_host)
	_join = _build_join()
	col.add_child(_join)
	_settings = _build_settings()
	col.add_child(_settings)

	_foot = MenuKit.label("Version %s  ·  réseau local  ·  protocole %s" % [ProjectSettings.get_setting("application/config/version", "dev"), Net.PROTOCOL], 14, Color(UiStyle.MUTED, 0.7), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3)
	_foot.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_foot.offset_top = -62
	_foot.offset_left = -300
	_foot.offset_right = 300
	root.add_child(_foot)

	Net.connection_failed.connect(_on_failed)
	Net.lobby_joined.connect(_on_lobby_joined)
	Net.discovery.games_changed.connect(_refresh_list)
	_show(_home)
	if Net.last_error != "":
		_status.show_message(Net.last_error, true)
		Net.last_error = ""


func _exit_tree() -> void:
	if not Net.is_host_online():
		Net.discovery.stop()


## Ouvre directement une page (« join » pour les captures, voir --open=join).
func open_page(page: String) -> void:
	match page:
		"join":
			_open_join()
		"host":
			_show(_host)
		"settings":
			_show(_settings)


func _draw_header(h: Control) -> void:
	var w := h.size.x
	UiStyle.draw_text(h, Vector2(0, 26), "UN DONJON À ABATTRE  ·  TROIS VOIES POUR Y PARVENIR", 14, UiStyle.MUTED, w, HORIZONTAL_ALIGNMENT_CENTER, 3)
	UiStyle.draw_text(h, Vector2(0, 104), "Trois Voies", 76, UiStyle.GOLD, w, HORIZONTAL_ALIGNMENT_CENTER, 9, UiStyle.title())
	UiStyle.draw_divider(h, Vector2(w * 0.5, 134), 260.0, UiStyle.GOLD, 6.0)
	UiStyle.draw_crossed_swords(h, Vector2(w * 0.5 - 300.0, 78), 16.0, UiStyle.GOLD_LIGHT)
	UiStyle.draw_crossed_swords(h, Vector2(w * 0.5 + 300.0, 78), 16.0, UiStyle.GOLD_LIGHT)


func _panel(width: float) -> Array:
	var holder := CenterContainer.new()
	var panel := OrnatePanel.new(false, 40)
	panel.custom_minimum_size.x = width
	holder.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return [holder, box]


func _show(page: Control) -> void:
	for p in [_home, _host, _join, _settings]:
		p.visible = p == page
	_foot.visible = page != _settings


# --- Accueil ---------------------------------------------------------------------------

func _build_home() -> Control:
	var pb := _panel(PANEL_W)
	var box: VBoxContainer = pb[1]
	box.add_child(MenuKit.rubric("Votre nom", PANEL_W - 80.0))
	_name = MenuKit.field("Nom du joueur", 320.0)
	_name.text = Net.player_name
	_name.max_length = 24
	_name.text_changed.connect(func(t: String) -> void: Net.set_player_name(t))
	box.add_child(_name)
	box.add_child(MenuKit.divider(300.0, Color(UiStyle.GOLD_DARK, 0.9)))
	box.add_child(MenuKit.button("Solo", _solo, true, 320.0, 52.0))
	box.add_child(MenuKit.button("Héberger", func() -> void: _show(_host), false, 320.0, 48.0))
	box.add_child(MenuKit.button("Rejoindre", _open_join, false, 320.0, 48.0))
	box.add_child(MenuKit.button("Paramètres", func() -> void: _show(_settings), false, 320.0, 48.0))
	box.add_child(MenuKit.button("Quitter", func() -> void: get_tree().quit(), false, 320.0, 48.0))
	return pb[0]


func _solo() -> void:
	_status.show_message("")
	solo_chosen.emit()
	queue_free()


# --- Héberger ----------------------------------------------------------------------------

func _build_host() -> Control:
	var pb := _panel(PANEL_W + 60.0)
	var box: VBoxContainer = pb[1]
	box.add_child(MenuKit.rubric("Héberger une partie", PANEL_W - 20.0))
	var sub := MenuKit.label("Format de la bataille (joueurs par équipe)", 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3)
	box.add_child(sub)
	_format = MenuKit.Choice.new(["1v1", "2v2", "3v3", "4v4", "5v5"], clampi(Net.lobby.team_size, 1, 5) - 1)
	box.add_child(_format)
	box.add_child(MenuKit.spacer(4))
	var c := CenterContainer.new()
	_bots = MenuKit.Seal.new("Compléter les équipes avec des bots", Net.fill_bots)
	c.add_child(_bots)
	box.add_child(c)
	var hint := MenuKit.label("Les places libres sont tenues par l'IA.", 15, Color(UiStyle.MUTED, 0.8), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3)
	_bots.toggled.connect(func(on: bool) -> void:
		hint.text = "Les places libres sont tenues par l'IA." if on else "Seuls les humains combattent (équipes inégales possibles).")
	box.add_child(hint)
	box.add_child(MenuKit.divider(300.0, Color(UiStyle.GOLD_DARK, 0.9)))
	box.add_child(MenuKit.button("Ouvrir le salon", _open_lobby, true, 320.0, 52.0))
	box.add_child(MenuKit.button("Retour", func() -> void: _show(_home), false, 320.0, 46.0))
	return pb[0]


func _open_lobby() -> void:
	if Net.host_lobby(_format.index + 1, _bots.button_pressed) != OK:
		_status.show_message(Net.last_error if Net.last_error != "" else "Impossible d'héberger", true)
		return
	lobby_entered.emit()
	queue_free()


# --- Paramètres ----------------------------------------------------------------------------

func _build_settings() -> Control:
	GraphicsSettings.load_settings()
	var pb := _panel(PANEL_W + 60.0)
	var box: VBoxContainer = pb[1]
	box.add_theme_constant_override("separation", 7) # page longue : rangs resserrés
	box.add_child(MenuKit.rubric("Paramètres graphiques", PANEL_W - 20.0))
	_setting_row(box, "Images par seconde (au plus)", GraphicsSettings.FPS_LABELS, GraphicsSettings.fps, "fps")
	_setting_row(box, "Anticrénelage", GraphicsSettings.MSAA_LABELS, GraphicsSettings.msaa, "msaa")
	_setting_row(box, "Qualité des ombres", GraphicsSettings.SHADOW_LABELS, GraphicsSettings.shadows, "shadows")
	box.add_child(MenuKit.spacer(4))
	var c := CenterContainer.new()
	var sync := MenuKit.Seal.new("Synchronisation verticale", GraphicsSettings.vsync)
	sync.toggled.connect(func(on: bool) -> void: GraphicsSettings.change("vsync", on, get_viewport()))
	c.add_child(sync)
	box.add_child(c)
	box.add_child(MenuKit.label("Moins d'images et des ombres plus basses ménagent la batterie.", 15, Color(UiStyle.MUTED, 0.8), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	box.add_child(MenuKit.rubric("Musique", PANEL_W - 20.0))
	var music := MenuKit.Choice.new(Music.VOLUME_LABELS, Music.volume)
	music.selected.connect(Music.set_volume)
	box.add_child(music)
	box.add_child(MenuKit.rubric("Effets sonores", PANEL_W - 20.0))
	var sfx := MenuKit.Choice.new(Sfx.VOLUME_LABELS, Sfx.volume)
	sfx.selected.connect(Sfx.set_volume)
	box.add_child(sfx)
	box.add_child(MenuKit.divider(300.0, Color(UiStyle.GOLD_DARK, 0.9)))
	box.add_child(MenuKit.button("Retour", func() -> void: _show(_home), false, 320.0, 46.0))
	return pb[0]


func _setting_row(box: VBoxContainer, title: String, labels: Array, current: int, key: String) -> void:
	box.add_child(MenuKit.label(title, 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	var choice := MenuKit.Choice.new(labels, current)
	choice.selected.connect(func(k: int) -> void: GraphicsSettings.change(key, k, get_viewport()))
	box.add_child(choice)


# --- Rejoindre -----------------------------------------------------------------------------

func _build_join() -> Control:
	var pb := _panel(780.0)
	var box: VBoxContainer = pb[1]
	box.add_child(MenuKit.rubric("Parties du réseau local", 700.0))
	var frame := PanelContainer.new()
	var sb := UiStyle.flat_box(Color(UiStyle.IRON_DEEP, 0.7), Color(UiStyle.BRONZE, 0.7), 10, 10)
	sb.shadow_size = 0
	frame.add_theme_stylebox_override("panel", sb)
	frame.custom_minimum_size = Vector2(700, 262)
	box.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	_empty = MenuKit.label("Recherche des parties en cours…", 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3)
	_empty.custom_minimum_size = Vector2(680, 230)
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_list.add_child(_empty)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(MenuKit.label("Adresse", 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_LEFT, 3))
	_ip = MenuKit.field("192.168.1.20", 280.0)
	_ip.text_submitted.connect(func(_t: String) -> void: _join_ip())
	row.add_child(_ip)
	_join_btn = MenuKit.button("Rejoindre", _join_ip, true, 200.0, 46.0)
	row.add_child(_join_btn)
	box.add_child(row)
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 14)
	row2.add_child(MenuKit.button("Actualiser", _on_refresh, false, 240.0, 46.0))
	row2.add_child(MenuKit.button("Retour", _close_join, false, 240.0, 46.0))
	box.add_child(row2)
	return pb[0]


func _open_join() -> void:
	_show(_join)
	Net.discovery.start_browse()
	_refresh_list()


func _on_refresh() -> void:
	Net.discovery.refresh()
	_refresh_list()


func _close_join() -> void:
	Net.discovery.stop()
	if _connecting:
		Net.shutdown()
		_connecting = false
	_status.show_message("")
	_show(_home)


func _refresh_list() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		if c != _empty:
			_list.remove_child(c)
			c.queue_free()
	var games: Dictionary = Net.discovery.games
	_empty.visible = games.is_empty()
	var keys := games.keys()
	keys.sort()
	for k in keys:
		var row := GameRow.new(games[k])
		row.pressed.connect(_join_game.bind(games[k]))
		_list.add_child(row)


func _join_game(g: Dictionary) -> void:
	if String(g.version) != Net.PROTOCOL:
		_status.show_message("Version différente : l'hôte utilise %s" % String(g.version), true)
		return
	_connect(String(g.address), int(g.port))


func _join_ip() -> void:
	var addr := _ip.text.strip_edges()
	if addr == "":
		_status.show_message("Saisissez l'adresse IP de l'hôte", true)
		return
	var at_port := Net.DEFAULT_PORT
	if ":" in addr:
		at_port = addr.get_slice(":", 1).to_int()
		addr = addr.get_slice(":", 0)
	_connect(addr, at_port)


func _connect(addr: String, at_port: int) -> void:
	Net.set_player_name(_name.text)
	_status.show_message("Connexion à %s…" % addr)
	_connecting = true
	if Net.join(addr, at_port) != OK:
		_connecting = false
		_status.show_message("Hôte injoignable", true)


func _on_failed(reason: String) -> void:
	_connecting = false
	if is_instance_valid(_status):
		_status.show_message(reason, true)


func _on_lobby_joined() -> void:
	_connecting = false
	Net.discovery.stop()
	lobby_entered.emit()
	queue_free()


## Ligne d'une partie trouvée : nom de l'hôte, état, places, version et ping.
class GameRow extends BaseButton:
	var g: Dictionary

	func _init(game: Dictionary) -> void:
		g = game
		custom_minimum_size = Vector2(676, 62)
		focus_mode = Control.FOCUS_NONE
		disabled = int(g.players) >= int(g.slots) or String(g.phase) != "salon"

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var hover := is_hovered() and not disabled
		var top := Color("3e322a") if hover else Color("2c241f")
		UiStyle.draw_plate(self, r, top, UiStyle.LEATHER_DEEP, 6.0, UiStyle.GOLD_LIGHT if hover else UiStyle.GOLD_DARK, 2.0, false)
		var bad_version := String(g.version) != Net.PROTOCOL
		UiStyle.draw_shield(self, Rect2(14, 12, 30, 38), UiStyle.ROYAL.darkened(0.1), UiStyle.GOLD, 2.0)
		UiStyle.draw_crossed_swords(self, Vector2(29, 28), 8.0, UiStyle.GOLD_LIGHT)
		UiStyle.draw_text(self, Vector2(58, 28), String(g.name), 21, UiStyle.GOLD_LIGHT if hover else UiStyle.GOLD, 300, HORIZONTAL_ALIGNMENT_LEFT, 3)
		var sub := "%s  ·  %d contre %d" % ["Salon ouvert" if String(g.phase) == "salon" else "Partie en cours", int(g.format), int(g.format)]
		if bad_version:
			sub = "Version différente (%s)" % String(g.version)
		UiStyle.draw_text(self, Vector2(58, 50), sub, 15, UiStyle.RED if bad_version else UiStyle.MUTED, 320, HORIZONTAL_ALIGNMENT_LEFT, 2, UiStyle.italic())
		var full := int(g.players) >= int(g.slots)
		UiStyle.draw_text(self, Vector2(380, 39), "%d / %d" % [int(g.players), int(g.slots)], 22, UiStyle.RED if full else UiStyle.CREAM, 90,
			HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.numeric())
		UiStyle.draw_text(self, Vector2(380, 54), "PLEINE" if full else "PLACES", 10, UiStyle.MUTED, 90, HORIZONTAL_ALIGNMENT_CENTER, 2)
		MenuKit.draw_ping(self, Vector2(500, 40), int(g.ping), 15)
		if not disabled:
			UiStyle.draw_text(self, Vector2(size.x - 130, 38), "REJOINDRE", 13, UiStyle.GOLD_LIGHT if hover else Color(UiStyle.GOLD, 0.7), 110,
				HORIZONTAL_ALIGNMENT_RIGHT, 3)
