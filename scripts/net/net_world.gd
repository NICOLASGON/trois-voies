class_name NetWorld
extends Node
## État de la partie en réseau (créé par main.gd quand Net n'est pas hors ligne).
##
## Hôte : repère les unités qui apparaissent et disparaissent (annonces fiables), envoie à 20 Hz
## un instantané binaire de toutes les unités, et regroupe les événements de présentation
## (effets, animations, projectiles : voir NetEvents) avec les annonces.
## Client : crée les marionnettes (NetFactory), applique les instantanés, interpole les positions
## avec un délai d'environ 100 ms, estime l'horloge de l'hôte (Game.time) et rejoue les événements.
##
## Instantané (petit-boutiste) :
##   en-tête  u32 numéro, f32 Game.time de l'hôte, u8 éliminations bleues, u8 rouges, u16 nombre d'unités
##   (une unité inchangée depuis le dernier envoi est omise, sauf une fois sur dix)
##   unité    u16 id, u16 drapeaux (F_*), i16 x, i16 z (pas de 3,4 mm), u8 cap, u16 PV (fraction des PV max)
##            [f32 PV max si F_MAXHP] [bloc héros si F_HERO]
##            [u16 cible si F_TARGET : tours et tourelles]
##   héros    u8 niveau, u16 mana (fraction), f32 mana max, u16 or, u16 XP, u8 éliminations, u8 morts,
##            u8 assistances, u16 sbires tués, u8 réapparition (quarts de seconde), u8 points de compétence
##
## Événements : chacun peut être réservé à une équipe (pièges) ou à un pair (or gagné, attribut).

signal local_hero_spawned(hero: Hero)
signal probe_report_received(report: Dictionary)

const SNAPSHOT_EVERY := 3 ## images physiques (60 Hz) entre deux instantanés : 20 Hz
const INTERP_DELAY := 0.1 ## retard d'affichage des clients (s)
const POS_RANGE := 110.0 ## |x| et |z| couverts par la quantification
const POS_STEP := POS_RANGE / 32767.0
const BUFFER_SIZE := 24
const MAX_EXTRAPOLATION := 0.1 ## s au-delà du dernier instantané reçu
const TELEPORT_SPEED := 40.0 ## au-delà (m/s entre deux instantanés), on saute sans interpoler

enum Ev { SPAWN = 10, DESPAWN = 11 }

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

var team_size := 1
var spell_test: NetSpellTest = null ## hôte : essai des sorts (--net-spell-test)
var local_hero_id := 0 ## client : identifiant du héros du joueur

# --- Hôte ---
var _tick := 0
var _frame := 0
var _known := {} ## id -> true : unités déjà annoncées
var _events: Array = [] ## [événement, équipe destinataire (-1 : toutes), pair destinataire (0 : tous)]
var _new_projs: Array[Projectile] = []
var _new_zones: Array[GroundZone] = []
var _next_pid := 1
var _next_zid := 1
var _next_tid := 1
var _last_max_hp := {} ## id -> PV max envoyés en dernier
var _last_rec := {} ## id -> état quantifié envoyé en dernier (voir _build_snapshot)
var _hist_pos: Array = [] ## [Game.time, {id: Vector2}] par image physique (héros), 4 s
var _hist_hp: Array = [] ## [tick, {id: hp}] par instantané, 5 s
var _probe := {"pos_n": 0, "pos_sum": 0.0, "pos_max": 0.0, "hp_n": 0, "hp_max": 0.0}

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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = 100 # après la simulation de l'image
	Net.world = self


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
			if h.team == team and h.controller_peer == 0 and h != Game.local_hero:
				for c in h.get_children():
					if c is BotController:
						c.queue_free()
						h.remove_child(c)
				h.set_controller(peer)
				h.command_stop()
				h.display_name = pname
				return h
	return null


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
			print("[net] un bot reprend ", h.display_name)


