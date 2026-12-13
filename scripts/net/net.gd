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
##   --net-stats            débit (octets par seconde) : journal toutes les 5 s, et cadre en jeu
##   --net-lag=ms           (v4) délai simulé ajouté à chaque paquet, dans chaque sens
##   --net-jitter=ms        (v4) variation aléatoire du délai simulé (0 à ms)
##   --net-loss=pourcent    (v4) pertes simulées (paquets non fiables perdus, fiables retardés)
##   --net-audit            (v4) vérifie qu'aucune position ennemie hors de vue n'est envoyée ni reçue
##   --net-autopause=s      (v4) durée de la pause automatique à la déconnexion d'un humain (30 s)
##   --token=jeton          (v4) jeton de session (sinon celui mémorisé pour ce nom dans settings.cfg)
##   --net-bot              client piloté par NetSmokeDriver (test de fumée automatique)
##   --net-smoke-seconds=N  durée maximale du test de fumée (secondes réelles)
##   --lobby                avec --host : ouvre le salon au lieu de lancer aussitôt la partie
##   --no-bots              salon : pas de bots en renfort
##   --lobby-name=texte     avec --host --lobby : nom du salon (« Salon de <nom> » par défaut ; sur un
##                          serveur, le nom du salon est --name=)
##   --protocol=texte       (essais) se présente avec une autre version du protocole
##   --server               serveur de salons en ligne : hôte sans joueur (implique --host --lobby
##                          --dedicated), départ seul quand tous sont prêts (compte à rebours),
##                          cadence bridée à 60 images/s, retour seul au salon
##   --register=hôte[:port] serveur : s'inscrit auprès de cet annuaire (au lieu de la découverte LAN)
##   --public-address=…     serveur : adresse annoncée à l'annuaire
##   --public-port=N        serveur : port annoncé à l'annuaire (0 : celui de --port)
##   --directory-key=clé    clé partagée entre l'annuaire et les serveurs
##   --idle-reset=s         serveur : retour au salon après s secondes de partie sans joueur (60)
##   --directory[=port]     rôle annuaire seul (port 7351 par défaut) : ni menu, ni carte
##
## Phases (v3) : NONE (menu, ou partie lancée en ligne de commande), LOBBY (salon), LOADING (carte en
## construction chez chacun), GAME (partie lancée depuis le salon). Le salon, la discussion, le ping
## et le vote d'abandon sont dans l'enfant « Lobby » (NetLobby) ; la découverte LAN dans « Discovery ».
## Passer du salon à la partie (et revenir) recharge la scène principale sans fermer la connexion.
##
## v4 : jeton de session (reconnexion : le joueur retrouve son héros, repris entre-temps par un bot),
## pause globale décidée par l'hôte et pause automatique à la déconnexion d'un humain, conditions
## réseau simulées (NetSimPeer), expulsion d'un joueur du salon.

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
## Pause de la partie : {on, by, peer, auto, left (s avant la reprise automatique, -1), resume_in (s, -1)}.
signal pause_changed(state: Dictionary)
## Hôte : un client demande une pause (l'hôte décide).
signal pause_requested(peer_id: int, player_name: String)
## Client : état de la reconnexion (texte pour l'écran « Connexion perdue »).
signal reconnect_status(text: String)

enum Mode { OFFLINE, HOST, CLIENT }
enum Phase { NONE, LOBBY, LOADING, GAME }

