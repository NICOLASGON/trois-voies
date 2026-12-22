class_name NetSpellTest
extends Node
## Test des sorts en réseau (--net-spell-test), héros par héros.
##
## Hôte (--host --net-spell-test --enemy=<héros testé>) : pas de vagues ; son propre héros (bleu, au
## centre de la carte) sert de mannequin, soigné en permanence et sans IA. Le héros rouge, pris par le
## client, est porté au niveau 16 avec ses sorts appris et les objets à actif (Masque du loup, Sceptre
## des ronces, Reliquaire du pèlerin, Pierre de passage, Bottes de l'errant) ; sa mana est rechargée.
##
## Client (--join --net-spell-test) : pour chaque sort (Q W E R) puis chaque actif d'objet, il se
## place à bonne distance du mannequin, annonce l'essai à l'hôte, lance le sort par une vraie commande
## et observe pendant quelques secondes les événements rejoués (effets, animations, projectiles,
## zones, pièges, apparitions) et la recharge répliquée. L'hôte vérifie de son côté les effets de jeu
## (dégâts de sort, étourdissement, immobilisation, ralentissement, bouclier, bonus, déplacement,
## tourelle, piège ou zone posés, soin, attribut changé).
## Sortie : une ligne « [net-spell] » par essai, puis « [net-spell] OK » (code 0) ou « ÉCHEC » (code 1).
## --net-shots=dossier : capture d'écran du client pendant chaque sort (client avec fenêtre).

const DUMMY_POS := Vector3(0, 0, 0)
const TEST_LEVEL := 16
const TEST_ITEMS: Array[String] = ["masque", "ronces", "reliquaire", "passage", "errant"]
const WINDOW := 3.5 ## durée d'observation d'un essai (s)