## Un client a construit sa carte : on lui annonce toutes les unités existantes.
func on_client_ready(peer: int) -> void:
	var evs: Array = []
	for id in Game.units_by_id:
		var u := Game.unit_by_id(id)
		if u == null:
			continue
		var d := _spawn_desc(u)
		if not d.is_empty():
			evs.append([Ev.SPAWN, d])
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
func push_event(ev: Array, team := -1, peer := 0) -> void:
	_events.append([ev, team, peer])


func watch_projectile(p: Projectile) -> void:
	_new_projs.append(p)


func watch_zone(z: GroundZone) -> void:
	_new_zones.append(z)


## Piège posé : annoncé à son équipe seulement ; sa fin (expiration, remplacement) aussi.
func watch_trap(t: Trap) -> void:
	var tid := _next_tid
	_next_tid = _next_tid % 65535 + 1
	t.net_tid = tid
	push_event([NetEvents.Ev.TRAP, tid, t.global_position, t.team], t.team)
	t.tree_exiting.connect(func() -> void:
		if not t.sprung:
			push_event([NetEvents.Ev.TRAP_END, tid], t.team), CONNECT_ONE_SHOT)


## Piège déclenché : son équipe le voit toujours ; l'autre équipe si elle voit l'endroit.
func trap_sprung(t: Trap) -> void:
	var ev := [NetEvents.Ev.TRAP_SPRING, t.net_tid, t.global_position, t.team]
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
	var peers := _ready_peers()
	if not _events.is_empty():
		for id in peers:
			var team := _peer_team(id)
			var evs: Array = []
			for e: Array in _events:
				if (int(e[1]) < 0 or int(e[1]) == team) and (int(e[2]) == 0 or int(e[2]) == id):
					evs.append(e[0])
			if not evs.is_empty():
				Net._s_events.rpc_id(id, Game.time, evs)
				Net.note_sent("events", var_to_bytes(evs).size())
		_events = []
	var snap := _build_snapshot()
	for id in peers:
		Net._s_snap.rpc_id(id, snap)
		Net.note_sent("snap", snap.size())
	if _tick % 2 == 0:
		_send_private(peers)


## État privé (10 Hz) des héros de l'équipe de chaque client : de quoi faire vivre son HUD, sa
## boutique et ses sorts. Les marionnettes ne recalculent rien (ni recalc_stats ni _refresh_items).
## S'y ajoutent les objets des héros ennemis que son équipe voit en ce moment (décision 3 du plan :
## ceux des alliés toujours, ceux des ennemis seulement quand ils sont vus).
const PRIVATE_CHUNK := 2


func _send_private(peers: Array[int]) -> void:
	var by_team := {}
	var foes_by_team := {}
	for id in peers:
		var mine := Game.unit_by_id(int(Net.peers[id].hero)) as Hero
		if mine == null:
			continue
		if not by_team.has(mine.team):
			var states: Array = []
			var foes: Array = []
			for h in Game.heroes:
				if h.team == mine.team:
					states.append(_private_state(h))
				elif h.visible_to[mine.team]:
					var ids := PackedStringArray()
					for it in h.items:
						ids.append(String(it.id))
					foes.append([h.net_id, ids])
			by_team[mine.team] = states
			foes_by_team[mine.team] = foes
		# Par paquets de PRIVATE_CHUNK héros : un paquet non fiable doit tenir sous le MTU (≈ 1400 octets).
		var states: Array = by_team[mine.team]
		for k in range(0, maxi(states.size(), 1), PRIVATE_CHUNK):
			var part := states.slice(k, k + PRIVATE_CHUNK)
			var foes: Array = foes_by_team[mine.team] if k == 0 else []
			Net._s_private.rpc_id(id, part, foes)
			Net.note_sent("events", var_to_bytes(part).size() + var_to_bytes(foes).size())


func _private_state(h: Hero) -> Array:
	var ranks := PackedInt32Array()
	var cds := PackedFloat32Array()
	for a in h.abilities:
		ranks.append(int(a.get("rank", 0)))
		cds.append(float(a.cd))
	var items: Array = []
	for it in h.items:
		items.append([String(it.id), float(it.cd), float(it.cd_max), int(it.mode)])
	var buffs := {}
	for k in h.buffs:
		buffs[k] = h.buffs[k]
	return [h.net_id, ranks, cds, h.stat_rank, items, PackedFloat32Array([h.attack_damage, h.armor, h.attack_speed,
		h.move_speed, h.strength, h.agility, h.intellect, h.shield, h.hp_regen, h.mana_regen, h.busy_time]), buffs, h.bonus]


