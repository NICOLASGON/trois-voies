class_name NetWorld
extends Node
## État de la partie en réseau (créé par main.gd quand Net n'est pas hors ligne).
##
## Hôte : repère les unités qui apparaissent et disparaissent (annonces fiables), envoie à 20 Hz
## à chaque équipe un instantané binaire filtré par son brouillard (v4), et regroupe les événements
## de présentation (effets, animations, projectiles : voir NetEvents) avec les annonces, eux aussi
## filtrés par équipe.
## Client : crée les marionnettes (NetFactory), applique les instantanés, interpole les positions
## avec un délai d'environ 100 ms, estime l'horloge de l'hôte (Game.time) et rejoue les événements.
##
## Instantané (petit-boutiste), découpé en morceaux de SNAP_CHUNK octets au plus, chacun décodable seul :
##   en-tête  u32 numéro, f32 Game.time de l'hôte, u8 éliminations bleues, u8 rouges, u16 nombre d'unités
##   (une unité inchangée depuis le dernier envoi est omise, sauf une fois sur dix)
##   unité    u16 id, u16 drapeaux (F_*) ; si F_HIDDEN (unité sortie de la vue de l'équipe), rien d'autre ;
##            sinon i16 x, i16 z (pas de 3,4 mm), u8 cap, u16 PV (fraction des PV max)
##            [f32 PV max si F_MAXHP] [bloc héros si F_HERO]
##            [u16 cible si F_TARGET : tours et tourelles]
##   héros    u8 niveau, u16 mana (fraction), f32 mana max, u16 or, u16 XP, u8 éliminations, u8 morts,
##            u8 assistances, u16 sbires tués, u8 réapparition (quarts de seconde), u8 points de compétence
##            (or et points de compétence à 0 pour un héros ennemi)
##
## Brouillard (v4, décision 9 du plan) : une équipe ne reçoit la position, les PV et l'état d'une
## unité que si elle la voit (`visible_to`), sauf ses alliés et les bâtiments. L'apparition des
## sbires, monstres et tourelles est annoncée à tous, sans position quand l'équipe ne les voit pas.
## Événements : chacun peut être réservé à une équipe (pièges) ou à un pair (or gagné, attribut) ;
## les événements localisés (effets, animations, projectiles, zones) ne partent qu'aux équipes qui
## voient l'endroit ou l'unité concernée (ou à l'équipe de l'auteur, voir NetEvents.actor_team).
## --net-audit : l'hôte vérifie chaque envoi, et le client renvoie chaque position ennemie reçue,
## contrôlée par l'hôte contre la vue de l'équipe à cet instantané.

signal local_hero_spawned(hero: Hero)
signal probe_report_received(report: Dictionary)

const SNAPSHOT_EVERY := 3 ## images physiques (60 Hz) entre deux instantanés : 20 Hz
const INTERP_DELAY := 0.1 ## retard d'affichage des clients (s)
const POS_RANGE := 110.0 ## |x| et |z| couverts par la quantification
const POS_STEP := POS_RANGE / 32767.0
const BUFFER_SIZE := 24
const MAX_EXTRAPOLATION := 0.1 ## s au-delà du dernier instantané reçu
const TELEPORT_SPEED := 40.0 ## au-delà (m/s entre deux instantanés), on saute sans interpoler

const SNAP_CHUNK := 1150 ## octets utiles au plus par morceau d'instantané (paquet < 1 200 octets)
const HIDE_REPEAT := 3 ## envois du drapeau « caché » (instantanés non fiables)
const AUDIT_TICKS := 240 ## instantanés gardés pour l'audit (12 s)

enum Ev { SPAWN = 10, DESPAWN = 11, OWNER = 12 }

const F_DEAD := 1
const F_INVULN := 2
const F_STUN := 4
const F_ROOT := 8
const F_SHIELD := 16
const F_SLOW := 32
const F_UNTARGETABLE := 64
const F_RECALL := 128
const F_MAXHP := 256
const F_HERO := 512
const F_TARGET := 1024
const F_HIDDEN := 2048
const F_STEALTH := 4096
const F_PRONE := 8192
const F_ALOFT := 16384
const F_SHIFTED := 32768 ## dernier bit libre des drapeaux (u16)

var team_size := 1
var spell_test: NetSpellTest = null ## hôte : essai des sorts (--net-spell-test)
var local_hero_id := 0 ## client : identifiant du héros du joueur

# --- Hôte ---
var _tick := 0
var _frame := 0
var _known := {} ## id -> true : unités déjà annoncées
## [événement, équipe destinataire (-1 : toutes), pair destinataire (0 : tous), lieu] ; lieu : null
## (partout), {"u": id} (là où est l'unité) ou {"p": point, "a": équipe de l'auteur}.
var _events: Array = []
var _new_projs: Array[Projectile] = []
var _new_zones: Array[GroundZone] = []
var _next_pid := 1
var _next_zid := 1
var _next_tid := 1
var _last_max_hp: Array = [{}, {}] ## par équipe : id -> PV max envoyés en dernier
var _last_rec: Array = [{}, {}] ## par équipe : id -> état quantifié envoyé en dernier (voir _build_snapshot)
var _changed_at: Array = [{}, {}] ## par équipe : id -> tick du dernier changement d'état envoyé
const CHANGE_REPEAT := 3 ## un changement est répété dans autant d'instantanés (pertes de paquets)
var _shown: Array = [{}, {}] ## par équipe : id -> vrai si la dernière position envoyée était visible
var _hide_left: Array = [{}, {}] ## par équipe : id -> envois restants du drapeau « caché »
var _zone_seen := {} ## zid -> [zone, [annoncée aux bleus, aux rouges]] (zones apparues dans le brouillard)
var _traps_alive := {} ## tid -> Trap (renvoyés à un joueur qui se reconnecte)
## Mesures : plus gros morceau d'instantané et plus gros paquet d'état privé (octets utiles).
var max_chunk := 0
var max_private := 0
var chunks_sent := 0
var hidden_sent := 0 ## drapeaux « caché » envoyés
var hidden_received := 0 ## client : unités passées hors de vue
# --- Audit (--net-audit) ---
var audit := false
var _audit_hist: Array = [{}, {}] ## par équipe : numéro d'instantané -> {id ennemi visible: true}
var audit_sent := 0 ## positions ennemies envoyées
var audit_events := 0 ## événements localisés envoyés
var audit_bad := 0 ## envois hors de la vue (hôte)
var audit_checked := 0 ## positions reçues par les clients et vérifiées
var audit_leaks := 0 ## positions reçues hors de la vue (clients)
var audit_unchecked := 0 ## positions trop anciennes pour être vérifiées
var _hist_pos: Array = [] ## [Game.time, {id: Vector2}] par image physique (héros), 4 s
var _hist_hp: Array = [] ## [tick, {id: hp}] par instantané, 5 s
var _probes := {} ## pair -> mesures du test de fumée : {pos_n, pos_sum, pos_max, hp_n, hp_max}

# --- Client ---
var _buffers := {} ## id -> Array de [t, x, z, yaw]
var _last_tick := -1
var _offset := 0.0
var _has_offset := false
var _projs := {} ## pid -> Projectile visuel
var _zones := {} ## zid -> GroundZone visuelle
var _traps := {} ## tid -> Trap visuel (pièges de son équipe)
var _dead_state := {} ## id -> dernier état « mort » reçu
var _event_queue: Array = [] ## [temps de l'hôte, événements] en attente du temps de rendu
var _transitions: Array = [] ## [temps de l'hôte, id, mort ?] : morts et réapparitions à jouer
var snapshots_received := 0
var zones_received := 0
var ev_log: Array[String] = []
var ev_total := 0
var traps_received := 0
var privates_received := 0
var last_render_time := 0.0 ## temps de rendu de la dernière interpolation
var last_snapshot_tick := 0
var _net_hidden := {} ## id -> dernier état « caché » reçu
var _vis_queue: Array = [] ## [temps de l'hôte, id, caché ?] : apparitions et disparitions à jouer
var _audit_out: Array = [] ## client : [numéro, id, numéro, id…] des positions ennemies reçues
var _audit_timer := 0.0
var _frozen := false ## partie en pause : horloge figée
var _freeze_wall := 0.0
var clock_errors: Array[float] = [] ## écart (temps estimé - temps de l'hôte) à chaque instantané reçu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100 # après la simulation de l'image
	Net.world = self
	audit = Net.audit
	if Net.is_client() and Net.is_paused():
		freeze_clock(true) # reconnexion pendant une pause
		get_tree().paused = true


