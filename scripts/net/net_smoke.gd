class_name NetSmokeDriver
extends Node
## Pilote du test de fumée réseau (client lancé avec --net-bot).
##
## Ne lit que l'état répliqué (marionnettes, PV, sbires tués du bloc héros) et n'agit que par de
## vraies commandes (Net.send_command) : il mène le héros du client au milieu de la carte et frappe
## le sbire ennemi visible le plus entamé. Il envoie à l'hôte des mesures (position affichée,
## PV lus) que l'hôte compare à son propre état.
##
## Une fois un sbire tué, il marche sous la première tour ennemie du milieu jusqu'à y mourir,
## pour vérifier la mort et la réapparition.
## Il vérifie aussi, par l'état privé répliqué, les commandes de la v2 : apprentissage d'un rang,
## revente puis achat à l'église, lancement d'un sort sur un sbire, rappel mené à son terme.
## Réussite : le héros s'est déplacé, a tué au moins un sbire, est mort puis réapparu, et l'hôte
## mesure un écart de position < 0,5 m et un écart de PV < 1. Sortie : « [net-smoke] OK » (code 0) ou
## « [net-smoke] ÉCHEC » (code 1) ; délai : --net-smoke-seconds.

const LANE_POINT := {0: Vector3(-10, 0, 10), 1: Vector3(10, 0, -10)} ## avant-poste au milieu, par équipe
const MIN_POS_PROBES := 60

var _start_ms := 0
var _hero: Hero = null
var _spawn := Vector3.INF
var _max_travel := 0.0
var _cmd_timer := 0.0
var _probe_timer := 0.0
var _hp_timer := 0.0
var _target: Unit = null
var _pos_probes := 0
var _hp_probes := 0
var _deaths_seen := 0
var _respawns_seen := 0
var _was_dead := false
var _commands := 0
var _report_asked := false
# Commandes de la v2 : -1 pas encore tenté, 0 en attente du résultat, 1 vérifié (2 : sans objet)
var _learn := -1
var _rank_sum := 0
var _shop := -1
var _items_before := 0
var _cast := -1
var _cast_slot := -1
var _recall := -1
var _recall_seen := 0.0 ## durée de canalisation observée
var _step_timer := 0.0
var _done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_ms = Time.get_ticks_msec()
	Net.connection_failed.connect(func(reason: String) -> void: _finish(false, "connexion : " + reason))
	print("[net-smoke] pilote prêt (délai %d s)" % int(Net.smoke_seconds))


func _elapsed() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0


func _process(delta: float) -> void:
	if _done:
		return
	if _elapsed() > Net.smoke_seconds:
		_finish(false, "délai dépassé (sbires tués : %d, déplacement : %.1f m)" % [_hero.cs if _hero != null else 0, _max_travel])
		return
	var w := Net.world
	if w == null or w.local_hero_id == 0 or w.snapshots_received == 0:
		return
	if _hero == null:
		_hero = Game.unit_by_id(w.local_hero_id) as Hero
		if _hero == null:
			return
		_spawn = _hero.global_position
		print("[net-smoke] héros reçu : %s (n°%d, équipe %s)" % [_hero.display_name, _hero.net_id, Game.TEAM_NAMES[_hero.team]])
		if not w.probe_report_received.is_connected(_on_report):
			w.probe_report_received.connect(_on_report)
	_max_travel = maxf(_max_travel, _hero.global_position.distance_to(_spawn))
	if _hero.dead and not _was_dead:
		_deaths_seen += 1
		print("[net-smoke] héros mort à %.0f s (réapparition dans %.0f s)" % [_elapsed(), _hero.respawn_left])
	elif _was_dead and not _hero.dead:
		_respawns_seen += 1
		print("[net-smoke] héros réapparu à %.0f s, à %.0f m de son église" % [_elapsed(), _hero.global_position.distance_to(Game.FOUNTAIN_POS[_hero.team])])
	_was_dead = _hero.dead
	_probe(delta, w)
	_check_v2(delta)
	if _recall == 0:
		return # rappel en cours : on ne bouge plus
	if _shop in [-1, 0, 3, 4] and _hero.can_shop() and not _hero.dead:
		return # achats en cours à l'église : on attend leur résultat avant de partir
	_drive(delta)
	if _recall < 0 and _respawns_seen >= 1 and not _hero.dead and _hero.cs >= 1:
		_recall = 0
		_step_timer = 10.0
		_send(HeroCommands.recall())
	if not _report_asked and _hero.cs >= 1 and _max_travel > 10.0 and _pos_probes >= MIN_POS_PROBES \
			and _respawns_seen >= 1 and not _hero.dead and _recall == 1:
		_report_asked = true
		print("[net-smoke] objectifs atteints à %.0f s : %d sbire(s) tué(s), demande du bilan de l'hôte" % [_elapsed(), _hero.cs])
		Net._c_probe.rpc_id(1, "report", [])