## Annonce les unités apparues ou disparues depuis l'image précédente.
func _track_units() -> void:
	for id in Game.units_by_id:
		if not _known.has(id):
			_known[id] = true
			var u := Game.unit_by_id(id)
			if u != null:
				var d := _spawn_desc(u)
				if not d.is_empty():
					push_event([Ev.SPAWN, d])
	for id in _known.keys():
		if not Game.units_by_id.has(id):
			_known.erase(id)
			_last_max_hp.erase(id)
			_last_rec.erase(id)
			push_event([Ev.DESPAWN, id])


## Projectiles créés depuis le dernier envoi : décrits maintenant que le lanceur les a réglés.
func _describe_projectiles() -> void:
	for p in _new_projs:
		if not is_instance_valid(p) or p.is_queued_for_deletion():
			continue
		var pid := _next_pid
		_next_pid = _next_pid % 65535 + 1
		var tgt := p.target.net_id if is_instance_valid(p.target) else 0
		push_event([NetEvents.Ev.PROJ, pid, p.skillshot, tgt, p.look, p.color, p.scale_factor, p.global_position,
			p.direction, p.speed, p.max_distance - p.travelled, p.width])
		p.tree_exiting.connect(func() -> void: push_event([NetEvents.Ev.PROJ_END, pid]), CONNECT_ONE_SHOT)
	_new_projs.clear()


## Zones au sol créées depuis le dernier envoi : [ZONE, zid, centre, équipe, rayon, durée restante,
## couleur, décor, échelle du décor].
func _describe_zones() -> void:
	for z in _new_zones:
		if not is_instance_valid(z) or z.is_queued_for_deletion():
			continue
		var zid := _next_zid
		_next_zid = _next_zid % 65535 + 1
		push_event([NetEvents.Ev.ZONE, zid, z.global_position, z.team, z.radius, z.time_left(), z.color, z.prop_path, z.prop_scale])
		z.tree_exiting.connect(func() -> void: push_event([NetEvents.Ev.ZONE_END, zid]), CONNECT_ONE_SHOT)
	_new_zones.clear()


