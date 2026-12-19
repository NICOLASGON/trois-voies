class_name NetEvents
extends RefCounted
## Crochets d'événements de présentation (effets, animations, projectiles).
##
## Les fonctions statiques de Effects et TeleportFx appellent `fx` en tête ; les unités appellent
## `anim` (voir Unit.anim) et les projectiles `projectile`. Hors ligne, et chez un client, ces
## crochets ne font rien. Sur l'hôte en réseau, ils enregistrent l'événement (unités converties en
## identifiants réseau) dans la file que NetWorld envoie aux clients, qui le rejouent.
##
## `mute` / `unmute` encadrent un visuel que les clients reproduisent d'eux-mêmes à partir de
## l'état reçu (mort, réapparition…) ou les appels imbriqués d'un effet déjà enregistré.
##
## `if_seen(u, draw)` : effet montré seulement à qui voit l'unité `u`. L'hôte le dessine selon sa
## propre vue, et le diffuse avec cette condition, que chaque client évalue selon la sienne.
## `fx_to_peer` : effet réservé au joueur d'un héros (or gagné, attribut choisi).
##
## Brouillard (v4) : un effet porte un lieu (l'unité porteuse, sinon le premier point de ses
## arguments, sinon la première unité citée) ; l'hôte ne l'envoie qu'aux équipes qui voient ce lieu,
## et toujours à l'équipe de l'auteur (`actor_team`, posé pendant un sort ou un objet). Cette équipe
## voyage avec l'effet : le client qui le rejoue sait ainsi s'il doit le montrer dans son brouillard
## (voir FogOfWar, « Effets »).

enum Ev { FX, ANIM, PROJ, PROJ_END, SIGNAL, ZONE, ZONE_END, TRAP, TRAP_SPRING, TRAP_END }

static var _mute := 0
## Identifiant de l'unité dont la visibilité conditionne les effets en cours d'enregistrement (0 : aucune).
static var _gate := 0
## Équipe de l'auteur des effets en cours (sort, objet) ; -1 hors d'un sort.
static var actor_team := -1


static func mute() -> void:
	_mute += 1


static func unmute() -> void:
	_mute = maxi(_mute - 1, 0)


## Vrai si l'événement doit être enregistré (hôte en réseau, hors section muette).
static func recording() -> bool:
	return _mute == 0 and Net.world != null and Net.is_host_online()


## Effet visuel `fx_name` (« ring », « tp.blink_in »…) avec ses arguments.
static func fx(fx_name: String, args: Array) -> void:
	Sfx.on_fx(fx_name, args) # le son de l'effet, ici comme chez le client qui le rejoue
	if not recording():
		return
	Net.world.push_event([Ev.FX, fx_name, encode_args(args), _gate, actor_team], -1, 0, _where(args))


## Lieu d'un effet (voir NetWorld._events) : l'unité porteuse, le premier point, la première unité.
static func _where(args: Array) -> Variant:
	if _gate != 0:
		return {"u": _gate}
	var u := _first_unit(args)
	var p: Variant = _first_point(args)
	if p != null:
		return {"p": p, "a": actor_team}
	if u != null:
		return {"u": u.net_id}
	return null


static func _first_point(args: Array) -> Variant:
	for a in args:
		if a is Vector3:
			return a
		if a is Array:
			var p: Variant = _first_point(a)
			if p != null:
				return p
	return null


static func _first_unit(args: Array) -> Unit:
	for a in args:
		if a is Unit and is_instance_valid(a):
			return a
		if a is Array:
			var u := _first_unit(a)
			if u != null:
				return u
	return null


## Effet envoyé au seul pair `peer` (retour réservé au joueur d'un héros).
## Effet montré à une seule équipe (signal d'un joueur à ses coéquipiers).
static func fx_team(fx_name: String, args: Array, team: int) -> void:
	if not recording():
		return
	Net.world.push_event([Ev.FX, fx_name, encode_args(args), 0, FogOfWar.FX_ALWAYS], team)


static func fx_to_peer(peer: int, fx_name: String, args: Array) -> void:
	if not recording():
		return
	Net.world.push_event([Ev.FX, fx_name, encode_args(args), 0, FogOfWar.FX_ALWAYS], -1, peer)


