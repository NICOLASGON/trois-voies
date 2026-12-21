class_name SettingsPanel
extends RefCounted
## Réglages d'image, de caméra et de son, communs à la page Paramètres du menu principal et au menu Échap
## de la partie : chaque changement s'applique et s'enregistre aussitôt (GraphicsSettings, CameraRig, Music, Sfx).


## Ajoute les réglages à la colonne `box` (largeur des rubriques : `width`). `host` sert à trouver
## la fenêtre à laquelle appliquer les réglages graphiques.
static func build(box: VBoxContainer, width: float, host: Node) -> void:
	GraphicsSettings.load_settings()
	box.add_child(MenuKit.rubric("Paramètres graphiques", width))
	_row(box, "Images par seconde (au plus)", GraphicsSettings.FPS_LABELS, GraphicsSettings.fps, "fps", host)
	_row(box, "Anticrénelage", GraphicsSettings.MSAA_LABELS, GraphicsSettings.msaa, "msaa", host)
	_row(box, "Qualité des ombres", GraphicsSettings.SHADOW_LABELS, GraphicsSettings.shadows, "shadows", host)
	box.add_child(MenuKit.spacer(4))
	var c := CenterContainer.new()
	var sync := MenuKit.Seal.new("Synchronisation verticale", GraphicsSettings.vsync)
	sync.toggled.connect(func(on: bool) -> void: GraphicsSettings.change("vsync", on, host.get_viewport()))
	c.add_child(sync)
	box.add_child(c)
	box.add_child(MenuKit.label("Moins d'images et des ombres plus basses ménagent la batterie.", 15, Color(UiStyle.MUTED, 0.8), UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	CameraRig.load_settings()
	box.add_child(MenuKit.rubric("Caméra", width))
	var cam_row := CenterContainer.new()
	var lock := MenuKit.Seal.new("Toujours centrée sur le héros", CameraRig.locked)
	lock.toggled.connect(CameraRig.set_locked)
	# La touche Y a pu changer le réglage depuis la dernière ouverture.
	lock.visibility_changed.connect(func() -> void:
		lock.set_pressed_no_signal(CameraRig.locked)
		lock.queue_redraw())
	cam_row.add_child(lock)
	box.add_child(cam_row)
	box.add_child(MenuKit.rubric("Musique", width))
	var music := MenuKit.Choice.new(Music.VOLUME_LABELS, Music.volume)
	music.selected.connect(Music.set_volume)
	box.add_child(music)
	box.add_child(MenuKit.rubric("Effets sonores", width))
	var sfx := MenuKit.Choice.new(Sfx.VOLUME_LABELS, Sfx.volume)
	sfx.selected.connect(Sfx.set_volume)
	box.add_child(sfx)


static func _row(box: VBoxContainer, title: String, labels: Array, current: int, key: String, host: Node) -> void:
	box.add_child(MenuKit.label(title, 18, UiStyle.MUTED, UiStyle.italic(), HORIZONTAL_ALIGNMENT_CENTER, 3))
	var choice := MenuKit.Choice.new(labels, current)
	choice.selected.connect(func(k: int) -> void: GraphicsSettings.change(key, k, host.get_viewport()))
	box.add_child(choice)
