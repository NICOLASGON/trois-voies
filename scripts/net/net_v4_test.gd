class_name NetV4Test
extends Node
## Essais d'acceptation de la v4 (tools/net_v4_test.sh), hôte et clients : --net-v4-test=<mode>.
## Enfant du singleton Net : survit aux rechargements de scène (reconnexion).
##
## Hôte :
##   audit      affiche le bilan de --net-audit toutes les 10 s ; verdict quand tous les clients sont partis
##   reconnect  verdict après deux reconnexions (sur place, puis après redémarrage du client)
##   pause      met la partie en pause (Game.time 12 s), vérifie que Game.time et les héros sont figés,
##              reprend ; puis la pause demandée par un client, et la pause automatique à son départ
##   bandwidth  héros de fin de partie (niveau 16, six objets) ; tailles des morceaux à la fin
## Client :
##   audit      ordre d'attaque sur une unité cachée (refus attendu) ; unités masquées reçues
##   reconnect  achat et apprentissage, coupure de la connexion puis reconnexion automatique (même
##              jeton), comparaison de l'état ; puis « prêt à être coupé » (le script le tue)
##   rejoin     relancé après avoir été tué : retrouve son héros (jeton de settings.cfg), compare
##   pause      vérifie le gel de Game.time et l'absence de dérive de l'horloge à la reprise, puis
##              demande lui-même une pause et la reprise
##   observer   client avec fenêtre : captures de la pause automatique et de l'annonce de reconnexion
## Options : --net-v4-seconds=N (délai), --net-v4-state=fichier (état du héros entre deux lancements),
## --net-v4-shots=dossier (captures v4_*.png).

var mode := ""
var limit := 240.0
var state_path := ""
var shots_dir := ""

var _t := 0.0
var _done := false
var _step := 0
var _step_t := 0.0
var _had_peer := false
var _empty_t := 0.0
var _report_t := 0.0
var _results: Array[String] = []
var _ok := true
# client
var _hero_id := 0
var _state_before := {}
var _attack_tries := 0
var _refused := false
var _pause_seen := false
var _pause_game_time := 0.0
var _pause_pos := Vector3.ZERO
var _pause_dev := 0.0
var _clock_before := 0.0
var _resume_wall := -1.0
var _pause_cycles := 0
var _shot_pending: Array = [] ## [chemin, instant réel]
# hôte
var _host_pause_t := -1.0
var _host_frozen_time := 0.0
var _host_positions := {}
var _auto_seen := false
var _late_done := false
var _announces := 0


static func wanted() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net-v4-test="):
			return true
	return false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--net-v4-test="):
			mode = v
		elif a.begins_with("--net-v4-seconds="):
			limit = v.to_float()
		elif a.begins_with("--net-v4-state="):
			state_path = v
		elif a.begins_with("--net-v4-shots="):
			shots_dir = v
	Net.command_result.connect(_on_cmd_result)
	Net.pause_changed.connect(_on_pause_changed)
	Game.announcement.connect(_on_announcement)
	Net.connection_failed.connect(func(reason: String) -> void: print("[net-v4] connexion : ", reason))
	print("[net-v4] essai « %s » (%d s au plus)" % [mode, int(limit)])


func _process(delta: float) -> void:
	_t += delta
	for k in range(_shot_pending.size() - 1, -1, -1):
		if _t >= float(_shot_pending[k][1]):
			var path := String(_shot_pending[k][0])
			_shot_pending.remove_at(k)
			get_viewport().get_texture().get_image().save_png(path)
			print("[net-v4] capture : ", path)
	if _done:
		return
	if _t > limit:
		_check(false, "délai de %d s dépassé (étape %d)" % [int(limit), _step])
		_finish()
		return
	if Net.mode == Net.Mode.HOST:
		_host(delta)
	elif Net.mode == Net.Mode.CLIENT or Net.reconnecting:
		_client(delta)


func _check(ok: bool, what: String) -> void:
	_ok = _ok and ok
	var line := "[net-v4] %s %s" % ["OK   " if ok else "ÉCHEC", what]
	_results.append(line)
	print(line)


func _finish() -> void:
	if _done:
		return
	_done = true
	print("[net-v4] %s : %s" % [mode, "OK" if _ok else "ÉCHEC"])
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func() -> void: get_tree().quit(0 if _ok else 1))


func _shot(file: String, after: float) -> void:
	if shots_dir != "":
		_shot_pending.append([shots_dir.path_join(file), _t + after])


# =====================================================================================
# Hôte
# =====================================================================================

