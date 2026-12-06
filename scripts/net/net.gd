extends Node
## Singleton « Net » : mode réseau, connexion ENet, poignée de main et envoi des commandes.
##
## Modes :
##   OFFLINE  solo (et --autotest) : l'hôte sans client ; toute commande est appliquée localement.
##   HOST     serveur d'écoute (--host) : simulation complète, l'hôte joue aussi.
##   CLIENT   (--join=ip) : marionnettes pilotées par l'état reçu de l'hôte ; les ordres du joueur
##            partent en commandes vers l'hôte.
## L'état et les événements de la partie passent par NetWorld (Net.world), créé par main.gd.
##
## Arguments (après `--`) :
##   --host                 héberge une partie (port --port=7350 par défaut)
##   --join=adresse         rejoint une partie (adresse IP ou nom, 127.0.0.1 en local)
##   --name=nom             nom du joueur
##   --windowed             fenêtre (pas de plein écran exclusif), pour lancer plusieurs instances
##   --dedicated            hôte sans joueur : son héros est confié à un bot
##   --net-loopback         solo : chaque commande est sérialisée puis désérialisée avant d'être appliquée
##   --net-stats            affiche le débit (octets par seconde) toutes les 5 s
##   --net-bot              client piloté par NetSmokeDriver (test de fumée automatique)
##   --net-smoke-seconds=N  durée maximale du test de fumée (secondes réelles)
##   --lobby                avec --host : ouvre le salon au lieu de lancer aussitôt la partie
##   --no-bots              salon : pas de bots en renfort
##   --protocol=texte       (essais) se présente avec une autre version du protocole
##
## Phases (v3) : NONE (menu, ou partie lancée en ligne de commande), LOBBY (salon), LOADING (carte en
## construction chez chacun), GAME (partie lancée depuis le salon). Le salon, la discussion, le ping
## et le vote d'abandon sont dans l'enfant « Lobby » (NetLobby) ; la découverte LAN dans « Discovery ».
## Passer du salon à la partie (et revenir) recharge la scène principale sans fermer la connexion.

signal command_result(cmd: Dictionary, result: Dictionary)
## Client : poignée de main acceptée ({map_seed, team_size, hero_id, team, protocol}).
signal connected(welcome: Dictionary)
## Client : échec de connexion ou refus de l'hôte (raison lisible).
signal connection_failed(reason: String)
signal peer_joined(peer_id: int, player_name: String)
signal peer_left(peer_id: int)
## Client : accepté dans le salon de l'hôte.
signal lobby_joined
## Chargement de la partie : joueurs dont la carte est prête, sur le total.
signal load_progress(ready_count: int, total: int)
## Tous les joueurs ont chargé : la partie commence.
signal game_go

enum Mode { OFFLINE, HOST, CLIENT }
enum Phase { NONE, LOBBY, LOADING, GAME }

## Version du protocole : l'hôte refuse un client différent.
const PROTOCOL := "moba-net-1"
const DEFAULT_PORT := 7350
const MAX_CLIENTS := 9
## Canaux ENet : 0 fiable (commandes, apparitions, événements), 1 non fiable ordonné (instantanés),
## 2 fiable (discussion).
const CH_RELIABLE := 0
const CH_SNAPSHOT := 1
const CH_CHAT := 2
const CHANNELS := 3
const JOIN_TIMEOUT := 7.0 ## s sans réponse de l'hôte : « Hôte injoignable »
const LOAD_TIMEOUT := 60.0 ## s d'attente au plus des joueurs lents au chargement