## Version du protocole : l'hôte refuse un client différent.
const PROTOCOL := "moba-net-6"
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
const RESUME_COUNTDOWN := 3.0 ## s de compte à rebours avant la reprise
const PAUSE_REQUEST_INTERVAL := 10.0 ## s entre deux demandes de pause d'un même joueur
const RECONNECT_TRIES := 10
const RECONNECT_EVERY := 3.0 ## s entre deux tentatives de reconnexion
const DEFAULT_DIRECTORY_PORT := 7351
const ENDED_RESET := 45.0 ## serveur : s après la fin de partie avant le retour seul au salon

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
var lobby_name_arg := "" ## --lobby-name=… : nom du salon ouvert en ligne de commande
var protocol := PROTOCOL ## version annoncée (--protocol=… pour les essais de refus)
# --- Serveur dédié et annuaire ---
var server := false ## --server : salon en ligne hébergé par un serveur sans joueur
var register_address := "" ## --register=hôte[:port] : annuaire où inscrire ce salon
var public_address := "" ## --public-address=… : adresse annoncée à l'annuaire
var public_port := 0 ## --public-port=N : port annoncé (0 : port)
var directory_key := "" ## --directory-key=… : clé partagée avec l'annuaire
var idle_reset := 60.0 ## --idle-reset=s : partie sans aucun joueur depuis s secondes : retour au salon
var directory_role := false ## --directory[=port] : cette instance n'est que l'annuaire
var directory_port := DEFAULT_DIRECTORY_PORT
var directory: NetDirectory
var _idle_time := 0.0 ## serveur : s de chargement ou de partie sans aucun pair connecté
var _ended_time := 0.0 ## serveur : s depuis la fin de la partie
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
# --- v4 : conditions simulées, audit ---
var sim_lag := 0.0
var sim_jitter := 0.0
var sim_loss := 0.0
var audit := false
## Texte du cadre --net-stats (mis à jour chaque seconde).
var stats_text := ""
var _stats_1s := 0.0
var _stats_1s_sent := 0
var _stats_1s_recv := 0
# --- v4 : sessions et reconnexion ---
var session_token := "" ## client : jeton donné par l'hôte
var _cli_token := "" ## --token=…
## Hôte : joueurs partis en cours de partie, par jeton : {name, hero (net_id), peer (ancien pair)}.
var departed := {}
var reconnecting := false ## client : tentatives de reconnexion en cours
var _reconnect_left := 0
var _reconnect_timer := -1.0
var pending_rejoin := {} ## client : poignée de main d'une reconnexion, à reprendre après rechargement
var rejoin_count := 0 ## hôte : reconnexions acceptées
var rejoined := false ## client : la partie en cours vient d'une reconnexion
# --- v4 : pause ---
var auto_pause_time := 30.0
var pause := {"on": false} ## état courant (voir pause_changed)
var _pause_auto_left := -1.0
var _resume_left := -1.0
var _pause_wait_token := "" ## pause automatique : jeton du joueur attendu
var _pause_requests := {} ## pair -> instant (ms) de sa dernière demande


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_args()
	lobby = NetLobby.new()
	lobby.name = "Lobby"
	add_child(lobby)
	discovery = LanDiscovery.new()
	discovery.name = "Discovery"
	add_child(discovery)
	directory = NetDirectory.new()
	directory.name = "Directory"
	add_child(directory)
	_load_settings()
	if LobbyBot.wanted():
		var bot := LobbyBot.new()
		bot.name = "LobbyBot"
		add_child(bot)
	if NetV4Test.wanted():
		var v4 := NetV4Test.new()
		v4.name = "NetV4Test"
		add_child(v4)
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
		elif a.begins_with("--lobby-name="):
			lobby_name_arg = a.substr("--lobby-name=".length()).strip_edges()
		elif a == "--no-bots":
			fill_bots = false
		elif a.begins_with("--protocol="):
			protocol = a.get_slice("=", 1)
		elif a.begins_with("--load-hold="):
			load_hold = a.get_slice("=", 1).to_float()
		elif a.begins_with("--net-lag="):
			sim_lag = a.get_slice("=", 1).to_float()
		elif a.begins_with("--net-jitter="):
			sim_jitter = a.get_slice("=", 1).to_float()
		elif a.begins_with("--net-loss="):
			sim_loss = a.get_slice("=", 1).to_float()
		elif a == "--net-audit":
			audit = true
		elif a.begins_with("--net-autopause="):
			auto_pause_time = maxf(a.get_slice("=", 1).to_float(), 0.0)
		elif a.begins_with("--token="):
			_cli_token = a.get_slice("=", 1)
		elif a == "--server":
			server = true
			want_host = true
			want_lobby = true
			dedicated = true
		elif a.begins_with("--register="):
			register_address = a.get_slice("=", 1)
		elif a.begins_with("--public-address="):
			public_address = a.get_slice("=", 1)
		elif a.begins_with("--public-port="):
			public_port = clampi(a.get_slice("=", 1).to_int(), 0, 65535)
		elif a.begins_with("--directory-key="):
			directory_key = a.get_slice("=", 1)
		elif a.begins_with("--idle-reset="):
			idle_reset = maxf(a.get_slice("=", 1).to_float(), 1.0)
		elif a == "--directory" or a.begins_with("--directory="):
			directory_role = true
			if a.contains("="):
				directory_port = clampi(a.get_slice("=", 1).to_int(), 1024, 65535)
	if server:
		# Sans écran, Godot tournerait sinon à pleine vitesse (100 % d'un cœur).
		Engine.max_fps = 60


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