func _exit_tree() -> void:
	if Net.world == self:
		Net.world = null


# =====================================================================================
# Hôte
# =====================================================================================

## Confie au pair `peer` le premier héros de l'équipe rouge encore tenu par un bot (v1 : pas de salon).
func assign_hero(peer: int, pname: String) -> Hero:
	var order: Array[int] = [Game.RED, Game.BLUE]
	for team in order:
		for h in Game.heroes:
			if h.team == team and h.controller_peer == 0 and (h != Game.local_hero or Net.dedicated):
				give_hero(h, peer, pname)
				return h
	return null


## Le pair `peer` prend (ou reprend, à la reconnexion) le héros `h` : le bot s'efface.
func give_hero(h: Hero, peer: int, pname: String) -> void:
	for c in h.get_children():
		if c is BotController:
			c.queue_free()
			h.remove_child(c)
	h.set_controller(peer)
	h.command_stop()
	h.display_name = pname
	push_event([Ev.OWNER, h.net_id, peer, pname])


## Un pair est parti : un bot reprend son héros aussitôt.
func on_peer_left(peer: int) -> void:
	for h in Game.heroes:
		if h.controller_peer == peer:
			h.set_controller(0)
			h.display_name = Game.bot_hero_name(h.hero_id, h.team, Game.local_team)
			var bot := BotController.new()
			bot.name = "Bot"
			bot.hero = h
			h.add_child(bot)
			push_event([Ev.OWNER, h.net_id, 0, ""])
			print("[net] un bot reprend ", h.display_name)


## Un client a construit sa carte : on lui annonce toutes les unités existantes (sans la position
## de celles que son équipe ne voit pas), les zones qu'il voit et les pièges de son équipe.
## Sert aussi à la reconnexion (état complet).
func on_client_ready(peer: int) -> void:
	var team := _peer_team(peer)
	var evs: Array = []
	if team >= 0:
		_slow_sent[team].clear() # état privé complet au prochain envoi
		_foes_sent[team] = [0, -1000]
	for id in Game.units_by_id:
		var u := Game.unit_by_id(id)
		if u == null:
			continue
		var d := _spawn_desc(u)
		if d.is_empty():
			continue
		if team >= 0:
			d = _spawn_for(team, u, d)
			# l'instantané suivant envoie l'état complet de l'unité à l'équipe
			_last_rec[team].erase(id)
			_shown[team][id] = not bool(d.get("hidden", false))
		evs.append([Ev.SPAWN, d])
	for zid in _zone_seen:
		var z: GroundZone = _zone_seen[zid][0]
		if is_instance_valid(z) and team >= 0 and _zone_seen[zid][1][team]:
			evs.append(_zone_event(zid, z))
	for tid in _traps_alive:
		var tr: Trap = _traps_alive[tid]
		if is_instance_valid(tr) and tr.team == team:
			evs.append([NetEvents.Ev.TRAP, tid, tr.global_position, tr.team, tr.net_kind(), tr.rotation.y])
	for h in Game.heroes:
		evs.append([Ev.OWNER, h.net_id, h.controller_peer, h.display_name if h.is_human() else ""])
	Net._s_events.rpc_id(peer, -1.0, evs)
	print("[net] pair %d prêt : %d unités annoncées" % [peer, evs.size()])


func _spawn_desc(u: Unit) -> Dictionary:
	var d := u.net_desc()
	if d.is_empty():
		return d
	d.id = u.net_id
	d.pos = u.global_position
	d.yaw = u.body.rotation.y if u.body != null else 0.0
	d.max_hp = u.max_hp
	d.hp = u.hp
	d.dead = u.dead
	return d


## Description d'apparition pour l'équipe `t` : sans position ni état si elle ne voit pas l'unité
## (son existence peut fuiter, pas sa position : décision 9 du plan).
func _spawn_for(t: int, u: Unit, d: Dictionary) -> Dictionary:
	if sees(t, u):
		return d
	var h := d.duplicate()
	h.pos = Vector3.ZERO
	h.yaw = 0.0
	h.hp = h.max_hp
	h.dead = false
	h.hidden = true
	return h


## Vrai si l'équipe `t` voit l'unité (alliés et bâtiments toujours).
static func sees(t: int, u: Unit) -> bool:
	return u.team == t or u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS or u.visible_to[t]


## Empreinte des bâtiments (identifiants et positions) : l'hôte l'envoie à la poignée de main, le
## client vérifie que sa carte attribue les mêmes identifiants (créés dans le même ordre).
static func structures_signature() -> String:
	var parts := PackedStringArray()
	for id in Game.units_by_id:
		var u := Game.unit_by_id(id)
		if u != null and (u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS):
			parts.append("%d:%d:%d" % [id, roundi(u.position.x * 10.0), roundi(u.position.z * 10.0)])
	parts.sort()
	return str(",".join(parts).hash())


## Événement à envoyer à l'instantané suivant : à tous, à l'équipe `team` ou au seul pair `peer`.
## `where` : lieu de l'événement (voir _events) ; il ne part qu'aux équipes qui le voient.
func push_event(ev: Array, team := -1, peer := 0, where: Variant = null) -> void:
	_events.append([ev, team, peer, where])


func watch_projectile(p: Projectile) -> void:
	_new_projs.append(p)


func watch_zone(z: GroundZone) -> void:
	_new_zones.append(z)


## Piège posé : annoncé à son équipe seulement ; sa fin (expiration, remplacement) aussi.
func watch_trap(t: Trap) -> void:
	var tid := _next_tid
	_next_tid = _next_tid % 65535 + 1
	t.net_tid = tid
	_traps_alive[tid] = t
	push_event([NetEvents.Ev.TRAP, tid, t.global_position, t.team, t.net_kind(), t.rotation.y], t.team)
	t.tree_exiting.connect(func() -> void:
		_traps_alive.erase(tid)
		if not t.sprung:
			push_event([NetEvents.Ev.TRAP_END, tid], t.team), CONNECT_ONE_SHOT)


## Piège déclenché : son équipe le voit toujours ; l'autre équipe si elle voit l'endroit.
func trap_sprung(t: Trap) -> void:
	_traps_alive.erase(t.net_tid)
	var ev := [NetEvents.Ev.TRAP_SPRING, t.net_tid, t.global_position, t.team, t.net_kind(), t.rotation.y]
	push_event(ev, t.team)
	var other := 1 - t.team
	if Game.fog == null or Game.fog.point_visible(other, t.global_position):
		push_event(ev, other)


## Équipe du héros d'un pair (-1 si inconnue).
func _peer_team(id: int) -> int:
	var h := Game.unit_by_id(int(Net.peers.get(id, {}).get("hero", 0))) as Hero
	return h.team if h != null else -1


func _ready_peers() -> Array[int]:
	var out: Array[int] = []
	for id in Net.peers:
		if Net.peers[id].ready:
			out.append(id)
	return out