## Attentes par héros et par sort : distance au mannequin, effets de jeu vérifiés par l'hôte
## (dmg : dégâts de sort au mannequin ; stun, root, slow : état du mannequin ; moved : le lanceur
## s'est déplacé ; shifted : il s'est métamorphosé ; shield ; buff:x ; turret, cannon, trap, zone : objets posés), événements que le
## client doit avoir rejoués, et délai de la capture.
const SPELLS := {
	"archer": [
		{"dist": 8.0, "host": ["dmg"], "client": ["proj", "anim:cast"], "shot": 0.25},
		{"dist": 6.0, "host": ["dmg", "slow"], "client": ["proj", "anim:volley"], "shot": 0.2},
		{"dist": 7.0, "host": ["moved"], "client": ["anim:dodge"], "shot": 0.15},
		{"dist": 8.0, "host": ["dmg", "slow"], "client": ["fx:telegraph", "anim:rain"], "shot": 0.9},
	],
	"mage": [
		{"dist": 8.0, "host": ["dmg"], "client": ["proj", "anim:cast"], "shot": 0.35},
		{"dist": 7.0, "host": ["dmg", "root"], "client": ["fx:telegraph", "anim:cast_area"], "shot": 0.5},
		{"dist": 7.0, "host": ["moved"], "client": ["fx:tp.blink_out", "fx:tp.blink_in"], "shot": 0.15},
		{"dist": 8.0, "host": ["dmg", "stun"], "client": ["fx:telegraph", "anim:cast_big"], "shot": 1.0},
	],
	"barbarian": [
		{"dist": 2.6, "host": ["dmg"], "client": ["fx:sweep", "anim:cleave"], "shot": 0.15},
		{"dist": 3.0, "host": ["slow", "buff:as"], "client": ["anim:shout"], "shot": 0.2},
		{"dist": 6.0, "host": ["moved", "dmg", "slow"], "client": ["fx:hop", "anim:leap"], "shot": 0.25},
		{"dist": 2.0, "host": ["dmg", "buff:ms"], "client": ["anim:spin"], "shot": 0.6},
	],
	"hunter": [
		{"dist": 8.0, "host": ["dmg"], "client": ["proj", "fx:floating_text", "anim:attack"], "shot": 0.2},
		{"dist": 6.0, "host": ["buff:as", "buff:ms"], "client": ["anim:instinct"], "shot": 0.2},
		{"dist": 5.0, "host": ["dmg", "root", "moved"], "client": ["proj", "anim:throw", "anim:dodge"], "shot": 0.2},
		{"dist": 9.0, "host": ["dmg"], "client": ["fx:telegraph", "anim:aim", "proj"], "shot": 0.75},
	],
	"sniper": [
		{"dist": 5.0, "host": ["trap"], "client": ["trap", "anim:plant"], "shot": 0.5},
		{"dist": 8.0, "host": [], "client": ["anim:prone_in"], "shot": 0.7},
		{"skip": true}, # Tir ajusté : passif, rien à lancer
		{"dist": 9.0, "host": ["dmg"], "client": ["fx:sp.laser_sight", "anim:aim", "proj", "fx:sp.muzzle"], "shot": 1.0},
	],
	"soldier": [
		{"dist": 2.2, "host": ["dmg", "stun"], "client": ["fx:sweep", "anim:bash"], "shot": 0.15},
		{"dist": 4.0, "host": ["shield", "buff:armor"], "client": ["anim:block"], "shot": 0.2},
		{"dist": 5.0, "host": ["moved", "dmg", "slow"], "client": ["anim:charge"], "shot": 0.3},
		{"dist": 5.0, "host": ["zone", "dmg", "slow"], "client": ["zone", "anim:banner"], "shot": 0.8},
	],
	"engineer": [
		{"dist": 5.0, "host": ["turret"], "client": ["spawn:turret", "anim:build"], "shot": 0.6},
		{"dist": 5.0, "host": ["trap"], "client": ["trap", "anim:build"], "shot": 0.4},
		{"dist": 6.0, "host": ["dmg"], "client": ["fx:telegraph", "fx:lob", "anim:throw"], "shot": 0.3},
		{"dist": 5.0, "host": ["cannon"], "client": ["spawn:turret", "anim:build"], "shot": 0.8},
	],
	"vampire": [
		{"dist": 2.2, "host": ["dmg", "heal"], "client": ["fx:sweep", "fx:blood_splash", "fx:floating_text", "anim:bite"], "shot": 0.3},
		{"dist": 3.0, "host": ["buff:lifesteal", "buff:as"], "client": ["anim:thirst"], "shot": 0.2},
		{"dist": 6.0, "host": ["moved", "dmg", "slow"], "client": ["fx:tp.blink_out", "fx:bat_swarm", "fx:tp.blink_in"], "shot": 0.25},
		{"dist": 2.5, "host": ["dmg", "heal"], "client": ["anim:feast"], "shot": 0.6},
	],
	"witch": [
		{"dist": 7.0, "host": ["dmg", "slow"], "client": ["fx:telegraph", "fx:lob", "anim:throw"], "shot": 0.6},
		{"dist": 5.0, "host": ["heal"], "client": ["fx:burst", "anim:elixir"], "shot": 0.2},
		{"dist": 6.0, "host": ["moved", "buff:ms"], "client": ["fx:sp.broom_flight", "anim:ride"], "shot": 0.2},
		{"dist": 5.0, "host": ["zone", "dmg", "slow"], "client": ["zone", "anim:cauldron"], "shot": 0.8},
	],
	"tiefling": [
		{"dist": 2.2, "host": ["dmg"], "client": ["fx:sweep", "anim:slash"], "shot": 0.15},
		{"dist": 3.0, "host": ["buff:ms"], "client": ["anim:ward"], "shot": 0.2},
		{"dist": 4.0, "host": ["moved", "dmg"], "client": ["anim:dash"], "shot": 0.3},
		{"dist": 5.0, "host": ["moved", "dmg"], "client": ["fx:tp.blink_out", "fx:tp.blink_in", "anim:execute"], "shot": 0.2},
	],
	"caveman": [
		{"dist": 2.2, "host": ["dmg", "slow"], "client": ["fx:sweep", "anim:smash"], "shot": 0.15},
		{"dist": 7.0, "host": ["dmg", "stun"], "client": ["proj", "fx:burst", "anim:throw"], "shot": 0.3},
		{"dist": 2.5, "host": ["zone", "heal", "dmg"], "client": ["zone", "anim:camp"], "shot": 0.8},
		{"dist": 3.0, "host": ["dmg", "stun"], "client": ["fx:telegraph", "anim:quake"], "shot": 0.6},
	],
	"clanker": [
		{"dist": 7.0, "host": ["dmg"], "client": ["proj", "fx:burst", "anim:hook"], "shot": 0.3},
		{"dist": 2.5, "host": ["buff:armor", "dmg"], "client": ["anim:overheat"], "shot": 0.6},
		{"dist": 5.0, "host": ["moved", "dmg", "slow"], "client": ["anim:boost"], "shot": 0.35},
		{"dist": 5.0, "host": ["dmg", "slow", "stun"], "client": ["fx:sp.magnet", "fx:sp.magnet_stop", "fx:sp.magnet_surge", "fx:sp.lightning", "anim:magnet", "anim:surge"], "shot": 1.2},
	],
	"golem": [
		{"dist": 5.0, "host": ["dmg", "stun"], "client": ["fx:sp.rock_spikes", "fx:sp.toss", "anim:spikes"], "shot": 0.45},
		{"dist": 3.0, "host": ["shield", "buff:armor"], "client": ["fx:sp.stone_guard", "anim:harden"], "shot": 0.3},
		{"dist": 5.0, "host": ["moved", "dmg"], "client": ["fx:sp.ground_slam", "anim:roll"], "shot": 0.25},
		{"dist": 5.0, "host": ["zone", "dmg", "slow"], "client": ["fx:telegraph", "fx:sp.rockfall", "zone", "anim:avalanche"], "shot": 1.0},
	],
	"demon": [
		{"dist": 7.0, "host": ["dmg"], "client": ["proj", "fx:sp.fire_blast", "anim:fireball"], "shot": 0.55},
		{"dist": 6.0, "host": ["dmg"], "client": ["fx:telegraph", "fx:sp.ignite", "anim:ignite"], "shot": 1.0},
		{"dist": 3.5, "host": ["dmg"], "client": ["fx:sp.fire_breath", "anim:breath"], "shot": 0.9},
		{"dist": 6.0, "host": ["zone", "dmg", "stun", "slow"], "client": ["fx:telegraph", "fx:sp.eruption", "zone", "anim:eruption"], "shot": 1.3},
	],
	"dragon": [
		{"dist": 7.0, "host": ["dmg"], "client": ["fx:sp.ember_bounce", "anim:ember"], "shot": 0.5},
		{"dist": 4.0, "host": ["dmg", "slow"], "client": ["fx:sp.gust", "anim:gust"], "shot": 0.35},
		{"dist": 5.0, "host": [], "client": ["fx:sp.wing_dust", "anim:takeoff"], "shot": 0.8},
		{"dist": 6.0, "host": ["zone", "dmg"], "client": ["fx:sp.strip_telegraph", "fx:sp.dragon_jet", "fx:sp.fire_strip", "zone", "anim:breath"], "shot": 1.0},
	],
	"druid": [
		{"dist": 6.0, "host": ["dmg", "root"], "client": ["fx:telegraph", "fx:thorns", "anim:thorns"], "shot": 0.9},
		{"dist": 4.0, "host": ["heal"], "client": ["fx:ring", "fx:sp.leaves", "anim:sap"], "shot": 0.4},
		{"dist": 4.0, "host": ["shield", "buff:ms"], "client": ["fx:sp.shield_dome", "anim:bark"], "shot": 0.4},
		{"dist": 4.0, "host": ["shifted"], "client": ["fx:sp.leaves", "fx:sp.shapeshift", "anim:shift", "anim:rise"], "shot": 0.9},
		{"slot": 0, "tag": "ours", "dist": 3.0, "host": ["dmg", "slow"], "client": ["fx:sp.claws", "anim:claws"], "shot": 0.35},
		{"slot": 1, "tag": "ours", "dist": 3.0, "host": ["slow"], "client": ["fx:sp.shout", "anim:roar"], "shot": 0.5},
		{"slot": 2, "tag": "ours", "dist": 6.0, "host": ["moved", "dmg", "stun"], "client": ["fx:sp.ground_slam", "anim:charge"], "shot": 0.45},
	],
	"mech": [
		{"dist": 7.0, "host": ["dmg"], "client": ["proj", "anim:burst"], "shot": 0.2},
		{"dist": 7.0, "host": ["dmg", "slow"], "client": ["fx:telegraph", "fx:lob", "anim:missiles"], "shot": 0.5},
		{"dist": 6.0, "host": ["moved"], "client": ["fx:hop", "anim:jets"], "shot": 0.2},
		{"dist": 5.0, "host": ["dmg"], "client": ["proj", "anim:barrage"], "shot": 1.0},
	],
	"hiker": [
		{"dist": 6.0, "host": ["dmg"], "client": ["proj", "anim:throw"], "shot": 0.3},
		{"dist": 2.0, "host": ["heal", "buff:ms"], "client": ["anim:drink"], "shot": 0.3},
		{"dist": 3.0, "host": ["zone", "heal"], "client": ["zone", "anim:pitch"], "shot": 1.2},
		{"dist": 2.0, "host": ["buff:as", "buff:ms"], "client": ["anim:hunt"], "shot": 0.4},
	],
	"elf": [
		{"dist": 6.0, "host": ["dmg"], "client": ["proj", "anim:throw"], "shot": 0.3},
		{"dist": 6.0, "host": ["dmg", "root", "zone"], "client": ["fx:telegraph", "fx:lob", "zone", "anim:throw"], "shot": 0.7},
		{"dist": 6.0, "host": ["moved", "buff:ms"], "client": ["fx:hop", "anim:hop"], "shot": 0.2},
		{"dist": 6.0, "host": ["dmg", "stun"], "client": ["proj", "anim:train"], "shot": 0.4},
	],
	"blackknight": [
		{"dist": 3.0, "host": ["dmg", "slow"], "client": ["fx:sweep", "anim:thrust"], "shot": 0.3},
		{"dist": 2.5, "host": ["shield"], "client": ["anim:ward"], "shot": 0.6},
		{"dist": 5.0, "host": ["moved", "dmg", "stun"], "client": ["anim:charge"], "shot": 0.35},
		{"dist": 2.0, "host": ["buff:ad", "buff:armor"], "client": ["fx:grow", "anim:oath"], "shot": 0.6},
	],
}
## Actifs des objets : identifiant de l'actif, distance, effets attendus.
const ITEMS := [
	{"active": "frenzy", "dist": 4.0, "host": ["buff:as:item"], "client": ["fx:aura"], "shot": 0.3},
	{"active": "snare", "dist": 6.0, "host": ["dmg", "root"], "client": ["fx:thorns"], "shot": 0.3},
	{"active": "blessing", "dist": 6.0, "host": ["heal"], "client": ["fx:blessing", "fx:ring"], "shot": 0.25},
	{"active": "blink", "dist": 6.0, "host": ["moved"], "client": ["fx:tp.blink_out", "fx:tp.blink_in"], "shot": 0.15},
	{"active": "toggle", "dist": 6.0, "host": ["mode"], "client": ["fx:floating_text"], "shot": 0.2},
]

