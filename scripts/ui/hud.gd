class_name Hud
extends CanvasLayer
## Interface : barres de vie, bandeau héraldique, panneau du héros, mini-carte, boutique,
## annonces, menu de pause et écran de fin de partie. Style : voir UiStyle.

var health_bars: HealthBars
var hero_panel: HeroPanel
var minimap: Minimap
var shop: ShopPanel
var top_banner: TopBanner
var feed: VBoxContainer
var announce_label: Label
var death_screen: DeathScreen
var game_over_panel: Control
var game_over_title: Label
var game_over_subtitle: Label
var game_over_stats: HBoxContainer
var pause_panel: Control
var settings_panel: Control ## réglages d'image et de son, ouverts depuis le menu Échap
var kill_feedback: KillFeedback
var chat: ChatBox = null
var vote_panel: Control = null
var lost_panel: Control = null
var game_over_table: Control
var pause_banner: Control = null
var _pause_title: Label
var _pause_sub: Label
var _pause_resume_btn: OrnateButton
var _pause_btn: OrnateButton = null
var _request_panel: Control = null
var _request_label: Label
var _request_peer := 0
var _lost_status: Label = null
var _stats_label: Label = null

var _vote := {}
var _vote_seen := 0.0
var _vote_label: Label
var _vote_buttons: HBoxContainer

var _game_over_won := false