func _build_snapshot() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u32(_tick)
	b.put_float(Game.time)
	b.put_u8(int(Game.kills[0]) % 256)
	b.put_u8(int(Game.kills[1]) % 256)
	var count_at := b.get_position()
	b.put_u16(0)
	var count := 0
	var hp_map := {}
	for id in Game.units_by_id:
		var u := Game.unit_by_id(id)
		if u == null:
			continue
		hp_map[u.net_id] = u.hp
		var h := u as Hero
		var flags := _flags_of(u)
		var tgt := 0
		if (u.kind == Unit.Kind.TOWER or u is Turret) and is_instance_valid(u.target) and not u.target.dead:
			tgt = u.target.net_id
			flags |= F_TARGET
		var refresh := (_tick + u.net_id) % 10 == 0
		var send_max := refresh or float(_last_max_hp.get(u.net_id, -1.0)) != u.max_hp
		var send_hero := h != null and _tick % 2 == 0
		var p := u.global_position
		var yaw := u.body.rotation.y if u.body != null else 0.0
		var qx := clampi(roundi(p.x / POS_STEP), -32767, 32767)
		var qz := clampi(roundi(p.z / POS_STEP), -32767, 32767)
		var qyaw := int(round(wrapf(yaw, 0.0, TAU) / TAU * 256.0)) % 256
		var qhp := clampi(roundi(u.hp / maxf(u.max_hp, 1.0) * 65535.0), 0, 65535)
		# Unité inchangée (bâtiment, monstre au repos…) : rien à envoyer, sauf le rappel périodique
		# qui rattrape un instantané perdu.
		var key := Vector4i(flags, qx * 65536 + qz, qyaw + tgt * 256, qhp)
		if not refresh and not send_max and not send_hero and _last_rec.get(u.net_id) == key:
			continue
		_last_rec[u.net_id] = key
		if send_max:
			flags |= F_MAXHP
			_last_max_hp[u.net_id] = u.max_hp
		if send_hero:
			flags |= F_HERO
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
			b.put_u8(h.level)
			b.put_u16(clampi(roundi(h.mana / maxf(h.max_mana, 1.0) * 65535.0), 0, 65535))
			b.put_float(h.max_mana)
			b.put_u16(clampi(int(h.gold), 0, 65535))
			b.put_u16(clampi(int(h.xp), 0, 65535))
			b.put_u8(mini(h.kills, 255))
			b.put_u8(mini(h.deaths, 255))
			b.put_u8(mini(h.assists, 255))
			b.put_u16(mini(h.cs, 65535))
			b.put_u8(clampi(int(ceil(h.respawn_left * 4.0)), 0, 255) if h.dead else 0)
			b.put_u8(clampi(h.skill_points, 0, 255))
	var end := b.get_position()
	b.seek(count_at)
	b.put_u16(count)
	b.seek(end)
	_hist_hp.append([_tick, hp_map])
	if _hist_hp.size() > 100:
		_hist_hp.pop_front()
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
	if kind.begins_with("spell_"):
		if spell_test != null:
			spell_test.on_probe(peer, kind, data)
		return
	match kind:
		"pos": # [temps de rendu, id, x, z]
			var hp: Variant = _host_pos_at(int(data[1]), float(data[0]))
			if hp == null:
				return
			var err := (hp as Vector2).distance_to(Vector2(float(data[2]), float(data[3])))
			_probe.pos_n += 1
			_probe.pos_sum += err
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
					_buffers[u.net_id] = [[Game.time - INTERP_DELAY, d.pos.x, d.pos.z, float(d.yaw)]]
					var mine := u.net_id == local_hero_id or (local_hero_id == 0 and int(d.get("peer", 0)) == Net.local_peer_id())
					if mine and u is Hero:
						local_hero_id = u.net_id
						local_hero_spawned.emit(u)
			Ev.DESPAWN:
				var u := Game.unit_by_id(int(ev[1]))
				_buffers.erase(int(ev[1]))
				_dead_state.erase(int(ev[1]))
				if u != null:
					u.queue_free()
			NetEvents.Ev.FX:
				NetEvents.replay_fx(String(ev[1]), ev[2], int(ev[3]) if ev.size() > 3 else 0)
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
			NetEvents.Ev.TRAP: # [TRAP, tid, position, équipe]
				_traps[int(ev[1])] = Trap.spawn_visual(ev[2], int(ev[3]))
				traps_received += 1
			NetEvents.Ev.TRAP_SPRING:
				var t: Variant = _traps.get(int(ev[1]))
				_traps.erase(int(ev[1]))
				if not is_instance_valid(t):
					t = Trap.spawn_visual(ev[2], int(ev[3])) # piège adverse : on ne le découvre qu'en le déclenchant
				(t as Trap).spring_visual()
			NetEvents.Ev.TRAP_END:
				var t: Variant = _traps.get(int(ev[1]))
				_traps.erase(int(ev[1]))
				if is_instance_valid(t):
					(t as Trap).queue_free()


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


func apply_private(states: Array, foes: Array = []) -> void:
	privates_received += 1
	for f: Array in foes:
		var foe := Game.unit_by_id(int(f[0])) as Hero
		if foe != null:
			_apply_foe_items(foe, f[1])
	for st: Array in states:
		var h := Game.unit_by_id(int(st[0])) as Hero
		if h == null:
			continue
		var ranks: PackedInt32Array = st[1]
		var cds: PackedFloat32Array = st[2]
		for i in mini(ranks.size(), h.abilities.size()):
			var ab := h.abilities[i]
			if int(ab.get("rank", 0)) != ranks[i]:
				ab.rank = ranks[i]
				h._apply_rank(ab)
			ab.cd = cds[i]
		h.stat_rank = int(st[3])
		_apply_items(h, st[4])
		var f: PackedFloat32Array = st[5]
		h.attack_damage = f[0]
		h.armor = f[1]
		h.attack_speed = f[2]
		h.move_speed = f[3]
		h.strength = f[4]
		h.agility = f[5]
		h.intellect = f[6]
		h.shield = f[7]
		h.hp_regen = f[8]
		h.mana_regen = f[9]
		h.busy_time = f[10]
		h.buffs = st[6]
		h.bonus = st[7]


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
		if it.has("passive") and not h.passives.has(it.passive.id):
			h.passives[it.passive.id] = it.passive