var host_side := false
var shots_dir := ""

# --- Hôte ---
var _dummy: Hero = null
var _tested: Hero = null
var _trial := {} ## essai en cours : {label, expect, before…, seen…}
var _results: Array = [] ## [libellé, réussi, détail]
var _refill := 0.0

# --- Client ---
var _hero: Hero = null
var _queue: Array = [] ## essais restants : {label, slot ou item, spec}
var _step := ""
var _timer := 0.0
var _cur := {}
var _ev_mark := 0
var _shot_taken := false
var _client_results: Array = []
var _done := false
var _start_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_ms = Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net-shots="):
			shots_dir = a.get_slice("=", 1)
	if shots_dir != "":
		DirAccess.make_dir_recursive_absolute(shots_dir)
	if not host_side:
		Net.connection_failed.connect(func(reason: String) -> void: _finish(false, "connexion : " + reason))
	print("[net-spell] %s prêt" % ("hôte" if host_side else "client"))


# =====================================================================================
# Hôte
# =====================================================================================

## Le mannequin : héros de l'hôte, au centre, sans IA.
func setup_dummy(h: Hero) -> void:
	_dummy = h
	for c in h.get_children():
		if c is BotController:
			c.queue_free()
			h.remove_child(c)
	h.set_controller(0)
	h.global_position = DUMMY_POS
	h.command_stop()
	h.max_hp = 100000.0 # ne meurt pas d'un sort (un mort n'est plus étourdi ni immobilisé)
	h.hp = h.max_hp