const TeamRosterScript := preload("res://scripts/ui/team_roster.gd")
var roster_blue: Control
var roster_red: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	HeroPortraits.prepare(self)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiStyle.theme() # le thème de la fenêtre ne traverse pas un CanvasLayer
	add_child(root)

	health_bars = HealthBars.new()
	health_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(health_bars)

	# Bandeau du chronomètre et du score
	top_banner = TopBanner.new()
	_place(top_banner, 0.5, 0.0, -TopBanner.BANNER_SIZE.x / 2.0, 0, TopBanner.BANNER_SIZE.x / 2.0, TopBanner.BANNER_SIZE.y)
	root.add_child(top_banner)

	feed = VBoxContainer.new()
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	feed.add_theme_constant_override("separation", 1)
	_place_rect(feed, 1.0, 0.0, 1.0, 0.0, -620, 12, -18, 300)
	root.add_child(feed)

	announce_label = _label(27)
	announce_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	announce_label.modulate.a = 0.0
	_place(announce_label, 0.5, 0.2, -600, 0, 600, 50)
	root.add_child(announce_label)

	# Écran de mort : son voile grise la partie sous tout le reste du HUD
	death_screen = DeathScreen.new()
	death_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(death_screen)
	root.add_child(death_screen.veil)
	root.move_child(death_screen.veil, 0)

	hero_panel = HeroPanel.new()
	_place_rect(hero_panel, 0.5, 1.0, 0.5, 1.0, -HeroPanel.PANEL_SIZE.x / 2.0, -HeroPanel.PANEL_SIZE.y - 10.0, HeroPanel.PANEL_SIZE.x / 2.0, -10)
	hero_panel.shop_requested.connect(_toggle_shop)
	root.add_child(hero_panel)

	minimap = Minimap.new()
	_place_rect(minimap, 1.0, 1.0, 1.0, 1.0, -246, -246, -18, -18)
	root.add_child(minimap)

	var help := Label.new()
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.visible = false
	help.label_settings = UiStyle.label_settings(15, Color(0.86, 0.8, 0.66), 4, UiStyle.body())
	help.label_settings.line_spacing = 0.0
	help.text = "Clic droit : se déplacer / attaquer   ·   Clic gauche : attaquer la cible\n%s %s %s %s : viser un sort, clic gauche pour lancer (clic droit / Échap : annuler)\nCtrl + %s %s %s %s : apprendre un sort   ·   Ctrl + %s : bonus d'attributs (ou clic sur le +)\n%s : attaque-déplacement   ·   %s : stop   ·   %s : rappel   ·   %s : boutique   ·   1 à 6 : objets\nEspace : recentrer   ·   %s : verrouiller la caméra   ·   Molette : zoom\nCmd + clic gauche : signal à l'équipe   ·   Entrée : message à l'équipe (Maj + Entrée : à tous)\nF11 : plein écran   ·   Échap : menu" % [
		HeroPanel.key_label(KEY_Q), HeroPanel.key_label(KEY_W), HeroPanel.key_label(KEY_E), HeroPanel.key_label(KEY_R),
		HeroPanel.key_label(KEY_Q), HeroPanel.key_label(KEY_W), HeroPanel.key_label(KEY_E), HeroPanel.key_label(KEY_R),
		HeroPanel.key_label(KEY_T),
		HeroPanel.key_label(KEY_A), HeroPanel.key_label(KEY_S), HeroPanel.key_label(KEY_B), HeroPanel.key_label(KEY_P),
		HeroPanel.key_label(KEY_Y)]
	_place_rect(help, 0.0, 0.0, 0.0, 0.0, 16, 10, 560, 130)
	root.add_child(help)

	# Héros de chaque équipe, en colonne : bleue en haut à gauche, rouge en haut à droite
	roster_blue = TeamRosterScript.new()
	roster_blue.team = Game.BLUE
	_place_rect(roster_blue, 0.0, 0.0, 0.0, 0.0, 14, 12, 14 + TeamRosterScript.WIDTH, 300)
	root.add_child(roster_blue)
	roster_red = TeamRosterScript.new()
	roster_red.team = Game.RED
	roster_red.mirrored = true
	_place_rect(roster_red, 1.0, 0.0, 1.0, 0.0, -14 - TeamRosterScript.WIDTH, 12, -14, 300)
	root.add_child(roster_red)

	shop = ShopPanel.new()
	shop.visible = false
	_place_rect(shop, 0.5, 0.5, 0.5, 0.5, -ShopPanel.PANEL_SIZE.x / 2.0, -ShopPanel.PANEL_SIZE.y / 2.0 - 50.0, ShopPanel.PANEL_SIZE.x / 2.0, ShopPanel.PANEL_SIZE.y / 2.0 - 50.0)
	shop.close_requested.connect(func() -> void: shop.visible = false)
	root.add_child(shop)

	kill_feedback = KillFeedback.new()
	kill_feedback.set_anchors_preset(Control.PRESET_FULL_RECT)
	kill_feedback.hero_panel = hero_panel
	root.add_child(kill_feedback)

	# discussion, en bas à gauche (en solo aussi : messages des bots, signaux)
	chat = ChatBox.new(true)
	_place_rect(chat, 0.0, 1.0, 0.0, 1.0, 16, -330, 520, -60)
	root.add_child(chat)
	if Net.is_online():
		_build_online(root)
	_build_game_over(root)
	_build_pause_menu(root)

	Game.hero_killed.connect(_on_hero_killed)
	Game.announcement.connect(announce)
	Game.game_over.connect(_on_game_over)
	announce("Aux armes ! Les sbires arrivent dans quelques secondes.", UiStyle.GOLD_LIGHT)


func _label(font_size: int, color := UiStyle.CREAM, f: Font = null) -> Label:
	var l := Label.new()
	l.label_settings = UiStyle.label_settings(font_size, color, 5, f)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Place un contrôle par rapport à un point d'ancrage unique.
func _place(c: Control, ax: float, ay: float, l: float, t: float, r: float, b: float) -> void:
	_place_rect(c, ax, ay, ax, ay, l, t, r, b)


func _place_rect(c: Control, al: float, at: float, ar: float, ab: float, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _button(text: String, action: Callable, primary := false) -> OrnateButton:
	var btn := OrnateButton.new(text, primary)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(action)
	return btn


## Filet orné centré, à glisser entre deux éléments d'un menu.
func _divider(width: float, color := UiStyle.GOLD, height := 18.0) -> Control:
	var d := Control.new()
	d.custom_minimum_size = Vector2(width, height)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d.draw.connect(func() -> void: UiStyle.draw_divider(d, d.size * 0.5, width * 0.5, color, 5.0))
	return d


## Écran modal : voile sombre plein écran et panneau orné centré. Renvoie la colonne du contenu.
func _modal(holder: Control, min_width: float) -> VBoxContainer:
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.visible = false
	# voile : assombrit la partie et en estompe les bords
	holder.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, holder.size)
		holder.draw_rect(r, Color(0.04, 0.03, 0.02, 0.62))
		UiStyle.draw_edge_shade(holder, r, 260.0, Color(0, 0, 0, 0.55)))
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)
	var panel := OrnatePanel.new(false, 44)
	panel.custom_minimum_size.x = min_width
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	return box