## Jeton de session mémorisé pour ce nom de joueur (reconnexion après un redémarrage du jeu).
func stored_token() -> String:
	if _cli_token != "":
		return _cli_token
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return ""
	return String(cfg.get_value("session", player_name, ""))


func _store_token(token: String) -> void:
	session_token = token
	if token == "":
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("session", player_name, token)
	cfg.save(SETTINGS_PATH)


static func _new_token() -> String:
	return "%08x%08x" % [randi(), randi()]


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
	multiplayer.multiplayer_peer = _wrap(peer)
	mode = Mode.HOST
	print("[net] hôte à l'écoute sur le port %d (protocole %s)" % [port, PROTOCOL])
	return OK


## Conditions réseau simulées (--net-lag, --net-jitter, --net-loss) : enveloppe du pair ENet.
func _wrap(peer: ENetMultiplayerPeer) -> MultiplayerPeer:
	if sim_lag <= 0.0 and sim_jitter <= 0.0 and sim_loss <= 0.0:
		return peer
	print("[net] conditions simulées : délai %d ms, gigue %d ms, pertes %.1f %%" % [int(sim_lag), int(sim_jitter), sim_loss])
	return NetSimPeer.new(peer, sim_lag, sim_jitter, sim_loss)


## Pair ENet sous-jacent (sous l'éventuelle simulation), ou null.
func enet_peer() -> ENetMultiplayerPeer:
	var mp := multiplayer.multiplayer_peer
	if mp is NetSimPeer:
		return (mp as NetSimPeer).inner
	return mp as ENetMultiplayerPeer


## Aller-retour ajouté par la simulation locale (ms).
func sim_extra_rtt() -> int:
	var mp := multiplayer.multiplayer_peer
	return (mp as NetSimPeer).extra_rtt_ms() if mp is NetSimPeer else 0


func start_client() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(join_address, port, CHANNELS)
	if err != OK:
		if reconnecting:
			_reconnect_failed("Hôte injoignable (%s)" % error_string(err))
			return err
		connection_failed.emit("Hôte injoignable (%s)" % error_string(err))
		return err
	multiplayer.multiplayer_peer = _wrap(peer)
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
## `lobby_name` vide : « Salon de <nom du joueur> » ; sur un serveur, le nom du salon est --name=.
func host_lobby(size: int, bots: bool, lobby_name := "") -> Error:
	if multiplayer.multiplayer_peer == null or mode != Mode.HOST:
		var err := start_host()
		if err != OK:
			last_error = "Impossible d'héberger : port %d occupé" % port
			return err
	phase = Phase.LOBBY
	fill_bots = bots
	lobby.open(size, bots, player_name, player_name if server else lobby_name)
	if server and register_address != "":
		directory.start_register(register_address, directory_key)
	else:
		discovery.start_host()
	return OK


