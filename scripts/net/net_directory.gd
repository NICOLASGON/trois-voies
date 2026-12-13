class_name NetDirectory
extends Node
## Annuaire des salons en ligne (UDP, port 7351 par défaut). Deux rôles, un seul à la fois :
##
##   - inscription (salon hébergé par un serveur dédié) : toutes les 2 s, battement
##     « MOBA+|<json> » envoyé à l'annuaire avec les infos du salon (celles de la découverte LAN,
##     voir LanDiscovery.host_info) ; `port` est le port public du salon, `address` son adresse
##     publique (vide : même machine que l'annuaire), `key` la clé de l'annuaire. Le nom de
##     l'annuaire est résolu sans bloquer, et de nouveau toutes les 30 s (adresse changeante dans
##     Docker). À l'arrêt, un adieu « MOBA-|<json> » (token, key) retire aussitôt le salon.
##   - annuaire (processus lancé avec --directory) : écoute les battements (clé vérifiée si
##     l'annuaire en a une), oublie un salon muet depuis 6 s, et répond à une demande client
##     « MOBA?|protocole|seq » par un accusé « MOBA=|seq|nombre de salons » (même sans salon : le client
##     sait que l'annuaire répond) puis un paquet « MOBA!|<json> » par salon (format de la réponse LAN,
##     plus `address` et `online`, jamais la clé). Contre l'amplification : une demande servie au
##     plus par adresse source toutes les 0,5 s, et 64 salons au plus.

const BEAT := "MOBA+"
const BYE := "MOBA-"
const BEAT_EVERY := 2.0
const FORGET_AFTER := 6.0
const RESOLVE_EVERY := 30.0 ## s entre deux résolutions du nom de l'annuaire
const MAX_GAMES := 64
const ASK_COOLDOWN_MS := 500 ## une demande servie par adresse source toutes les 0,5 s
const DEFAULT_PORT := 7351

var _udp: PacketPeerUDP = null
var _serving := false
var _key := ""
# Inscription
var _target: Resolver = null
var _beat_timer := 0.0
var _registered_to := "" ## dernière adresse IP de l'annuaire utilisée (journal)
# Annuaire
## Salons inscrits, par jeton : {info: Dictionary, seen: float (s), from: String}.
var games := {}
var _last_ask := {} ## adresse source -> instant (ms) de la dernière demande servie
var _sweep_timer := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Rôle annuaire : écoute `port`. Renvoie false si le port est déjà pris.
func start_server(port: int, key: String) -> bool:
	stop()
	_udp = PacketPeerUDP.new()
	if _udp.bind(port) != OK:
		push_error("[annuaire] port %d occupé : annuaire non démarré" % port)
		_udp = null
		return false
	_serving = true
	_key = key
	games.clear()
	_last_ask.clear()
	print("[annuaire] à l'écoute du port UDP %d%s" % [port, " (clé exigée)" if key != "" else ""])
	return true


## Rôle inscription : annonce le salon à l'annuaire `address` (« hôte[:port] ») jusqu'à stop().
func start_register(address: String, key: String) -> void:
	stop()
	_target = Resolver.new(address, DEFAULT_PORT)
	if _target.host == "":
		push_warning("[annuaire] adresse d'annuaire vide : salon non inscrit")
		_target = null
		return
	_udp = PacketPeerUDP.new()
	if _udp.bind(0) != OK:
		push_warning("[annuaire] impossible d'ouvrir un port pour l'inscription")
	_serving = false
	_key = key
	_beat_timer = 0.0
	_registered_to = ""
	print("[annuaire] inscription du salon auprès de %s:%d" % [_target.host, _target.port])


func stop() -> void:
	if _udp != null:
		if _target != null and _target.ip != "":
			# adieu : l'annuaire retire le salon sans attendre 6 s
			_udp.set_dest_address(_target.ip, _target.port)
			_udp.put_packet(("%s|%s" % [BYE, JSON.stringify({"token": Net.discovery.token(), "key": _key})]).to_utf8_buffer())
		_udp.close()
	_udp = null
	if _target != null:
		_target.clear()
	_target = null
	_serving = false
	games.clear()


func is_serving() -> bool:
	return _udp != null and _serving


func is_registering() -> bool:
	return _udp != null and _target != null


func _process(delta: float) -> void:
	if _udp == null:
		return
	if _serving:
		_serve(delta)
	elif _target != null:
		_register(delta)


# --- Inscription -------------------------------------------------------------------------

func _register(delta: float) -> void:
	_target.poll(delta)
	# l'annuaire ne répond pas aux battements : on vide la file au cas où
	while _udp.get_available_packet_count() > 0:
		_udp.get_packet()
	_beat_timer -= delta
	if _beat_timer > 0.0 or _target.ip == "":
		return
	_beat_timer = BEAT_EVERY
	if _target.ip != _registered_to:
		_registered_to = _target.ip
		print("[annuaire] battements envoyés à %s:%d" % [_target.ip, _target.port])
	var info := Net.discovery.host_info()
	info.port = Net.public_port if Net.public_port > 0 else Net.port
	info.address = Net.public_address.strip_edges()
	info.key = _key
	_udp.set_dest_address(_target.ip, _target.port)
	_udp.put_packet(("%s|%s" % [BEAT, JSON.stringify(info)]).to_utf8_buffer())


# --- Annuaire ----------------------------------------------------------------------------

