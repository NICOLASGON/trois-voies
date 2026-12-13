class_name InputTrace
extends RefCounted
## Journal de diagnostic des entrées du joueur (clics, ordres envoyés au héros, écarts entre le
## déplacement voulu et le déplacement réel). Sert à comprendre après coup un héros qui « part
## tout seul » : le fichier user://input_trace.log garde la dernière partie.

static var _file: FileAccess = null
static var _opened := false
static var _last := {} ## clé -> instant (ms) du dernier message, pour limiter les répétitions


static func log(msg: String) -> void:
	if not _opened:
		_opened = true
		if Game.autotest or DisplayServer.get_name() == "headless":
			return
		_file = FileAccess.open("user://input_trace.log", FileAccess.WRITE)
		if _file != null:
			print("[trace] journal des entrées : ", ProjectSettings.globalize_path("user://input_trace.log"))
	if _file == null:
		return
	_file.store_line("%8.2f %s" % [Time.get_ticks_msec() / 1000.0, msg])
	_file.flush()


## Comme `log`, mais au plus une fois toutes les `every_ms` millisecondes par clé.
static func log_every(key: String, every_ms: int, msg: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(key, -1000000)) < every_ms:
		return
	_last[key] = now
	InputTrace.log(msg)


static func v(p: Variant) -> String:
	if p is Vector3:
		return "(%.1f, %.1f)" % [p.x, p.z]
	if p is Vector2:
		return "(%.0f, %.0f)" % [p.x, p.y]
	return str(p)