## Le héros du client : niveau, sorts, objets, mana.
func prepare_hero(h: Hero) -> void:
	_tested = h
	while h.level < TEST_LEVEL:
		h.add_xp(h.xp_to_next())
	h.bot_learn()
	var at := h.global_position
	h.global_position = Game.spawn_point(h.team)
	h.items.clear()
	h._refresh_items()
	for id in TEST_ITEMS:
		h.gold = 99999.0
		h.buy(Items.get_item(id))
	h.gold = 500.0
	h.global_position = DUMMY_POS + Vector3(6, 0, -6) if at.distance_to(DUMMY_POS) > 30.0 else at
	h.hp = h.max_hp
	h.mana = h.max_mana
	print("[net-spell] hôte : %s prêt (niveau %d, rangs %s, %d objets)" % [h.hero_id, h.level, _ranks(h), h.items.size()])
	Game.fx_root.child_entered_tree.connect(_on_fx_child)


func _ranks(h: Hero) -> String:
	var r := PackedStringArray()
	for a in h.abilities:
		r.append(str(int(a.rank)))
	return "/".join(r)


func _physics_process(delta: float) -> void:
	if not host_side:
		return
	if _dummy != null:
		_dummy.max_hp = maxf(_dummy.max_hp, 100000.0)
		_dummy.hp = _dummy.max_hp
		_dummy.mana = _dummy.max_mana
		if _dummy.flat_dist_to(DUMMY_POS) > 0.5 and _dummy.busy_time <= 0.0 and not _dummy.is_rooted():
			_dummy.command_move(DUMMY_POS)
	if _tested == null or _trial.is_empty():
		return
	# Observation de l'essai en cours : états du mannequin et du lanceur.
	var t := _trial
	if _dummy != null:
		if _dummy.stun_time > 0.0:
			t.seen.stun = true
		if _dummy.root_time > 0.0:
			t.seen.root = true
		if _dummy.slow_time > 0.0 and _dummy.slow_amount > 0.0:
			t.seen.slow = true
	if _tested.shield > 0.0:
		t.seen.shield = true
	t.max_move = maxf(float(t.max_move), _tested.flat_dist_to(t.from))
	_refill -= delta
	if _refill <= 0.0:
		_refill = 0.5
		_tested.mana = _tested.max_mana