var mode := Mode.OFFLINE
var world: NetWorld = null
var player_name := "Joueur"
var port := DEFAULT_PORT
var join_address := ""
var want_host := false
var windowed := false
var dedicated := false
var loopback := false
var show_stats := false
var net_bot := false
var smoke_seconds := 180.0
var map_seed := 1337
var welcome := {}
var phase := Phase.NONE
var want_lobby := false
var fill_bots := true
var protocol := PROTOCOL ## version annoncée (--protocol=… pour les essais de refus)
## Partie à construire au prochain chargement de la scène (GameSetup envoyé par l'hôte).
var pending_setup := {}
## Message d'erreur à montrer au retour au menu (connexion perdue, refus…).
var last_error := ""
## Vrai pendant un rechargement de scène qui garde la connexion (salon <-> partie).
var reloading := false
var cli_used := false ## arguments --host/--join déjà pris en compte (premier lancement)
var solo_again := false ## « Rejouer » en solo : retour direct au choix du héros
var lobby: NetLobby
var discovery: LanDiscovery
var _join_timer := -1.0
var _load_timer := 0.0
var _loading_host := false
var load_hold := 0.0 ## --load-hold=s : écran de chargement tenu au moins s secondes (captures)
var _load_elapsed := 0.0

## Hôte : pairs connectés, id -> {name, hero (net_id), ready}.
var peers := {}

var _loopback_count := 0
var _loopback_errors := 0
var _cmd_seq := 0
var _stats_timer := 0.0
var _last_sent := 0
var _last_recv := 0
var _bytes_snap := 0
var _bytes_events := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_args()
	lobby = NetLobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	discovery = LanDiscovery.new()
	discovery.name = "Discovery"
	add_child(discovery)
	_load_settings()
	if LobbyBot.wanted():
		var bot := LobbyBot.new()
		bot.name = "LobbyBot"
		add_child(bot)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--host":
			want_host = true
		elif a.begins_with("--join="):
			join_address = a.get_slice("=", 1)
		elif a.begins_with("--name="):
			player_name = a.get_slice("=", 1).strip_edges().left(24)
		elif a.begins_with("--port="):
			port = clampi(a.get_slice("=", 1).to_int(), 1024, 65535)
		elif a == "--windowed":
			windowed = true
		elif a == "--dedicated":
			dedicated = true
		elif a == "--net-loopback":
			loopback = true
		elif a == "--net-stats":
			show_stats = true
		elif a == "--net-bot":
			net_bot = true
		elif a.begins_with("--net-smoke-seconds="):
			smoke_seconds = a.get_slice("=", 1).to_float()
		elif a == "--lobby":
			want_lobby = true
		elif a == "--no-bots":
			fill_bots = false
		elif a.begins_with("--protocol="):
			protocol = a.get_slice("=", 1)
		elif a.begins_with("--load-hold="):
			load_hold = a.get_slice("=", 1).to_float()


# --- Réglages (user://settings.cfg) ---------------------------------------------------

const SETTINGS_PATH := "user://settings.cfg"
var _name_from_args := false


func _load_settings() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			_name_from_args = true
	if _name_from_args:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		var n := String(cfg.get_value("player", "name", "")).strip_edges().left(24)
		if n != "":
			player_name = n


## Nom du joueur, mémorisé pour les prochaines fois.
func set_player_name(n: String) -> void:
	n = n.strip_edges().left(24)
	if n == "":
		return
	player_name = n
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("player", "name", n)
	cfg.save(SETTINGS_PATH)


func is_client() -> bool:
	return mode == Mode.CLIENT


func is_host_online() -> bool:
	return mode == Mode.HOST


func is_online() -> bool:
	return mode != Mode.OFFLINE


## Pair de cette instance (1 : hôte ou solo).
func local_peer_id() -> int:
	if mode != Mode.CLIENT:
		return 1
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return 0
	return multiplayer.get_unique_id()


# --- Commandes -------------------------------------------------------------------

## Envoie une commande pour `hero` (le héros du joueur de cette instance). Hors ligne et sur
## l'hôte, elle est appliquée aussitôt et le résultat est renvoyé ; chez un client, elle part
## vers l'hôte et le résultat arrive plus tard par le signal command_result.
func send_command(hero: Hero, cmd: Dictionary) -> Dictionary:
	if hero == null:
		return {}
	if loopback:
		cmd = _loopback(cmd)
	if mode == Mode.CLIENT:
		_cmd_seq = (_cmd_seq + 1) % 65536
		_c_cmd.rpc_id(1, _cmd_seq, HeroCommands.encode(cmd))
		return {}
	var r := HeroCommands.apply(hero, cmd)
	command_result.emit(cmd, r)
	return r