## [PROJ, pid, skillshot, cible, look, couleur, échelle, départ, direction, vitesse, distance, largeur]
func _spawn_visual_projectile(ev: Array) -> void:
	var p := Projectile.new()
	p.visual_only = true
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


func apply_snapshot(bytes: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var tick := b.get_u32()
	if tick <= _last_tick:
		return
	_last_tick = tick
	last_snapshot_tick = tick
	snapshots_received += 1
	var host_time := b.get_float()
	_sync_clock(host_time)
	Game.kills[0] = b.get_u8()
	Game.kills[1] = b.get_u8()
	var n := b.get_u16()
	for _i in n:
		var id := b.get_u16()
		var flags := b.get_u16()
		var x := b.get_16() * POS_STEP
		var z := b.get_16() * POS_STEP
		var yaw := b.get_u8() / 256.0 * TAU
		var hp_frac := b.get_u16() / 65535.0
		var max_hp := b.get_float() if flags & F_MAXHP else -1.0
		var tgt := b.get_u16() if flags & F_TARGET else 0
		var hero_block := []
		if flags & F_HERO:
			hero_block = [b.get_u8(), b.get_u16() / 65535.0, b.get_float(), b.get_u16(), b.get_u16(), b.get_u8(),
				b.get_u8(), b.get_u8(), b.get_u16(), b.get_u8() / 4.0, b.get_u8()]
		var u := Game.unit_by_id(id)
		if u == null:
			continue
		if not u.can_move:
			u.target = Game.unit_by_id(tgt) # tours et tourelles : cible (cercle de portée, tête de la tourelle)
		_apply_unit(u, flags, x, z, yaw, hp_frac, max_hp, host_time)
		if not hero_block.is_empty() and u is Hero:
			_apply_hero(u as Hero, hero_block)


func _apply_unit(u: Unit, flags: int, x: float, z: float, yaw: float, hp_frac: float, max_hp: float, host_time: float) -> void:
	if max_hp > 0.0:
		u.max_hp = max_hp
	u.hp = hp_frac * u.max_hp
	u.invulnerable = flags & F_INVULN != 0
	u.targetable = flags & F_UNTARGETABLE == 0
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


## Horloge de l'hôte : décalage avec l'horloge locale, rattrapé vite quand un instantané arrive
## plus tôt que prévu, relâché lentement sinon (la gigue ne fait pas reculer le temps).
func _sync_clock(host_time: float) -> void:
	var now := Time.get_ticks_usec() / 1000000.0
	var off := host_time - now
	if not _has_offset:
		_offset = off
		_has_offset = true
	elif off > _offset:
		_offset = lerpf(_offset, off, 0.3)
	else:
		_offset = lerpf(_offset, off, 0.02)


## Temps de l'hôte estimé maintenant, et temps affiché (moins le délai d'interpolation).
func estimated_time() -> float:
	return Time.get_ticks_usec() / 1000000.0 + _offset


func render_time() -> float:
	return estimated_time() - INTERP_DELAY


func _process(delta: float) -> void:
	if not Net.is_client() or not _has_offset:
		return
	Game.time = maxf(Game.time, estimated_time())
	var rt := render_time()
	last_render_time = rt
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


func on_probe_report(report: Dictionary) -> void:
	probe_report_received.emit(report)


## L'hôte a disparu : on quitte proprement.
func on_server_lost() -> void:
	if Net.net_bot:
		return # le pilote de test conclut lui-même
	Game.announcement.emit("Connexion à l'hôte perdue", Color(1, 0.5, 0.4))