func _physics_process(_delta: float) -> void:
	if not Net.is_host_online():
		return
	_frame += 1
	_track_units()
	_record_history()
	if _frame % SNAPSHOT_EVERY != 0:
		return
	_tick += 1
	_describe_projectiles()
	_describe_zones()
	_reveal_zones()
	var peers := _ready_peers()
	var by_team := {}
	for id in peers:
		var t := _peer_team(id)
		if t < 0:
			continue
		if not by_team.has(t):
			by_team[t] = []
		by_team[t].append(id)
	if not _events.is_empty():
		for t: int in by_team:
			var mine := _events_for_team(t)
			for id: int in by_team[t]:
				var evs: Array = []
				for e: Array in mine:
					if int(e[1]) == 0 or int(e[1]) == id:
						evs.append(e[0])
				if not evs.is_empty():
					Net._s_events.rpc_id(id, Game.time, evs)
					Net.note_sent("events", var_to_bytes(evs).size())
		_events = []
	var hp_map := {}
	for id in Game.units_by_id:
		var u := Game.unit_by_id(id)
		if u != null:
			hp_map[id] = u.hp
	_hist_hp.append([_tick, hp_map])
	if _hist_hp.size() > 100:
		_hist_hp.pop_front()
	for t: int in by_team:
		var chunks := _build_snapshot(t)
		for c in chunks:
			max_chunk = maxi(max_chunk, c.size())
		for id: int in by_team[t]:
			for c in chunks:
				Net._s_snap.rpc_id(id, c)
				Net.note_sent("snap", c.size())
				chunks_sent += 1
	if _tick % 2 == 0:
		_send_private(peers)


## Événements de cette image destinés à l'équipe `t` : [événement, pair destinataire].
func _events_for_team(t: int) -> Array:
	var out: Array = []
	for e: Array in _events:
		if int(e[1]) >= 0 and int(e[1]) != t:
			continue
		if not _event_seen(t, e[3]):
			continue
		if audit and e[3] != null:
			audit_events += 1
		out.append([e[0], int(e[2])])
	return out


## Vrai si l'équipe `t` voit le lieu d'un événement (voir _events).
func _event_seen(t: int, where: Variant) -> bool:
	if where == null:
		return true
	var w: Dictionary = where
	if w.has("u"):
		var u := Game.unit_by_id(int(w.u))
		return u == null or sees(t, u)
	if int(w.get("a", -1)) == t:
		return true
	return Game.fog == null or Game.fog.point_visible(t, w.p)


## État privé (10 Hz) des héros de l'équipe de chaque client : de quoi faire vivre son HUD, sa
## boutique et ses sorts. Les marionnettes ne recalculent rien (ni recalc_stats ni _refresh_items).
## S'y ajoutent les objets des héros ennemis que son équipe voit en ce moment (décision 3 du plan :
## ceux des alliés toujours, ceux des ennemis seulement quand ils sont vus).
## Par héros : une partie « rapide » à chaque envoi (recharges des sorts et des objets, temps
## d'incantation, bouclier : flottants compacts) et une partie « lente » (rangs, objets, statistiques,
## buffs, bonus) seulement quand elle change, ou toutes les PRIVATE_REFRESH envois (paquets non fiables).
## Les objets des ennemis vus suivent la même règle. Paquets remplis au plus de SNAP_CHUNK octets.
const PRIVATE_REFRESH := 20
var _slow_sent: Array = [{}, {}] ## par équipe : id du héros -> [empreinte, numéro d'envoi]
var _foes_sent: Array = [[0, -1000], [0, -1000]] ## par équipe : [empreinte, numéro d'envoi]
var _private_n := 0


func _send_private(peers: Array[int]) -> void:
	_private_n += 1
	var packs_by_team := {}
	for id in peers:
		var mine := Game.unit_by_id(int(Net.peers[id].hero)) as Hero
		if mine == null:
			continue
		var t := mine.team
		if not packs_by_team.has(t):
			var states: Array = []
			var foes: Array = []
			for h in Game.heroes:
				if h.team == t:
					var slow := _private_slow(h)
					var hs := hash(slow)
					var last: Array = _slow_sent[t].get(h.net_id, [0, -1000])
					var with_slow := int(last[0]) != hs or _private_n - int(last[1]) >= PRIVATE_REFRESH
					if with_slow:
						_slow_sent[t][h.net_id] = [hs, _private_n]
					states.append([h.net_id, _private_fast(h), slow if with_slow else null])
				elif h.visible_to[t]:
					var ids := PackedStringArray()
					for it in h.items:
						ids.append(String(it.id))
					foes.append([h.net_id, ids])
			var fh := hash(foes)
			if int(_foes_sent[t][0]) == fh and _private_n - int(_foes_sent[t][1]) < PRIVATE_REFRESH:
				foes = []
			else:
				_foes_sent[t] = [fh, _private_n]
			var packs: Array = []
			var part: Array = []
			var part_size := var_to_bytes(foes).size() + 16
			for st: Array in states:
				var sz := var_to_bytes(st).size() + 8
				if not part.is_empty() and part_size + sz > SNAP_CHUNK:
					packs.append([part, foes if packs.is_empty() else []])
					part = []
					part_size = 16
				part.append(st)
				part_size += sz
			packs.append([part, foes if packs.is_empty() else []])
			packs_by_team[t] = packs
		for pk: Array in packs_by_team[t]:
			Net._s_private.rpc_id(id, pk[0], pk[1])
			var n := var_to_bytes(pk[0]).size() + var_to_bytes(pk[1]).size()
			max_private = maxi(max_private, n)
			Net.note_sent("events", n)


## Partie rapide : [nombre de sorts, nombre d'objets, recharges des sorts…, (recharge, recharge
## maximale) de chaque objet…, temps d'incantation, bouclier].
func _private_fast(h: Hero) -> PackedFloat32Array:
	var f := PackedFloat32Array([h.abilities.size(), h.items.size()])
	for a in h.abilities:
		f.append(float(a.cd))
	for it in h.items:
		f.append(float(it.cd))
		f.append(float(it.cd_max))
	f.append(h.busy_time)
	f.append(h.shield)
	return f


## Partie lente : [rangs, rang du bonus d'attributs, objets, modes des objets, statistiques, buffs, bonus,
## usages restants des objets (consommables)].
func _private_slow(h: Hero) -> Array:
	var ranks := PackedInt32Array()
	for a in h.abilities:
		ranks.append(int(a.get("rank", 0)))
	var ids := PackedStringArray()
	var modes := PackedInt32Array()
	var charges := PackedInt32Array()
	for it in h.items:
		ids.append(String(it.id))
		modes.append(int(it.mode))
		charges.append(int(it.get("charges", 0)))
	return [ranks, h.stat_rank, ids, modes, PackedFloat32Array([h.attack_damage, h.armor, h.attack_speed,
		h.move_speed, h.strength, h.agility, h.intellect, h.hp_regen, h.mana_regen]), h.buffs.duplicate(), h.bonus, charges]


## Annonce les unités apparues ou disparues depuis l'image précédente.
func _track_units() -> void:
	for id in Game.units_by_id:
		if not _known.has(id):
			_known[id] = true
			var u := Game.unit_by_id(id)
			if u != null:
				var d := _spawn_desc(u)
				if not d.is_empty():
					for t in 2:
						var dt := _spawn_for(t, u, d)
						_shown[t][id] = not bool(dt.get("hidden", false))
						push_event([Ev.SPAWN, dt], t)
	for id in _known.keys():
		if not Game.units_by_id.has(id):
			_known.erase(id)
			for t in 2:
				_last_max_hp[t].erase(id)
				_last_rec[t].erase(id)
				_shown[t].erase(id)
				_hide_left[t].erase(id)
			push_event([Ev.DESPAWN, id])