## Menu affiché par Échap : met le jeu en pause.
func _build_pause_menu(root: Control) -> void:
	pause_panel = Control.new()
	var box := _modal(pause_panel, 420.0)
	var title := _label(44, UiStyle.GOLD, UiStyle.title())
	title.text = "Pause"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label(18, UiStyle.MUTED, UiStyle.italic())
	sub.text = "La bataille retient son souffle"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(_divider(300.0))
	box.add_child(_button("Reprendre", close_pause_menu, true))
	if Net.is_online():
		# Pause pour tous (hôte) ou demande de pause (client) : décision 5 du plan.
		_pause_btn = _button("Pause pour tous" if Net.is_host_online() else "Demander une pause", _toggle_global_pause)
		box.add_child(_pause_btn)
	box.add_child(_button("Plein écran / fenêtre", Game.toggle_fullscreen))
	box.add_child(_button("Paramètres", open_settings))
	box.add_child(_button("Proposer l'abandon" if Net.is_online() else "Abandonner la partie", _surrender))
	box.add_child(_button("Menu principal", _to_menu))
	box.add_child(_button("Quitter le jeu", _quit))
	root.add_child(pause_panel)

	settings_panel = Control.new()
	var sbox := _modal(settings_panel, 520.0)
	sbox.add_theme_constant_override("separation", 7)
	SettingsPanel.build(sbox, 460.0, settings_panel)
	sbox.add_child(_divider(300.0, UiStyle.GOLD_DARK))
	sbox.add_child(_button("Retour", close_settings, true))
	root.add_child(settings_panel)


func open_pause_menu() -> void:
	shop.visible = false
	pause_panel.visible = true
	_update_pause_button()
	# En réseau, Échap n'arrête pas le jeu (la partie continue chez les autres).
	if not Net.is_online():
		get_tree().paused = true


## Réglages d'image et de son, par-dessus le menu Échap (la partie reste en pause).
func open_settings() -> void:
	pause_panel.visible = false
	settings_panel.visible = true


## Retour des réglages au menu Échap.
func close_settings() -> void:
	settings_panel.visible = false
	pause_panel.visible = true


func close_pause_menu() -> void:
	pause_panel.visible = false
	settings_panel.visible = false
	if not Net.is_online():
		get_tree().paused = false


func _update_pause_button() -> void:
	if _pause_btn == null:
		return
	var paused := Net.is_paused()
	if Net.is_host_online():
		_pause_btn.label = "Reprendre la partie" if paused else "Pause pour tous"
		_pause_btn.disabled = false
	else:
		var mine := int(Net.pause.get("peer", 0)) == Net.local_peer_id()
		_pause_btn.label = "Demander la reprise" if paused else "Demander une pause"
		_pause_btn.disabled = paused and not mine and not _host_away()
	_pause_btn.queue_redraw()


## Client : l'hôte n'a pas de joueur (serveur, --dedicated) ; aucun héros ne lui obéit. Il accorde
## alors toute demande de pause et chacun peut demander la reprise (voir Net._c_resume_request).
func _host_away() -> bool:
	if not Net.is_client():
		return false
	for h in Game.heroes:
		if is_instance_valid(h) and h.controller_peer == 1:
			return false
	return true


func _toggle_global_pause() -> void:
	if Net.is_paused():
		Net.request_resume()
	else:
		Net.request_pause()
		if Net.is_client() and not _host_away():
			announce("Demande de pause envoyée à l'hôte", UiStyle.GOLD_LIGHT)
	close_pause_menu()


func _surrender() -> void:
	close_pause_menu()
	if Net.is_online():
		# en réseau : vote de l'équipe (majorité des joueurs humains)
		Net.lobby.vote_surrender(true)
		return
	var p := Game.local_hero
	var team := p.team if p != null else Game.BLUE
	Game.end_game(Game.RED if team == Game.BLUE else Game.BLUE)


