class_name NetLobby
extends Node
## Salon d'avant-partie, discussion, ping et vote d'abandon (enfant « Lobby » du singleton Net,
## même chemin chez l'hôte et chez les clients : /root/Net/Lobby).
##
## L'hôte fait autorité : il tient la liste des joueurs (pair, nom, équipe, héros, voie, prêt),
## applique les demandes des clients (changer d'équipe, de héros, de voie, se dire prêt) et renvoie
## l'état complet à tous après chaque changement. Règles : au plus `team_size` joueurs par équipe,
## pas deux fois le même héros dans une équipe, lancement seulement quand tous sont prêts.
## Au lancement, il construit la description de la partie (GameSetup : places des humains, puis
## bots en renfort si `fill_bots`), l'envoie à tous et chacun recharge la scène (voir Net.begin_game).
##
## Serveur en ligne (Net.server) : personne ne règle, ne lance ni n'expulse (format et bots de la
## ligne de commande). Dès que tous les joueurs sont prêts, un compte à rebours de COUNTDOWN s part ;
## il s'annule si quelqu'un n'est plus prêt (ou si le lancement devient impossible), et la partie
## démarre à zéro.

signal changed
signal chat_received(sender: String, team: int, text: String, team_only: bool)
signal vote_changed(state: Dictionary)

## Ordre des voies des places d'une équipe (comme main.gd en solo).
const LANE_ORDER: Array[String] = ["mid", "top", "bot", "bot", "top"]
const LANES: Array[String] = ["top", "mid", "bot"]
const LANE_NAMES := {"top": "haut", "mid": "milieu", "bot": "bas"}
const CHAT_MAX := 140
const CHAT_INTERVAL := 0.4 ## s entre deux messages d'un même joueur
const VOTE_TIME := 30.0
const COUNTDOWN := 10.0 ## serveur : s entre « tous prêts » et le départ de la partie

var team_size := 2
var fill_bots := true
var host_name := "" ## nom du joueur hôte (ou du serveur)
## Nom du salon, donné à son ouverture (« Salon de <hôte> » par défaut) et vu de tous.
var lobby_name := ""
const NAME_MAX := 32
## Salon d'un serveur en ligne (Net.server).
var online := false
## Compte à rebours avant le départ (s restantes, -1 : aucun). Hôte : tenu à jour ; client : valeur
## à l'émission de l'état, complétée par l'horloge locale (voir countdown_left).
var countdown := -1.0
var _countdown_ms := 0 ## client : instant local (ms) de réception de `countdown`
var _counting_ready: Array = [] ## hôte : pairs prêts au départ du compte à rebours
## Joueurs dans l'ordre d'arrivée : {peer, name, team, hero, lane, ready}.
var players: Array = []
## Aller-retour mesuré par l'hôte, par pair (ms).
var pings := {}
## Messages reçus (pour l'affichage) : [nom, équipe, texte].
var chat_log: Array = []
var _chat_times := {}
var _ping_timer := 0.0
## Hôte : votes d'abandon ouverts, par équipe : {team, until, yes: [pairs], no: [pairs], by}.
var _votes := {}
## Dernier état de vote reçu pour l'équipe de ce joueur ({} : aucun vote).
var vote := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# =====================================================================================
# Hôte
# =====================================================================================

## Ouvre le salon (l'hôte y figure, sauf --dedicated).
func open(size: int, bots: bool, pname: String, lname := "") -> void:
	team_size = clampi(size, 1, 5)
	fill_bots = bots
	host_name = pname
	lobby_name = lname.strip_edges().left(NAME_MAX)
	if lobby_name == "":
		lobby_name = ("Salon de %s" % pname).left(NAME_MAX)
	online = Net.server
	countdown = -1.0
	players.clear()
	pings.clear()
	chat_log.clear()
	if not Net.dedicated:
		players.append(_new_player(1, pname, Game.BLUE))
	changed.emit()