## Projectiles créés depuis le dernier envoi : décrits maintenant que le lanceur les a réglés,
## pour chaque équipe qui voit leur départ (ou leur cible, ou une partie de leur course).
func _describe_projectiles() -> void:
	for p in _new_projs:
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		var pid := _next_pid
		_next_pid = _next_pid % 65535 + 1
		var tgt := p.target.net_id if is_instance_valid(p.target) else 0
		var sent := false
		for t in 2:
			var start: Variant = _proj_start_for(t, p)
			if start == null:
				continue
			var from: Vector3 = start
			var left := p.max_distance - p.travelled
			if p.skillshot:
				left -= Vector2(from.x - p.global_position.x, from.z - p.global_position.z).length()
			push_event([NetEvents.Ev.PROJ, pid, p.skillshot, tgt, p.look, p.color, p.scale_factor, from,
				p.direction, p.speed, left, p.width, p.source_team], t)
			if audit and p.source_team != t:
				audit_events += 1
			sent = true
		if sent:
			p.tree_exiting.connect(func() -> void: push_event([NetEvents.Ev.PROJ_END, pid]), CONNECT_ONE_SHOT)
	_new_projs.clear()


## Point de départ du projectile montré à l'équipe `t`, ou null si elle n'en voit rien.
func _proj_start_for(t: int, p: Projectile) -> Variant:
	var start := p.global_position
	if p.source_team == t or Game.fog == null or Game.fog.point_visible(t, start):
		return start
	if not p.skillshot:
		# Tir venu du brouillard sur une unité vue : il surgit près de sa cible.
		if is_instance_valid(p.target) and sees(t, p.target):
			var tp := p.target.global_position
			var off := Vector3(start.x - tp.x, 0.0, start.z - tp.z).limit_length(3.0)
			return Vector3(tp.x + off.x, start.y, tp.z + off.z)
		return null
	var left := p.max_distance - p.travelled
	for k in range(1, 9):
		var q := start + p.direction * left * k / 8.0
		if Game.fog.point_visible(t, q):
			return q
	return null


## Zones au sol créées depuis le dernier envoi : [ZONE, zid, centre, équipe, rayon, durée restante,
## couleur, décor, échelle du décor]. Une zone posée dans le brouillard est annoncée plus tard à
## l'équipe adverse, si elle finit par voir l'endroit (voir _reveal_zones).
func _describe_zones() -> void:
	for z in _new_zones:
		if not is_instance_valid(z) or z.is_queued_for_deletion():
			continue
		var zid := _next_zid
		_next_zid = _next_zid % 65535 + 1
		var told := [false, false]
		_zone_seen[zid] = [z, told]
		for t in 2:
			if z.team == t or Game.fog == null or Game.fog.point_visible(t, z.global_position):
				told[t] = true
				push_event(_zone_event(zid, z), t)
		z.tree_exiting.connect(func() -> void:
			_zone_seen.erase(zid)
			push_event([NetEvents.Ev.ZONE_END, zid]), CONNECT_ONE_SHOT)
	_new_zones.clear()


func _zone_event(zid: int, z: GroundZone) -> Array:
	return [NetEvents.Ev.ZONE, zid, z.global_position, z.team, z.radius, z.time_left(), z.color, z.prop_path, z.prop_scale]


func _reveal_zones() -> void:
	if Game.fog == null:
		return
	for zid in _zone_seen:
		var e: Array = _zone_seen[zid]
		var z: GroundZone = e[0]
		if not is_instance_valid(z):
			continue
		for t in 2:
			if not e[1][t] and Game.fog.point_visible(t, z.global_position):
				e[1][t] = true
				push_event(_zone_event(zid, z), t)


## Instantané de l'équipe `t`, en morceaux de SNAP_CHUNK octets au plus (chacun avec son en-tête).
func _build_snapshot(t: int) -> Array[PackedByteArray]:
	var chunks: Array[PackedByteArray] = []
	var b := _snap_header()
	var count := 0
	var last_rec: Dictionary = _last_rec[t]
	var changed_at: Dictionary = _changed_at[t]
	var last_max: Dictionary = _last_max_hp[t]
	var shown: Dictionary = _shown[t]
	var hide_left: Dictionary = _hide_left[t]
	var vis := {}
	for id in Game.units_by_id:
		var u := Game.unit_by_id(id)
		if u == null:
			continue
		var foe := u.team != t and u.kind != Unit.Kind.TOWER and u.kind != Unit.Kind.NEXUS
		if not sees(t, u):
			if bool(shown.get(id, false)):
				shown[id] = false
				hide_left[id] = HIDE_REPEAT
				last_rec.erase(id)
			var left := int(hide_left.get(id, 0))
			if left <= 0:
				continue
			if left == 1:
				hide_left.erase(id)
			else:
				hide_left[id] = left - 1
			if b.get_position() + 4 > SNAP_CHUNK:
				chunks.append(_close_chunk(b, count))
				b = _snap_header()
				count = 0
			b.put_u16(u.net_id)
			b.put_u16(F_HIDDEN)
			count += 1
			hidden_sent += 1
			continue
		var reveal := not bool(shown.get(id, false))
		if reveal:
			shown[id] = true
			hide_left.erase(id)
		if foe:
			vis[id] = true
		var h := u as Hero
		var flags := _flags_of(u)
		var tgt := 0
		if (u.kind == Unit.Kind.TOWER or u is Turret) and is_instance_valid(u.target) and not u.target.dead:
			tgt = u.target.net_id
			flags |= F_TARGET
		var refresh := (_tick + u.net_id) % 10 == 0 or reveal
		var send_max := refresh or float(last_max.get(u.net_id, -1.0)) != u.max_hp
		var send_hero := h != null and (_tick % 2 == 0 or reveal)
		var p := u.global_position
		var yaw := u.body.rotation.y if u.body != null else 0.0
		var qx := clampi(roundi(p.x / POS_STEP), -32767, 32767)
		var qz := clampi(roundi(p.z / POS_STEP), -32767, 32767)
		var qyaw := int(round(wrapf(yaw, 0.0, TAU) / TAU * 256.0)) % 256
		var qhp := clampi(roundi(u.hp / maxf(u.max_hp, 1.0) * 65535.0), 0, 65535)
		# Unité inchangée (bâtiment, monstre au repos…) : rien à envoyer, sauf le rappel périodique
		# qui rattrape un instantané perdu.
		var key := Vector4i(flags, qx * 65536 + qz, qyaw + tgt * 256, qhp)
		# Un changement est renvoyé dans les CHANGE_REPEAT instantanés suivants : si l'un d'eux est
		# perdu (paquet non fiable), le client n'attend pas le rappel périodique pour le recevoir.
		if last_rec.get(u.net_id) != key:
			changed_at[u.net_id] = _tick
		var recent := _tick - int(changed_at.get(u.net_id, -1000)) < CHANGE_REPEAT
		if not refresh and not send_max and not send_hero and not recent:
			continue
		last_rec[u.net_id] = key
		if send_max:
			flags |= F_MAXHP
			last_max[u.net_id] = u.max_hp
		if send_hero:
			flags |= F_HERO
		var size := 11 + (4 if send_max else 0) + (2 if flags & F_TARGET else 0) + (18 if send_hero else 0)
		if b.get_position() + size > SNAP_CHUNK:
			chunks.append(_close_chunk(b, count))
			b = _snap_header()
			count = 0
		if audit and foe:
			audit_sent += 1
			if not u.visible_to[t]:
				audit_bad += 1
				push_error("[net-audit] position de %s (n°%d) envoyée hors de la vue de l'équipe %d" % [u.display_name, id, t])
		count += 1
		b.put_u16(u.net_id)
		b.put_u16(flags)
		b.put_16(qx)
		b.put_16(qz)
		b.put_u8(qyaw)
		b.put_u16(qhp)
		if send_max:
			b.put_float(u.max_hp)
		if flags & F_TARGET:
			b.put_u16(tgt)
		if send_hero:
			var ally := h.team == t
			b.put_u8(h.level)
			b.put_u16(clampi(roundi(h.mana / maxf(h.max_mana, 1.0) * 65535.0), 0, 65535))
			b.put_float(h.max_mana)
			b.put_u16(clampi(int(h.gold), 0, 65535) if ally else 0)
			b.put_u16(clampi(int(h.xp), 0, 65535))
			b.put_u8(mini(h.kills, 255))
			b.put_u8(mini(h.deaths, 255))
			b.put_u8(mini(h.assists, 255))
			b.put_u16(mini(h.cs, 65535))
			b.put_u8(clampi(int(ceil(h.respawn_left * 4.0)), 0, 255) if h.dead else 0)
			b.put_u8(clampi(h.skill_points, 0, 255) if ally else 0)
			b.put_u16(clampi(int(h.reliable_gold), 0, 65535) if ally else 0)
			b.put_u16(clampi(int(ceil(h.buyback_cooldown_left())), 0, 65535) if ally else 0)
	chunks.append(_close_chunk(b, count))
	if audit:
		# Vérité de l'audit : ennemis vus par l'équipe à cet instantané (visible_to de l'hôte).
		for u in Game.units:
			if u.team != t and u.kind != Unit.Kind.TOWER and u.kind != Unit.Kind.NEXUS and u.visible_to[t]:
				vis[u.net_id] = true
		_audit_hist[t][_tick] = vis
		_audit_hist[t].erase(_tick - AUDIT_TICKS)
	return chunks


