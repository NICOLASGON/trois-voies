class_name ChatBox
extends VBoxContainer
## Discussion (salon et partie en réseau) : journal des messages et champ de saisie.
## Au salon, le champ est toujours visible. En partie, Entrée ouvre un message à l'équipe et
## Maj + Entrée un message à tous ; Entrée envoie, Échap referme ; hors saisie, seuls les messages
## des dernières secondes restent affichés.
## Couleurs : alliés en bleu, adversaires en rouge, messages du salon en italique.

const FADE_AFTER := 10.0

var in_game := false
var _log: RichTextLabel
var _field: LineEdit
var _entries: Array = [] ## [instant, nom, équipe, texte, réservé à l'équipe]
var _to_team := true ## en partie : le message en cours de saisie part à l'équipe seulement


func _init(game_mode := false) -> void:
	in_game = game_mode
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE if game_mode else Control.MOUSE_FILTER_PASS


func _ready() -> void:
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE if in_game else Control.MOUSE_FILTER_PASS
	_log.add_theme_constant_override("outline_size", 4)
	_log.add_theme_color_override("font_outline_color", UiStyle.INK)
	_log.add_theme_constant_override("line_separation", 2)
	add_child(_log)
	_field = LineEdit.new()
	_field.placeholder_text = "Écrire un message (Entrée pour envoyer)" if not in_game else "Message à tous (Entrée pour envoyer, Échap pour fermer)"
	_field.max_length = NetLobby.CHAT_MAX
	_field.context_menu_enabled = false
	_field.custom_minimum_size.y = 40
	_field.text_submitted.connect(_on_submit)
	_field.visible = not in_game
	add_child(_field)
	for e: Array in Net.lobby.chat_log:
		_entries.append([-100.0 if in_game else 0.0, e[0], e[1], e[2], e.size() > 3 and bool(e[3])])
	Net.lobby.chat_received.connect(_on_chat)
	_rebuild()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _on_chat(sender: String, team: int, text: String, team_only := false) -> void:
	_entries.append([_now(), sender, team, text, team_only])
	if _entries.size() > 60:
		_entries.pop_front()
	_rebuild()


func _rebuild() -> void:
	var lines := PackedStringArray()
	var now := _now()
	for e: Array in _entries:
		if in_game and not _field.visible and now - float(e[0]) > FADE_AFTER:
			continue
		var sender := String(e[1])
		var text := String(e[3]).replace("[", "[lb]")
		if sender == "":
			lines.append("[i][color=#%s]%s[/color][/i]" % [UiStyle.MUTED.to_html(false), text])
			continue
		var team := int(e[2])
		var col := UiStyle.GOLD_LIGHT
		if team >= 0:
			col = UiStyle.BLUE if team == Game.local_team else UiStyle.RED
		# En partie, chaque message porte sa portée : équipe ou tous.
		var scope := ""
		if in_game:
			scope = "[color=#%s][lb]%s[rb][/color] " % [(UiStyle.BLUE if bool(e[4]) else UiStyle.MUTED).to_html(false), "Équipe" if bool(e[4]) else "Tous"]
		lines.append("%s[b][color=#%s]%s[/color][/b] : %s" % [scope, col.to_html(false), sender.replace("[", "[lb]"), text])
	_log.text = "\n".join(lines)


func _process(_delta: float) -> void:
	# fondu des messages anciens en partie
	if in_game and not _field.visible and Engine.get_process_frames() % 30 == 0:
		_rebuild()


func _on_submit(text: String) -> void:
	Net.lobby.send_chat(text, in_game and _to_team)
	_field.clear()
	if in_game:
		close_input()


func is_typing() -> bool:
	return _field.visible and _field.has_focus()


func open_input(to_team := true) -> void:
	_to_team = to_team
	if in_game:
		_field.placeholder_text = ("Message à l'équipe" if to_team else "Message à tous") + " (Entrée pour envoyer, Échap pour fermer)"
	_field.visible = true
	_field.grab_focus()
	_rebuild()


func close_input() -> void:
	_field.release_focus()
	_field.visible = not in_game
	_rebuild()


func _input_event_cancel(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE


func _unhandled_key_input(event: InputEvent) -> void:
	if not in_game:
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and not _field.visible:
		# Entrée : à l'équipe ; Maj + Entrée : à tous.
		open_input(not k.shift_pressed)
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if in_game and _field.visible and _input_event_cancel(event):
		close_input()
		get_viewport().set_input_as_handled()
