class_name LobbyBot
extends Node
## Pilote automatique du menu et du salon (essais sans écran ou à plusieurs instances).
## Créé par Net si un argument --auto-… ou --discover est présent ; survit aux rechargements de scène.
##
##   --discover               rejoint la première partie trouvée sur le réseau local
##   --auto-hero=id           héros voulu (ou le premier libre de l'équipe s'il est pris)
##   --auto-team              change une fois d'équipe en entrant au salon
##   --auto-ready[=s]         se déclare prêt (après s secondes, 2 par défaut)
##   --auto-unready=s         retire son « Prêt » s secondes après être devenu prêt, puis se redéclare
##                            prêt 3 s plus tard (une fois par passage au salon ; annulation du décompte)
##   --auto-launch=N          hôte : lance dès que N joueurs sont là et prêts (un essai anticipé
##                            montre d'abord le refus « pas encore prêts »)
##   --auto-end=s             hôte : termine la partie au bout de s secondes de jeu (victoire bleue)
##   --auto-replay=N          hôte : « Rejouer » N fois (retour de tous au salon) avant de quitter ;
##                            client : demande « Retour au salon » à la fin de chaque partie
##   --auto-chat=texte        envoie ce message au salon puis en partie
##   --auto-surrender         en partie, propose l'abandon de son équipe (vote)
##   --auto-settings=N,b      hôte : règle le format (N contre N) et les bots (1 ou 0) au salon dès qu'un second joueur est là (v4)
##   --auto-kick=nom          hôte : expulse ce joueur dès son arrivée au salon (v4)
##   --auto-open=settings[@s] ouvre les réglages de la partie au salon (après s secondes ; captures)
##   --auto-quit=s            quitte au bout de s secondes quoi qu'il arrive (garde-fou)
##   --ui-shot=chemin@s[,…]   capture(s) d'écran après s secondes (temps réel, menus compris)

var hero := ""
var change_team := false
var ready_delay := -1.0
var unready_after := -1.0
var launch_at := 0
var end_after := -1.0
var replays := 0
var chat := ""
var surrender := false
var discover := false
var quit_after := -1.0
var settings := [] ## [format, bots]
var kick_name := ""
var open_ui := ""
var _settings_done := false
var _open_done := false
var shots: Array = [] ## [[chemin, instant], …]

var _t := 0.0
var _lobby_t := 0.0
var _phase := -1
var _team_done := false
var _tried_early := false
var _chat_sent := 0
var _rounds := 0
var _ended_t := -1.0
var _joining := false
var _game_chat_sent := false
var _team_chat_sent := false
var _vote_sent := false
var _unready_step := 0 ## --auto-unready : 0 en attente, 1 « Prêt » retiré, 2 fait
var _ready_since := -1.0
var _unready_t := 0.0


static func wanted() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--auto-") or a == "--discover" or a.begins_with("--ui-shot="):
			return true
	return false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1) if a.contains("=") else ""
		if a.begins_with("--auto-hero="):
			hero = v
		elif a == "--auto-team":
			change_team = true
		elif a.begins_with("--auto-unready="):
			unready_after = v.to_float()
		elif a.begins_with("--auto-ready"):
			ready_delay = v.to_float() if v != "" else 2.0
		elif a.begins_with("--auto-launch="):
			launch_at = v.to_int()
		elif a.begins_with("--auto-end="):
			end_after = v.to_float()
		elif a.begins_with("--auto-replay="):
			replays = v.to_int()
		elif a.begins_with("--auto-chat="):
			chat = v
		elif a == "--auto-surrender":
			surrender = true
		elif a == "--discover":
			discover = true
		elif a.begins_with("--auto-quit="):
			quit_after = v.to_float()
		elif a.begins_with("--auto-settings="):
			settings = [v.get_slice(",", 0).to_int(), v.get_slice(",", 1) != "0"]
		elif a.begins_with("--auto-kick="):
			kick_name = v
		elif a.begins_with("--auto-open="):
			open_ui = v
		elif a.begins_with("--ui-shot="):
			for part in a.substr(10).split(","):
				shots.append([part.get_slice("@", 0), part.get_slice("@", 1).to_float()])
	Net.connection_failed.connect(_on_failed)


func _on_failed(reason: String) -> void:
	print("[lobby-bot] connexion refusée ou perdue : ", reason)
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func() -> void: get_tree().quit(3))


func _process(delta: float) -> void:
	_t += delta
	for k in range(shots.size() - 1, -1, -1):
		if _t >= float(shots[k][1]):
			var path := String(shots[k][0])
			shots.remove_at(k)
			var img := get_viewport().get_texture().get_image()
			img.save_png(path)
			print("[lobby-bot] capture : ", path)
	if quit_after > 0.0 and _t > quit_after:
		print("[lobby-bot] garde-fou : arrêt après %.0f s" % quit_after)
		get_tree().quit(4)
		quit_after = -1.0
		return
	if Net.phase != _phase:
		_phase = Net.phase
		_lobby_t = 0.0
		_tried_early = false
		_ended_t = -1.0
		_game_chat_sent = false
		_team_chat_sent = false
		_vote_sent = false
		_unready_step = 0
		_ready_since = -1.0
	_lobby_t += delta
	match Net.phase:
		Net.Phase.NONE:
			_menu()
		Net.Phase.LOBBY:
			_in_lobby()
		Net.Phase.GAME:
			_in_game()