func _snap_header() -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.put_u32(_tick)
	b.put_float(Game.time)
	b.put_u8(int(Game.kills[0]) % 256)
	b.put_u8(int(Game.kills[1]) % 256)
	b.put_u16(0)
	return b


## Écrit le nombre d'unités dans l'en-tête d'un morceau et renvoie ses octets.
func _close_chunk(b: StreamPeerBuffer, count: int) -> PackedByteArray:
	var end := b.get_position()
	b.seek(10)
	b.put_u16(count)
	b.seek(end)
	return b.data_array


func _flags_of(u: Unit) -> int:
	var flags := 0
	if u.dead:
		flags |= F_DEAD
	if u.invulnerable:
		flags |= F_INVULN
	if u.stun_time > 0.0:
		flags |= F_STUN
	if u.root_time > 0.0:
		flags |= F_ROOT
	if u.shield > 0.0:
		flags |= F_SHIELD
	if u.slow_time > 0.0:
		flags |= F_SLOW
	if not u.targetable:
		flags |= F_UNTARGETABLE
	if u.stealth:
		flags |= F_STEALTH
	if u.prone:
		flags |= F_PRONE
	if u.aloft:
		flags |= F_ALOFT
	if u.shifted:
		flags |= F_SHIFTED
	if u is Hero and (u as Hero).recall_left > 0.0:
		flags |= F_RECALL
	return flags


## Positions des héros à chaque image physique (mesure de l'écart vu par les clients).
func _record_history() -> void:
	var m := {}
	for h in Game.heroes:
		m[h.net_id] = Vector2(h.global_position.x, h.global_position.z)
	_hist_pos.append([Game.time, m])
	if _hist_pos.size() > 240:
		_hist_pos.pop_front()


func _host_pos_at(id: int, t: float) -> Variant:
	for i in range(_hist_pos.size() - 1, 0, -1):
		var a: Array = _hist_pos[i - 1]
		var b: Array = _hist_pos[i]
		if float(a[0]) <= t and t <= float(b[0]):
			if not a[1].has(id) or not b[1].has(id):
				return null
			var k := (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 1e-6)
			return (a[1][id] as Vector2).lerp(b[1][id], k)
	return null


## Mesures envoyées par un client (test de fumée) : position affichée et PV lus.
func on_probe(peer: int, kind: String, data: Array) -> void:
	if kind.begins_with("v4_"):
		var v4 := Net.get_node_or_null("NetV4Test") as NetV4Test
		if v4 != null:
			v4.on_probe(peer, kind, data)
		return
	if kind.begins_with("spell_"):
		if spell_test != null:
			spell_test.on_probe(peer, kind, data)
		return
	if not _probes.has(peer):
		_probes[peer] = {"pos_n": 0, "pos_sum": 0.0, "pos_max": 0.0, "hp_n": 0, "hp_max": 0.0}
	var _probe: Dictionary = _probes[peer]
	match kind:
		"pos": # [temps de rendu, id, x, z]
			var hp: Variant = _host_pos_at(int(data[1]), float(data[0]))
			if hp == null:
				return
			var err := (hp as Vector2).distance_to(Vector2(float(data[2]), float(data[3])))
			_probe.pos_n += 1
			_probe.pos_sum += err
			if err > 0.5:
				print("[net-smoke] écart de position de %.2f m (pair %d, héros n°%d, temps %.2f)" % [err, peer, int(data[1]), float(data[0])])
			_probe.pos_max = maxf(_probe.pos_max, err)
		"hp": # [numéro d'instantané, id, pv, id, pv…]
			var tick := int(data[0])
			for e: Array in _hist_hp:
				if int(e[0]) != tick:
					continue
				var k := 1
				while k + 1 < data.size():
					var id := int(data[k])
					if e[1].has(id):
						var err := absf(float(e[1][id]) - float(data[k + 1]))
						_probe.hp_n += 1
						_probe.hp_max = maxf(_probe.hp_max, err)
					k += 2
				break
		"audit": # [numéro d'instantané, id, numéro, id…] : positions ennemies reçues par le client
			var team := _peer_team(peer)
			if team < 0:
				return
			var k := 0
			while k + 1 < data.size():
				var tick := int(data[k])
				var id := int(data[k + 1])
				k += 2
				var vis: Variant = _audit_hist[team].get(tick)
				if vis == null:
					audit_unchecked += 1
				elif (vis as Dictionary).has(id):
					audit_checked += 1
				else:
					audit_leaks += 1
					push_error("[net-audit] le pair %d a reçu la position de l'unité n°%d hors de la vue de son équipe (instantané %d)" % [peer, id, tick])
		"report":
			var r := _probe.duplicate()
			r.pos_avg = _probe.pos_sum / maxf(_probe.pos_n, 1.0)
			r.host_time = Game.time
			Net._s_probe_report.rpc_id(peer, r)
			print("[net-smoke] hôte : %d mesures de position (écart moyen %.3f m, max %.3f m), %d mesures de PV (écart max %.2f)" % [
				r.pos_n, r.pos_avg, r.pos_max, r.hp_n, r.hp_max])
			if Net.net_bot or OS.get_cmdline_user_args().has("--net-smoke"):
				var ok: bool = r.pos_n > 0 and r.pos_max < 0.5 and r.hp_n > 0 and r.hp_max < 1.0
				print("[net-smoke] hôte ", "OK" if ok else "ÉCHEC")
				get_tree().create_timer(1.0, true, false, true).timeout.connect(func() -> void: get_tree().quit(0 if ok else 1))


# =====================================================================================
# Client
# =====================================================================================

## Événements reçus : rejoués quand le temps de rendu atteint leur date (synchronisés avec les
## positions interpolées). Avant le premier instantané (annonces initiales), aussitôt.
func queue_events(t: float, events: Array) -> void:
	if t < 0.0 or not _has_offset:
		apply_events(events)
	else:
		_event_queue.append([t, events])


