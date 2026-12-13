class_name LanDiscovery
extends Node
## Recherche des parties : réseau local (UDP, port 7351) ou serveur en ligne (annuaire), une seule à la fois.
##
## Réseau local : seuls les hôtes écoutent le port 7351. Un client envoie, depuis un port éphémère, une
## demande « MOBA? » à l'adresse de diffusion de chaque interface locale (sous-réseau supposé en /24), à
## 255.255.255.255 et à 127.0.0.1 ; chaque hôte répond en unicast avec son nom, les places prises et
## offertes, la version du protocole, son état (salon ou partie) et le port de jeu. Le ping est
## l'aller-retour de la demande.
##
## En ligne : la même demande part vers le seul serveur en ligne (annuaire, voir NetDirectory), sans
## diffusion locale. Il répond par un accusé « MOBA=|seq|nombre » puis un paquet « MOBA! » par salon
## inscrit, avec l'adresse du salon (vide : celle de l'annuaire) et `online` vrai ; le ping est alors
## l'aller-retour jusqu'à l'annuaire. Réglage mémorisé dans user://settings.cfg (section « online », clé
## « directory ») ; --online=hôte[:port] le remplace sans l'enregistrer et fait chercher en ligne par
## défaut (essais automatiques : LobbyBot --discover).

signal games_changed

## Où chercher (start_browse) : AUTO = en ligne si --online=… est donné, sinon réseau local.
enum Where { AUTO, LAN, ONLINE }

const PORT := 7351
const ASK := "MOBA?"
const ANSWER := "MOBA!"
const ACK := "MOBA=" ## accusé de l'annuaire : « MOBA=|seq|nombre de salons »
const ASK_EVERY := 1.5
const FORGET_AFTER := 5.0
const DIRECTORY_PORT := 7351 ## port de l'annuaire si l'adresse n'en donne pas
const SILENT_AFTER := 4.0 ## s sans accusé de l'annuaire : « ne répond pas »

## Hôte : socket d'écoute ; client : socket de demande.
var _udp: PacketPeerUDP = null
var _hosting := false
var _token := ""
var _ask_timer := 0.0
var _sent := {} ## numéro de demande -> instant d'envoi (ms)
var _seq := 0
## Client : parties trouvées, par jeton d'hôte : {name (du salon), host, address, port, players, slots, version,
## phase, format, ping, seen, online}.
var games := {}
## Recherche en cours sur l'annuaire (vrai) ou sur le réseau local (faux).
var browsing_online := false
## Serveur en ligne (annuaire) : « hôte[:port] », vide si aucun.
## Serveur en ligne proposé d'office (annuaire officiel) ; le joueur peut le changer dans le menu.
const DEFAULT_ONLINE_SERVER := "troisvoies.apps.olidian.com:7351"
var online_server := DEFAULT_ONLINE_SERVER
var _online_from_args := false
var _directory: NetDirectory.Resolver = null
var _browse_ms := 0 ## début de la recherche en ligne (ou du dernier changement de serveur)
var _heard_ms := 0 ## dernier accusé de l'annuaire (0 : jamais)
var _heard_count := 0 ## nombre de salons annoncé par le dernier accusé


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_token = str(randi())
	_load_online_server()


## Jeton de cet hôte (le même sur le réseau local et dans l'annuaire).
func token() -> String:
	return _token


func _load_online_server() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--online="):
			online_server = a.get_slice("=", 1).strip_edges()
			_online_from_args = true
			return
	var cfg := ConfigFile.new()
	if cfg.load(Net.SETTINGS_PATH) == OK:
		online_server = String(cfg.get_value("online", "directory", DEFAULT_ONLINE_SERVER)).strip_edges()
	# Réglage absent ou vidé (anciennes versions : champ vide enregistré) : serveur officiel.
	if online_server == "":
		online_server = DEFAULT_ONLINE_SERVER