## --net-loopback : la commande fait l'aller-retour en octets ; tout écart est signalé.
func _loopback(cmd: Dictionary) -> Dictionary:
	var back := HeroCommands.decode(HeroCommands.encode(cmd))
	_loopback_count += 1
	if not HeroCommands.same(cmd, back):
		_loopback_errors += 1
		push_error("[net-loopback] commande altérée : %s -> %s" % [cmd, back])
	return back


## Vérifie l'aller-retour de chaque type de commande (jeu d'essai), puis affiche le bilan.
func loopback_self_test() -> bool:
	var ok := true
	var seen := {}
	for cmd in HeroCommands.samples():
		var bytes := HeroCommands.encode(cmd)
		var back := HeroCommands.decode(bytes)
		seen[cmd.t] = true
		if not HeroCommands.same(cmd, back):
			ok = false
			print("[net-loopback] ÉCHEC %s -> %s" % [cmd, back])
	for t in HeroCommands.TYPES:
		if not seen.has(t):
			ok = false
			print("[net-loopback] type sans essai : ", t)
	# Octets tronqués ou en trop : refusés.
	var b := HeroCommands.encode(HeroCommands.move(Vector3(1, 0, 2)))
	if not HeroCommands.decode(b.slice(0, b.size() - 1)).is_empty() or not HeroCommands.decode(b + PackedByteArray([0])).is_empty():
		ok = false
		print("[net-loopback] ÉCHEC : octets invalides acceptés")
	print("[net-loopback] essai : %d commandes de %d types, %s" % [HeroCommands.samples().size(), seen.size(), "OK" if ok else "ÉCHEC"])
	return ok


func loopback_report() -> String:
	return "[net-loopback] %d commandes de jeu passées par la sérialisation, %d altérée(s)" % [_loopback_count, _loopback_errors]


# --- Connexion ---------------------------------------------------------------------