## Ferme la connexion et revient au menu principal.
func leave() -> void:
	shutdown()
	go_to_menu()


func go_to_menu() -> void:
	reconnecting = false
	pending_rejoin = {}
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
		var was_human := hero != null and hero.controller_peer == id
		world.on_peer_left(id)
		if hero != null and was_human:
			var pname := String(p.get("name", "?"))
			Game._announce("%s s'est déconnecté·e : un bot reprend %s" % [pname, Game.hero_info(hero.hero_id).name],
				Color(1, 0.75, 0.45))
			# Place gardée pour une reconnexion (même jeton, ou à défaut même nom).
			var token := String(p.get("token", ""))
			if token == "":
				token = "nom:" + pname
			departed[token] = {"name": pname, "hero": hero.net_id, "peer": id}
			print("[net] place de %s gardée pour une reconnexion (%s, or %d, %d objet(s), niveau %d)" % [pname,
				Game.hero_info(hero.hero_id).name, int(hero.gold), hero.items.size(), hero.level])
			if not Game.ended:
				pause_game(pname, 0, true, token)
	elif phase == Phase.LOADING:
		lobby.remove_peer(id)
	peer_left.emit(id)


func _on_connected_to_server() -> void:
	var token := session_token if session_token != "" else stored_token()
	_c_hello.rpc_id(1, protocol, player_name, token)


func _on_connection_failed() -> void:
	_fail("Hôte injoignable")


func _on_server_disconnected() -> void:
	print("[net] l'hôte a fermé la connexion")
	if reconnecting:
		_reconnect_failed("Connexion refusée")
		return
	if phase == Phase.LOBBY or phase == Phase.LOADING:
		_fail("Connexion perdue : l'hôte a fermé le salon")
		return
	lose_connection()


## Client en partie : la connexion à l'hôte est perdue. Écran « Connexion perdue » et tentatives
## de reconnexion automatiques (le même jeton rend au joueur son héros).
func lose_connection() -> void:
	if mode != Mode.CLIENT:
		return
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	if pause.get("on", false):
		_s_pause({"on": false})
	if not Game.ended:
		begin_reconnect()
	connection_failed.emit("Connexion perdue")
	if world != null:
		world.on_server_lost()


## Client : tentatives de reconnexion (toutes les RECONNECT_EVERY s, RECONNECT_TRIES fois).
func begin_reconnect() -> void:
	if join_address == "":
		return
	reconnecting = true
	_reconnect_left = RECONNECT_TRIES
	_reconnect_timer = 0.5
	reconnect_status.emit("Nouvelle tentative dans un instant…")


## Bouton « Se reconnecter » : nouvelle tentative tout de suite.
func reconnect_now() -> void:
	if not reconnecting:
		begin_reconnect()
	_reconnect_left = maxi(_reconnect_left, 1)
	_reconnect_timer = 0.01


func _try_reconnect() -> void:
	_reconnect_left -= 1
	print("[net] tentative de reconnexion à %s:%d (%d restante(s))" % [join_address, port, _reconnect_left])
	reconnect_status.emit("Reconnexion à %s… (essai %d sur %d)" % [join_address, RECONNECT_TRIES - _reconnect_left, RECONNECT_TRIES])
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	start_client()


func _reconnect_failed(reason: String) -> void:
	print("[net] reconnexion : ", reason)
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	_join_timer = -1.0
	if _reconnect_left <= 0:
		reconnecting = false
		reconnect_status.emit("Échec de la reconnexion : %s" % reason)
		return
	_reconnect_timer = RECONNECT_EVERY
	reconnect_status.emit("%s : nouvelle tentative dans %d s" % [reason, int(RECONNECT_EVERY)])