func _rank_total() -> int:
	var n := _hero.stat_rank
	for a in _hero.abilities:
		n += int(a.get("rank", 0))
	return n


## Apprentissage, boutique, sort et rappel : chaque commande part une fois, puis on attend que
## l'état répliqué (privé ou instantané) en montre l'effet.
func _check_v2(delta: float) -> void:
	_step_timer -= delta
	if Net.world.privates_received < 3:
		return # rangs et besace pas encore reçus
	if _learn == -1:
		if _hero.skill_points <= 0:
			_learn = 2
		else:
			_rank_sum = _rank_total()
			for slot in Hero.STAT_SLOT + 1:
				if _hero.can_learn(slot):
					_send(HeroCommands.learn(slot))
					_learn = 0
					break
			if _learn == -1:
				_learn = 2
	elif _learn == 0 and _rank_total() > _rank_sum:
		_learn = 1
		print("[net-smoke] apprentissage d'un rang vu par le client")
	if _shop == -1 and _hero.can_shop():
		_items_before = _hero.items.size()
		if _items_before > 0:
			_send(HeroCommands.sell(0))
			_shop = 0
		else:
			_shop = 3 # rien à revendre : achat direct
	elif _shop == 0 and _hero.items.size() < _items_before:
		var cheapest := {}
		for it in Items.all():
			if Items.is_component(it) and float(it.cost) <= _hero.gold and (cheapest.is_empty() or it.cost < cheapest.cost):
				cheapest = it
		if not cheapest.is_empty():
			_send(HeroCommands.buy(String(cheapest.id)))
			_shop = 4
			_items_before = _hero.items.size()
	elif _shop == 3:
		_items_before = _hero.items.size()
		_send(HeroCommands.buy("boots"))
		_shop = 4
	elif _shop == 4 and _hero.items.size() > _items_before:
		_shop = 1
		print("[net-smoke] revente et achat vus par le client (or %d, %d objet(s))" % [int(_hero.gold), _hero.items.size()])
	if _cast == 0 and _hero.abilities[_cast_slot].cd > 0.0:
		_cast = 1
		print("[net-smoke] sort %d lancé, recharge vue par le client" % _cast_slot)
	if _recall == 0:
		if _hero.recall_left > 0.0:
			_recall_seen += delta
		elif _recall_seen >= 5.0 and _hero.global_position.distance_to(Game.FOUNTAIN_POS[_hero.team]) < 14.0:
			_recall = 1
			print("[net-smoke] rappel mené à son terme (canalisation vue pendant %.1f s)" % _recall_seen)
		elif _step_timer <= 0.0 or (_recall_seen > 0.0 and _recall_seen < 5.0):
			_recall = -1 # interrompu : on réessaie
			_recall_seen = 0.0