## Menu : recherche des parties du réseau local, puis connexion à la première.
func _menu() -> void:
	if not discover or _joining or Net.is_online():
		return
	if not Net.discovery.is_browsing():
		print("[lobby-bot] recherche des parties sur le réseau local…")
		Net.discovery.start_browse()
		return
	for key in Net.discovery.games:
		var g: Dictionary = Net.discovery.games[key]
		_joining = true
		print("[lobby-bot] découverte : connexion à %s (%s:%d, ping %d ms)" % [g.name, g.address, g.port, g.ping])
		Net.discovery.stop()
		Net.join(String(g.address), int(g.port))
		return


func _in_lobby() -> void:
	var me := Net.lobby.player(Net.local_peer_id())
	if _lobby_t < 0.6:
		return
	if Net.is_host_online():
		# Réglages changés une fois un autre joueur présent, pour qu'il les reçoive en direct.
		if not settings.is_empty() and not _settings_done and Net.lobby.players.size() >= 2:
			_settings_done = true
			print("[lobby-bot] réglages : %d contre %d, bots %s" % [settings[0], settings[0], "oui" if settings[1] else "non"])
			Net.lobby.action("settings", settings)
		if kick_name != "":
			for p: Dictionary in Net.lobby.players:
				if String(p.name) == kick_name and int(p.peer) != 1:
					print("[lobby-bot] expulsion de ", kick_name)
					Net.kick(int(p.peer))
					kick_name = ""
					break
	if open_ui.begins_with("settings") and not _open_done and _lobby_t >= open_ui.get_slice("@", 1).to_float():
		var ui := get_tree().root.find_children("*", "Lobby", true, false)
		if not ui.is_empty():
			_open_done = true
			(ui[0] as Lobby).open_settings()
	if me.is_empty():
		if Net.is_host_online():
			_try_launch() # hôte sans joueur (--dedicated)
		return
	if change_team and not _team_done:
		_team_done = true
		Net.lobby.action("team")
		return
	if String(me.hero) == "":
		var taken := Net.lobby.taken_heroes(int(me.team), Net.local_peer_id())
		var pick := hero if hero != "" and not taken.has(hero) else ""
		if pick == "":
			for info in Game.HEROES:
				if not taken.has(String(info.id)):
					pick = String(info.id)
					break
		if pick != "":
			Net.lobby.action("hero", pick)
		return
	if chat != "" and _chat_sent == 0 and _lobby_t > 1.0:
		_chat_sent = 1
		Net.lobby.send_chat(chat)
	if unready_after >= 0.0 and _unready_step < 2:
		if _unready_step == 0 and bool(me.ready):
			if _ready_since < 0.0:
				_ready_since = _lobby_t
			elif _lobby_t - _ready_since >= unready_after:
				_unready_step = 1
				_unready_t = _lobby_t
				print("[lobby-bot] retire son « Prêt »")
				Net.lobby.action("ready", false)
				return
		elif _unready_step == 1:
			if _lobby_t - _unready_t >= 3.0:
				_unready_step = 2
				print("[lobby-bot] de nouveau prêt")
				Net.lobby.action("ready", true)
			return
	if ready_delay >= 0.0 and not bool(me.ready) and _lobby_t >= ready_delay:
		Net.lobby.action("ready", true)
	_try_launch()


func _try_launch() -> void:
	if Net.is_host_online() and launch_at > 0 and Net.lobby.players.size() >= launch_at:
		if not _tried_early:
			_tried_early = true
			var why := Net.begin_game()
			if why != "":
				print("[lobby-bot] essai de lancement anticipé refusé : ", why)
			return
		if Net.lobby.launch_blocker() == "" and _lobby_t > 1.0:
			Net.begin_game()


func _in_game() -> void:
	if not is_instance_valid(Game.local_hero):
		return
	if chat != "" and not _game_chat_sent and Game.time > 4.0:
		_game_chat_sent = true
		Net.lobby.send_chat(chat + " (en partie)")
	# Puis un message réservé à son équipe (l'adversaire ne doit pas le recevoir).
	if chat != "" and not _team_chat_sent and Game.time > 5.5:
		_team_chat_sent = true
		Net.lobby.send_chat(chat + " (équipe)", true)
	if surrender and not _vote_sent and Game.time > 6.0:
		_vote_sent = true
		print("[lobby-bot] vote d'abandon proposé")
		Net.lobby.vote_surrender(true)
	if Net.is_client() and replays > 0 and Game.ended:
		if _ended_t < 0.0:
			_ended_t = _t
		elif _t - _ended_t > 2.0:
			_ended_t = INF
			print("[lobby-bot] client : demande de retour au salon")
			Net.return_to_lobby()
	if not Net.is_host_online():
		return
	if end_after > 0.0 and not Game.ended and Game.time >= end_after:
		print("[lobby-bot] fin de partie forcée à %.0f s" % Game.time)
		Game.end_game(Game.BLUE)
	if Game.ended and (end_after > 0.0 or replays > 0):
		if _ended_t < 0.0:
			_ended_t = _t
		elif _t - _ended_t > 2.0:
			_ended_t = INF
			_rounds += 1
			if _rounds <= replays:
				print("[lobby-bot] Rejouer : retour au salon (manche %d terminée)" % _rounds)
				Net.return_to_lobby()
			else:
				print("[lobby-bot] hôte : %d manche(s) jouée(s), fin de l'essai" % _rounds)
				get_tree().create_timer(1.0, true, false, true).timeout.connect(func() -> void: get_tree().quit(0))
