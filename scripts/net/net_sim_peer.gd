class_name NetSimPeer
extends MultiplayerPeerExtension
## Conditions réseau simulées (--net-lag, --net-jitter, --net-loss) : enveloppe d'un
## ENetMultiplayerPeer qui retient chaque paquet, entrant comme sortant, avant de le livrer.
##
##   lag     délai ajouté dans chaque sens (ms) : l'aller-retour augmente de 2 × lag
##   jitter  variation aléatoire ajoutée au délai (0 à jitter ms)
##   loss    pourcentage de paquets perdus. Un paquet non fiable perdu disparaît ; un paquet fiable
##           perdu est réémis par ENet : on le simule par un délai supplémentaire (environ un
##           aller-retour), et il retient les suivants du même canal (ordre conservé).
##
## L'ordre est conservé pour les modes fiable et non fiable ordonné (par pair et par canal) ; seuls
## les paquets non fiables purs peuvent se doubler. Les connexions et déconnexions ne sont pas
## retardées ; les paquets en attente d'un pair parti sont jetés.

var inner: ENetMultiplayerPeer
var lag := 0.0 ## s
var jitter := 0.0 ## s
var loss := 0.0 ## 0..1

var _target := 0
var _channel := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _in: Array = [] ## [instant de livraison, pair, canal, mode, octets], trié par instant
var _out: Array = [] ## idem, vers `pair` (0 : tous, négatif : tous sauf)
var _ready: Array = [] ## paquets entrants livrables, dans l'ordre
var _last_in := {} ## "pair:canal" -> dernier instant de livraison (ordre conservé)
var _last_out := {}
var _rng := RandomNumberGenerator.new()
## Compteurs : paquets perdus (non fiables) et retardés par une « réémission » (fiables).
var dropped := 0
var resent := 0
var delivered := 0


func _init(peer: ENetMultiplayerPeer, lag_ms: float, jitter_ms: float, loss_pct: float) -> void:
	inner = peer
	lag = maxf(lag_ms, 0.0) / 1000.0
	jitter = maxf(jitter_ms, 0.0) / 1000.0
	loss = clampf(loss_pct / 100.0, 0.0, 1.0)
	_rng.randomize()
	inner.peer_connected.connect(func(id: int) -> void: peer_connected.emit(id))
	inner.peer_disconnected.connect(_on_inner_disconnected)


func _on_inner_disconnected(id: int) -> void:
	_in = _in.filter(func(p: Array) -> bool: return int(p[1]) != id)
	_ready = _ready.filter(func(p: Array) -> bool: return int(p[1]) != id)
	_out = _out.filter(func(p: Array) -> bool: return int(p[1]) != id)
	peer_disconnected.emit(id)


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


## Instant de livraison d'un paquet, ou -1 s'il est perdu.
func _release_time(mode: int, key: String, last: Dictionary) -> float:
	var t := _now() + lag + _rng.randf() * jitter
	if loss > 0.0 and _rng.randf() < loss:
		if mode == MultiplayerPeer.TRANSFER_MODE_RELIABLE:
			resent += 1
			t += 2.0 * lag + jitter + 0.03 # réémission après environ un aller-retour
		else:
			dropped += 1
			return -1.0
	if mode != MultiplayerPeer.TRANSFER_MODE_UNRELIABLE:
		t = maxf(t, float(last.get(key, 0.0)))
		last[key] = t
	return t


static func _insert(queue: Array, item: Array) -> void:
	var i := queue.size()
	while i > 0 and float(queue[i - 1][0]) > float(item[0]):
		i -= 1
	queue.insert(i, item)


func _poll() -> void:
	inner.poll()
	while inner.get_available_packet_count() > 0:
		var from := inner.get_packet_peer()
		var ch := inner.get_packet_channel()
		var md := inner.get_packet_mode()
		var data := inner.get_packet()
		var t := _release_time(md, "%d:%d" % [from, ch], _last_in)
		if t >= 0.0:
			_insert(_in, [t, from, ch, md, data])
	var now := _now()
	while not _in.is_empty() and float(_in[0][0]) <= now:
		_ready.append(_in.pop_front())
	while not _out.is_empty() and float(_out[0][0]) <= now:
		var p: Array = _out.pop_front()
		if inner.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			continue
		inner.transfer_mode = int(p[3]) as MultiplayerPeer.TransferMode
		inner.transfer_channel = int(p[2])
		inner.set_target_peer(int(p[1]))
		inner.put_packet(p[4])
		delivered += 1


func _put_packet_script(buffer: PackedByteArray) -> Error:
	var t := _release_time(_mode, "%d:%d" % [_target, _channel], _last_out)
	if t >= 0.0:
		_insert(_out, [t, _target, _channel, _mode, buffer])
	return OK


func _get_packet_script() -> PackedByteArray:
	if _ready.is_empty():
		return PackedByteArray()
	return _ready.pop_front()[4]


func _get_available_packet_count() -> int:
	return _ready.size()


func _get_packet_peer() -> int:
	return int(_ready[0][1]) if not _ready.is_empty() else 0


func _get_packet_channel() -> int:
	return int(_ready[0][2]) if not _ready.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return (int(_ready[0][3]) if not _ready.is_empty() else 0) as MultiplayerPeer.TransferMode


func _get_max_packet_size() -> int:
	return 1 << 24


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_target_peer(peer: int) -> void:
	_target = peer


func _get_unique_id() -> int:
	return inner.get_unique_id()


func _is_server() -> bool:
	return inner.get_unique_id() == 1


func _is_server_relay_supported() -> bool:
	return inner.is_server_relay_supported()


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return inner.get_connection_status()


func _close() -> void:
	_in.clear()
	_out.clear()
	_ready.clear()
	inner.close()


func _disconnect_peer(peer: int, force: bool) -> void:
	inner.disconnect_peer(peer, force)


func _set_refuse_new_connections(enable: bool) -> void:
	inner.refuse_new_connections = enable


func _is_refusing_new_connections() -> bool:
	return inner.refuse_new_connections


## Aller-retour ajouté par la simulation (ms), pour l'affichage du ping.
func extra_rtt_ms() -> int:
	return int((2.0 * lag + jitter) * 1000.0)