func apply_events(events: Array) -> void:
	for ev: Array in events:
		_log_event(ev)
		match int(ev[0]):
			Ev.SPAWN:
				var d: Dictionary = ev[1]
				if Game.unit_by_id(int(d.id)) != null:
					continue
				var u := NetFactory.create(d)
				if u != null:
					if bool(d.get("hidden", false)):
						# Unité hors de la vue de l'équipe : elle existe, sans position (décision 9).
						_buffers[u.net_id] = []
						_net_hidden[u.net_id] = true
						u.net_hidden = true
						u.set_fog_hidden(true)
					else:
						_buffers[u.net_id] = [[Game.time - INTERP_DELAY, d.pos.x, d.pos.z, float(d.yaw)]]
					var mine := u.net_id == local_hero_id or (local_hero_id == 0 and int(d.get("peer", 0)) == Net.local_peer_id())
					if mine and u is Hero:
						local_hero_id = u.net_id
						local_hero_spawned.emit(u)
			Ev.DESPAWN:
				var u := Game.unit_by_id(int(ev[1]))
				_buffers.erase(int(ev[1]))
				_dead_state.erase(int(ev[1]))
				_net_hidden.erase(int(ev[1]))
				if u != null:
					u.queue_free()
			Ev.OWNER: # [OWNER, héros, pair (0 : bot), nom] : reprise par un bot, ou reconnexion
				var h := Game.unit_by_id(int(ev[1])) as Hero
				if h != null:
					h.set_controller(int(ev[2]))
					h.display_name = String(ev[3]) if h.is_human() and String(ev[3]) != "" \
						else Game.bot_hero_name(h.hero_id, h.team, Game.local_team)
			NetEvents.Ev.FX:
				NetEvents.replay_fx(String(ev[1]), ev[2], int(ev[3]) if ev.size() > 3 else 0, int(ev[4]) if ev.size() > 4 else -1)
			NetEvents.Ev.ANIM:
				var u := Game.unit_by_id(int(ev[1]))
				if u != null and not u.dead:
					u.puppet_anim(String(ev[2]), float(ev[3]))
			NetEvents.Ev.PROJ:
				_spawn_visual_projectile(ev)
			NetEvents.Ev.SIGNAL:
				_replay_signal(String(ev[1]), ev[2])
			NetEvents.Ev.PROJ_END:
				var p: Variant = _projs.get(int(ev[1]))
				_projs.erase(int(ev[1]))
				if is_instance_valid(p):
					(p as Projectile).queue_free()
			NetEvents.Ev.ZONE: # [ZONE, zid, centre, équipe, rayon, durée, couleur, décor, échelle]
				var z := GroundZone.spawn(ev[2], int(ev[3]), float(ev[4]), float(ev[5]), ev[6], Callable())
				if String(ev[7]) != "":
					z.add_prop(String(ev[7]), float(ev[8]))
				_zones[int(ev[1])] = z
				zones_received += 1
			NetEvents.Ev.ZONE_END:
				var z: Variant = _zones.get(int(ev[1]))
				_zones.erase(int(ev[1]))
				if is_instance_valid(z):
					(z as GroundZone).queue_free()
			NetEvents.Ev.TRAP: # [TRAP, tid, position, équipe, sorte, orientation]
				_traps[int(ev[1])] = _trap_visual(ev)
				traps_received += 1
			NetEvents.Ev.TRAP_SPRING:
				var t: Variant = _traps.get(int(ev[1]))
				_traps.erase(int(ev[1]))
				if not is_instance_valid(t):
					t = _trap_visual(ev) # piège adverse : on ne le découvre qu'en le déclenchant
				(t as Trap).spring_visual()
			NetEvents.Ev.TRAP_END:
				var t: Variant = _traps.get(int(ev[1]))
				_traps.erase(int(ev[1]))
				if is_instance_valid(t):
					(t as Trap).queue_free()


## Copie visuelle du piège décrit par un événement TRAP ou TRAP_SPRING, selon sa sorte.
func _trap_visual(ev: Array) -> Trap:
	if ev.size() > 4 and String(ev[4]) == Claymore.KIND:
		return Claymore.visual(ev[2], int(ev[3]), float(ev[5]) if ev.size() > 5 else 0.0)
	return Trap.spawn_visual(ev[2], int(ev[3]))


## Journal des derniers événements rejoués (« fx:ring », « proj », « zone »…) : lu par les tests.
func _log_event(ev: Array) -> void:
	var tag := ""
	match int(ev[0]):
		Ev.SPAWN:
			tag = "spawn:" + String((ev[1] as Dictionary).get("k", ""))
		Ev.DESPAWN:
			return
		NetEvents.Ev.FX:
			tag = "fx:" + String(ev[1])
		NetEvents.Ev.ANIM:
			tag = "anim:" + String(ev[2])
		NetEvents.Ev.PROJ:
			tag = "proj"
		NetEvents.Ev.PROJ_END:
			return
		NetEvents.Ev.SIGNAL:
			tag = "signal:" + String(ev[1])
		NetEvents.Ev.ZONE:
			tag = "zone"
		NetEvents.Ev.TRAP:
			tag = "trap"
		NetEvents.Ev.TRAP_SPRING:
			tag = "trap_spring"
		_:
			return
	ev_log.append(tag)
	ev_total += 1
	if ev_log.size() > 3000:
		ev_log = ev_log.slice(1000)


## Événements rejoués depuis que le compteur valait `since` (voir ev_total).
func events_since(since: int) -> Array[String]:
	var n := mini(ev_total - since, ev_log.size())
	var out: Array[String] = []
	out.assign(ev_log.slice(ev_log.size() - n))
	return out


## Signal de jeu de l'hôte, réémis ici (fil des éliminations, annonces, fin de partie).
func _replay_signal(signal_name: String, args: Array) -> void:
	var a: Variant = NetEvents.decode_args(args)
	match signal_name:
		"hero_killed":
			if a != null:
				Game.hero_killed.emit(a[0], a[1])
		"structure_destroyed":
			if a != null:
				Game.structure_destroyed.emit(a[0])
		"announcement":
			Game.announcement.emit(String(args[0]), args[1])
		"game_over":
			if args.size() > 1:
				var dmg: Dictionary = args[1]
				for id in dmg:
					var h := Game.unit_by_id(int(id)) as Hero
					if h != null:
						h.hero_damage_dealt = float(dmg[id])
			Game.end_game(int(args[0]))


var _pending_slow := {} ## id de héros -> état privé lent reçu avant la création de sa marionnette


func apply_private(states: Array, foes: Array = []) -> void:
	privates_received += 1
	# Un état lent (rangs, objets) peut arriver avant l'apparition du héros, rejouée avec le délai
	# d'interpolation (reconnexion) : on le garde et on le réapplique dès que le héros existe.
	if not _pending_slow.is_empty():
		var retry: Array = []
		for id in _pending_slow.keys():
			var pending: Array = _pending_slow[id]
			if Game.unit_by_id(int(id)) != null and not states.any(func(x: Array) -> bool: return int(x[0]) == int(id) and x[2] != null):
				retry.append([id, pending[1], pending[2]])
		for r: Array in retry:
			_pending_slow.erase(r[0])
		states = retry + states
	for f: Array in foes:
		var foe := Game.unit_by_id(int(f[0])) as Hero
		if foe != null:
			_apply_foe_items(foe, f[1])
	for st: Array in states:
		var h := Game.unit_by_id(int(st[0])) as Hero
		if h == null:
			if st[2] != null:
				_pending_slow[int(st[0])] = st
			continue
		if st[2] != null:
			var slow: Array = st[2]
			var ranks: PackedInt32Array = slow[0]
			for i in mini(ranks.size(), h.abilities.size()):
				var ab := h.abilities[i]
				if int(ab.get("rank", 0)) != ranks[i]:
					ab.rank = ranks[i]
					h._apply_rank(ab)
			h.stat_rank = int(slow[1])
			var ids: PackedStringArray = slow[2]
			var modes: PackedInt32Array = slow[3]
			var items: Array = []
			for k in ids.size():
				var old := h.items[k] if k < h.items.size() and String(h.items[k].id) == ids[k] else {}
				var charges: PackedInt32Array = slow[7] if slow.size() > 7 else PackedInt32Array()
				items.append([ids[k], float(old.get("cd", 0.0)), float(old.get("cd_max", 0.0)), modes[k], charges[k] if k < charges.size() else 0])
			_apply_items(h, items)
			var f: PackedFloat32Array = slow[4]
			h.attack_damage = f[0]
			h.armor = f[1]
			h.attack_speed = f[2]
			h.move_speed = f[3]
			h.strength = f[4]
			h.agility = f[5]
			h.intellect = f[6]
			h.hp_regen = f[7]
			h.mana_regen = f[8]
			h.buffs = slow[5]
			h.bonus = slow[6]
		var fast: PackedFloat32Array = st[1]
		var na := int(fast[0])
		var ni := int(fast[1])
		if na != h.abilities.size() or ni != h.items.size() or fast.size() != 4 + na + ni * 2:
			continue # objets changés : on attend la partie lente
		for i in na:
			h.abilities[i].cd = fast[2 + i]
		for k in ni:
			h.items[k].cd = fast[2 + na + k * 2]
			h.items[k].cd_max = fast[3 + na + k * 2]
		h.busy_time = fast[2 + na + ni * 2]
		h.shield = fast[3 + na + ni * 2]