func start_host() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS, CHANNELS)
	if err != OK:
		push_error("[net] impossible d'écouter le port %d (%s)" % [port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	print("[net] hôte à l'écoute sur le port %d (protocole %s)" % [port, PROTOCOL])
	return OK


func start_client() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(join_address, port, CHANNELS)
	if err != OK:
		connection_failed.emit("Hôte injoignable (%s)" % error_string(err))
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	_join_timer = JOIN_TIMEOUT
	last_error = ""
	print("[net] connexion à %s:%d…" % [join_address, port])
	return OK


## Rejoint l'hôte `address` (menu Rejoindre, ou --join) : salon ou partie en cours lancée en ligne de commande.
func join(address: String, at_port := DEFAULT_PORT) -> Error:
	if multiplayer.multiplayer_peer != null:
		shutdown()
	join_address = address
	port = at_port
	return start_client()


## Héberge un salon (menu Héberger, ou --host --lobby) et l'annonce sur le réseau local.
func host_lobby(size: int, bots: bool) -> Error:
	if multiplayer.multiplayer_peer == null or mode != Mode.HOST:
		var err := start_host()
		if err != OK:
			last_error = "Impossible d'héberger : port %d occupé" % port
			return err
	phase = Phase.LOBBY
	fill_bots = bots
	lobby.open(size, bots, player_name)
	discovery.start_host()
	return OK


## Ferme la connexion et revient au menu principal.
func leave() -> void:
	shutdown()
	go_to_menu()


func go_to_menu() -> void:
	phase = Phase.NONE
	pending_setup = {}
	_reload()


func _reload() -> void:
	reloading = true
	get_tree().paused = false
	get_tree().call_deferred("reload_current_scene")


func _on_peer_connected(id: int) -> void:
	if mode == Mode.HOST:
		print("[net] pair %d connecté, en attente de sa poignée de main" % id)


func _on_peer_disconnected(id: int) -> void:
	if mode != Mode.HOST:
		return
	var p: Dictionary = peers.get(id, {})
	peers.erase(id)
	print("[net] pair %d (%s) déconnecté" % [id, p.get("name", "?")])
	if phase == Phase.LOBBY:
		lobby.remove_peer(id)
	elif world != null:
		var hero := Game.unit_by_id(int(p.get("hero", 0))) as Hero
		world.on_peer_left(id)
		if hero != null:
			Game._announce("%s s'est déconnecté·e : un bot reprend %s" % [String(p.get("name", "?")), Game.hero_info(hero.hero_id).name],
				Color(1, 0.75, 0.45))
	elif phase == Phase.LOADING:
		lobby.remove_peer(id)
	peer_left.emit(id)


func _on_connected_to_server() -> void:
	_c_hello.rpc_id(1, protocol, player_name)


func _on_connection_failed() -> void:
	_fail("Hôte injoignable")


func _on_server_disconnected() -> void:
	print("[net] l'hôte a fermé la connexion")
	if phase == Phase.LOBBY or phase == Phase.LOADING:
		_fail("Connexion perdue : l'hôte a fermé le salon")
		return
	connection_failed.emit("Connexion perdue")
	if world != null:
		world.on_server_lost()


## Échec ou perte de la connexion d'un client : on prévient (menu, test) et on referme.
func _fail(reason: String) -> void:
	print("[net] ", reason)
	_join_timer = -1.0
	last_error = reason
	var was_lobby := phase == Phase.LOBBY or phase == Phase.LOADING
	shutdown()
	connection_failed.emit(reason)
	if was_lobby and not net_bot and not is_queued_for_deletion():
		go_to_menu()


## Client -> hôte : version du protocole et nom du joueur.
@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_hello(their_protocol: String, pname: String) -> void:
	if mode != Mode.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if their_protocol != PROTOCOL:
		_s_reject.rpc_id(id, "Version différente (hôte : %s, vous : %s)" % [PROTOCOL, their_protocol])
		_kick_later(id)
		return
	if phase == Phase.LOBBY:
		var why := lobby.add_peer(id, pname)
		if why != "":
			_s_reject.rpc_id(id, why)
			_kick_later(id)
			return
		peers[id] = {"name": String(lobby.player(id).name), "hero": 0, "ready": false}
		print("[net] %s (pair %d) entre dans le salon (%d/%d)" % [pname, id, lobby.players.size(), lobby.capacity()])
		_s_lobby_welcome.rpc_id(id, lobby.state())
		peer_joined.emit(id, pname)
		return
	if phase == Phase.LOADING or phase == Phase.GAME:
		_s_reject.rpc_id(id, "Partie en cours")
		_kick_later(id)
		return
	if world == null:
		_s_reject.rpc_id(id, "Partie pas encore prête")
		_kick_later(id)
		return
	var taken := ""
	for h in Game.heroes:
		if h.team == Game.RED and h.controller_peer == 0:
			taken = h.display_name
			break
	var hero := world.assign_hero(id, pname)
	if hero == null:
		_s_reject.rpc_id(id, "Partie pleine")
		_kick_later(id)
		return
	peers[id] = {"name": pname, "hero": hero.net_id, "ready": false}
	if world.spell_test != null:
		world.spell_test.prepare_hero(hero)
	print("[net] %s (pair %d) prend la place de %s" % [pname, id, taken if taken != "" else Game.hero_info(hero.hero_id).name])
	_s_welcome.rpc_id(id, {"protocol": PROTOCOL, "map_seed": map_seed, "team_size": world.team_size,
		"hero_id": hero.net_id, "team": hero.team, "time": Game.time, "structures": NetWorld.structures_signature()})
	peer_joined.emit(id, pname)


func _kick_later(id: int) -> void:
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id))


## Hôte -> client : accepté dans le salon (état complet).
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_lobby_welcome(st: Dictionary) -> void:
	_join_timer = -1.0
	phase = Phase.LOBBY
	lobby.apply_state(st)
	print("[net] entré dans le salon de %s (%d/%d)" % [lobby.host_name, lobby.players.size(), lobby.capacity()])
	lobby_joined.emit()


