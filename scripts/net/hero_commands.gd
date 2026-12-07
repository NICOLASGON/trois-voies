class_name HeroCommands
extends RefCounted
## API des commandes d'un héros : tout ce qu'un joueur peut ordonner passe par ici
## (Net.send_command), en solo comme en réseau.
##
## Une commande est un dictionnaire {"t": type, champs…}, construit par les fonctions ci-dessous.
## `apply` l'exécute sur le héros (hôte ou solo) après validation et renvoie un résultat
## {"ok": bool, "msg": texte pour le joueur (peut être vide), "color": couleur du message}.
## `encode` / `decode` la sérialisent en octets compacts pour le réseau.

## Types, dans l'ordre de leur code sur le réseau.
const TYPES: Array[String] = ["move", "attack", "attack_move", "stop", "cast", "learn", "buy", "sell",
	"use_item", "recall", "chat", "pause_request", "surrender_vote", "buyback", "ping"]
## Champs de chaque type : nom et format ("v" : Vector3 en 3 flottants 32 bits, "u16", "u8",
## "s" : texte UTF-8, "b" : booléen).
const FIELDS := {
	"move": [["pos", "v"]],
	"attack": [["unit_id", "u16"]],
	"attack_move": [["pos", "v"]],
	"stop": [],
	"cast": [["slot", "u8"], ["point", "v"]],
	"learn": [["slot", "u8"]],
	"buy": [["item_id", "s"]],
	"sell": [["slot", "u8"]],
	"use_item": [["slot", "u8"], ["point", "v"]],
	"recall": [],
	"chat": [["text", "s"]],
	"pause_request": [],
	"surrender_vote": [["yes", "b"]],
	"buyback": [],
	"ping": [["pos", "v"], ["unit_id", "u16"]],
}
const PING_INTERVAL_MS := 700 ## délai minimal entre deux signaux d'un même joueur
const MSG_COLOR := Color(1, 0.8, 0.5)


# --- Construction ------------------------------------------------------------

static func move(pos: Vector3) -> Dictionary:
	return {"t": "move", "pos": pos}


static func attack(u: Unit) -> Dictionary:
	return {"t": "attack", "unit_id": u.net_id if u != null else 0}


static func attack_move(pos: Vector3) -> Dictionary:
	return {"t": "attack_move", "pos": pos}


static func stop() -> Dictionary:
	return {"t": "stop"}


static func cast(slot: int, point: Vector3) -> Dictionary:
	return {"t": "cast", "slot": slot, "point": point}


static func learn(slot: int) -> Dictionary:
	return {"t": "learn", "slot": slot}


## Achat « au mieux » : l'article entier si l'or suffit, sinon son prochain composant abordable.
static func buy(item_id: String) -> Dictionary:
	return {"t": "buy", "item_id": item_id}


static func sell(slot: int) -> Dictionary:
	return {"t": "sell", "slot": slot}


static func use_item(slot: int, point: Vector3) -> Dictionary:
	return {"t": "use_item", "slot": slot, "point": point}


static func recall() -> Dictionary:
	return {"t": "recall"}


static func buyback() -> Dictionary:
	return {"t": "buyback"}


# --- Exécution (hôte ou solo) ----------------------------------------------------

## Signal envoyé à l'équipe : « regardez ici » (Cmd ou Alt + clic gauche au sol ou sur la mini-carte).
## Sur une unité, un héros ou un bâtiment (`target`), le signal suit sa cible : « attaquez »
## si elle est ennemie ou neutre, « protégez » si elle est alliée.
static func ping(pos: Vector3, target: Unit = null) -> Dictionary:
	return {"t": "ping", "pos": pos, "unit_id": target.net_id if target != null else 0}


static func _result(ok: bool, msg := "", color := MSG_COLOR) -> Dictionary:
	return {"ok": ok, "msg": msg, "color": color}


