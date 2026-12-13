class_name MainMenu
extends CanvasLayer
## Menu principal : nom du joueur (mémorisé dans user://settings.cfg), Solo, Jouer en réseau local, Jouer en
## ligne, Paramètres, Quitter. Six pages dans un même écran :
##   - accueil ;
##   - Réseau local : choix entre Héberger et Rejoindre ;
##   - Héberger : format (1 contre 1 à 5 contre 5) et bots en renfort, puis ouverture du salon ;
##   - Rejoindre : parties trouvées sur le réseau local seulement (LanDiscovery), adresse saisie
##     (hôte[:port]), Actualiser ;
##   - En ligne : serveur en ligne (annuaire, mémorisé), salons qu'il annonce et eux seuls, Actualiser, avec
##     l'état de la recherche (aucun serveur, recherche, introuvable, muet, aucun salon) ;
##   - Paramètres : réglages graphiques (GraphicsSettings) volumes de la musique (Music) et des effets (Sfx),
##     appliqués et enregistrés aussitôt.
## Émet `solo_chosen` (choix du héros puis partie solo) ou `lobby_entered` (salon ouvert ou rejoint).
## Une partie lancée en ligne de commande (--host sans --lobby) peut aussi être rejointe : main.gd
## écoute alors Net.connected.

signal solo_chosen
signal lobby_entered

const PANEL_W := 470.0

var _home: Control
var _lan: Control
var _host: Control
var _join: Control
var _online_page: Control
var _settings: Control
var _foot: Label ## pied de page (version) : masqué sur la page Paramètres, trop haute pour lui
var _name: LineEdit
var _status: MenuKit.StatusBanner
var _format: MenuKit.Choice
var _bots: MenuKit.Seal
var _lobby_name: LineEdit
var _list: VBoxContainer ## parties du réseau local
var _empty: Label
var _online_list: VBoxContainer ## salons en ligne
var _online_empty: Label
var _ip: LineEdit
var _online: LineEdit
var _join_btn: OrnateButton
var _connecting := false
var _status_timer := 0.0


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
	_lan = _build_lan()
	col.add_child(_lan)
	_host = _build_host()
	col.add_child(_host)
	_join = _build_join()
	col.add_child(_join)
	_online_page = _build_online()
	col.add_child(_online_page)
	_settings = _build_settings()
	col.add_child(_settings)

	_foot = MenuKit.label("", 14, Color(UiStyle.MUTED, 0.7), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3)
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


## Ouvre directement une page (captures, voir --open=lan|join|host|online|settings).
func open_page(page: String) -> void:
	match page:
		"lan":
			_show(_lan)
		"join":
			_open_join()
		"host":
			_open_host()
		"online":
			_open_online()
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
	for p in [_home, _lan, _host, _join, _online_page, _settings]:
		p.visible = p == page
	_foot.visible = page != _settings
	var where := ""
	if page in [_lan, _host, _join]:
		where = "réseau local  ·  "
	elif page == _online_page:
		where = "en ligne  ·  "
	_foot.text = "Version %s  ·  %sprotocole %s" % [ProjectSettings.get_setting("application/config/version", "dev"), where, Net.PROTOCOL]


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
	box.add_child(MenuKit.button("Jouer en réseau local", func() -> void: _show(_lan), false, 320.0, 48.0))
	box.add_child(MenuKit.button("Jouer en ligne", _open_online, false, 320.0, 48.0))
	box.add_child(MenuKit.button("Paramètres", func() -> void: _show(_settings), false, 320.0, 48.0))
	box.add_child(MenuKit.button("Quitter", func() -> void: get_tree().quit(), false, 320.0, 48.0))
	return pb[0]


func _solo() -> void:
	_status.show_message("")
	solo_chosen.emit()
	queue_free()


# --- Réseau local ------------------------------------------------------------------------

