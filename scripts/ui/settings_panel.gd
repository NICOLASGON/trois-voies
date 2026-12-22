class_name SettingsPanel
extends RefCounted
## Réglages d'image, de caméra et de son, communs à la page Paramètres du menu principal et au menu Échap
## de la partie : chaque changement s'applique et s'enregistre aussitôt (GraphicsSettings, CameraRig, Music, Sfx).


## Ajoute les réglages à la colonne `box`, sur deux colonnes : l'image à gauche, la caméra et le son
## à droite (largeur de chacune : `width`). `host` sert à trouver la fenêtre à laquelle appliquer
## les réglages graphiques.
static func build(box: VBoxContainer, width: float, host: Node) -> void:
	var columns := HBoxContainer.new()
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_theme_constant_override("separation", 30)
	box.add_child(columns)
	_build_graphics(_column(columns), width, host)
	_build_camera_and_sound(_column(columns), width)


static func _column(columns: HBoxContainer) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 7)
	columns.add_child(col)
	return col


static func _build_graphics(box: VBoxContainer, width: float, host: Node) -> void:
	GraphicsSettings.load_settings()
	box.add_child(MenuKit.rubric("Paramètres graphiques", width))
	var preset := _row(box, "Préréglage", GraphicsSettings.PRESET_LABELS, GraphicsSettings.preset())
	var fps := _row(box, "Images par seconde (au plus)", GraphicsSettings.FPS_LABELS, GraphicsSettings.fps)
	var scale := _row(box, "Résolution de la 3D", GraphicsSettings.SCALE_LABELS, GraphicsSettings.scale)
	var msaa := _row(box, "Anticrénelage", GraphicsSettings.MSAA_LABELS, GraphicsSettings.msaa)
	var shadows := _row(box, "Qualité des ombres", GraphicsSettings.SHADOW_LABELS, GraphicsSettings.shadows)
	box.add_child(MenuKit.spacer(4))
	var effects := _seal(box, "Effets de lumière", GraphicsSettings.effects)
	var vsync := _seal(box, "Synchronisation verticale", GraphicsSettings.vsync)
	# Chaque réglage peut faire quitter (ou retrouver) un préréglage.
	var change := func(value: Variant, key: String) -> void:
		GraphicsSettings.change(key, value, host.get_viewport())
		preset.select(GraphicsSettings.preset(), false)
	fps.selected.connect(change.bind("fps"))
	scale.selected.connect(change.bind("scale"))
	msaa.selected.connect(change.bind("msaa"))
	shadows.selected.connect(change.bind("shadows"))
	effects.toggled.connect(change.bind("effects"))
	vsync.toggled.connect(change.bind("vsync"))
	preset.selected.connect(func(k: int) -> void:
		GraphicsSettings.use_preset(k, host.get_viewport())
		scale.select(GraphicsSettings.scale, false)
		msaa.select(GraphicsSettings.msaa, false)
		shadows.select(GraphicsSettings.shadows, false)
		effects.set_pressed_no_signal(GraphicsSettings.effects)
		effects.queue_redraw())


static func _build_camera_and_sound(box: VBoxContainer, width: float) -> void:
	CameraRig.load_settings()
	box.add_child(MenuKit.rubric("Caméra", width))
	var lock := _seal(box, "Toujours centrée sur le héros", CameraRig.locked)
	lock.toggled.connect(CameraRig.set_locked)
	# La touche Y a pu changer le réglage depuis la dernière ouverture.
	lock.visibility_changed.connect(func() -> void:
		lock.set_pressed_no_signal(CameraRig.locked)
		lock.queue_redraw())
	box.add_child(MenuKit.rubric("Musique", width))
	var music := MenuKit.Choice.new(Music.VOLUME_LABELS, Music.volume)
	music.selected.connect(Music.set_volume)
	box.add_child(music)
	box.add_child(MenuKit.rubric("Effets sonores", width))
	var sfx := MenuKit.Choice.new(Sfx.VOLUME_LABELS, Sfx.volume)
	sfx.selected.connect(Sfx.set_volume)
	box.add_child(sfx)
	box.add_child(MenuKit.spacer(12))
	box.add_child(MenuKit.label("Le jeu saccade ? Choisissez le préréglage « PC ancien ».\nMoins d'images par seconde ménagent la batterie.", 15,
		Color(UiStyle.MUTED, 0.8), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))


static func _row(box: VBoxContainer, title: String, labels: Array, current: int) -> MenuKit.Choice:
	box.add_child(MenuKit.label(title, 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	var choice := MenuKit.Choice.new(labels, current)
	box.add_child(choice)
	return choice


static func _seal(box: VBoxContainer, title: String, on: bool) -> MenuKit.Seal:
	var c := CenterContainer.new()
	var seal := MenuKit.Seal.new(title, on)
	c.add_child(seal)
	box.add_child(c)
	return seal