## Valide puis exécute `cmd` sur `hero`.
static func apply(hero: Hero, cmd: Dictionary) -> Dictionary:
	if hero == null or not is_instance_valid(hero) or Game.ended:
		return _result(false)
	var t := String(cmd.get("t", ""))
	match t:
		"move":
			hero.command_move(_clamp_to_map(cmd.pos))
		"attack_move":
			hero.command_attack_move(_clamp_to_map(cmd.pos))
		"attack":
			var u := Game.unit_by_id(int(cmd.unit_id))
			if u == null:
				return _result(false)
			if u.team != hero.team and not hero.can_see(u):
				return _result(false, "Cible hors de vue") # brouillard : ordre refusé (v4)
			if u.invulnerable and u.team != hero.team:
				return _result(false, "%s est invulnérable pour l'instant" % u.display_name)
			if not hero.is_valid_target(u):
				return _result(false)
			hero.command_attack(u)
		"stop":
			hero.command_stop()
		"cast":
			return _result(hero.cast(int(cmd.slot), _clamp_to_map(cmd.point)))
		"learn":
			return _result(hero.learn_spell(int(cmd.slot)))
		"buy":
			return _buy(hero, String(cmd.item_id))
		"sell":
			return _sell(hero, int(cmd.slot))
		"use_item":
			return _use_item(hero, int(cmd.slot), _clamp_to_map(cmd.point))
		"recall":
			hero.start_recall()
		"buyback":
			var err := hero.try_buyback()
			if err != "":
				return _result(false, err)
		"ping":
			# Vu par l'équipe du joueur seulement ; cadence limitée contre le harcèlement.
			var now := Time.get_ticks_msec()
			if now - int(hero.get_meta(&"last_ping", -100000)) < PING_INTERVAL_MS:
				return _result(false)
			hero.set_meta(&"last_ping", now)
			var shown := Game.local_hero != null and Game.local_team == hero.team
			var marked := Game.unit_by_id(int(cmd.get("unit_id", 0)))
			# Cible valable : vivante, et visible de l'équipe si elle n'est pas alliée (brouillard).
			if marked != null and not marked.dead and (marked.team == hero.team or hero.can_see(marked)):
				NetEvents.fx_team("ping_unit", [marked, hero.team, hero.display_name], hero.team)
				if shown:
					Effects.ping_unit(marked, hero.team, hero.display_name)
				if hero.is_human():
					BotController.give_order(hero.team, marked.global_position, marked, hero)
			else:
				var at := _clamp_to_map(cmd.pos)
				if hero.is_human():
					BotController.give_order(hero.team, at, null, hero)
				NetEvents.fx_team("ping", [at, hero.color, hero.display_name], hero.team)
				if shown:
					Effects.ping(at, hero.color, hero.display_name)
		_:
			return _result(false)
	return _result(true)


static func _clamp_to_map(p: Vector3) -> Vector3:
	var h := Game.MAP_HALF
	return Vector3(clampf(p.x, -h, h), 0.0, clampf(p.z, -h, h))


static func _buy(h: Hero, item_id: String) -> Dictionary:
	var it := Items.get_item(item_id)
	if it.is_empty() or not h.can_shop():
		return _result(false)
	var plan := h.purchase_plan(it)
	if h.buy(it):
		return _result(true, "%s : %s." % [it.name, "acquis" if Items.is_component(it) else "assemblé"])
	var piece := h.next_piece(it)
	if not piece.is_empty() and h.buy(piece):
		return _result(true, "%s acquis, en vue de : %s." % [piece.name, it.name])
	if plan.slots > Hero.MAX_ITEMS or (h.items.size() >= Hero.MAX_ITEMS and h.gold < plan.price and not Items.is_component(it)):
		return _result(false, "Votre besace est pleine.")
	return _result(false, "Il vous manque %d pièces d'or." % int(ceil(plan.price - h.gold)))


static func _sell(h: Hero, slot: int) -> Dictionary:
	if slot < 0 or slot >= h.items.size():
		return _result(false)
	var it: Dictionary = h.items[slot]
	if h.sell(slot):
		return _result(true, "%s revendu pour %d pièces d'or." % [it.name, Items.sell_price(it)])
	return _result(false)


static func _use_item(h: Hero, slot: int, point: Vector3) -> Dictionary:
	if slot < 0 or slot >= h.items.size() or not h.items[slot].has("active"):
		return _result(false)
	var was_ready := h.can_use_item(slot)
	if h.use_item(slot, point):
		return _result(true)
	if was_ready and String(h.items[slot].active.id) == "snare":
		return _result(false, "Aucun héros ennemi à portée du curseur")
	return _result(false)