func _quit() -> void:
	get_tree().quit()


## Retour au menu principal (en réseau : quitte la partie ; un bot reprend le héros).
func _to_menu() -> void:
	if Net.is_online():
		Net.leave()
	else:
		Net.go_to_menu()


func _toggle_shop() -> void:
	if not Game.ended and not pause_panel.visible and not settings_panel.visible:
		shop.visible = not shop.visible


func _build_game_over(root: Control) -> void:
	game_over_panel = Control.new()
	var box := _modal(game_over_panel, 660.0)
	# portrait du héros en médaillon (grisé en cas de défaite), entre deux filets
	var crest := Control.new()
	crest.custom_minimum_size = Vector2(560, 112)
	HeroPortraits.setup_canvas(crest)
	crest.draw.connect(func() -> void:
		var p := Game.local_hero
		if p == null:
			return
		var c := crest.size * 0.5
		var metal := UiStyle.GOLD if _game_over_won else UiStyle.IRON_LIGHT.lightened(0.25)
		var id := UiIcons.hero_id(p)
		HeroPortraits.draw_medallion(crest, id, p.team, c, 64.0, p.color, metal, not _game_over_won)
		HeroPortraits.draw_badge(crest, id, c + Vector2(47, 46), 30.0, p.color.darkened(0.4) if _game_over_won else Color(0.25, 0.23, 0.22), metal)
		for sgn in [-1.0, 1.0]:
			UiStyle.draw_divider(crest, Vector2(c.x + sgn * 190.0, c.y), 110.0, metal, 5.0))
	box.add_child(crest)
	game_over_title = _label(68, UiStyle.GOLD, UiStyle.title())
	game_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(game_over_title)
	game_over_subtitle = _label(20, UiStyle.MUTED, UiStyle.italic())
	game_over_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(game_over_subtitle)
	box.add_child(_divider(420.0))
	game_over_stats = HBoxContainer.new()
	game_over_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	game_over_stats.add_theme_constant_override("separation", 44)
	box.add_child(game_over_stats)
	# tableau de tous les héros (deux équipes)
	game_over_table = Control.new()
	game_over_table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroPortraits.setup_canvas(game_over_table)
	game_over_table.draw.connect(_draw_table)
	box.add_child(game_over_table)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	box.add_child(gap)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var again := _button("Rejouer" if not Net.is_online() else "Retour au salon", _restart, true)
	again.custom_minimum_size.x = 300
	row.add_child(again)
	row.add_child(_button("Menu principal", _to_menu))
	row.add_child(_button("Quitter le jeu", _quit))
	box.add_child(row)
	root.add_child(game_over_panel)


