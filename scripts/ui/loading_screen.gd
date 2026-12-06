class_name LoadingScreen
extends CanvasLayer
## Écran « Chargement de la carte » entre le salon et la partie : les deux équipes en présence
## (portrait et nom de chaque héros), jauge des joueurs dont la carte est prête. Se retire quand
## l'hôte donne le départ (Net.game_go).

var _setup := {}
var _ready_n := 0
var _total := 1
var _step := "Construction de la carte…"
var _canvas: Control
var _t := 0.0


func _init(setup: Dictionary) -> void:
	_setup = setup


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	HeroPortraits.prepare(self)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiStyle.theme()
	add_child(root)
	root.add_child(MenuBackdrop.new(true))
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroPortraits.setup_canvas(_canvas)
	_canvas.draw.connect(_paint)
	root.add_child(_canvas)
	Net.load_progress.connect(_on_progress)
	Net.game_go.connect(_finish)


func _on_progress(n: int, total: int) -> void:
	_ready_n = n
	_total = maxi(total, 1)
	_step = "En attente des autres joueurs (%d / %d)" % [n, total] if n < total else "Tous prêts"


func set_step(text: String) -> void:
	_step = text


func _process(delta: float) -> void:
	_t += delta
	_canvas.queue_redraw()


func _finish() -> void:
	var tw := create_tween()
	tw.tween_property(get_child(0), "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)


func _paint() -> void:
	var ci := _canvas
	var w := ci.size.x
	var h := ci.size.y
	UiStyle.draw_text(ci, Vector2(0, h * 0.2), "LA BATAILLE SE PRÉPARE", 15, UiStyle.MUTED, w, HORIZONTAL_ALIGNMENT_CENTER, 3)
	UiStyle.draw_text(ci, Vector2(0, h * 0.2 + 64), "Chargement de la carte", 54, UiStyle.GOLD, w, HORIZONTAL_ALIGNMENT_CENTER, 8, UiStyle.title())
	UiStyle.draw_divider(ci, Vector2(w * 0.5, h * 0.2 + 92), 260.0, UiStyle.GOLD, 6.0)
	var size := int(_setup.get("team_size", 1))
	UiStyle.draw_text(ci, Vector2(0, h * 0.2 + 124), "%d contre %d" % [size, size], 20, UiStyle.MUTED, w, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.italic())
	# les deux équipes face à face
	var slots: Array = _setup.get("slots", [])
	var y := h * 0.5
	for team in [Game.BLUE, Game.RED]:
		var list := []
		for sl: Dictionary in slots:
			if int(sl.team) == team:
				list.append(sl)
		var n := list.size()
		var gap := 116.0
		var side := -1.0 if team == Game.BLUE else 1.0
		for k in n:
			var sl: Dictionary = list[k]
			var x := w * 0.5 + side * (120.0 + k * gap)
			var c := Vector2(x, y)
			var human := not bool(sl.bot)
			HeroPortraits.draw_medallion(ci, String(sl.hero_id), team, c, 40.0, Lobby.hero_color(String(sl.hero_id)),
				UiStyle.GOLD if human else UiStyle.GOLD_DARK)
			var nm := String(sl.name) if human else "Bot"
			UiStyle.draw_text(ci, Vector2(x - 60, y + 66), nm, 16, UiStyle.CREAM if human else UiStyle.MUTED, 120, HORIZONTAL_ALIGNMENT_CENTER, 3)
			UiStyle.draw_text(ci, Vector2(x - 60, y + 86), String(Game.hero_info(String(sl.hero_id)).name), 13, UiStyle.MUTED, 120,
				HORIZONTAL_ALIGNMENT_CENTER, 2, UiStyle.italic())
	UiStyle.draw_text(ci, Vector2(0, y + 12), "CONTRE", 16, UiStyle.GOLD, w, HORIZONTAL_ALIGNMENT_CENTER, 3)
	UiStyle.draw_crossed_swords(ci, Vector2(w * 0.5, y - 22), 15.0, UiStyle.GOLD_LIGHT)
	# jauge
	var gw := 520.0
	var gr := Rect2(w * 0.5 - gw * 0.5, h * 0.78, gw, 14)
	var frac := float(_ready_n) / float(_total) if _total > 0 else 0.0
	if _ready_n == 0:
		frac = 0.08 + 0.04 * sin(_t * 3.0)
	UiStyle.draw_gauge(ci, gr, frac, UiStyle.GOLD_DARK.lightened(0.2), UiStyle.GOLD_DARK, true)
	UiStyle.draw_text(ci, Vector2(0, gr.end.y + 34), _step, 19, UiStyle.CREAM, w, HORIZONTAL_ALIGNMENT_CENTER, 3, UiStyle.body_bold())