func _new_player(peer: int, pname: String, team: int) -> Dictionary:
	return {"peer": peer, "name": pname, "team": team, "hero": "", "lane": _free_lane(team), "ready": false}


func capacity() -> int:
	return team_size * 2


func is_full() -> bool:
	return players.size() >= capacity()


## Un client arrive dans le salon. Renvoie un motif de refus, ou "".
func add_peer(peer: int, pname: String) -> String:
	if is_full():
		return "Partie pleine"
	var team := Game.BLUE if count(Game.BLUE) <= count(Game.RED) else Game.RED
	if count(team) >= team_size:
		team = 1 - team
	players.append(_new_player(peer, _unique_name(pname), team))
	_broadcast()
	_system_message("%s rejoint le salon" % String(player(peer).name))
	return ""


func remove_peer(peer: int) -> void:
	var p := player(peer)
	if p.is_empty():
		return
	players.erase(p)
	pings.erase(peer)
	_system_message("%s a quitté le salon" % String(p.name))
	_broadcast()


## Reconnexion en cours de partie : le joueur garde sa place au salon sous son nouveau pair.
func rename_peer(old_peer: int, new_peer: int) -> void:
	var p := player(old_peer)
	if not p.is_empty():
		p.peer = new_peer
	pings.erase(old_peer)


## Retour au salon : on retire les joueurs partis pendant la partie (et jamais revenus).
func prune(connected: Dictionary) -> void:
	for p: Dictionary in players.duplicate():
		if int(p.peer) != 1 and not connected.has(int(p.peer)):
			players.erase(p)
			pings.erase(int(p.peer))


## Message du salon (hôte), sans auteur.
func announce(text: String) -> void:
	_system_message(text)


func _unique_name(pname: String) -> String:
	pname = pname.strip_edges().left(24)
	if pname == "":
		pname = "Joueur"
	var base := pname
	var k := 2
	while not _player_named(pname).is_empty():
		pname = "%s %d" % [base, k]
		k += 1
	return pname


func _player_named(pname: String) -> Dictionary:
	for p: Dictionary in players:
		if String(p.name) == pname:
			return p
	return {}


func player(peer: int) -> Dictionary:
	for p: Dictionary in players:
		if int(p.peer) == peer:
			return p
	return {}


func count(team: int) -> int:
	var n := 0
	for p: Dictionary in players:
		if int(p.team) == team:
			n += 1
	return n


## Joueurs d'une équipe, dans l'ordre d'arrivée.
func team_players(team: int) -> Array:
	var out := []
	for p: Dictionary in players:
		if int(p.team) == team:
			out.append(p)
	return out


## Héros déjà pris dans l'équipe `team` (par un autre que `except_peer`) -> nom du joueur.
func taken_heroes(team: int, except_peer := 0) -> Dictionary:
	var out := {}
	for p: Dictionary in players:
		if int(p.team) == team and int(p.peer) != except_peer and String(p.hero) != "":
			out[String(p.hero)] = String(p.name)
	return out


func _free_lane(team: int) -> String:
	var free := bot_lanes(team)
	return free[0] if not free.is_empty() else "mid"


## Voies laissées aux bots d'une équipe : celles du format (milieu, haut, bas, bas, haut) que les
## humains n'occupent pas, dans cet ordre.
func bot_lanes(team: int, size := -1) -> Array[String]:
	var free: Array[String] = []
	free.assign(LANE_ORDER.slice(0, team_size if size < 0 else size))
	var extra := 0
	for p: Dictionary in team_players(team):
		var k := free.find(String(p.lane))
		if k >= 0:
			free.remove_at(k)
		else:
			extra += 1 # voie déjà pleine : un bot de moins quelque part
	for i in extra:
		if not free.is_empty():
			free.pop_back()
	return free


func state() -> Dictionary:
	return {"host": host_name, "team_size": team_size, "fill_bots": fill_bots, "players": players, "pings": pings,
		"online": online, "countdown": countdown, "name": lobby_name}