func _serve(delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		var port := _udp.get_packet_port()
		if pkt.begins_with(BEAT + "|"):
			_on_beat(pkt.substr(BEAT.length() + 1), ip)
		elif pkt.begins_with(BYE + "|"):
			_on_bye(pkt.substr(BYE.length() + 1))
		elif pkt.begins_with(LanDiscovery.ASK + "|"):
			_on_ask(pkt, ip, port)
	_sweep_timer -= delta
	if _sweep_timer <= 0.0:
		_sweep_timer = 1.0
		_sweep()


func _on_beat(body: String, from: String) -> void:
	var parsed: Variant = JSON.parse_string(body)
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	if _key != "" and String(d.get("key", "")) != _key:
		return
	var token := String(d.get("token", "")).left(32)
	if token == "":
		return
	var known := games.has(token)
	if not known and games.size() >= MAX_GAMES:
		return
	# Champs recopiés un à un (bornés) : jamais la clé, rien d'inattendu.
	var info := {"token": token, "name": String(d.get("name", "?")).left(32),
		"players": int(d.get("players", 0)), "slots": int(d.get("slots", 0)),
		"version": String(d.get("version", "")).left(32), "phase": String(d.get("phase", "")).left(16),
		"format": int(d.get("format", 0)), "port": clampi(int(d.get("port", 0)), 1, 65535),
		"address": String(d.get("address", "")).strip_edges().left(253)}
	games[token] = {"info": info, "seen": Time.get_ticks_msec() / 1000.0, "from": from}
	if not known:
		print("[annuaire] salon inscrit : %s (%s:%d, %d/%d, %s, depuis %s)" % [info.name,
			info.address if info.address != "" else "même machine", info.port, info.players, info.slots, info.version, from])


func _on_bye(body: String) -> void:
	var parsed: Variant = JSON.parse_string(body)
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	if _key != "" and String(d.get("key", "")) != _key:
		return
	var token := String(d.get("token", ""))
	if games.has(token):
		print("[annuaire] salon fermé : %s" % String(games[token].info.name))
		games.erase(token)


func _on_ask(pkt: String, ip: String, port: int) -> void:
	var parts := pkt.split("|")
	if parts.size() < 3:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_ask.get(ip, -ASK_COOLDOWN_MS)) < ASK_COOLDOWN_MS:
		return
	_last_ask[ip] = now
	var seq := int(parts[2])
	_udp.set_dest_address(ip, port)
	_udp.put_packet(("%s|%d|%d" % [LanDiscovery.ACK, seq, mini(games.size(), MAX_GAMES)]).to_utf8_buffer())
	var n := 0
	for token in games:
		if n >= MAX_GAMES:
			break
		n += 1
		var info: Dictionary = games[token].info.duplicate()
		info.seq = seq
		info.online = true
		_udp.put_packet(("%s|%s" % [LanDiscovery.ANSWER, JSON.stringify(info)]).to_utf8_buffer())


## Oubli des salons muets et des demandeurs anciens.
func _sweep() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for token in games.keys():
		if now - float(games[token].seen) > FORGET_AFTER:
			print("[annuaire] salon disparu (muet depuis %d s) : %s" % [int(FORGET_AFTER), String(games[token].info.name)])
			games.erase(token)
	var now_ms := Time.get_ticks_msec()
	for ip in _last_ask.keys():
		if now_ms - int(_last_ask[ip]) > 5000:
			_last_ask.erase(ip)


func _exit_tree() -> void:
	stop()


## Adresse « hôte[:port] » résolue sans bloquer (IPv4), puis de nouveau toutes les 30 s.
## Une IP littérale est prise telle quelle. `ip` reste vide tant que rien n'est résolu.
class Resolver extends RefCounted:
	var host := ""
	var port := 0
	var ip := ""
	var failed := false ## dernière résolution sans réponse (nom introuvable)
	var _id := -1
	var _timer := 0.0

	func _init(address: String, default_port: int) -> void:
		var a := address.strip_edges()
		port = default_port
		if a.count(":") == 1: # « hôte:port » (IPv6 non prise en charge)
			var p := a.get_slice(":", 1).to_int()
			if p > 0 and p <= 65535:
				port = p
			a = a.get_slice(":", 0)
		host = a
		if host.is_valid_ip_address():
			ip = host

	func poll(delta: float) -> void:
		if host == "" or host.is_valid_ip_address():
			return
		if _id >= 0:
			var st := IP.get_resolve_item_status(_id)
			if st == IP.RESOLVER_STATUS_WAITING:
				return
			var found := IP.get_resolve_item_address(_id) if st == IP.RESOLVER_STATUS_DONE else ""
			IP.erase_resolve_item(_id)
			_id = -1
			if found != "":
				if found != ip:
					print("[annuaire] %s -> %s" % [host, found])
				ip = found
				failed = false
				_timer = RESOLVE_EVERY
			else:
				if not failed:
					push_warning("[annuaire] nom introuvable : %s" % host)
				failed = true
				_timer = 5.0 # nouvel essai bientôt (on garde l'ancienne adresse)
			return
		_timer -= delta
		if _timer <= 0.0:
			IP.clear_cache(host) # sinon la résolution suivante reprend l'ancienne réponse
			_id = IP.resolve_hostname_queue_item(host, IP.TYPE_IPV4)

	func clear() -> void:
		if _id >= 0:
			IP.erase_resolve_item(_id)
		_id = -1