func _on_fx_child(n: Node) -> void:
	if _trial.is_empty():
		return
	if n is GroundZone:
		_trial.seen.zone = true
	elif n is Trap:
		_trial.seen.trap = true


## Mesures du client : début et fin d'un essai, bilan.
func on_probe(peer: int, kind: String, data: Array) -> void:
	match kind:
		"spell_begin": # [libellé, attentes de l'hôte]
			if _tested == null:
				return
			if String(data[0]).ends_with("blessing") or (data[1] as Array).has("heal"):
				_tested.hp = _tested.max_hp * 0.5 # quelque chose à soigner
			_tested.mana = _tested.max_mana
			var buffs := {}
			for k in _tested.buffs:
				buffs[k] = float(_tested.buffs[k][1])
			var modes := []
			for it in _tested.items:
				modes.append(int(it.mode))
			_trial = {"label": String(data[0]), "expect": data[1], "from": _tested.global_position, "max_move": 0.0,
				"spell_dmg": _tested.spell_damage_dealt, "buffs": buffs, "hp": _tested.hp, "modes": modes,
				"turrets": _count_turrets(false), "cannons": _count_turrets(true), "seen": {}}
		"spell_end": # [libellé, réussite côté client, détail côté client]
			if _trial.is_empty():
				return
			var r := _evaluate()
			var ok: bool = r[0] and bool(data[1])
			_results.append([_trial.label, ok, "hôte : %s ; client : %s" % [r[1], String(data[2])]])
			print("[net-spell] %-22s %s  (hôte : %s ; client : %s)" % [_trial.label, "OK" if ok else "ÉCHEC", r[1], String(data[2])])
			_trial = {}
		"spell_report":
			var n_ok := 0
			for e: Array in _results:
				if e[1]:
					n_ok += 1
			var all_ok := n_ok == _results.size() and not _results.is_empty()
			print("[net-spell] hôte : %d essai(s) sur %d réussi(s) : %s" % [n_ok, _results.size(), "OK" if all_ok else "ÉCHEC"])
			Net._s_probe_report.rpc_id(peer, {"spell": true, "ok": all_ok, "n": _results.size(), "n_ok": n_ok})
			get_tree().create_timer(1.0, true, false, true).timeout.connect(func() -> void: get_tree().quit(0 if all_ok else 1))