func _broadcast() -> void:
	if Net.mode == Net.Mode.HOST:
		_s_state.rpc(state())
	changed.emit()


## Hôte -> clients : état complet du salon.
@rpc("authority", "call_remote", "reliable", 0)
func _s_state(st: Dictionary) -> void:
	apply_state(st)


func apply_state(st: Dictionary) -> void:
	host_name = String(st.get("host", ""))
	var size := int(st.get("team_size", 2))
	var bots := bool(st.get("fill_bots", true))
	if not players.is_empty() and (size != team_size or bots != fill_bots):
		print("[lobby] réglages de l'hôte : %d contre %d, %s" % [size, size, "bots en renfort" if bots else "sans bots"])
	team_size = size
	fill_bots = bots
	players = st.get("players", [])
	pings = st.get("pings", {})
	online = bool(st.get("online", false))
	lobby_name = String(st.get("name", "")).strip_edges().left(NAME_MAX)
	countdown = float(st.get("countdown", -1.0))
	_countdown_ms = Time.get_ticks_msec()
	changed.emit()


## Demande du joueur de cette instance : appliquée ici sur l'hôte, envoyée à l'hôte sinon.
## Actions : "hero" (identifiant), "team", "lane", "ready" (booléen), "settings" ([format, bots], hôte).
func action(act: String, value: Variant = null) -> void:
	if Net.mode == Net.Mode.CLIENT:
		_c_action.rpc_id(1, act, value)
	else:
		_apply(1, act, value)


@rpc("any_peer", "call_remote", "reliable", 0)
func _c_action(act: String, value: Variant) -> void:
	if Net.mode == Net.Mode.HOST and Net.phase == Net.Phase.LOBBY:
		_apply(multiplayer.get_remote_sender_id(), act, value)


func _apply(peer: int, act: String, value: Variant) -> void:
	var p := player(peer)
	if p.is_empty() and act != "settings":
		return
	match act:
		"hero":
			var id := String(value)
			if Game.hero_info(id).id != id or taken_heroes(int(p.team), peer).has(id):
				return
			p.hero = id
			p.ready = false
		"team":
			var t := 1 - int(p.team)
			if count(t) >= team_size:
				return
			if taken_heroes(t).has(String(p.hero)):
				p.hero = ""
			p.lane = _free_lane(t)
			p.team = t
			p.ready = false
			print("[lobby] %s passe dans l'équipe %s" % [p.name, Game.TEAM_NAMES[t]])
			_system_message("%s passe dans l'équipe %s" % [p.name, String(Game.TEAM_NAMES[t]).to_lower()])
		"lane":
			var k := LANES.find(String(p.lane))
			p.lane = LANES[(k + 1) % LANES.size()]
		"ready":
			p.ready = bool(value) and String(p.hero) != ""
		"settings":
			if peer != 1:
				return
			var size := clampi(int(value[0]), 1, 5)
			if count(Game.BLUE) > size or count(Game.RED) > size:
				return
			team_size = size
			fill_bots = bool(value[1])
			for q: Dictionary in players:
				q.ready = false
			print("[lobby] réglages : %d contre %d, %s" % [size, size, "bots en renfort" if fill_bots else "sans bots"])
			_system_message("L'hôte passe la partie en %d contre %d, %s" % [size, size, "avec des bots en renfort" if fill_bots else "sans bots"])
		_:
			return
	_broadcast()


## Motif qui empêche de lancer la partie, ou "".
func launch_blocker() -> String:
	if players.is_empty():
		return "Aucun joueur"
	var not_ready := 0
	for p: Dictionary in players:
		if not bool(p.ready) or String(p.hero) == "":
			not_ready += 1
	if not_ready > 0:
		return "%d joueur%s pas encore prêt%s" % [not_ready, "s" if not_ready > 1 else "", "s" if not_ready > 1 else ""]
	if not fill_bots and (count(Game.BLUE) == 0 or count(Game.RED) == 0):
		return "Une équipe est vide (bots en renfort désactivés)"
	return ""