## Hôte : lance la partie si tous sont prêts. Renvoie le motif du refus, ou "".
func begin_game() -> String:
	if mode != Mode.HOST or phase != Phase.LOBBY:
		return "Pas de salon"
	var why := lobby.launch_blocker()
	if why != "":
		print("[lobby] lancement refusé : ", why)
		return why
	var setup := lobby.build_setup()
	var humans := 0
	for sl: Dictionary in setup.slots:
		if not sl.bot:
			humans += 1
	print("[lobby] partie lancée : %d contre %d, %d humain(s), %d bot(s)" % [setup.team_size, setup.team_size, humans, setup.slots.size() - humans])
	for id in peers:
		peers[id].ready = false
		peers[id].hero = 0
	_s_start.rpc(setup)
	_start_loading(setup)
	return ""


@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_start(setup: Dictionary) -> void:
	_start_loading(setup)


func _start_loading(setup: Dictionary) -> void:
	pending_setup = setup
	map_seed = int(setup.map_seed)
	phase = Phase.LOADING
	_reload()


## Hôte : sa carte et ses héros sont prêts ; on attend ceux des clients (jeu en pause).
func host_loaded() -> void:
	_loading_host = true
	_load_timer = LOAD_TIMEOUT
	_load_elapsed = 0.0
	get_tree().paused = true
	for id in peers:
		if peers[id].ready and world != null:
			world.on_client_ready(id)
	_check_loaded()


func _check_loaded() -> void:
	if not _loading_host:
		return
	var n := 0
	for id in peers:
		if peers[id].ready:
			n += 1
	_s_load_progress.rpc(n + 1, peers.size() + 1)
	load_progress.emit(n + 1, peers.size() + 1)
	if (n >= peers.size() and _load_elapsed >= load_hold) or _load_timer <= 0.0:
		_loading_host = false
		phase = Phase.GAME
		get_tree().paused = false
		print("[lobby] tous les joueurs ont chargé la carte : la partie commence")
		_s_go.rpc()
		game_go.emit()


@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_load_progress(n: int, total: int) -> void:
	load_progress.emit(n, total)


@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_go() -> void:
	phase = Phase.GAME
	game_go.emit()


## Rejouer : retour de tous au salon (l'hôte décide ; un client le demande).
func return_to_lobby() -> void:
	if mode == Mode.CLIENT:
		_c_replay.rpc_id(1)
		return
	if mode != Mode.HOST:
		return
	if phase != Phase.GAME and phase != Phase.LOADING:
		return
	lobby.reset_ready()
	phase = Phase.LOBBY
	pending_setup = {}
	print("[lobby] retour au salon")
	_s_return_lobby.rpc(lobby.state())
	_reload()


@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_replay() -> void:
	if mode == Mode.HOST and Game.ended:
		return_to_lobby()


@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_return_lobby(st: Dictionary) -> void:
	lobby.reset_ready()
	lobby.apply_state(st)
	phase = Phase.LOBBY
	pending_setup = {}
	print("[lobby] retour au salon")
	_reload()


## Hôte -> client : poignée de main acceptée.
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_welcome(info: Dictionary) -> void:
	_join_timer = -1.0
	welcome = info
	map_seed = int(info.get("map_seed", map_seed))
	print("[net] accepté par l'hôte : graine %d, %d contre %d, héros n°%d" % [map_seed, info.team_size, info.team_size, info.hero_id])
	connected.emit(info)


## Hôte -> client : refus (version, partie pleine…).
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_reject(reason: String) -> void:
	print("[net] refusé par l'hôte : ", reason)
	_fail(reason)


## Client -> hôte : carte construite, prêt à recevoir les entités et l'état.
@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or not peers.has(id):
		return
	peers[id].ready = true
	if world != null and (phase != Phase.LOADING or _loading_host):
		world.on_client_ready(id)
	_check_loaded()