func _host(delta: float) -> void:
	var w := Net.world
	if w == null:
		return
	if not Net.peers.is_empty():
		_had_peer = true
		_empty_t = 0.0
	elif _had_peer:
		_empty_t += delta
	match mode:
		"audit":
			_report_t -= delta
			if _report_t <= 0.0:
				_report_t = 10.0
				print(w.audit_summary(), " ; drapeaux « caché » envoyés : %d" % w.hidden_sent)
			if _had_peer and _empty_t > 3.0:
				print(w.audit_summary())
				_check(w.audit_bad == 0, "aucune position ennemie envoyée hors de la vue (%d envoyées)" % w.audit_sent)
				_check(w.audit_leaks == 0 and w.audit_checked >= 200,
					"positions ennemies reçues par les clients toutes dans la vue de leur équipe (%d vérifiées, %d hors de vue, %d trop anciennes)" % [w.audit_checked, w.audit_leaks, w.audit_unchecked])
				_check(w.hidden_sent > 0, "drapeaux « caché » envoyés quand une unité sort de la vue (%d)" % w.hidden_sent)
				_check(w.max_chunk <= 1200, "plus gros morceau d'instantané : %d octets" % w.max_chunk)
				_finish()
		"reconnect":
			if Net.rejoin_count >= 2 and _empty_t > 2.0:
				_check(true, "deux reconnexions acceptées")
				_finish()
		"pause":
			_host_pause(delta)
		"bandwidth":
			if not _late_done and Game.heroes.size() > 0 and Game.time > 1.0:
				_late_done = true
				_make_late_game()
			if _had_peer and _empty_t > 3.0:
				_check(w.max_chunk <= 1200, "plus gros morceau d'instantané : %d octets (%d morceaux envoyés)" % [w.max_chunk, w.chunks_sent])
				_check(w.max_private <= 1200, "plus gros paquet d'état privé : %d octets" % w.max_private)
				_finish()
		_:
			if _had_peer and _empty_t > 3.0:
				_finish()


## Héros de fin de partie : niveau 16, sorts appris, six objets parmi les plus chers.
func _make_late_game() -> void:
	var best: Array = []
	for it in Items.all():
		if not Items.is_component(it) and not it.has("active"):
			best.append(it)
	best.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.cost) > float(b.cost))
	for h in Game.heroes:
		while h.level < 16:
			h.add_xp(h.xp_to_next())
		h.bot_learn()
		var at := h.global_position
		h.global_position = Game.spawn_point(h.team)
		for k in mini(6, best.size()):
			h.gold = 99999.0
			h.buy(best[k])
		h.gold = 1500.0
		h.global_position = at
	print("[net-v4] héros de fin de partie : niveau 16, %d objets chacun" % Game.heroes[0].items.size())


func _host_pause(delta: float) -> void:
	match _step:
		0:
			if not Net.peers.is_empty() and Game.time >= 12.0 and Net.world._ready_peers().size() > 0:
				_host_frozen_time = Game.time
				for h in Game.heroes:
					_host_positions[h.net_id] = h.global_position
				Net.request_pause()
				_step = 1
				_step_t = 0.0
		1:
			_step_t += delta
			if _step_t >= 4.0:
				var moved := 0.0
				for h in Game.heroes:
					moved = maxf(moved, h.global_position.distance_to(_host_positions[h.net_id]))
				_check(Net.is_paused() and is_equal_approx(Game.time, _host_frozen_time) and moved < 0.001,
					"hôte : Game.time figé pendant la pause (%.3f puis %.3f après 4 s), héros immobiles (%.4f m)" % [_host_frozen_time, Game.time, moved])
				Net.resume_game()
				_step = 2
				_step_t = 0.0
		2:
			_step_t += delta
			if not Net.is_paused() and _step_t > 3.5:
				_check(Game.time - _host_frozen_time < 1.0, "hôte : reprise après le compte à rebours, Game.time %.3f" % Game.time)
				_step = 3
		3:
			# pause demandée par le client (hôte sans joueur : accordée d'office), puis pause
			# automatique à son départ
			if _auto_seen and not Net.is_paused():
				_check(true, "pause automatique levée seule après %d s" % int(Net.auto_pause_time))
				_finish()


func _on_pause_changed(st: Dictionary) -> void:
	if bool(st.get("on", false)) and bool(st.get("auto", false)) and float(st.get("resume_in", -1.0)) < 0.0 and float(st.get("left", -1.0)) >= 0.0:
		_auto_seen = true
		if Net.mode == Net.Mode.HOST:
			_check(true, "pause automatique à la déconnexion de %s" % String(st.get("by", "?")))
		if mode == "observer":
			_shot("v4_autopause.png", 1.2)
	if Net.mode == Net.Mode.CLIENT and mode == "pause":
		_client_pause_event(st)