## Échec ou perte de la connexion d'un client : on prévient (menu, test) et on referme.
func _fail(reason: String) -> void:
	if reconnecting:
		_reconnect_failed(reason)
		return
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
func _c_hello(their_protocol: String, pname: String, token: String) -> void:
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
		var tk := _new_token()
		peers[id] = {"name": String(lobby.player(id).name), "hero": 0, "ready": false, "token": tk}
		print("[net] %s (pair %d) entre dans le salon (%d/%d)" % [pname, id, lobby.players.size(), lobby.capacity()])
		_s_lobby_welcome.rpc_id(id, lobby.state(), tk)
		peer_joined.emit(id, pname)
		return
	if world != null and phase != Phase.LOADING:
		var key := _find_departed(token, pname)
		if key != "":
			_rejoin(id, key)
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
	var tk := _new_token()
	peers[id] = {"name": pname, "hero": hero.net_id, "ready": false, "token": tk}
	if world.spell_test != null:
		world.spell_test.prepare_hero(hero)
	print("[net] %s (pair %d) prend la place de %s" % [pname, id, taken if taken != "" else Game.hero_info(hero.hero_id).name])
	_s_welcome.rpc_id(id, _welcome_info(hero, tk, false))
	peer_joined.emit(id, pname)


func _welcome_info(hero: Hero, token: String, rejoin: bool) -> Dictionary:
	return {"protocol": PROTOCOL, "map_seed": map_seed, "team_size": world.team_size, "hero_id": hero.net_id,
		"team": hero.team, "time": Game.time, "structures": NetWorld.structures_signature(), "token": token,
		"reconnect": rejoin, "phase": "game" if phase == Phase.GAME else "", "pause": pause}


## Place gardée pour ce joueur : par jeton, sinon par nom. Renvoie sa clé dans `departed`, ou "".
func _find_departed(token: String, pname: String) -> String:
	if token != "" and departed.has(token):
		return token
	for k: String in departed:
		if String(departed[k].name) == pname:
			return k
	return ""


## Hôte : le joueur revient (même jeton ou même nom) et retrouve son héros, avec or, objets, niveaux
## et rangs (le bot qui le tenait s'efface). Le client reçoit ensuite l'état complet (on_client_ready).
func _rejoin(id: int, key: String) -> void:
	var rec: Dictionary = departed[key]
	departed.erase(key)
	rejoin_count += 1
	var hero := Game.unit_by_id(int(rec.hero)) as Hero
	if hero == null or hero.is_human():
		_s_reject.rpc_id(id, "Partie en cours")
		_kick_later(id)
		return
	var pname := String(rec.name)
	var tk := key if not key.begins_with("nom:") else _new_token()
	world.give_hero(hero, id, pname)
	peers[id] = {"name": pname, "hero": hero.net_id, "ready": false, "token": tk}
	lobby.rename_peer(int(rec.peer), id)
	var ranks := PackedInt32Array()
	for a in hero.abilities:
		ranks.append(int(a.get("rank", 0)))
	var items := PackedStringArray()
	for it in hero.items:
		items.append(String(it.id))
	print("[net] %s s'est reconnecté·e (pair %d, %s) : reprend %s, or %d, objets [%s], niveau %d, rangs %s" % [pname, id,
		"jeton" if key == tk else "nom", Game.hero_info(hero.hero_id).name, int(hero.gold), ",".join(items), hero.level, str(ranks)])
	Game._announce("%s s'est reconnecté·e" % pname, Color(0.6, 1.0, 0.6))
	_s_welcome.rpc_id(id, _welcome_info(hero, tk, true))
	peer_joined.emit(id, pname)
	if pause.get("on", false) and pause.get("auto", false) and _pause_wait_token == key:
		resume_game()


func _kick_later(id: int) -> void:
	get_tree().create_timer(0.5, true, false, true).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id))