func _count_turrets(heavy: bool) -> int:
	var n := 0
	for u in Game.units:
		if u is Turret and (u as Turret).owner_hero == _tested and (u as Turret).heavy == heavy and not u.dead:
			n += 1
	return n


## Vérifie les attentes de l'hôte pour l'essai en cours : [réussi, détail].
func _evaluate() -> Array:
	var t := _trial
	var ok := true
	var parts := PackedStringArray()
	for e: String in t.expect:
		var good := false
		match e:
			"dmg":
				var d: float = _tested.spell_damage_dealt - float(t.spell_dmg)
				good = d > 0.0
				parts.append("dégâts %d" % int(d))
			"stun", "root", "slow", "shield", "zone", "trap":
				good = bool(t.seen.get(e, false))
			"shifted":
				good = _tested.shifted
			"moved":
				good = float(t.max_move) >= 2.0
			"turret":
				good = _count_turrets(false) > int(t.turrets)
			"cannon":
				good = _count_turrets(true) > int(t.cannons)
			"heal":
				good = _tested.hp > float(t.hp) + 1.0
			"mode":
				for k in _tested.items.size():
					if k < t.modes.size() and int(_tested.items[k].mode) != int(t.modes[k]):
						good = true
			_:
				if e.begins_with("buff:"):
					var key := e.substr(5)
					good = _tested.buffs.has(key) and float(_tested.buffs[key][1]) > float(t.buffs.get(key, -1.0))
		if e != "dmg":
			parts.append("%s %s" % [e, "oui" if good else "NON"])
		ok = ok and good
	return [ok, ", ".join(parts)]


# =====================================================================================
# Client
# =====================================================================================

func _process(delta: float) -> void:
	if host_side or _done:
		return
	if (Time.get_ticks_msec() - _start_ms) / 1000.0 > Net.smoke_seconds:
		_finish(false, "délai dépassé à l'étape « %s »" % _step)
		return
	var w := Net.world
	if w == null or w.local_hero_id == 0 or w.snapshots_received == 0 or w.privates_received < 5:
		return
	if _hero == null:
		_hero = Game.unit_by_id(w.local_hero_id) as Hero
		if _hero == null:
			return
		if _hero.level < TEST_LEVEL:
			_hero = null
			return
		_build_queue()
		w.probe_report_received.connect(_on_report)
		print("[net-spell] client : %s, niveau %d, %d essais" % [_hero.hero_id, _hero.level, _queue.size()])
		_next()
		return
	_timer -= delta
	match _step:
		"approach":
			var d := _dummy_pos()
			var spot := d + (_hero.global_position - d).normalized() * float(_cur.spec.dist)
			if _hero.global_position.distance_to(d) < 0.5:
				spot = d + Vector3(1, 0, -1).normalized() * float(_cur.spec.dist)
			if _hero.flat_dist_to(spot) < 0.8 or _timer <= 0.0:
				Net.send_command(_hero, HeroCommands.stop())
				_step = "settle"
				_timer = 0.6
			elif fmod(_timer, 0.4) < delta:
				Net.send_command(_hero, HeroCommands.move(spot))
		"settle":
			if _timer <= 0.0:
				_cast()
		"watch":
			if not _shot_taken and shots_dir != "" and WINDOW - _timer >= float(_cur.spec.get("shot", 0.3)):
				_shot_taken = true
				_screenshot()
			if _timer <= 0.0:
				_conclude()
		"report":
			pass


