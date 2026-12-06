class_name LanDiscovery
extends Node
## Découverte des parties en réseau local (UDP, port 7351).
##
## Seuls les hôtes écoutent le port 7351. Un client envoie, depuis un port éphémère, une demande
## « MOBA? » à l'adresse de diffusion de chaque interface locale (sous-réseau supposé en /24), à
## 255.255.255.255 et à 127.0.0.1 ; chaque hôte répond en unicast avec son nom, les places prises et
## offertes, la version du protocole, son état (salon ou partie) et le port de jeu. Le ping est
## l'aller-retour de la demande.

signal games_changed

const PORT := 7351
const ASK := "MOBA?"
const ANSWER := "MOBA!"
const ASK_EVERY := 1.5
const FORGET_AFTER := 5.0

## Hôte : socket d'écoute ; client : socket de demande.
var _udp: PacketPeerUDP = null
var _hosting := false
var _token := ""
var _ask_timer := 0.0
var _sent := {} ## numéro de demande -> instant d'envoi (ms)
var _seq := 0
## Client : parties trouvées, par jeton d'hôte : {name, address, port, players, slots, version, phase, ping, seen}.
var games := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_token = str(randi())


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


## Client : commence à chercher (demandes répétées jusqu'à stop()).
func start_browse() -> void:
	stop()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(0) != OK:
		push_warning("[lan] impossible d'ouvrir un port pour la découverte")
	_hosting = false
	games.clear()
	_ask_timer = 0.0


func stop() -> void:
	if _udp != null:
		_udp.close()
	_udp = null
	_hosting = false


func is_browsing() -> bool:
	return _udp != null and not _hosting


## Demande immédiate (bouton Actualiser).
func refresh() -> void:
	games.clear()
	games_changed.emit()
	_ask_timer = 0.0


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
	_ask_timer -= delta
	if _ask_timer <= 0.0:
		_ask_timer = ASK_EVERY
		_ask()
	_read_answers()


func _ask() -> void:
	_seq += 1
	_sent[_seq] = Time.get_ticks_msec()
	var msg := ("%s|%s|%d" % [ASK, Net.PROTOCOL, _seq]).to_utf8_buffer()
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
		var lobby := Net.lobby
		var info := {"token": _token, "name": lobby.host_name if lobby.host_name != "" else Net.player_name,
			"players": lobby.players.size(), "slots": lobby.capacity(), "version": Net.PROTOCOL,
			"phase": "salon" if Net.phase == Net.Phase.LOBBY else "partie", "port": Net.port, "seq": int(parts[2]),
			"format": lobby.team_size}
		_udp.set_dest_address(ip, port)
		_udp.put_packet(("%s|%s" % [ANSWER, JSON.stringify(info)]).to_utf8_buffer())


func _read_answers() -> void:
	var changed := false
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		if not pkt.begins_with(ANSWER + "|"):
			continue
		var info: Variant = JSON.parse_string(pkt.substr(ANSWER.length() + 1))
		if not (info is Dictionary):
			continue
		var d: Dictionary = info
		var key := String(d.get("token", ip))
		var sent_ms: int = _sent.get(int(d.get("seq", 0)), Time.get_ticks_msec())
		var g: Dictionary = games.get(key, {})
		# Un même hôte répond par la boucle locale et par le réseau : on garde la première adresse vue.
		g.address = g.get("address", ip)
		g.name = String(d.get("name", "?"))
		g.port = int(d.get("port", Net.DEFAULT_PORT))
		g.players = int(d.get("players", 0))
		g.slots = int(d.get("slots", 0))
		g.version = String(d.get("version", ""))
		g.phase = String(d.get("phase", ""))
		g.format = int(d.get("format", 0))
		g.ping = Time.get_ticks_msec() - sent_ms
		g.seen = Time.get_ticks_msec() / 1000.0
		if not games.has(key):
			print("[lan] partie trouvée : %s (%s:%d, %d/%d, %s)" % [g.name, g.address, g.port, g.players, g.slots, g.version])
		games[key] = g
		changed = true
	if changed:
		games_changed.emit()


func _exit_tree() -> void:
	stop()
