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
var death_label: Label
var game_over_panel: Control
var game_over_title: Label
var game_over_subtitle: Label
var game_over_stats: HBoxContainer
var pause_panel: Control
var kill_feedback: KillFeedback

var _game_over_won := false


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

	death_label = _label(24)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.label_settings.font_color = UiStyle.RED
	death_label.visible = false
	_place(death_label, 0.5, 0.32, -500, 0, 500, 44)
	root.add_child(death_label)

	hero_panel = HeroPanel.new()
	_place_rect(hero_panel, 0.5, 1.0, 0.5, 1.0, -HeroPanel.PANEL_SIZE.x / 2.0, -HeroPanel.PANEL_SIZE.y - 10.0, HeroPanel.PANEL_SIZE.x / 2.0, -10)
	hero_panel.shop_requested.connect(_toggle_shop)
	root.add_child(hero_panel)

	minimap = Minimap.new()
	_place_rect(minimap, 1.0, 1.0, 1.0, 1.0, -246, -246, -18, -18)
	root.add_child(minimap)

	var help := Label.new()
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.label_settings = UiStyle.label_settings(15, Color(0.86, 0.8, 0.66), 4, UiStyle.body())
	help.label_settings.line_spacing = 0.0
	help.text = "Clic droit : se déplacer / attaquer   ·   Clic gauche : attaquer la cible\n%s %s %s %s : viser un sort, clic gauche pour lancer (clic droit / Échap : annuler)\nCtrl + %s %s %s %s : apprendre un sort   ·   Ctrl + %s : bonus d'attributs (ou clic sur le +)\n%s : attaque-déplacement   ·   %s : stop   ·   %s : rappel   ·   %s : boutique   ·   1 à 6 : objets\nEspace : recentrer   ·   %s : verrouiller la caméra   ·   Molette : zoom\nF11 : plein écran   ·   Échap : menu" % [
		HeroPanel.key_label(KEY_Q), HeroPanel.key_label(KEY_W), HeroPanel.key_label(KEY_E), HeroPanel.key_label(KEY_R),
		HeroPanel.key_label(KEY_Q), HeroPanel.key_label(KEY_W), HeroPanel.key_label(KEY_E), HeroPanel.key_label(KEY_R),
		HeroPanel.key_label(KEY_T),
		HeroPanel.key_label(KEY_A), HeroPanel.key_label(KEY_S), HeroPanel.key_label(KEY_B), HeroPanel.key_label(KEY_P),
		HeroPanel.key_label(KEY_Y)]
	_place_rect(help, 0.0, 0.0, 0.0, 0.0, 16, 10, 560, 130)
	root.add_child(help)

	shop = ShopPanel.new()
	shop.visible = false
	_place_rect(shop, 0.5, 0.5, 0.5, 0.5, -ShopPanel.PANEL_SIZE.x / 2.0, -ShopPanel.PANEL_SIZE.y / 2.0 - 50.0, ShopPanel.PANEL_SIZE.x / 2.0, ShopPanel.PANEL_SIZE.y / 2.0 - 50.0)
	shop.close_requested.connect(func() -> void: shop.visible = false)
	root.add_child(shop)

	kill_feedback = KillFeedback.new()
	kill_feedback.set_anchors_preset(Control.PRESET_FULL_RECT)
	kill_feedback.hero_panel = hero_panel
	root.add_child(kill_feedback)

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
	box.add_child(_button("Plein écran / fenêtre", Game.toggle_fullscreen))
	box.add_child(_button("Abandonner la partie", _surrender))
	box.add_child(_button("Quitter le jeu", _quit))
	root.add_child(pause_panel)


func open_pause_menu() -> void:
	shop.visible = false
	pause_panel.visible = true
	# En réseau, Échap n'arrête pas le jeu (la partie continue chez les autres).
	if not Net.is_online():
		get_tree().paused = true


func close_pause_menu() -> void:
	pause_panel.visible = false
	if not Net.is_online():
		get_tree().paused = false


func _surrender() -> void:
	pause_panel.visible = false
	if Net.is_client():
		Game.announcement.emit("En réseau, l'abandon se décidera par un vote d'équipe", Color(1, 0.8, 0.5))
		return
	var p := Game.local_hero
	var team := p.team if p != null else Game.BLUE
	Game.end_game(Game.RED if team == Game.BLUE else Game.BLUE)


func _quit() -> void:
	get_tree().quit()


func _toggle_shop() -> void:
	if not Game.ended and not pause_panel.visible:
		shop.visible = not shop.visible


func _build_game_over(root: Control) -> void:
	game_over_panel = Control.new()
	var box := _modal(game_over_panel, 660.0)
	# portrait du héros en médaillon (grisé en cas de défaite), entre deux filets
	var crest := Control.new()
	crest.custom_minimum_size = Vector2(560, 132)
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
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	box.add_child(gap)
	box.add_child(_button("Rejouer", _restart, true))
	box.add_child(_button("Quitter le jeu", _quit))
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
	var p := Game.local_hero
	if p != null:
		death_label.visible = p.dead and not Game.ended
		if p.dead:
			death_label.text = "Vous êtes tombé·e, retour dans %d s" % ceili(p.respawn_left)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not Game.ended:
		get_viewport().set_input_as_handled()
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
	if event.is_action_pressed("shop") and not Game.ended and not pause_panel.visible:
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
	get_tree().create_timer(8.0).timeout.connect(func() -> void:
		if is_instance_valid(l):
			l.queue_free())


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
	shop.visible = false
	pause_panel.visible = false
	game_over_panel.visible = true


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