## Mesures : position affichée du héros (au temps de rendu) et PV lus dans le dernier instantané.
func _probe(delta: float, w: NetWorld) -> void:
	_probe_timer -= delta
	if _probe_timer <= 0.0 and not _hero.dead and w.last_render_time > 0.0:
		_probe_timer = 0.2
		var p := _hero.global_position
		Net._c_probe.rpc_id(1, "pos", [w.last_render_time, _hero.net_id, p.x, p.z])
		_pos_probes += 1
	_hp_timer -= delta
	if _hp_timer <= 0.0:
		_hp_timer = 0.5
		var data: Array = [w.last_snapshot_tick, _hero.net_id, _hero.hp]
		var near := Game.find_units(_hero.global_position, 20.0, func(u: Unit) -> bool: return u.kind == Unit.Kind.MINION)
		for k in mini(near.size(), 6):
			data.append_array([near[k].net_id, near[k].hp])
		Net._c_probe.rpc_id(1, "hp", data)
		_hp_probes += 1


## Va au milieu, puis frappe le sbire ennemi visible le plus entamé à portée de vue.
func _drive(delta: float) -> void:
	_cmd_timer -= delta
	if _cmd_timer > 0.0 or _hero.dead:
		return
	_cmd_timer = 0.4
	if _hero.cs >= 1 and _deaths_seen == 0:
		# Deuxième temps : se faire abattre par la tour ennemie du milieu.
		_send(HeroCommands.move(_enemy_mid_tower()))
		return
	var best: Unit = null
	for u in Game.find_units(_hero.global_position, 14.0, _is_prey):
		if best == null or u.hp < best.hp:
			best = u
	if best != null:
		if _cast == -1:
			for i in 3:
				if _hero.can_cast(i) and String(_hero.abilities[i].get("aim", "")) != "self":
					_cast_slot = i
					_cast = 0
					_send(HeroCommands.cast(i, best.global_position))
					return
		if best != _target:
			_target = best
			_send(HeroCommands.attack(best))
		return
	_target = null
	_send(HeroCommands.move(LANE_POINT[_hero.team]))


func _enemy_mid_tower() -> Vector3:
	for t in Game.towers:
		if t.team != _hero.team and t.lane == "mid" and t.tier == 1:
			return t.global_position + (Game.NEXUS_POS[_hero.team] - t.global_position).normalized() * 3.0
	return Vector3.ZERO


func _is_prey(u: Unit) -> bool:
	return u.kind == Unit.Kind.MINION and u.team != _hero.team and u.team != Game.NEUTRAL and not u.dead \
		and u.targetable and u.visible_to[_hero.team]


func _send(cmd: Dictionary) -> void:
	_commands += 1
	Net.send_command(_hero, cmd)


func _on_report(r: Dictionary) -> void:
	var ok: bool = int(r.pos_n) > 0 and float(r.pos_max) < 0.5 and int(r.hp_n) > 0 and float(r.hp_max) < 1.0
	var v2 := "apprentissage %s, boutique %s, sort %s, rappel %s" % [_state(_learn), _state(_shop), _state(_cast), _state(_recall)]
	print("[net-smoke] commandes v2 : ", v2)
	ok = ok and _learn in [1, 2] and _shop == 1 and _cast == 1 and _recall == 1
	var kbps := Net.total_recv / maxf(_elapsed(), 1.0) / 1024.0
	print("[net-smoke] client : %d commandes, %d instantanés, %d sbire(s) tué(s), %d mort(s), %d réapparition(s), déplacement max %.0f m, reçu en moyenne %.1f Ko/s" % [
		_commands, Net.world.snapshots_received, _hero.cs, _deaths_seen, _respawns_seen, _max_travel, kbps])
	_finish(ok, "écart de position moyen %.3f m, max %.3f m (%d mesures) ; écart de PV max %.2f (%d mesures)" % [
		float(r.pos_avg), float(r.pos_max), int(r.pos_n), float(r.hp_max), int(r.hp_n)])


func _state(v: int) -> String:
	return {1: "OK", 2: "sans objet"}.get(v, "ÉCHEC")


func _finish(ok: bool, why: String) -> void:
	if _done:
		return
	_done = true
	print("[net-smoke] %s : %s" % ["OK" if ok else "ÉCHEC", why])
	get_tree().create_timer(0.3, true, false, true).timeout.connect(func() -> void: get_tree().quit(0 if ok else 1))
