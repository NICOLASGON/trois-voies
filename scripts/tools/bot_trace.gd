class_name BotTrace
extends Node
## Enregistre les déplacements des héros pilotés par l'IA, pour repérer les comportements
## étranges (allers-retours, piétinement) : --bot-trace=<fichier.csv>, avec --autotest.
## Une ligne par héros toutes les PERIOD secondes de jeu ; analyse : tools/bot_trace_analyze.py.

const PERIOD := 0.1

var path := ""
var _file: FileAccess
var _next := 0.0


func _ready() -> void:
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_error("[bot-trace] impossible d'écrire " + path)
		return
	_file.store_line("t,hero,team,lane,x,z,moving,gx,gz,why,mode,target,tx,tz,hp,busy,dead,recall,retreat,hit,hero_hit")
	print("[bot-trace] enregistrement dans ", path)


func _physics_process(_delta: float) -> void:
	if _file == null or Game.time < _next:
		return
	_next = Game.time + PERIOD
	for h in Game.heroes:
		var bot := h.get_node_or_null("Bot") as BotController
		if bot == null:
			continue
		var p := h.global_position
		var tgt: String = "" if not is_instance_valid(h.target) else Unit.Kind.keys()[h.target.kind]
		var tp: Vector3 = h.target.global_position if tgt != "" else Vector3.ZERO
		_file.store_line("%.2f,%s,%d,%s,%.2f,%.2f,%d,%.2f,%.2f,%s,%s,%s,%.2f,%.2f,%.2f,%d,%d,%d,%d,%.2f,%.2f" % [
			Game.time, h.hero_id + str(h.team), h.team, h.lane, p.x, p.z, int(h.moving), h.move_goal.x, h.move_goal.z,
			bot.why, BotController.Mode.keys()[bot.mode], tgt, tp.x, tp.z, h.hp / h.max_hp, int(h.busy_time > 0.0),
			int(h.dead), int(h.recall_left > 0.0), int(bot.retreating),
			minf(Game.time - h.last_damage_time, 99.0), minf(Game.time - h.last_hero_damage_time, 99.0)])


func _exit_tree() -> void:
	if _file != null:
		_file.close()