## Objets d'un héros ennemi vu par son équipe : fiches seulement (ni état ni passif). Hors de vue,
## on garde les derniers objets aperçus.
func _apply_foe_items(h: Hero, ids: PackedStringArray) -> void:
	var same := ids.size() == h.items.size()
	if same:
		for k in ids.size():
			if String(h.items[k].id) != ids[k]:
				same = false
				break
	if same:
		return
	h.items.clear()
	for id in ids:
		var inst := Items.get_item(id).duplicate()
		if not inst.is_empty():
			inst.cd = 0.0
			inst.cd_max = 0.0
			inst.mode = Items.ATTRS.find(h.primary)
			h.items.append(inst)


## Besace d'une marionnette : fiches des objets (pour l'interface) et leur état ; passifs déduits.
func _apply_items(h: Hero, items: Array) -> void:
	var same := items.size() == h.items.size()
	if same:
		for k in items.size():
			if String(h.items[k].id) != String(items[k][0]):
				same = false
				break
	if not same:
		h.items.clear()
		for e: Array in items:
			var inst := Items.get_item(String(e[0])).duplicate()
			if inst.is_empty():
				continue
			h.items.append(inst)
	h.passives.clear()
	for k in mini(items.size(), h.items.size()):
		var it := h.items[k]
		it.cd = float(items[k][1])
		it.cd_max = float(items[k][2])
		it.mode = int(items[k][3])
		if it.has("charges"):
			it.charges = int(items[k][4])
		if it.has("passive") and not h.passives.has(it.passive.id):
			h.passives[it.passive.id] = it.passive


## [PROJ, pid, skillshot, cible, look, couleur, échelle, départ, direction, vitesse, distance, largeur,
## équipe du tireur]
func _spawn_visual_projectile(ev: Array) -> void:
	var p := Projectile.new()
	p.visual_only = true
	p.source_team = int(ev[12]) if ev.size() > 12 else -1
	p.skillshot = bool(ev[2])
	if not p.skillshot:
		p.target = Game.unit_by_id(int(ev[3]))
		if p.target == null:
			p.free()
			return
	p.look = String(ev[4])
	p.color = ev[5]
	p.scale_factor = float(ev[6])
	p.position = ev[7]
	p.direction = ev[8]
	p.speed = float(ev[9])
	p.max_distance = float(ev[10])
	p.width = float(ev[11])
	Game.fx_root.add_child(p)
	_projs[int(ev[1])] = p


## Un morceau d'instantané (décodable seul). Plusieurs morceaux portent le même numéro.
func apply_snapshot(bytes: PackedByteArray) -> void:
	if bytes.size() < 12:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var tick := b.get_u32()
	if tick < _last_tick:
		return
	if tick > _last_tick:
		snapshots_received += 1
	_last_tick = tick
	last_snapshot_tick = tick
	var host_time := b.get_float()
	_sync_clock(host_time)
	Game.kills[0] = b.get_u8()
	Game.kills[1] = b.get_u8()
	var n := b.get_u16()
	for _i in n:
		var id := b.get_u16()
		var flags := b.get_u16()
		if flags & F_HIDDEN:
			_set_net_hidden(id, true, host_time)
			continue
		var x := b.get_16() * POS_STEP
		var z := b.get_16() * POS_STEP
		var yaw := b.get_u8() / 256.0 * TAU
		var hp_frac := b.get_u16() / 65535.0
		var max_hp := b.get_float() if flags & F_MAXHP else -1.0
		var tgt := b.get_u16() if flags & F_TARGET else 0
		var hero_block := []
		if flags & F_HERO:
			hero_block = [b.get_u8(), b.get_u16() / 65535.0, b.get_float(), b.get_u16(), b.get_u16(), b.get_u8(),
				b.get_u8(), b.get_u8(), b.get_u16(), b.get_u8() / 4.0, b.get_u8(), b.get_u16(), b.get_u16()]
		var u := Game.unit_by_id(id)
		if u == null:
			continue
		if audit and u.team != Game.local_team and u.kind != Unit.Kind.TOWER and u.kind != Unit.Kind.NEXUS:
			_audit_out.append_array([tick, id])
		if _net_hidden.get(id, false):
			# Retour dans la vue : on repart de la nouvelle position, sans traînée depuis l'ancienne.
			_buffers[id] = []
			_set_net_hidden(id, false, host_time)
		if not u.can_move:
			u.target = Game.unit_by_id(tgt) # tours et tourelles : cible (cercle de portée, tête de la tourelle)
		_apply_unit(u, flags, x, z, yaw, hp_frac, max_hp, host_time)
		if not hero_block.is_empty() and u is Hero:
			_apply_hero(u as Hero, hero_block)


## Unité sortie de la vue de l'équipe (ou revenue) : appliqué au temps de rendu, comme les morts.
func _set_net_hidden(id: int, hidden: bool, host_time: float) -> void:
	if bool(_net_hidden.get(id, false)) == hidden:
		return
	_net_hidden[id] = hidden
	_vis_queue.append([host_time, id, hidden])
	if hidden:
		hidden_received += 1


func _apply_unit(u: Unit, flags: int, x: float, z: float, yaw: float, hp_frac: float, max_hp: float, host_time: float) -> void:
	if max_hp > 0.0:
		u.max_hp = max_hp
	u.hp = hp_frac * u.max_hp
	u.invulnerable = flags & F_INVULN != 0
	u.targetable = flags & F_UNTARGETABLE == 0
	u.stealth = flags & F_STEALTH != 0
	u.prone = flags & F_PRONE != 0
	u.aloft = flags & F_ALOFT != 0
	u.shifted = flags & F_SHIFTED != 0
	u.stun_time = 0.25 if flags & F_STUN else 0.0
	u.root_time = 0.25 if flags & F_ROOT else 0.0
	u.slow_time = 0.25 if flags & F_SLOW else 0.0
	var h := u as Hero
	if h != null:
		_apply_recall(h, flags & F_RECALL != 0)
	# Mort et réapparition : jouées au temps de rendu (voir _process) ; la réapparition est un
	# saut de position que l'interpolation reconnaît (vitesse > TELEPORT_SPEED).
	var is_dead := flags & F_DEAD != 0
	var known_dead: bool = _dead_state.get(u.net_id, u.dead)
	if is_dead != known_dead:
		_dead_state[u.net_id] = is_dead
		_transitions.append([host_time, u.net_id, is_dead])
	if not u.can_move:
		return
	var buf: Array = _buffers.get(u.net_id, [])
	if not buf.is_empty() and host_time <= float(buf[-1][0]):
		buf[-1] = [host_time, x, z, yaw] # même instant (morceaux, pause) : on remplace
	else:
		buf.append([host_time, x, z, yaw])
	if buf.size() > BUFFER_SIZE:
		buf.pop_front()
	_buffers[u.net_id] = buf