## Une colonne du bilan de fin de partie : valeur en grand, légende dessous.
func _stat_block(value: String, caption: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	var a := _label(30, UiStyle.CREAM, UiStyle.numeric())
	a.text = value
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(a)
	var b := _label(17, UiStyle.MUTED, UiStyle.italic())
	b.label_settings.outline_size = 3
	b.text = caption
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(b)
	return v


func _process(_delta: float) -> void:
	if pause_banner != null and pause_banner.visible:
		_update_pause_banner()
	if _stats_label != null:
		_stats_label.text = Net.stats_text
	if vote_panel != null and vote_panel.visible:
		_update_vote_label()
		if Game.ended:
			vote_panel.visible = false
	# le fil des annonces se range sous la liste de l'équipe rouge
	feed.offset_top = 12.0 + roster_red.content_height() + 10.0
	feed.offset_bottom = feed.offset_top + 288.0


func _unhandled_input(event: InputEvent) -> void:
	if chat != null and chat.is_typing():
		return
	if event.is_action_pressed("ui_cancel") and not Game.ended:
		get_viewport().set_input_as_handled()
		if settings_panel.visible:
			close_settings()
			return
		if pause_panel.visible:
			close_pause_menu()
			return
		# Échap annule d'abord la visée d'un sort, puis ferme la boutique, sinon ouvre le menu.
		var pc := get_tree().get_first_node_in_group("player_controller") as PlayerController
		if pc != null and pc.aiming >= 0:
			pc.cancel_aim()
		elif shop.visible:
			shop.visible = false
		else:
			open_pause_menu()
		return
	if event.is_action_pressed("shop") and not Game.ended and not pause_panel.visible and not settings_panel.visible:
		shop.visible = not shop.visible
		get_viewport().set_input_as_handled()


func announce(text: String, color: Color) -> void:
	announce_label.text = text
	announce_label.label_settings.font_color = color.lightened(0.25)
	var tw := create_tween()
	announce_label.modulate.a = 1.0
	tw.tween_interval(2.5)
	tw.tween_property(announce_label, "modulate:a", 0.0, 0.8)
	_add_feed(text, color)


func _add_feed(text: String, color: Color) -> void:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.label_settings = UiStyle.label_settings(16, color.lightened(0.3), 4, UiStyle.body_bold())
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	feed.add_child(l)
	while feed.get_child_count() > 6:
		var old := feed.get_child(0)
		feed.remove_child(old)
		old.queue_free()
	# Minuteur porté par le message lui-même : il disparaît avec lui s'il est retiré avant.
	var tw := l.create_tween()
	tw.tween_interval(8.0)
	tw.tween_callback(l.queue_free)


func _on_hero_killed(victim: Hero, killer: Node) -> void:
	# Bannière animée, pièces d'or et éclat à l'écran (voir KillFeedback).
	kill_feedback.on_kill(victim, killer as Hero)
	var text := "%s a été tué·e" % victim.display_name
	if killer is Hero:
		text = "%s a tué %s" % [(killer as Hero).display_name, victim.display_name]
	_add_feed(text, UiStyle.RED if victim == Game.local_hero else UiStyle.CREAM)


func _on_game_over(winning_team: int) -> void:
	var p := Game.local_hero
	var won := p != null and winning_team == p.team
	_game_over_won = won
	game_over_title.text = "Victoire" if won else "Défaite"
	game_over_title.label_settings.font_color = UiStyle.GOLD if won else UiStyle.RED
	game_over_subtitle.text = "Le donjon ennemi est tombé. Gloire à votre bannière !" if won else "Votre bannière gît dans la poussière."
	for c in game_over_stats.get_children():
		game_over_stats.remove_child(c)
		c.queue_free()
	var t := int(Game.time)
	game_over_stats.add_child(_stat_block("%02d:%02d" % [t / 60, t % 60], "Durée"))
	if p != null:
		game_over_stats.add_child(_stat_block(str(p.level), "Niveau"))
		game_over_stats.add_child(_stat_block("%d / %d / %d" % [p.kills, p.deaths, p.assists], "Tués / Morts / Aides"))
		game_over_stats.add_child(_stat_block(str(p.cs), "Sbires"))
	var rows := 0
	for team: int in [Game.BLUE, Game.RED]:
		var n := 0
		for h in Game.heroes:
			if h.team == team:
				n += 1
		rows = maxi(rows, n)
	game_over_table.custom_minimum_size = Vector2(1180, 40 + rows * TABLE_ROW)
	game_over_table.queue_redraw()
	if chat != null:
		chat.close_input()
	if vote_panel != null:
		vote_panel.visible = false
	shop.visible = false
	pause_panel.visible = false
	settings_panel.visible = false
	game_over_panel.visible = true


func _restart() -> void:
	if Net.is_online():
		Net.return_to_lobby() # l'hôte ramène tout le monde au salon
		return
	Net.solo_again = true
	Net.go_to_menu()


const TABLE_ROW := 46.0


## Tableau de fin : une colonne par équipe ; portrait, nom, niveau, T/M/A, sbires, dégâts aux héros.
func _draw_table() -> void:
	var ci := game_over_table
	var col_w := ci.size.x * 0.5 - 12.0
	for team: int in [Game.BLUE, Game.RED]:
		var x0 := 0.0 if team == Game.BLUE else ci.size.x * 0.5 + 12.0
		var tc: Color = UiStyle.BLUE if team == Game.BLUE else UiStyle.RED
		var won := Game.winner == team
		UiStyle.draw_text(ci, Vector2(x0, 18), ("ÉQUIPE %s" % Game.TEAM_NAMES[team].to_upper()) + ("  ·  VICTOIRE" if won else ""), 14,
			tc.lightened(0.35), col_w, HORIZONTAL_ALIGNMENT_LEFT, 3)
		var heads: Array[String] = ["Niv.", "T / M / A", "Sbires", "Dégâts"]
		var hx: Array[float] = [col_w - 300.0, col_w - 236.0, col_w - 140.0, col_w - 70.0]
		for k in heads.size():
			UiStyle.draw_text(ci, Vector2(x0 + hx[k], 18), heads[k], 13, UiStyle.MUTED, 70.0, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.italic())
		ci.draw_line(Vector2(x0, 27), Vector2(x0 + col_w, 27), Color(UiStyle.GOLD_DARK, 0.8), 1.0)
		var y := 34.0
		for h in Game.heroes:
			if h.team != team:
				continue
			var mine := h == Game.local_hero
			var r := Rect2(x0, y, col_w, TABLE_ROW - 6.0)
			ci.draw_rect(r, Color(tc.darkened(0.6), 0.55 if mine else 0.3))
			if mine:
				ci.draw_rect(r, UiStyle.GOLD, false, 1.5)
			var id := UiIcons.hero_id(h)
			HeroPortraits.draw_medallion(ci, id, h.team, Vector2(x0 + 22, y + r.size.y * 0.5), 17.0, h.color, UiStyle.GOLD if h.is_human() else UiStyle.GOLD_DARK)
			var nm_col := UiStyle.GOLD_LIGHT if h.is_human() else UiStyle.CREAM
			UiStyle.draw_text(ci, Vector2(x0 + 46, y + 18), h.display_name, 16, nm_col, col_w - 360.0, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.body_bold())
			UiStyle.draw_text(ci, Vector2(x0 + 46, y + 34), String(Game.hero_info(h.hero_id).name) + ("" if h.is_human() else "  (bot)"), 12,
				UiStyle.MUTED, col_w - 360.0, HORIZONTAL_ALIGNMENT_LEFT, 2, UiStyle.italic())
			var vals: Array[String] = [str(h.level), "%d / %d / %d" % [h.kills, h.deaths, h.assists], str(h.cs), str(int(h.hero_damage_dealt))]
			for k in vals.size():
				UiStyle.draw_text(ci, Vector2(x0 + hx[k] - 10.0, y + 26), vals[k], 17, UiStyle.CREAM, 90.0, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.numeric())
			y += TABLE_ROW


# =====================================================================================
# En réseau : ping, discussion, vote d'abandon, perte de connexion
# =====================================================================================

func _build_online(root: Control) -> void:
	# ping, à droite du bandeau
	var ping := Control.new()
	ping.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(ping, 0.5, 0.0, TopBanner.BANNER_SIZE.x / 2.0 + 6.0, 10, TopBanner.BANNER_SIZE.x / 2.0 + 112.0, 40)
	ping.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, ping.size)
		UiStyle.draw_plate(ping, r, Color("3a2b20"), UiStyle.LEATHER_DEEP, 5.0, UiStyle.GOLD_DARK, 1.5)
		var ms := Net.lobby.my_ping() if Net.is_client() else 0
		MenuKit.draw_ping(ping, Vector2(12, r.size.y * 0.5 + 8), ms, 14))
	root.add_child(ping)
	get_tree().create_timer(1.0, true, false, true).timeout.connect(_tick_ping.bind(ping))
	# vote d'abandon de son équipe
	vote_panel = PanelContainer.new()
	vote_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_place(vote_panel, 0.5, 0.0, -230, 96, 230, 200)
	vote_panel.visible = false
	var plate := OrnatePanel.new(true, 18)
	vote_panel.add_child(plate)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	plate.add_child(box)
	_vote_label = _label(17, UiStyle.CREAM, UiStyle.body_bold())
	_vote_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vote_label.custom_minimum_size.x = 400
	_vote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_vote_label)
	_vote_buttons = HBoxContainer.new()
	_vote_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_vote_buttons.add_theme_constant_override("separation", 14)
	var yes := _button("Pour", func() -> void: Net.lobby.vote_surrender(true), true)
	var no := _button("Contre", func() -> void: Net.lobby.vote_surrender(false))
	for b: OrnateButton in [yes, no]:
		b.custom_minimum_size = Vector2(150, 40)
		_vote_buttons.add_child(b)
	box.add_child(_vote_buttons)
	root.add_child(vote_panel)
	Net.lobby.vote_changed.connect(_on_vote)
	_build_pause_banner(root)
	if Net.show_stats:
		_stats_label = _label(15, UiStyle.CREAM, UiStyle.body_bold())
		_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_stats_label.label_settings.outline_size = 4
		_place_rect(_stats_label, 1.0, 1.0, 1.0, 1.0, -760, -310, -18, -254)
		root.add_child(_stats_label)
	# perte de la connexion (client)
	if Net.is_client():
		lost_panel = Control.new()
		var lbox := _modal(lost_panel, 460.0)
		var t := _label(40, UiStyle.RED, UiStyle.title())
		t.text = "Connexion perdue"
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbox.add_child(t)
		var sub := _label(18, UiStyle.MUTED, UiStyle.italic())
		sub.text = "L'hôte a quitté la partie ou ne répond plus."
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbox.add_child(sub)
		_lost_status = _label(18, UiStyle.GOLD_LIGHT, UiStyle.body_bold())
		_lost_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lost_status.custom_minimum_size.x = 420
		_lost_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbox.add_child(_lost_status)
		lbox.add_child(_divider(300.0))
		lbox.add_child(_button("Se reconnecter", func() -> void: Net.reconnect_now(), true))
		lbox.add_child(_button("Menu principal", func() -> void: Net.go_to_menu()))
		lbox.add_child(_button("Quitter le jeu", _quit))
		root.add_child(lost_panel)
		Net.connection_failed.connect(_on_connection_lost)
		Net.reconnect_status.connect(func(text: String) -> void:
			if is_instance_valid(_lost_status):
				_lost_status.text = text)