## Hôte -> client : accepté dans le salon (état complet).
@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_lobby_welcome(st: Dictionary, token: String) -> void:
	_join_timer = -1.0
	_store_token(token)
	phase = Phase.LOBBY
	lobby.apply_state(st)
	print("[net] entré dans le salon de %s : « %s » (%d/%d)" % [lobby.host_name, lobby.lobby_name, lobby.players.size(), lobby.capacity()])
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
	lobby.prune(peers)
	departed.clear()
	_loading_host = false
	if pause.get("on", false):
		_unpause()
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
	_store_token(String(info.get("token", "")))
	phase = Phase.GAME if String(info.get("phase", "")) == "game" else Phase.NONE
	rejoined = bool(info.get("reconnect", false))
	print("[net] accepté par l'hôte : graine %d, %d contre %d, héros n°%d%s" % [map_seed, info.team_size, info.team_size,
		info.hero_id, " (reconnexion)" if rejoined else ""])
	var p: Dictionary = info.get("pause", {})
	pause = p if p.get("on", false) else {"on": false}
	if reconnecting or world != null:
		# Reconnexion depuis une partie en cours : la scène est reconstruite, puis la partie reprise.
		reconnecting = false
		pending_rejoin = info
		_reload()
		return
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
	if pause.get("on", false):
		return # partie en pause : les ordres sont ignorés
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


# --- Pause (décision 5 du plan) ------------------------------------------------------
# L'hôte seul met la partie en pause (Échap : « Pause pour tous ») ; un client peut la demander,
# l'hôte décide (accordée d'office par un hôte sans joueur). À la déconnexion d'un humain, pause
# automatique de auto_pause_time s au plus, levée plus tôt s'il revient. Reprise après un compte
# à rebours de 3 s. Game.time est figé chez l'hôte (arbre en pause) et chez les clients (horloge
# estimée gelée, voir NetWorld.freeze_clock), sans dérive à la reprise.

func is_paused() -> bool:
	return bool(pause.get("on", false))


## Hôte : met la partie en pause pour tous (`auto` : déconnexion de `wait_token`).
func pause_game(by: String, by_peer := 1, auto := false, wait_token := "") -> void:
	if mode != Mode.HOST or world == null or Game.ended or phase == Phase.LOADING or phase == Phase.LOBBY:
		return
	if is_paused():
		if _resume_left >= 0.0 and not auto:
			_resume_left = -1.0 # nouvelle pause pendant le compte à rebours
			pause.resume_in = -1.0
			pause.by = by
			pause.peer = by_peer
			_send_pause()
		return
	if auto and auto_pause_time <= 0.0:
		return
	get_tree().paused = true
	_pause_auto_left = auto_pause_time if auto else -1.0
	_pause_wait_token = wait_token
	pause = {"on": true, "by": by, "peer": by_peer, "auto": auto, "left": _pause_auto_left, "resume_in": -1.0, "time": Game.time}
	print("[pause] partie en pause par %s%s, Game.time %.3f" % [by, " (déconnexion, %d s au plus)" % int(auto_pause_time) if auto else "", Game.time])
	_send_pause()


## Hôte : reprise après le compte à rebours.
func resume_game() -> void:
	if mode != Mode.HOST or not is_paused() or _resume_left >= 0.0:
		return
	_resume_left = RESUME_COUNTDOWN
	_pause_auto_left = -1.0
	pause.left = -1.0
	pause.resume_in = RESUME_COUNTDOWN
	print("[pause] reprise dans %d s" % int(RESUME_COUNTDOWN))
	_send_pause()


func _unpause() -> void:
	_resume_left = -1.0
	_pause_auto_left = -1.0
	_pause_wait_token = ""
	pause = {"on": false, "time": Game.time}
	if not Game.ended:
		get_tree().paused = false
	print("[pause] reprise de la partie, Game.time %.3f" % Game.time)
	_send_pause()