## Change le serveur en ligne et le mémorise (le reste du fichier de réglages est conservé).
## Une recherche en ligne en cours s'adresse aussitôt au nouveau serveur.
func set_online_server(addr: String) -> void:
	online_server = addr.strip_edges()
	if online_server == "":
		online_server = DEFAULT_ONLINE_SERVER
	_online_from_args = false
	var cfg := ConfigFile.new()
	cfg.load(Net.SETTINGS_PATH)
	cfg.set_value("online", "directory", online_server)
	cfg.save(Net.SETTINGS_PATH)
	if is_browsing() and browsing_online:
		_new_directory_target()
		refresh()


func _new_directory_target() -> void:
	if _directory != null:
		_directory.clear()
	_directory = NetDirectory.Resolver.new(online_server, DIRECTORY_PORT) if online_server != "" else null
	if _directory != null and _directory.host == "":
		_directory = null
	_browse_ms = Time.get_ticks_msec()
	_heard_ms = 0
	_heard_count = 0


## Hôte : écoute les demandes. Renvoie false si le port est déjà pris (autre hôte sur la machine).
func start_host() -> bool:
	stop()
	_udp = PacketPeerUDP.new()
	if _udp.bind(PORT) != OK:
		push_warning("[lan] port de découverte %d occupé : partie non annoncée" % PORT)
		_udp = null
		return false
	_hosting = true
	print("[lan] découverte : à l'écoute du port %d" % PORT)
	return true


## Client : commence à chercher (demandes répétées jusqu'à stop()), sur le réseau local ou en ligne.
func start_browse(where := Where.AUTO) -> void:
	stop()
	if where == Where.AUTO:
		where = Where.ONLINE if _online_from_args else Where.LAN
	browsing_online = where == Where.ONLINE
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(not browsing_online)
	if _udp.bind(0) != OK:
		push_warning("[lan] impossible d'ouvrir un port pour la recherche")
	_hosting = false
	games.clear()
	_ask_timer = 0.0
	if browsing_online:
		_new_directory_target()


func stop() -> void:
	if _udp != null:
		_udp.close()
	_udp = null
	_hosting = false
	if _directory != null:
		_directory.clear()
	_directory = null


func is_browsing() -> bool:
	return _udp != null and not _hosting


## Demande immédiate (bouton Actualiser).
func refresh() -> void:
	games.clear()
	games_changed.emit()
	_ask_timer = 0.0


## État de la recherche en ligne, pour les messages du menu :
## "none" (aucun serveur saisi), "searching" (résolution du nom ou première demande en cours),
## "not_found" (nom introuvable), "silent" (l'annuaire ne répond pas), "empty" (aucun salon), "ok".
func online_status() -> String:
	if online_server == "" or (is_browsing() and _directory == null):
		return "none"
	if not is_browsing() or not browsing_online:
		return "searching"
	var now := Time.get_ticks_msec()
	if _directory.ip == "":
		return "not_found" if _directory.failed else "searching"
	if _heard_ms == 0:
		return "silent" if now - _browse_ms > SILENT_AFTER * 1000.0 else "searching"
	if now - _heard_ms > SILENT_AFTER * 1000.0:
		return "silent"
	return "empty" if games.is_empty() and _heard_count == 0 else "ok"


## Adresses de diffusion : celle de chaque interface IPv4 (en /24), la diffusion générale et la boucle locale.
static func broadcast_addresses() -> PackedStringArray:
	var out := PackedStringArray(["255.255.255.255", "127.0.0.1"])
	for itf in IP.get_local_interfaces():
		for a: String in itf.addresses:
			if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254."):
				continue
			var parts := a.split(".")
			var b := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
			if not out.has(b):
				out.append(b)
	return out


func _process(delta: float) -> void:
	if _udp == null:
		return
	if _hosting:
		_answer_requests()
		return
	if _directory != null:
		_directory.poll(delta)
	_ask_timer -= delta
	if _ask_timer <= 0.0:
		_ask_timer = ASK_EVERY
		_ask()
	_read_answers()