## Description de la partie : les humains de chaque équipe, puis des bots jusqu'au format choisi.
func build_setup() -> Dictionary:
	var slots: Array = []
	var size := team_size
	if not fill_bots:
		size = maxi(count(Game.BLUE), count(Game.RED))
	for team in [Game.BLUE, Game.RED]:
		var used: Array[String] = []
		var humans := team_players(team)
		for p: Dictionary in humans:
			used.append(String(p.hero))
			slots.append({"team": team, "lane": String(p.lane), "hero_id": String(p.hero), "peer_id": int(p.peer),
				"name": String(p.name), "bot": false})
		if fill_bots:
			var lanes := bot_lanes(team, size)
			for i in range(humans.size(), size):
				var pool: Array[String] = []
				for info in Game.HEROES:
					if not used.has(String(info.id)):
						pool.append(String(info.id))
				var id: String = pool[randi() % pool.size()] if not pool.is_empty() else Game.random_hero_id()
				used.append(id)
				slots.append({"team": team, "lane": lanes[i - humans.size()] if i - humans.size() < lanes.size() else LANE_ORDER[i], "hero_id": id, "peer_id": 0,
					"name": Game.bot_hero_name(id, team, Game.BLUE), "bot": true})
	# Les joueurs gardent leur voie ; les bots se répartissent les rôles restants selon leur héros.
	LaneDraft.assign(slots, true)
	return {"team_size": size, "map_seed": randi() % 1000000 + 1, "slots": slots, "from_lobby": true}


## Retour au salon après une partie : personne n'est plus prêt.
func reset_ready() -> void:
	for p: Dictionary in players:
		p.ready = false
	_votes.clear()
	vote = {}
	countdown = -1.0


# =====================================================================================
# Ping
# =====================================================================================

func _process(delta: float) -> void:
	if Net.mode != Net.Mode.HOST:
		return
	_ping_timer -= delta
	if _ping_timer <= 0.0:
		_ping_timer = 1.0
		_measure_pings()
	if not _votes.is_empty():
		_tick_votes()
	_tick_countdown(delta)


# =====================================================================================
# Compte à rebours (serveur)
# =====================================================================================

## Secondes avant le départ (-1 : pas de compte à rebours). Chez un client, sans dérive : valeur
## reçue moins le temps écoulé depuis sa réception.
func countdown_left() -> float:
	if countdown < 0.0:
		return -1.0
	if Net.mode == Net.Mode.HOST:
		return countdown
	return maxf(countdown - (Time.get_ticks_msec() - _countdown_ms) / 1000.0, 0.0)


## Hôte d'un serveur, au salon : départ du compte à rebours quand plus rien n'empêche de lancer,
## annulation sinon, lancement à zéro. Hors du salon, aucun compte à rebours.
func _tick_countdown(delta: float) -> void:
	if not Net.server or Net.phase != Net.Phase.LOBBY:
		countdown = -1.0
		return
	var why := launch_blocker()
	if countdown < 0.0:
		if why != "":
			return
		countdown = COUNTDOWN
		_counting_ready.clear()
		for p: Dictionary in players:
			_counting_ready.append(int(p.peer))
		print("[lobby] tous les joueurs sont prêts : départ dans %d s" % int(COUNTDOWN))
		_system_message("Tous les joueurs sont prêts : la partie commence dans %d s" % int(COUNTDOWN))
		_broadcast()
		return
	if why != "":
		countdown = -1.0
		var reason := why
		if players.is_empty():
			reason = "le salon est vide"
		else:
			for p: Dictionary in players:
				if not bool(p.ready) or String(p.hero) == "":
					reason = "%s %s prêt" % [String(p.name), "n'est plus" if _counting_ready.has(int(p.peer)) else "n'est pas"]
					break
		print("[lobby] départ annulé : ", reason)
		_system_message("Départ annulé : " + reason)
		_broadcast()
		return
	countdown -= delta
	if countdown <= 0.0:
		countdown = -1.0
		Net.begin_game()