func _build_lan() -> Control:
	var pb := _panel(PANEL_W + 60.0)
	var box: VBoxContainer = pb[1]
	box.add_child(MenuKit.rubric("Jouer en réseau local", PANEL_W - 20.0))
	box.add_child(MenuKit.label("Les joueurs d'un même réseau (maison, salle, bureau).", 17, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	box.add_child(MenuKit.spacer(4))
	box.add_child(MenuKit.button("Héberger", _open_host, true, 320.0, 52.0))
	box.add_child(MenuKit.label("Ouvrir un salon sur cette machine.", 15, Color(UiStyle.MUTED, 0.8), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	box.add_child(MenuKit.button("Rejoindre", _open_join, false, 320.0, 48.0))
	box.add_child(MenuKit.label("Choisir une partie trouvée sur le réseau, ou saisir son adresse.", 15, Color(UiStyle.MUTED, 0.8), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	box.add_child(MenuKit.divider(300.0, Color(UiStyle.GOLD_DARK, 0.9)))
	box.add_child(MenuKit.button("Retour", func() -> void: _show(_home), false, 320.0, 46.0))
	return pb[0]


# --- Héberger ----------------------------------------------------------------------------

func _build_host() -> Control:
	var pb := _panel(PANEL_W + 60.0)
	var box: VBoxContainer = pb[1]
	box.add_child(MenuKit.rubric("Héberger une partie", PANEL_W - 20.0))
	box.add_child(MenuKit.label("Nom du salon", 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	_lobby_name = MenuKit.field("", 360.0)
	_lobby_name.max_length = 32
	_lobby_name.text = _stored_lobby_name()
	box.add_child(_lobby_name)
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
	box.add_child(MenuKit.button("Retour", func() -> void: _show(_lan), false, 320.0, 46.0))
	return pb[0]


func _open_host() -> void:
	_lobby_name.placeholder_text = "Salon de %s" % (_name.text.strip_edges() if _name.text.strip_edges() != "" else Net.player_name)
	_show(_host)


func _open_lobby() -> void:
	var lname := _lobby_name.text.strip_edges().left(32)
	_store_lobby_name(lname)
	if Net.host_lobby(_format.index + 1, _bots.button_pressed, lname) != OK:
		_status.show_message(Net.last_error if Net.last_error != "" else "Impossible d'héberger", true)
		return
	lobby_entered.emit()
	queue_free()


## Dernier nom de salon choisi (user://settings.cfg, section « host »).
func _stored_lobby_name() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) != OK:
		return ""
	return String(cfg.get_value("host", "lobby_name", "")).strip_edges().left(32)


func _store_lobby_name(n: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH)
	cfg.set_value("host", "lobby_name", n)
	cfg.save(Net.SETTINGS_PATH)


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
	var lst := _game_list(box, 262.0, "Recherche des parties du réseau local…")
	_list = lst[0]
	_empty = lst[1]

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_field_label("Adresse"))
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


## Cadre à défilement d'une liste de parties ; renvoie [liste, libellé affiché quand elle est vide].
func _game_list(box: VBoxContainer, height: float, waiting: String) -> Array:
	var frame := PanelContainer.new()
	var sb := UiStyle.flat_box(Color(UiStyle.IRON_DEEP, 0.7), Color(UiStyle.BRONZE, 0.7), 10, 10)
	sb.shadow_size = 0
	frame.add_theme_stylebox_override("panel", sb)
	frame.custom_minimum_size = Vector2(700, height)
	box.add_child(frame)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	var empty := MenuKit.label(waiting, 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3)
	empty.custom_minimum_size = Vector2(680, height - 32.0)
	empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(empty)
	return [list, empty]


## Libellé d'un champ (largeur commune : champs alignés d'une ligne à l'autre).
func _field_label(text: String) -> Label:
	var l := MenuKit.label(text, 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_RIGHT, 3)
	l.custom_minimum_size.x = 150.0
	return l


func _open_join() -> void:
	_show(_join)
	Net.discovery.start_browse(LanDiscovery.Where.LAN)
	_refresh_list()


# --- En ligne ------------------------------------------------------------------------------

func _build_online() -> Control:
	var pb := _panel(780.0)
	var box: VBoxContainer = pb[1]
	box.add_child(MenuKit.rubric("Salons en ligne", 700.0))
	var lst := _game_list(box, 262.0, "")
	_online_list = lst[0]
	_online_empty = lst[1]

	# Serveur en ligne (annuaire des salons) : validé par Entrée ou par le bouton, relance la recherche.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_field_label("Serveur en ligne"))
	_online = MenuKit.field("jeu.exemple.com", 280.0)
	_online.text = Net.discovery.online_server
	_online.max_length = 260
	_online.text_submitted.connect(func(_t: String) -> void: _set_online())
	row.add_child(_online)
	row.add_child(MenuKit.button("Valider", _set_online, true, 200.0, 46.0))
	box.add_child(row)
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 14)
	row2.add_child(MenuKit.button("Actualiser", _on_refresh, false, 240.0, 46.0))
	row2.add_child(MenuKit.button("Retour", _close_online, false, 240.0, 46.0))
	box.add_child(row2)
	return pb[0]


func _open_online() -> void:
	_show(_online_page)
	_online.text = Net.discovery.online_server
	Net.discovery.start_browse(LanDiscovery.Where.ONLINE)
	_refresh_list()


func _set_online() -> void:
	var addr := _online.text.strip_edges()
	_online.text = addr
	_status.show_message("")
	Net.discovery.set_online_server(addr)
	Net.discovery.start_browse(LanDiscovery.Where.ONLINE)
	_refresh_list()


func _close_online() -> void:
	Net.discovery.stop()
	if _connecting:
		Net.shutdown()
		_connecting = false
	_status.show_message("")
	_show(_home)


## Message de la liste en ligne vide, selon l'état de la recherche.
func _online_message() -> String:
	var server := Net.discovery.online_server
	match Net.discovery.online_status():
		"none":
			return "Saisissez l'adresse du serveur en ligne ci-dessous, puis Valider."
		"not_found":
			return "Serveur introuvable : %s\nVérifiez l'adresse saisie." % server
		"silent":
			return "Le serveur %s ne répond pas.\nVérifiez l'adresse et le port, ou réessayez plus tard." % server
		"empty":
			return "Aucun salon ouvert sur %s pour l'instant." % server
	return "Recherche des salons sur %s…" % server


func _process(delta: float) -> void:
	# l'état de la recherche en ligne change sans nouvelle réponse (serveur muet, nom introuvable)
	if _online_page == null or not _online_page.visible:
		return
	_status_timer -= delta
	if _status_timer <= 0.0:
		_status_timer = 0.25
		_online_empty.text = _online_message()


func _on_refresh() -> void:
	Net.discovery.refresh()
	_refresh_list()


func _close_join() -> void:
	Net.discovery.stop()
	if _connecting:
		Net.shutdown()
		_connecting = false
	_status.show_message("")
	_show(_lan)


## Liste de la page affichée (réseau local ou en ligne) refaite d'après Net.discovery.games.
func _refresh_list() -> void:
	if _list == null or _online_list == null:
		return
	var online := _online_page.visible
	var list := _online_list if online else _list
	var empty := _online_empty if online else _empty
	for c in list.get_children():
		if c != empty:
			list.remove_child(c)
			c.queue_free()
	var games: Dictionary = Net.discovery.games
	empty.visible = games.is_empty()
	if online:
		empty.text = _online_message()
	var keys := games.keys()
	keys.sort()
	for k in keys:
		var row := GameRow.new(games[k])
		row.pressed.connect(_join_game.bind(games[k]))
		list.add_child(row)


func _join_game(g: Dictionary) -> void:
	if String(g.version) != Net.PROTOCOL:
		_status.show_message("Version différente : la partie utilise %s" % String(g.version), true)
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
		_status.show_message("Salon injoignable" if _online_page.visible else "Hôte injoignable", true)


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
		var host := String(g.get("host", ""))
		if not bool(g.get("online", false)) and host != "" and host != String(g.name):
			sub += "  ·  hôte : %s" % (host if host.length() <= 16 else host.left(15) + "…")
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