func _ask() -> void:
	_seq += 1
	_sent[_seq] = Time.get_ticks_msec()
	_sent.erase(_seq - 20) # seules les demandes récentes servent au ping
	var msg := ("%s|%s|%d" % [ASK, Net.PROTOCOL, _seq]).to_utf8_buffer()
	if browsing_online:
		if _directory != null and _directory.ip != "":
			_udp.set_dest_address(_directory.ip, _directory.port)
			_udp.put_packet(msg)
	else:
		for addr in broadcast_addresses():
			_udp.set_dest_address(addr, PORT)
			_udp.put_packet(msg)
	# oubli des parties qui ne répondent plus
	var now := Time.get_ticks_msec() / 1000.0
	var gone := false
	for k in games.keys():
		if now - float(games[k].seen) > FORGET_AFTER:
			games.erase(k)
			gone = true
	if gone:
		games_changed.emit()


func _answer_requests() -> void:
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		var parts := pkt.split("|")
		if parts.size() < 3 or parts[0] != ASK:
			continue
		var info := host_info()
		info.seq = int(parts[2])
		_udp.set_dest_address(ip, port)
		_udp.put_packet(("%s|%s" % [ANSWER, JSON.stringify(info)]).to_utf8_buffer())


## Infos du salon hébergé, annoncées sur le réseau local et à l'annuaire (NetDirectory) : `name` est le nom
## du salon (à défaut celui de l'hôte), `host` le nom de l'hôte.
func host_info() -> Dictionary:
	var lobby := Net.lobby
	var host := lobby.host_name if lobby.host_name != "" else Net.player_name
	return {"token": _token, "name": lobby.lobby_name if lobby.lobby_name != "" else host, "host": host,
		"players": lobby.players.size(), "slots": lobby.capacity(), "version": Net.PROTOCOL,
		"phase": "salon" if Net.phase == Net.Phase.LOBBY else "partie", "port": Net.port,
		"format": lobby.team_size}


func _read_answers() -> void:
	var changed := false
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		if pkt.begins_with(ACK + "|"):
			if browsing_online:
				_heard_ms = Time.get_ticks_msec()
				_heard_count = pkt.get_slice("|", 2).to_int()
				changed = true # message d'état à jour (« aucun salon »)
			continue
		if not pkt.begins_with(ANSWER + "|"):
			continue
		var info: Variant = JSON.parse_string(pkt.substr(ANSWER.length() + 1))
		if not (info is Dictionary):
			continue
		var d: Dictionary = info
		# Chaque recherche n'écoute que sa source : un annuaire du réseau local (port 7351) peut répondre
		# à la diffusion, un hôte local n'a rien à dire à la recherche en ligne.
		var online := bool(d.get("online", false))
		if online != browsing_online:
			continue
		if online:
			_heard_ms = Time.get_ticks_msec()
		var key := String(d.get("token", ip))
		var sent_ms: int = _sent.get(int(d.get("seq", 0)), Time.get_ticks_msec())
		var g: Dictionary = games.get(key, {})
		# Un même hôte répond par la boucle locale et par le réseau : on garde la première adresse vue (avec son
		# port). Réponse de l'annuaire : adresse du salon, à défaut celle de l'annuaire.
		if not g.has("address"):
			var at := String(d.get("address", "")).strip_edges()
			g.address = at if at != "" else ip
			g.port = int(d.get("port", Net.DEFAULT_PORT))
		g.online = online
		g.name = String(d.get("name", "?"))
		g.host = String(d.get("host", ""))
		g.players = int(d.get("players", 0))
		g.slots = int(d.get("slots", 0))
		g.version = String(d.get("version", ""))
		g.phase = String(d.get("phase", ""))
		g.format = int(d.get("format", 0))
		g.ping = Time.get_ticks_msec() - sent_ms
		g.seen = Time.get_ticks_msec() / 1000.0
		if not games.has(key):
			print("[lan] partie trouvée : %s (%s:%d, %d/%d, %s%s)" % [g.name, g.address, g.port, g.players, g.slots, g.version,
				", en ligne" if online else ""])
		games[key] = g
		changed = true
	if changed:
		games_changed.emit()


func _exit_tree() -> void:
	stop()