func _measure_pings() -> void:
	var mp := Net.enet_peer()
	if mp == null:
		return
	pings[1] = 0
	for id in multiplayer.get_peers():
		var pp := mp.get_peer(id)
		if pp != null:
			pings[id] = int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) + Net.sim_extra_rtt()
	_s_pings.rpc(pings)
	changed.emit()


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _s_pings(p: Dictionary) -> void:
	pings = p
	changed.emit()


## Aller-retour du joueur de cette instance vers l'hôte (ms ; 0 sur l'hôte, -1 inconnu).
func my_ping() -> int:
	if Net.mode == Net.Mode.HOST:
		return 0
	var p := int(pings.get(Net.local_peer_id(), -1))
	return p + Net.sim_extra_rtt() if p >= 0 else p


# =====================================================================================
# Discussion
# =====================================================================================

## Envoie un message (salon ou partie) : à tous, ou à sa seule équipe si `team_only`.
func send_chat(text: String, team_only := false) -> void:
	text = text.strip_edges().left(CHAT_MAX)
	if text == "":
		return
	if Net.mode == Net.Mode.CLIENT:
		_c_chat.rpc_id(1, text, team_only)
	elif Net.mode == Net.Mode.HOST:
		_relay(1, text, team_only)
	else:
		_receive_chat(Net.player_name, Game.local_team, text, team_only)


@rpc("any_peer", "call_remote", "reliable", 2)
func _c_chat(text: String, team_only := false) -> void:
	if Net.mode == Net.Mode.HOST:
		_relay(multiplayer.get_remote_sender_id(), text, team_only)


func _relay(peer: int, text: String, team_only := false) -> void:
	text = text.strip_edges().left(CHAT_MAX)
	var now := Time.get_ticks_msec() / 1000.0
	if text == "" or now - float(_chat_times.get(peer, -10.0)) < CHAT_INTERVAL:
		return
	_chat_times[peer] = now
	var sender := _sender_of(peer)
	var team := int(sender[1])
	if team_only and team >= 0:
		# Message d'équipe : l'hôte ne le remet qu'aux coéquipiers de l'auteur.
		for other in multiplayer.get_peers():
			if int(_sender_of(other)[1]) == team:
				_s_chat.rpc_id(other, String(sender[0]), team, text, true)
		if int(_sender_of(1)[1]) == team:
			_receive_chat(String(sender[0]), team, text, true)
		return
	_s_chat.rpc(String(sender[0]), team, text, false)
	_receive_chat(String(sender[0]), team, text, false)


## Nom et équipe d'un pair : héros en partie, sinon place au salon.
func _sender_of(peer: int) -> Array:
	for h in Game.heroes:
		if is_instance_valid(h) and h.controller_peer == peer and h.is_human():
			return [h.display_name, h.team]
	var p := player(peer)
	if not p.is_empty():
		return [String(p.name), int(p.team)]
	return [String(Net.peers.get(peer, {}).get("name", "?")), -1]


@rpc("authority", "call_remote", "reliable", 2)
func _s_chat(sender: String, team: int, text: String, team_only := false) -> void:
	_receive_chat(sender, team, text, team_only)


func _receive_chat(sender: String, team: int, text: String, team_only := false) -> void:
	chat_log.append([sender, team, text, team_only])
	if chat_log.size() > 60:
		chat_log.pop_front()
	print("[chat%s] %s : %s" % [" équipe" if team_only else "", sender if sender != "" else "*", text])
	chat_received.emit(sender, team, text, team_only)


## Message d'équipe d'un bot (réponse à un signal) : remis aux seuls joueurs de son équipe.
## Appelé sur l'hôte (ou en solo), qui fait tourner l'IA.
func bot_say(sender: String, team: int, text: String) -> void:
	text = text.strip_edges().left(CHAT_MAX)
	if text == "":
		return
	if Net.mode == Net.Mode.HOST:
		for other in multiplayer.get_peers():
			if int(_sender_of(other)[1]) == team:
				_s_chat.rpc_id(other, sender, team, text, true)
	if Game.local_team == team or DisplayServer.get_name() == "headless":
		_receive_chat(sender, team, text, true)


