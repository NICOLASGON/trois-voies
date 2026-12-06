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

signal command_result(cmd: Dictionary, result: Dictionary)
## Client : poignée de main acceptée ({map_seed, team_size, hero_id, team, protocol}).
signal connected(welcome: Dictionary)
## Client : échec de connexion ou refus de l'hôte (raison lisible).
signal connection_failed(reason: String)
signal peer_joined(peer_id: int, player_name: String)
signal peer_left(peer_id: int)

enum Mode { OFFLINE, HOST, CLIENT }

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


func is_client() -> bool:
	return mode == Mode.CLIENT


func is_host_online() -> bool:
	return mode == Mode.HOST


func is_online() -> bool:
	return mode != Mode.OFFLINE


## Pair de cette instance (1 : hôte ou solo).
func local_peer_id() -> int:
	return multiplayer.get_unique_id() if mode == Mode.CLIENT else 1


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
	print("[net] connexion à %s:%d…" % [join_address, port])
	return OK


func _on_peer_connected(id: int) -> void:
	if mode == Mode.HOST:
		print("[net] pair %d connecté, en attente de sa poignée de main" % id)


func _on_peer_disconnected(id: int) -> void:
	if mode != Mode.HOST:
		return
	var p: Dictionary = peers.get(id, {})
	peers.erase(id)
	print("[net] pair %d (%s) déconnecté" % [id, p.get("name", "?")])
	if world != null:
		world.on_peer_left(id)
	peer_left.emit(id)


func _on_connected_to_server() -> void:
	_c_hello.rpc_id(1, PROTOCOL, player_name)


func _on_connection_failed() -> void:
	connection_failed.emit("Hôte injoignable")


func _on_server_disconnected() -> void:
	print("[net] l'hôte a fermé la connexion")
	connection_failed.emit("Connexion perdue")
	if world != null:
		world.on_server_lost()


## Client -> hôte : version du protocole et nom du joueur.
@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_hello(protocol: String, pname: String) -> void:
	if mode != Mode.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_s_reject.rpc_id(id, "Version différente (hôte : %s)" % PROTOCOL)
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
	print("[net] %s (pair %d) prend la place de %s" % [pname, id, taken if taken != "" else Game.hero_info(hero.hero_id).name])
	_s_welcome.rpc_id(id, {"protocol": PROTOCOL, "map_seed": map_seed, "team_size": world.team_size,
		"hero_id": hero.net_id, "team": hero.team, "time": Game.time, "structures": NetWorld.structures_signature()})
	peer_joined.emit(id, pname)


func _kick_later(id: int) -> void:
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id))


## Hôte -> client : poignée de main acceptée.
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_welcome(info: Dictionary) -> void:
	welcome = info
	map_seed = int(info.get("map_seed", map_seed))
	print("[net] accepté par l'hôte : graine %d, %d contre %d, héros n°%d" % [map_seed, info.team_size, info.team_size, info.hero_id])
	connected.emit(info)


## Hôte -> client : refus (version, partie pleine…).
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_reject(reason: String) -> void:
	print("[net] refusé par l'hôte : ", reason)
	connection_failed.emit(reason)


## Client -> hôte : carte construite, prêt à recevoir les entités et l'état.
@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or not peers.has(id) or world == null:
		return
	peers[id].ready = true
	world.on_client_ready(id)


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


## Hôte -> client : état privé des héros de son équipe (rangs, recharges, objets, statistiques).
@rpc("authority", "call_remote", "unreliable_ordered", CH_SNAPSHOT)
func _s_private(states: Array) -> void:
	if world != null:
		world.apply_private(states)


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