func _send_pause() -> void:
	if mode == Mode.HOST:
		for id in peers:
			_s_pause.rpc_id(id, pause)
	_pause_received_ms = Time.get_ticks_msec()
	pause_changed.emit(pause)


var _pause_received_ms := 0


## Secondes écoulées (temps réel) depuis le dernier état de pause reçu (comptes à rebours affichés).
func pause_elapsed() -> float:
	return (Time.get_ticks_msec() - _pause_received_ms) / 1000.0


@rpc("authority", "call_remote", "reliable", CH_RELIABLE)
func _s_pause(st: Dictionary) -> void:
	var was := is_paused()
	pause = st
	_pause_received_ms = Time.get_ticks_msec()
	var now := is_paused()
	if now != was:
		if not Game.ended:
			get_tree().paused = now
		if world != null:
			world.freeze_clock(now)
		print("[pause] %s, Game.time %.3f" % ["partie en pause par " + String(st.get("by", "?")) if now else "reprise de la partie", Game.time])
	pause_changed.emit(st)


## Demande de pause du joueur de cette instance (l'hôte la décrète, un client la demande).
func request_pause() -> void:
	if mode == Mode.HOST:
		pause_game(player_name, 1)
	elif mode == Mode.CLIENT:
		_c_pause_request.rpc_id(1)


## Demande de reprise (hôte : toujours ; client : s'il est l'auteur de la pause).
func request_resume() -> void:
	if mode == Mode.HOST:
		resume_game()
	elif mode == Mode.CLIENT:
		_c_resume_request.rpc_id(1)


## Vrai si l'hôte a un joueur devant l'écran (il décide des pauses demandées).
func host_plays() -> bool:
	return not dedicated and DisplayServer.get_name() != "headless" and Game.local_hero != null \
		and Game.local_hero.controller_peer == 1


@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_pause_request() -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or not peers.has(id) or is_paused():
		return
	var now := Time.get_ticks_msec()
	if now - int(_pause_requests.get(id, -100000)) < int(PAUSE_REQUEST_INTERVAL * 1000.0):
		return
	_pause_requests[id] = now
	var pname := String(peers[id].name)
	print("[pause] %s demande une pause" % pname)
	if host_plays():
		pause_requested.emit(id, pname)
	else:
		pause_game(pname, id)


## Hôte : accorde la pause demandée par `peer`.
func grant_pause(peer: int) -> void:
	if peers.has(peer):
		pause_game(String(peers[peer].name), peer)


@rpc("any_peer", "call_remote", "reliable", CH_RELIABLE)
func _c_resume_request() -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and is_paused() and (int(pause.get("peer", 0)) == id or not host_plays()):
		resume_game()


# --- Salon : expulsion ---------------------------------------------------------------

## Hôte : expulse un joueur du salon.
func kick(peer: int) -> void:
	if mode != Mode.HOST or phase != Phase.LOBBY or peer == 1 or not peers.has(peer):
		return
	var pname := String(peers[peer].name)
	print("[lobby] %s est expulsé·e par l'hôte" % pname)
	lobby.announce("%s a été expulsé·e du salon" % pname)
	_s_reject.rpc_id(peer, "Expulsé·e du salon par l'hôte")
	_kick_later(peer)


# --- Mesures -------------------------------------------------------------------------

func note_sent(kind: String, size: int) -> void:
	if kind == "snap":
		_bytes_snap += size
	else:
		_bytes_events += size


## Octets envoyés et reçus par l'hôte ENet (en-têtes du protocole compris).
func enet_totals() -> Vector2i:
	var mp := enet_peer()
	if mp == null or mp.host == null:
		return Vector2i.ZERO
	return Vector2i(int(mp.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)),
		int(mp.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)))


var total_sent := 0
var total_recv := 0
var _stats_elapsed := 0.0