# --- Sérialisation -------------------------------------------------------------

## Octets : code du type (u8), puis les champs dans l'ordre de FIELDS.
static func encode(cmd: Dictionary) -> PackedByteArray:
	var t := String(cmd.get("t", ""))
	var code := TYPES.find(t)
	if code < 0:
		return PackedByteArray()
	var b := StreamPeerBuffer.new()
	b.put_u8(code)
	for f: Array in FIELDS[t]:
		var v: Variant = cmd.get(f[0])
		match String(f[1]):
			"v":
				var p: Vector3 = v
				b.put_float(p.x)
				b.put_float(p.y)
				b.put_float(p.z)
			"u16":
				b.put_u16(int(v))
			"u8":
				b.put_u8(int(v))
			"b":
				b.put_u8(1 if v else 0)
			"s":
				var raw := String(v).to_utf8_buffer()
				b.put_u16(mini(raw.size(), 1024))
				b.put_data(raw.slice(0, 1024))
	return b.data_array


## Inverse de encode ; renvoie {} si les octets sont invalides.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty():
		return {}
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var code := b.get_u8()
	if code >= TYPES.size():
		return {}
	var t := TYPES[code]
	var cmd := {"t": t}
	for f: Array in FIELDS[t]:
		var need := {"v": 12, "u16": 2, "u8": 1, "b": 1, "s": 2}[String(f[1])] as int
		if b.get_available_bytes() < need:
			return {}
		match String(f[1]):
			"v":
				cmd[f[0]] = Vector3(b.get_float(), b.get_float(), b.get_float())
			"u16":
				cmd[f[0]] = b.get_u16()
			"u8":
				cmd[f[0]] = b.get_u8()
			"b":
				cmd[f[0]] = b.get_u8() != 0
			"s":
				var n := b.get_u16()
				if b.get_available_bytes() < n:
					return {}
				var r: Array = b.get_data(n)
				cmd[f[0]] = (r[1] as PackedByteArray).get_string_from_utf8()
	if b.get_available_bytes() != 0:
		return {}
	return cmd


## Vrai si `a` et `b` décrivent la même commande (mêmes champs, mêmes valeurs exactes).
static func same(a: Dictionary, b: Dictionary) -> bool:
	if a.get("t") != b.get("t") or not FIELDS.has(String(a.get("t", ""))):
		return false
	for f: Array in FIELDS[String(a.t)]:
		var va: Variant = a.get(f[0])
		var vb: Variant = b.get(f[0])
		match String(f[1]):
			"v":
				if not (va is Vector3) or not (vb is Vector3) or va != vb:
					return false
			"u16", "u8":
				if int(va) != int(vb):
					return false
			"b":
				if bool(va) != bool(vb):
					return false
			"s":
				if String(va) != String(vb):
					return false
	return true


## Jeu d'essai : un exemple de chaque type, valeurs limites comprises (voir --net-loopback).
static func samples() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		move(Vector3(12.25, 0.0, -87.5)), move(Vector3(-100.0, 0.0, 100.0)), move(Vector3(0.1, 0.0, 1e-3)),
		{"t": "attack", "unit_id": 1}, {"t": "attack", "unit_id": 65535},
		attack_move(Vector3(33.3, 0.0, -44.4)), stop(),
		cast(0, Vector3(5.5, 0.0, 6.25)), cast(3, Vector3(-99.9, 0.0, 99.9)),
		learn(0), learn(Hero.STAT_SLOT),
		buy("boots"), buy("heart"), buy("épée « test » à 100 %"),
		sell(0), sell(5), use_item(2, Vector3(1.0, 0.0, -1.0)), recall(), buyback(), ping(Vector3(-12.5, 0.0, 40.0)), {"t": "ping", "pos": Vector3(3.0, 0.0, 4.0), "unit_id": 65535},
		{"t": "chat", "text": "Bonjour à tous, prêts ?"}, {"t": "pause_request"},
		{"t": "surrender_vote", "yes": true}, {"t": "surrender_vote", "yes": false},
	]
	return out