## Message du salon (arrivée, départ), sans auteur.
func _system_message(text: String) -> void:
	if Net.mode == Net.Mode.HOST:
		_s_chat.rpc("", -1, text)
	_receive_chat("", -1, text)


# =====================================================================================
# Vote d'abandon (décision 7 du plan)
# =====================================================================================

## Vote du joueur de cette instance (ouvre le vote s'il n'y en a pas pour son équipe).
func vote_surrender(yes: bool) -> void:
	if Net.mode == Net.Mode.CLIENT:
		_c_vote.rpc_id(1, yes)
	elif Net.mode == Net.Mode.HOST:
		_on_vote(1, yes)


@rpc("any_peer", "call_remote", "reliable", 0)
func _c_vote(yes: bool) -> void:
	if Net.mode == Net.Mode.HOST:
		_on_vote(multiplayer.get_remote_sender_id(), yes)


## Pairs humains d'une équipe en partie (l'hôte compte pour 1).
func _team_humans(team: int) -> Array[int]:
	var out: Array[int] = []
	for h in Game.heroes:
		if h.team == team and h.is_human():
			out.append(h.controller_peer)
	return out


func _on_vote(peer: int, yes: bool) -> void:
	if Game.ended:
		return
	var hero: Hero = null
	for h in Game.heroes:
		if h.controller_peer == peer:
			hero = h
	if hero == null:
		return
	var team := hero.team
	if not _votes.has(team):
		if not yes:
			return
		_votes[team] = {"team": team, "until": Game.time + VOTE_TIME, "yes": [], "no": [], "by": hero.display_name}
	var v: Dictionary = _votes[team]
	v.yes.erase(peer)
	v.no.erase(peer)
	(v.yes if yes else v.no).append(peer)
	_tick_votes()


## Bilan des votes ouverts : abandon à la majorité des humains de l'équipe, rejet sinon (ou au bout de 30 s).
func _tick_votes() -> void:
	for team in _votes.keys():
		var v: Dictionary = _votes[team]
		var humans := _team_humans(team)
		var needed := humans.size() / 2 + 1
		var outcome := ""
		if v.yes.size() >= needed:
			outcome = "yes"
		elif v.no.size() > humans.size() - needed or Game.time >= float(v.until):
			outcome = "no"
		var st := {"team": team, "yes": v.yes.size(), "no": v.no.size(), "needed": needed, "humans": humans.size(),
			"left": maxf(float(v.until) - Game.time, 0.0), "by": v.by, "voters": v.yes + v.no, "outcome": outcome}
		if outcome != "" or not v.get("sent", false) or int(v.get("sent_n", -1)) != v.yes.size() + v.no.size():
			v.sent = true
			v.sent_n = v.yes.size() + v.no.size()
			_send_vote(team, st)
		if outcome == "":
			continue
		_votes.erase(team)
		if outcome == "yes":
			Game._announce("L'équipe %s abandonne la partie" % Game.TEAM_NAMES[team].to_lower(), Game.TEAM_COLORS[team])
			Game.end_game(1 - team)
		else:
			Game._announce("Vote d'abandon rejeté (équipe %s)" % Game.TEAM_NAMES[team].to_lower(), Color(1, 0.85, 0.55))


func _send_vote(team: int, st: Dictionary) -> void:
	for h in Game.heroes:
		if h.team == team and h.is_human() and h.controller_peer > 1:
			_s_vote.rpc_id(h.controller_peer, st)
	if Game.local_team == team:
		_s_vote(st)


@rpc("authority", "call_remote", "reliable", 0)
func _s_vote(st: Dictionary) -> void:
	vote = {} if String(st.get("outcome", "")) != "" else st
	vote_changed.emit(st)