func _process(delta: float) -> void:
	if reconnecting and _reconnect_timer > 0.0:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_try_reconnect()
	if mode == Mode.HOST and is_paused():
		if _resume_left >= 0.0:
			_resume_left -= delta
			if _resume_left <= 0.0:
				_unpause()
		elif _pause_auto_left >= 0.0:
			_pause_auto_left -= delta
			if _pause_auto_left <= 0.0:
				print("[pause] fin de la pause automatique")
				resume_game()
	if mode == Mode.OFFLINE:
		return
	if server and mode == Mode.HOST:
		_server_tick(delta)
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
	_stats_1s += delta
	if _stats_1s >= 1.0:
		var t := enet_totals() # remis à zéro à chaque lecture
		total_sent += t.x
		total_recv += t.y
		_stats_1s_sent += t.x
		_stats_1s_recv += t.y
		if show_stats:
			var sim := ""
			var mp := multiplayer.multiplayer_peer
			if mp is NetSimPeer:
				var sp := mp as NetSimPeer
				sim = "\nSimulé : +%d ms, gigue %d ms, pertes %.0f %% (%d perdus, %d réémis)" % [int(sim_lag), int(sim_jitter), sim_loss, sp.dropped, sp.resent]
			stats_text = "Reçu %.1f Ko/s · émis %.1f Ko/s · ping %d ms%s" % [t.y / _stats_1s / 1024.0, t.x / _stats_1s / 1024.0,
				lobby.my_ping(), sim]
		_stats_1s = 0.0
	if _stats_timer >= 5.0:
		if show_stats:
			var extra := ""
			if world != null and mode == Mode.HOST:
				extra = ", plus gros morceau d'instantané %d o, plus gros état privé %d o" % [world.max_chunk, world.max_private]
			var mp := multiplayer.multiplayer_peer
			if mp is NetSimPeer:
				extra += ", simulés : %d paquets perdus, %d réémis" % [(mp as NetSimPeer).dropped, (mp as NetSimPeer).resent]
			print("[net-stats] %s : émis %.1f Ko/s, reçus %.1f Ko/s (instantanés %.1f Ko/s, événements %.1f Ko/s)%s" % [
				"hôte" if mode == Mode.HOST else "client", _stats_1s_sent / _stats_timer / 1024.0, _stats_1s_recv / _stats_timer / 1024.0,
				_bytes_snap / _stats_timer / 1024.0, _bytes_events / _stats_timer / 1024.0, extra])
		_stats_1s_sent = 0
		_stats_1s_recv = 0
		_bytes_snap = 0
		_bytes_events = 0
		_stats_timer = 0.0


## Serveur : retour seul au salon quand la partie est finie depuis ENDED_RESET s sans que personne
## ait demandé « Retour au salon », ou quand plus aucun joueur n'est connecté depuis idle_reset s
## (les bots ne jouent pas seuls indéfiniment). Temps réel : Net tourne même jeu en pause.
func _server_tick(delta: float) -> void:
	if phase != Phase.LOADING and phase != Phase.GAME:
		_idle_time = 0.0
		_ended_time = 0.0
		return
	_idle_time = _idle_time + delta if peers.is_empty() else 0.0
	_ended_time = _ended_time + delta if phase == Phase.GAME and Game.ended else 0.0
	if _idle_time >= idle_reset:
		print("[server] aucun joueur depuis %d s : retour au salon" % int(idle_reset))
	elif _ended_time >= ENDED_RESET:
		print("[server] partie terminée depuis %d s : retour au salon" % int(ENDED_RESET))
	else:
		return
	_idle_time = 0.0
	_ended_time = 0.0
	return_to_lobby()


func shutdown() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	mode = Mode.OFFLINE
	peers.clear()
	departed.clear()
	_join_timer = -1.0
	_loading_host = false
	reconnecting = false
	_resume_left = -1.0
	_pause_auto_left = -1.0
	pause = {"on": false}
	if discovery != null:
		discovery.stop()
	if directory != null:
		directory.stop()
