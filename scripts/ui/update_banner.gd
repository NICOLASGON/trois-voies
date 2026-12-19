class_name UpdateBanner
extends Control
## Bandeau de mise à jour, en haut du menu principal (voir Updater) : annonce la version disponible,
## lance son installation, montre le téléchargement, puis le jeu se relance tout seul. Quand le jeu ne
## peut pas se remplacer lui-même, le bouton ouvre la page de la release dans le navigateur.

const W := 820.0
const H := 60.0
const TEXT_X := 38.0

## Faux sur les pages trop hautes pour lui (Paramètres).
var allowed := true:
	set(v):
		allowed = v
		_refresh()

var _buttons: Array[OrnateButton] = []
var _text_w := W ## largeur laissée au texte par les boutons


func _init() -> void:
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -W * 0.5
	offset_right = W * 0.5
	offset_top = 16.0
	offset_bottom = 16.0 + H
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	Updater.changed.connect(_refresh)
	_refresh()


func _process(_delta: float) -> void:
	if visible and Updater.state == Updater.State.DOWNLOADING:
		queue_redraw()


func _refresh() -> void:
	visible = allowed and Updater.wants_banner()
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	match Updater.state:
		Updater.State.AVAILABLE:
			_add("Mettre à jour" if Updater.can_install() else "Télécharger", Updater.install, true)
			_add("Plus tard", Updater.dismiss)
		Updater.State.DOWNLOADING:
			_add("Annuler", Updater.cancel)
		Updater.State.READY:
			_add("Redémarrer", Updater.apply, true)
			_add("Plus tard", Updater.dismiss)
	# boutons rangés depuis le bord droit
	var x := W - 16.0
	for k in range(_buttons.size() - 1, -1, -1):
		var b := _buttons[k]
		x -= b.custom_minimum_size.x
		b.position = Vector2(x, (H - b.custom_minimum_size.y) * 0.5)
		b.size = b.custom_minimum_size
		x -= 10.0
	_text_w = x - TEXT_X - 8.0
	queue_redraw()


func _add(text: String, action: Callable, primary := false) -> void:
	var b := OrnateButton.new(text, primary)
	b.font_size = 14
	b.custom_minimum_size = Vector2(UiStyle.text_width(text.to_upper(), 14) + 64.0, 40.0)
	b.pressed.connect(action)
	add_child(b)
	_buttons.append(b)


func _draw() -> void:
	UiStyle.draw_plate(self, Rect2(Vector2.ZERO, size), Color("3a2b20"), UiStyle.LEATHER_DEEP, 7.0, UiStyle.GOLD, 2.0)
	UiStyle.draw_diamond(self, Vector2(22, H * 0.5), 4.0, UiStyle.GOLD)
	var title := ""
	var sub := ""
	var sub_color := UiStyle.MUTED
	match Updater.state:
		Updater.State.AVAILABLE:
			title = "Version %s disponible" % Updater.latest
			if Updater.error != "":
				sub = Updater.error
				sub_color = UiStyle.RED
			elif Updater.can_install():
				sub = "Version installée : %s" % Updater.current
			else:
				sub = "À installer depuis la page de cette version."
		Updater.State.DOWNLOADING:
			title = "Téléchargement de la version %s" % Updater.latest
		Updater.State.INSTALLING:
			title = "Installation de la version %s" % Updater.latest
			sub = "Le jeu va se relancer."
		Updater.State.READY:
			title = "Version %s prête" % Updater.latest
			sub = "Elle s'installera à la relance du jeu."
		Updater.State.RESTARTING:
			title = "Version %s installée" % Updater.latest
			sub = "Relance du jeu…"
	UiStyle.draw_text(self, Vector2(TEXT_X, 26), title, 19, UiStyle.GOLD_LIGHT, _text_w, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.body_bold())
	if Updater.state == Updater.State.DOWNLOADING:
		var frac := Updater.progress()
		var count := "%d %%  ·  %d Mo" % [roundi(frac * 100.0), roundi(Updater.megabytes())]
		var count_w := UiStyle.text_width("100 %%  ·  %d Mo" % roundi(Updater.megabytes()), 15, UiStyle.numeric())
		var gauge_w := _text_w - count_w - 22.0
		UiStyle.draw_gauge(self, Rect2(TEXT_X + 4.0, 37, gauge_w, 10), frac, UiStyle.GOLD)
		UiStyle.draw_text(self, Vector2(TEXT_X + gauge_w + 22.0, 47), count, 15, UiStyle.CREAM, count_w, HORIZONTAL_ALIGNMENT_RIGHT, 3, UiStyle.numeric())
	else:
		UiStyle.draw_text(self, Vector2(TEXT_X, 47), sub, 15, sub_color, _text_w, HORIZONTAL_ALIGNMENT_LEFT, 3, UiStyle.italic())