func _on_announcement(text: String, _color: Color) -> void:
	if mode == "observer" and text.contains("s'est reconnecté"):
		print("[net-v4] annonce reçue : ", text)
		_announces += 1
		if _announces == 1:
			_shot("v4_reconnect.png", 0.5)
			_check(true, "annonce de reconnexion reçue par un autre joueur : « %s »" % text)
		else:
			get_tree().create_timer(2.0, true, false, true).timeout.connect(_finish)


# =====================================================================================
# Client
# =====================================================================================

func _my_hero() -> Hero:
	var w := Net.world
	if w == null or w.local_hero_id == 0:
		return null
	return Game.unit_by_id(w.local_hero_id) as Hero


func _client(delta: float) -> void:
	var h := _my_hero()
	if h == null or Net.world.privates_received < 3:
		return
	match mode:
		"audit":
			_client_audit(h)
		"reconnect":
			_client_reconnect(h, delta)
		"rejoin":
			_client_rejoin(h)
		"pause":
			_client_pause(h, delta)
		"observer":
			if Game.ended:
				_finish()


func _client_audit(h: Hero) -> void:
	if _refused or _attack_tries >= 8 or _t < 15.0 or fmod(_t, 2.0) > 0.05:
		return
	for u in Game.units:
		if u.team != h.team and u.net_hidden and not u.dead and u.targetable:
			_attack_tries += 1
			print("[net-v4] attaque d'une unité cachée (%s, n°%d)" % [u.display_name, u.net_id])
			Net.send_command(h, HeroCommands.attack(u))
			return


func _on_cmd_result(cmd: Dictionary, r: Dictionary) -> void:
	if String(cmd.get("t", "")) == "attack" and mode == "audit" and not _refused and not bool(r.ok):
		_refused = true
		var hidden := 0
		for u in Game.units:
			if u.net_hidden:
				hidden += 1
		_check(String(r.msg) == "Cible hors de vue", "attaque d'une unité cachée refusée par l'hôte (« %s ») ; unités cachées en ce moment : %d, sorties de la vue depuis le début : %d" % [
			String(r.msg), hidden, Net.world.hidden_received])


func _state_of(h: Hero) -> Dictionary:
	var items: Array[String] = []
	for it in h.items:
		items.append(String(it.id))
	var ranks: Array[int] = []
	for a in h.abilities:
		ranks.append(int(a.get("rank", 0)))
	return {"id": h.net_id, "hero": h.hero_id, "gold": int(h.gold), "items": items, "level": h.level, "ranks": ranks,
		"stat_rank": h.stat_rank}


func _client_reconnect(h: Hero, delta: float) -> void:
	_step_t += delta
	match _step:
		0: # achats à l'église et apprentissage
			if h.can_shop():
				Net.send_command(h, HeroCommands.buy("boots"))
			for slot in Hero.STAT_SLOT + 1:
				if h.can_learn(slot):
					Net.send_command(h, HeroCommands.learn(slot))
					break
			_step = 1
			_step_t = 0.0
		1:
			if _step_t > 3.0 and not h.items.is_empty():
				Net.send_command(h, HeroCommands.move(Vector3(-40, 0, 40) if h.team == Game.BLUE else Vector3(40, 0, -40)))
				_step = 2
				_step_t = 0.0
		2:
			if _step_t > 4.0:
				Net.send_command(h, HeroCommands.stop())
				_step = 3
				_step_t = 0.0
		3:
			if _step_t > 1.0:
				_state_before = _state_of(h)
				print("[net-v4] état avant la coupure : ", _state_before)
				print("[net-v4] coupure de la connexion (le client ferme sa liaison)")
				_hero_id = h.net_id
				_step = 4
				_step_t = 0.0
				Net.lose_connection()
		4:
			if Net.rejoined and _step_t > 1.0:
				var now := _state_of(h)
				_check(_same_hero(_state_before, now, 25),
					"reconnexion automatique après « Connexion perdue » : même héros, or, objets, niveau et rangs (%s)" % [now])
				Net._c_probe.rpc_id(1, "v4_state", [now.id, now.gold, now.items, now.level, now.ranks])
				var f := FileAccess.open(state_path, FileAccess.WRITE)
				if f != null:
					f.store_string(JSON.stringify(now))
					f.close()
				print("[net-v4] prêt à être coupé")
				_step = 5


func _same_hero(a: Dictionary, b: Dictionary, gold_tol: int) -> bool:
	return int(a.id) == int(b.id) and String(a.hero) == String(b.hero) and absi(int(a.gold) - int(b.gold)) <= gold_tol \
		and str(a.items) == str(b.items) and int(a.level) == int(b.level) and str(a.ranks) == str(b.ranks)