## Dessine les effets de `draw` seulement si cette instance voit `u` ; sur l'hôte en réseau, ils sont
## de toute façon diffusés, avec la condition « visible », évaluée par chaque client selon sa vue.
static func if_seen(u: Unit, draw: Callable) -> void:
	if not is_instance_valid(u):
		return
	if not recording():
		if not u.fog_hidden:
			draw.call()
		return
	var outer := _gate
	_gate = u.net_id
	var root := Game.fx_root
	var sink: Node3D = null
	if u.fog_hidden:
		# Caché pour l'hôte : on enregistre l'effet sans l'afficher (dessiné dans un noeud invisible).
		sink = Node3D.new()
		sink.visible = false
		root.add_child(sink)
		Game.fx_root = sink
	draw.call()
	Game.fx_root = root
	if sink != null:
		sink.queue_free()
	_gate = outer


## Animation d'une unité (voir Unit.anim : durée -2 pour une canalisation, rôle vide pour l'arrêt).
static func anim(u: Unit, role: String, duration: float) -> void:
	if not recording() or u.net_id == 0:
		return
	Net.world.push_event([Ev.ANIM, u.net_id, role, duration], -1, 0, {"u": u.net_id})


## Signal de jeu de Game (hero_killed, structure_destroyed, game_over, announcement), réémis chez les clients.
static func game_signal(signal_name: String, args: Array) -> void:
	if not recording():
		return
	Net.world.push_event([Ev.SIGNAL, signal_name, encode_args(args)])


## Projectile créé : décrit une image plus tard (le lanceur règle `look` après la création).
static func projectile(p: Projectile) -> void:
	if not recording():
		return
	Net.world.watch_projectile(p)


## Zone au sol créée (Étendard de guerre…) : décrite à l'envoi suivant (le décor est posé après).
static func zone(z: GroundZone) -> void:
	if not recording():
		return
	Net.world.watch_zone(z)


## Piège posé : annoncé à l'équipe qui l'a posé seulement.
static func trap(t: Trap) -> void:
	if not recording():
		return
	Net.world.watch_trap(t)


## Piège déclenché : montré à tous ceux qui voient l'endroit (et toujours à l'équipe du piège).
static func trap_spring(t: Trap) -> void:
	if not recording():
		return
	Net.world.trap_sprung(t)


## Unités -> {"u": identifiant}, récursivement dans les tableaux.
static func encode_args(args: Array) -> Array:
	var out := []
	for a in args:
		if a is Unit:
			out.append({"u": (a as Unit).net_id})
		elif a is Array:
			out.append(encode_args(a))
		elif a is Object:
			out.append(null) # noeud de présentation (parent d'un effet) : sans équivalent ailleurs
		else:
			out.append(a)
	return out


## Inverse de encode_args ; renvoie null si une unité citée n'existe pas (ou plus) ici.
static func decode_args(args: Array) -> Variant:
	var out := []
	for a in args:
		if a is Dictionary and (a as Dictionary).has("u"):
			var u := Game.unit_by_id(int(a.u))
			if u == null:
				return null
			out.append(u)
		elif a is Array:
			var inner: Variant = decode_args(a)
			if inner == null:
				return null
			out.append(inner)
		else:
			out.append(a)
	return out


## Rejoue chez le client un effet reçu de l'hôte (`gate` : unité qu'il faut voir, 0 sinon ; `team` :
## équipe de son auteur, -1 si elle est inconnue).
static func replay_fx(fx_name: String, args: Array, gate := 0, team := -1) -> void:
	actor_team = team
	_replay_fx(fx_name, args, gate)
	actor_team = -1


static func _replay_fx(fx_name: String, args: Array, gate: int) -> void:
	if gate != 0:
		var g := Game.unit_by_id(gate)
		if g == null or g.fog_hidden:
			return
	var decoded: Variant = decode_args(args)
	if decoded == null:
		return
	if fx_name.begins_with("tp."):
		(TeleportFx as Script).callv(fx_name.substr(3), decoded)
	elif fx_name.begins_with("sp."):
		(SpellFx as Script).callv(fx_name.substr(3), decoded)
	else:
		(Effects as Script).callv(fx_name, decoded)