func _on_connection_lost(_reason: String) -> void:
	if not Game.ended and is_instance_valid(lost_panel):
		lost_panel.visible = true
		if pause_banner != null:
			pause_banner.visible = false
		if Net.reconnecting and _lost_status.text == "":
			_lost_status.text = "Reconnexion automatique en cours…"


# --- Pause pour tous (v4) ------------------------------------------------------------

## Bandeau « Partie en pause par X » (voile léger sur la partie) et demande de pause d'un client
## (hôte : Accorder / Refuser).
func _build_pause_banner(root: Control) -> void:
	pause_banner = Control.new()
	pause_banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_banner.visible = false
	pause_banner.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, pause_banner.size)
		pause_banner.draw_rect(r, Color(0.05, 0.04, 0.03, 0.35))
		UiStyle.draw_edge_shade(pause_banner, r, 220.0, Color(0, 0, 0, 0.45)))
	root.add_child(pause_banner)
	var holder := PanelContainer.new()
	holder.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_place(holder, 0.5, 0.0, -300, 96, 300, 250)
	pause_banner.add_child(holder)
	var plate := OrnatePanel.new(false, 22)
	holder.add_child(plate)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	plate.add_child(box)
	_pause_title = _label(30, UiStyle.GOLD, UiStyle.title())
	_pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_title.custom_minimum_size.x = 540
	box.add_child(_pause_title)
	box.add_child(_divider(260.0))
	_pause_sub = _label(19, UiStyle.CREAM, UiStyle.italic())
	_pause_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pause_sub)
	_pause_resume_btn = _button("Reprendre la partie" if Net.is_host_online() else "Demander la reprise", func() -> void: Net.request_resume(), true)
	_pause_resume_btn.custom_minimum_size = Vector2(260, 42)
	box.add_child(_pause_resume_btn)
	# demande de pause d'un client, montrée à l'hôte
	_request_panel = PanelContainer.new()
	_request_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_place(_request_panel, 0.5, 0.0, -250, 210, 250, 320)
	_request_panel.visible = false
	var rplate := OrnatePanel.new(true, 18)
	_request_panel.add_child(rplate)
	var rbox := VBoxContainer.new()
	rbox.add_theme_constant_override("separation", 8)
	rplate.add_child(rbox)
	_request_label = _label(18, UiStyle.INK, UiStyle.body_bold())
	_request_label.label_settings.outline_size = 0
	_request_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_request_label.custom_minimum_size.x = 420
	rbox.add_child(_request_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var yes := _button("Accorder", func() -> void:
		_request_panel.visible = false
		Net.grant_pause(_request_peer), true)
	var no := _button("Refuser", func() -> void: _request_panel.visible = false)
	for b: OrnateButton in [yes, no]:
		b.custom_minimum_size = Vector2(150, 40)
		row.add_child(b)
	rbox.add_child(row)
	root.add_child(_request_panel)
	Net.pause_changed.connect(_on_pause_changed)
	Net.pause_requested.connect(func(peer: int, pname: String) -> void:
		_request_peer = peer
		_request_label.text = "%s demande une pause" % pname
		_request_panel.visible = true)
	if Net.is_paused():
		_on_pause_changed(Net.pause)


func _on_pause_changed(st: Dictionary) -> void:
	var on := bool(st.get("on", false))
	pause_banner.visible = on and not Game.ended
	if on:
		_request_panel.visible = false
		_update_pause_banner()
		pause_banner.queue_redraw()
	_update_pause_button()


func _update_pause_banner() -> void:
	var st := Net.pause
	var by := String(st.get("by", "?"))
	var auto := bool(st.get("auto", false))
	_pause_title.text = ("Partie en pause : %s s'est déconnecté·e" if auto else "Partie en pause par %s") % by
	var el := Net.pause_elapsed()
	var resume_in := float(st.get("resume_in", -1.0))
	var left := float(st.get("left", -1.0))
	if resume_in >= 0.0:
		_pause_sub.text = "Reprise dans %d…" % maxi(ceili(resume_in - el), 1)
		_pause_sub.label_settings.font_color = UiStyle.GOLD_LIGHT
	elif auto and left >= 0.0:
		_pause_sub.text = "Reprise automatique dans %d s, ou à son retour" % maxi(ceili(left - el), 0)
		_pause_sub.label_settings.font_color = UiStyle.CREAM
	else:
		var own := int(st.get("peer", 0)) == Net.local_peer_id()
		if Net.is_host_online():
			_pause_sub.text = "La bataille retient son souffle"
		elif own:
			_pause_sub.text = "Pause accordée : demandez la reprise quand vous êtes prêt·e"
		elif _host_away():
			_pause_sub.text = "Chacun peut demander la reprise"
		else:
			_pause_sub.text = "Seul l'hôte peut reprendre la partie"
		_pause_sub.label_settings.font_color = UiStyle.CREAM
	var mine := int(st.get("peer", 0)) == Net.local_peer_id()
	_pause_resume_btn.visible = resume_in < 0.0 and (Net.is_host_online() or mine or _host_away())


func _tick_ping(ping: Control) -> void:
	if not is_instance_valid(ping):
		return
	ping.queue_redraw()
	get_tree().create_timer(1.0, true, false, true).timeout.connect(_tick_ping.bind(ping))


func _on_vote(st: Dictionary) -> void:
	_vote = st
	_vote_seen = Game.time
	var done := String(st.get("outcome", "")) != ""
	vote_panel.visible = not done and not Game.ended
	var voted: Array = st.get("voters", [])
	_vote_buttons.visible = not voted.has(Net.local_peer_id())
	_update_vote_label()


func _update_vote_label() -> void:
	if _vote.is_empty() or not vote_panel.visible:
		return
	var left := maxf(float(_vote.left) - (Game.time - _vote_seen), 0.0)
	_vote_label.text = "%s propose d'abandonner\nPour %d · Contre %d (il en faut %d sur %d) · %d s" % [
		String(_vote.by), int(_vote.yes), int(_vote.no), int(_vote.needed), int(_vote.humans), ceili(left)]