## Rappel d'une marionnette : cercle runique (RecallFx) à l'ouverture, jauge décomptée ici,
## puis achèvement (téléportation) ou extinction (interruption) à la fermeture.
func _apply_recall(h: Hero, on: bool) -> void:
	if on and h._recall_fx == null:
		h.recall_left = Hero.RECALL_TIME
		h._recall_fx = RecallFx.new(h)
		h.add_child(h._recall_fx)
	elif not on and h._recall_fx != null:
		if is_instance_valid(h._recall_fx):
			if h.recall_left < 0.6:
				h._recall_fx.complete()
			else:
				h._recall_fx.fizzle()
		h._recall_fx = null
		h.recall_left = 0.0


func _apply_hero(h: Hero, v: Array) -> void:
	h.level = int(v[0])
	h.max_mana = float(v[2])
	h.mana = float(v[1]) * h.max_mana
	h.gold = float(v[3])
	h.xp = float(v[4])
	h.kills = int(v[5])
	h.deaths = int(v[6])
	h.assists = int(v[7])
	h.cs = int(v[8])
	h.respawn_left = float(v[9])
	h.skill_points = int(v[10])
	h.reliable_gold = float(v[11])
	h.buyback_ready_at = Game.time + float(v[12])


## Horloge de l'hôte : décalage avec l'horloge locale, rattrapé vite quand un instantané arrive
## plus tôt que prévu, relâché lentement sinon (la gigue ne fait pas reculer le temps).
func _sync_clock(host_time: float) -> void:
	var now := Time.get_ticks_usec() / 1000000.0
	var off := host_time - now
	if _frozen:
		# Pause : l'hôte n'avance plus, l'horloge du client non plus (premier instantané reçu en
		# pause, après une reconnexion : l'horloge part figée à ce temps).
		if not _has_offset:
			_offset = off
			_freeze_wall = now
			_has_offset = true
			Game.time = host_time
		return
	if _has_offset:
		clock_errors.append(now + _offset - host_time)
		if clock_errors.size() > 400:
			clock_errors = clock_errors.slice(200)
	if not _has_offset:
		_offset = off
		_has_offset = true
	elif off > _offset:
		_offset = lerpf(_offset, off, 0.3)
	else:
		_offset = lerpf(_offset, off, 0.02)


## Temps de l'hôte estimé maintenant, et temps affiché (moins le délai d'interpolation).
func estimated_time() -> float:
	if _frozen:
		return _freeze_wall + _offset
	return Time.get_ticks_usec() / 1000000.0 + _offset


## Pause de la partie : l'horloge estimée se fige ; à la reprise, elle repart de là (le décalage
## absorbe la durée de la pause, sans dérive).
func freeze_clock(on: bool) -> void:
	if on == _frozen:
		return
	var now := Time.get_ticks_usec() / 1000000.0
	if on:
		_freeze_wall = now
	else:
		_offset -= now - _freeze_wall
	_frozen = on


func render_time() -> float:
	return estimated_time() - INTERP_DELAY


func _process(delta: float) -> void:
	if not Net.is_client():
		return
	if audit:
		_flush_audit(delta)
	if not _has_offset or _frozen:
		return
	Game.time = maxf(Game.time, estimated_time())
	var rt := render_time()
	last_render_time = rt
	while not _vis_queue.is_empty() and float(_vis_queue[0][0]) <= rt:
		var vq: Array = _vis_queue.pop_front()
		var vu := Game.unit_by_id(int(vq[1]))
		if vu == null:
			continue
		vu.net_hidden = bool(vq[2])
		vu.visible_to[Game.local_team] = not vu.net_hidden
		vu.set_fog_hidden(vu.net_hidden)
	while not _event_queue.is_empty() and float(_event_queue[0][0]) <= rt:
		apply_events(_event_queue.pop_front()[1])
	while not _transitions.is_empty() and float(_transitions[0][0]) <= rt:
		var tr: Array = _transitions.pop_front()
		var tu := Game.unit_by_id(int(tr[1]))
		if tu == null:
			continue
		if tr[2]:
			tu.puppet_die()
		elif tu.dead:
			_interpolate(tu, _buffers.get(tu.net_id, []), rt)
			tu.puppet_revive()
	for h in Game.heroes:
		if h._recall_fx != null:
			h.recall_left = maxf(h.recall_left - delta, 0.0)
	for id in _buffers:
		var u := Game.unit_by_id(id)
		if u == null or u.dead or not u.can_move:
			continue
		_interpolate(u, _buffers[id], rt)


func _interpolate(u: Unit, buf: Array, rt: float) -> void:
	if buf.is_empty():
		return
	var pos := Vector2(buf[-1][1], buf[-1][2])
	var yaw := float(buf[-1][3])
	var speed := 0.0
	if rt > float(buf[-1][0]) and buf.size() >= 2:
		# Instantané en retard (hôte chargé, gigue) : courte extrapolation sur la dernière vitesse
		# plutôt qu'un arrêt net, bornée à MAX_EXTRAPOLATION.
		var a: Array = buf[-2]
		var c: Array = buf[-1]
		var dt := maxf(float(c[0]) - float(a[0]), 1e-4)
		var vel := (Vector2(c[1], c[2]) - Vector2(a[1], a[2])) / dt
		if vel.length() < TELEPORT_SPEED and dt < 0.25:
			pos += vel * minf(rt - float(c[0]), MAX_EXTRAPOLATION)
			speed = vel.length()
	elif rt <= float(buf[0][0]):
		pos = Vector2(buf[0][1], buf[0][2])
		yaw = float(buf[0][3])
	else:
		for i in range(buf.size() - 1, 0, -1):
			var a: Array = buf[i - 1]
			var c: Array = buf[i]
			if float(a[0]) <= rt and rt <= float(c[0]):
				var dt := maxf(float(c[0]) - float(a[0]), 1e-4)
				var pa := Vector2(a[1], a[2])
				var pc := Vector2(c[1], c[2])
				var d := pa.distance_to(pc)
				speed = d / dt
				if speed > TELEPORT_SPEED:
					pos = pc # téléportation (rappel, Transfert, réapparition) : pas de glissade
					yaw = float(c[3])
					speed = 0.0
				else:
					var k := (rt - float(a[0])) / dt
					pos = pa.lerp(pc, k)
					yaw = lerp_angle(float(a[3]), float(c[3]), k)
				break
	u.global_position = Vector3(pos.x, 0.0, pos.y)
	if u.body != null:
		u.body.rotation.y = yaw
	if u.model != null:
		u.model.set_moving(speed > 0.6, speed / maxf(u.move_speed * Game.PACE_MOVE, 0.1) * 1.1)


## --net-audit (client) : renvoie à l'hôte les positions ennemies reçues, qu'il vérifie.
func _flush_audit(delta: float) -> void:
	_audit_timer -= delta
	if _audit_timer > 0.0 or _audit_out.is_empty():
		return
	_audit_timer = 0.5
	while not _audit_out.is_empty():
		var part := _audit_out.slice(0, 240)
		_audit_out = _audit_out.slice(240)
		Net._c_probe.rpc_id(1, "audit", part)


## Bilan de l'audit (hôte).
func audit_summary() -> String:
	return "[net-audit] hôte : %d positions ennemies envoyées, %d événements localisés, %d envoi(s) hors de la vue ; clients : %d positions ennemies reçues vérifiées, %d hors de la vue, %d trop anciennes" % [
		audit_sent, audit_events, audit_bad, audit_checked, audit_leaks, audit_unchecked]


func on_probe_report(report: Dictionary) -> void:
	probe_report_received.emit(report)


## L'hôte a disparu : on quitte proprement.
func on_server_lost() -> void:
	if Net.net_bot:
		return # le pilote de test conclut lui-même
	Game.announcement.emit("Connexion à l'hôte perdue", Color(1, 0.5, 0.4))