## Client -> hôte : une commande pour son héros.
@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_cmd(_seq: int, bytes: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or not peers.has(id) or world == null:
		return
	var cmd := HeroCommands.decode(bytes)
	if cmd.is_empty():
		return
	var hero := Game.unit_by_id(int(peers[id].hero)) as Hero
	if hero == null or hero.controller_peer != id:
		return
	var r := HeroCommands.apply(hero, cmd)
	if String(r.get("msg", "")) != "" or cmd.t in ["buy", "sell", "learn", "use_item"]:
		_s_cmd_result.rpc_id(id, bytes, bool(r.ok), String(r.get("msg", "")))


## Hôte -> client : résultat d'une commande (message pour le joueur).
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_cmd_result(cmd_bytes: PackedByteArray, ok: bool, msg: String) -> void:
	command_result.emit(HeroCommands.decode(cmd_bytes), {"ok": ok, "msg": msg, "color": HeroCommands.MSG_COLOR})


## Hôte -> clients : événements (apparitions, disparitions, effets, animations, projectiles).
## `t` : Game.time de l'hôte à l'envoi ; le client les rejoue quand son temps de rendu l'atteint.
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_events(t: float, events: Array) -> void:
	if world != null:
		world.queue_events(t, events)


## Hôte -> clients : instantané d'état (voir NetWorld).
@rpc("authority", "call_remote", "unreliable_ordered", CH_SNAPSHOT)
func _s_snap(bytes: PackedByteArray) -> void:
	_bytes_snap += bytes.size()
	if world != null:
		world.apply_snapshot(bytes)


## Hôte -> client : état privé des héros de son équipe (rangs, recharges, objets, statistiques),
## et objets des ennemis que son équipe voit.
@rpc("authority", "call_remote", "unreliable_ordered", CH_SNAPSHOT)
func _s_private(states: Array, foes: Array) -> void:
	if world != null:
		world.apply_private(states, foes)


## Client -> hôte : mesures du test de fumée (voir NetSmokeDriver).
@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_probe(kind: String, data: Array) -> void:
	if mode == Mode.HOST and world != null:
		world.on_probe(multiplayer.get_remote_sender_id(), kind, data)


## Hôte -> client : bilan des mesures du test de fumée.
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_probe_report(report: Dictionary) -> void:
	if world != null:
		world.on_probe_report(report)


# --- Mesures -------------------------------------------------------------------------

func note_sent(kind: String, size: int) -> void:
	if kind == "snap":
		_bytes_snap += size
	else:
		_bytes_events += size


## Octets envoyés et reçus par l'hôte ENet (en-têtes du protocole compris).
func enet_totals() -> Vector2i:
	var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if mp == null or mp.host == null:
		return Vector2i.ZERO
	return Vector2i(int(mp.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)),
		int(mp.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)))


var total_sent := 0
var total_recv := 0
var _stats_elapsed := 0.0


func _process(delta: float) -> void:
	if mode == Mode.OFFLINE:
		return
	if _join_timer > 0.0:
		_join_timer -= delta
		if _join_timer <= 0.0:
			_fail("Hôte injoignable")
			return
	if _loading_host:
		_load_timer -= delta
		var was := _load_elapsed
		_load_elapsed += delta
		if _load_timer <= 0.0 or (load_hold > 0.0 and was < load_hold and _load_elapsed >= load_hold):
			_check_loaded()
	_stats_timer += delta
	_stats_elapsed += delta
	if _stats_timer >= 5.0:
		var t := enet_totals() # remis à zéro à chaque lecture
		total_sent += t.x
		total_recv += t.y
		if show_stats:
			print("[net-stats] %s : émis %.1f Ko/s, reçus %.1f Ko/s (instantanés %.1f Ko/s, événements %.1f Ko/s)" % [
				"hôte" if mode == Mode.HOST else "client", t.x / _stats_timer / 1024.0, t.y / _stats_timer / 1024.0,
				_bytes_snap / _stats_timer / 1024.0, _bytes_events / _stats_timer / 1024.0])
		_bytes_snap = 0
		_bytes_events = 0
		_stats_timer = 0.0


func shutdown() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	mode = Mode.OFFLINE
	peers.clear()
	_join_timer = -1.0
	_loading_host = false
	if discovery != null:
		discovery.stop()