func _client_rejoin(h: Hero) -> void:
	if _step != 0 or not Net.rejoined:
		return
	_step = 1
	var before := {}
	var f := FileAccess.open(state_path, FileAccess.READ)
	if f != null:
		before = JSON.parse_string(f.get_as_text())
	var now := _state_of(h)
	print("[net-v4] état après la reconnexion : ", now)
	var items_kept := true
	for it in before.get("items", []):
		if not now.items.has(String(it)):
			items_kept = false
	_check(not before.is_empty() and int(before.id) == int(now.id) and String(before.hero) == String(now.hero) and items_kept \
		and int(now.level) >= int(before.level),
		"relancé avec le même jeton : même héros (n°%d), objets d'avant conservés %s, niveau %d" % [int(now.id), str(now.items), int(now.level)])
	Net._c_probe.rpc_id(1, "v4_state", [now.id, now.gold, now.items, now.level, now.ranks])
	get_tree().create_timer(2.0, true, false, true).timeout.connect(_finish)


## Hôte : l'état vu par un client reconnecté doit être celui du héros chez l'hôte.
func on_probe(peer: int, kind: String, data: Array) -> void:
	if kind != "v4_state":
		return
	var h := Game.unit_by_id(int(data[0])) as Hero
	if h == null:
		_check(false, "héros n°%d introuvable" % int(data[0]))
		return
	var host := _state_of(h)
	var same := h.controller_peer == peer and absi(int(host.gold) - int(data[1])) <= 10 and str(host.items) == str(data[2]) \
		and int(host.level) == int(data[3]) and str(host.ranks) == str(data[4])
	_check(same, "état du héros reconnecté identique chez l'hôte et le client (or %d / %d, objets %s, niveau %d, rangs %s)" % [
		int(host.gold), int(data[1]), str(host.items), host.level, str(host.ranks)])


func _client_pause(h: Hero, delta: float) -> void:
	if Net.is_paused():
		_pause_dev = maxf(_pause_dev, absf(Game.time - _pause_game_time))
		_pause_dev = maxf(_pause_dev, h.global_position.distance_to(_pause_pos))
		return
	if _resume_wall >= 0.0 and _t - _resume_wall > 3.0:
		var errs := Net.world.clock_errors
		var after := _mean(errs.slice(maxi(errs.size() - 40, 0)))
		_check(absf(after - _clock_before) < 0.05,
			"client : pas de dérive de l'horloge à la reprise (écart moyen avant %.3f s, après %.3f s)" % [_clock_before, after])
		_check(Game.time >= _pause_game_time and Game.time - _pause_game_time < 4.5,
			"client : Game.time reprend où il s'était figé (%.3f puis %.3f, 3 s après la reprise)" % [_pause_game_time, Game.time])
		_resume_wall = -1.0
		_pause_cycles += 1
		_step_t = 0.0
	if _pause_cycles == 1:
		_step_t += delta
		if _step_t > 2.0:
			_pause_cycles = 2
			print("[net-v4] le client demande une pause")
			Net.request_pause()
	elif _pause_cycles >= 3:
		_finish()


func _client_pause_event(st: Dictionary) -> void:
	var h := _my_hero()
	if h == null:
		return
	if bool(st.get("on", false)) and not _pause_seen:
		_pause_seen = true
		_pause_game_time = Game.time
		_pause_pos = h.global_position
		_pause_dev = 0.0
		_clock_before = _mean(Net.world.clock_errors.slice(maxi(Net.world.clock_errors.size() - 40, 0)))
		print("[net-v4] pause reçue (par %s), Game.time %.3f" % [String(st.get("by", "?")), Game.time])
		if _pause_cycles == 0:
			_shot("v4_pause.png", 1.0)
		if _pause_cycles == 2:
			_check(String(st.get("by", "")) == Net.player_name, "pause demandée par le client accordée (hôte sans joueur)")
			get_tree().create_timer(2.0, true, false, true).timeout.connect(func() -> void:
				print("[net-v4] le client demande la reprise")
				Net.request_resume())
	elif not bool(st.get("on", false)) and _pause_seen:
		_pause_seen = false
		_check(_pause_dev < 0.001, "client : Game.time et position figés pendant la pause (écart max %.4f)" % _pause_dev)
		if _pause_cycles == 2:
			_pause_cycles = 3
			_check(true, "reprise accordée au client auteur de la pause")
		else:
			_resume_wall = _t


static func _mean(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += float(v)
	return s / a.size()