func _dummy_pos() -> Vector3:
	for h in Game.heroes:
		if h.team != _hero.team:
			return h.global_position
	return DUMMY_POS


func _build_queue() -> void:
	var specs: Array = SPELLS.get(_hero.hero_id, [])
	var keys := ["Q", "W", "E", "R"]
	for i in specs.size():
		if bool((specs[i] as Dictionary).get("skip", false)):
			continue # sort passif
		# « slot » et « tag » : sort d'une autre forme du héros (ours du Druide), après les quatre premiers
		var slot := int(specs[i].get("slot", i))
		_queue.append({"label": ("%s %s %s" % [_hero.hero_id, keys[slot], specs[i].get("tag", "")]).strip_edges(), "slot": slot, "spec": specs[i]})
	for spec: Dictionary in ITEMS:
		_queue.append({"label": "%s %s" % [_hero.hero_id, spec.active], "item": String(spec.active), "spec": spec})


func _next() -> void:
	if _queue.is_empty():
		_step = "report"
		Net._c_probe.rpc_id(1, "spell_report", [])
		return
	_cur = _queue.pop_front()
	_step = "approach"
	_timer = 6.0
	_shot_taken = false


func _cast() -> void:
	var target := _dummy_pos()
	Net._c_probe.rpc_id(1, "spell_begin", [_cur.label, _cur.spec.host])
	_ev_mark = Net.world.ev_total
	if _cur.has("slot"):
		Net.send_command(_hero, HeroCommands.cast(int(_cur.slot), target))
	else:
		var slot := _hero.item_slot_with_active(String(_cur.item))
		if slot < 0:
			_client_results.append([_cur.label, false])
			Net._c_probe.rpc_id(1, "spell_end", [_cur.label, false, "objet absent"])
			_next()
			return
		var point := target
		if String(_cur.item) == "blink":
			point = _hero.global_position + (_hero.global_position - target).normalized() * 6.0 # recul
		Net.send_command(_hero, HeroCommands.use_item(slot, point))
	_step = "watch"
	_timer = WINDOW


func _conclude() -> void:
	var seen := Net.world.events_since(_ev_mark)
	var missing := PackedStringArray()
	for e: String in _cur.spec.client:
		if not seen.has(e):
			missing.append(e)
	var cd_ok := true
	if _cur.has("slot"):
		cd_ok = float(_hero.abilities[int(_cur.slot)].cd) > 0.0
	elif String(_cur.item) != "toggle":
		var slot := _hero.item_slot_with_active(String(_cur.item))
		cd_ok = slot >= 0 and float(_hero.items[slot].cd) > 0.0
	var ok := missing.is_empty() and cd_ok
	var detail := "%d événement(s)%s%s" % [seen.size(), "" if missing.is_empty() else ", manque " + ", ".join(missing),
		"" if cd_ok else ", recharge NON répliquée"]
	_client_results.append([_cur.label, ok])
	Net._c_probe.rpc_id(1, "spell_end", [_cur.label, ok, detail])
	_next()


func _screenshot() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path := shots_dir.path_join("%s.png" % String(_cur.label).replace(" ", "_"))
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[net-spell] capture : ", path)


func _on_report(r: Dictionary) -> void:
	if not r.get("spell", false):
		return
	_finish(bool(r.ok), "%d essai(s) sur %d réussi(s) (hôte et client)" % [int(r.n_ok), int(r.n)])


func _finish(ok: bool, why: String) -> void:
	if _done:
		return
	_done = true
	print("[net-spell] %s : %s" % ["OK" if ok else "ÉCHEC", why])
	get_tree().create_timer(0.3, true, false, true).timeout.connect(func() -> void: get_tree().quit(0 if ok else 1))
