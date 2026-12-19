class_name Projectile
extends Node3D
## Projectile : soit à tête chercheuse (attaques de base), soit en ligne droite (sorts).

var source: Unit
var source_team := 0
var target: Unit
var damage := 0.0
var speed := 25.0
var color := Color.WHITE
var skillshot := false
var direction := Vector3.ZERO
var max_distance := 0.0
var travelled := 0.0
var width := 0.8
var pierce := false
var slow := 0.0
var slow_duration := 0.0
var scale_factor := 1.0
var hit_registry := {} ## unités déjà touchées (peut être partagé entre plusieurs flèches)
var look := "bolt" ## "bolt" (flèche), "orb" (boule d'énergie), "net" (filet), "hook" (grappin), "bullet" (balle traçante), "hellfire" (boule de feu du Démon)
var on_hit: Callable = Callable() ## appelé avec l'unité touchée (en plus des dégâts)
var on_end: Callable = Callable() ## appelé avec la position finale (impact ou portée atteinte)
var can_hit_structures := false
var heroes_only := false ## traverse tout sauf les héros (Tir du traqueur)
var hits_allies := false ## touche aussi les unités alliées, jamais le lanceur (Grappin du Clanker)
var is_attack := false ## attaque de base : déclenche les effets à l'impact du tireur
## Tête chercheuse qu'un héros ennemi peut intercepter : le premier qui se tient sur sa route (à
## moins de `width` / 2) la prend à la place de la cible (Ligne de mire du Sniper).
var interceptable := false
## Copie purement visuelle chez un client (ni dégâts ni effets ; l'hôte annonce la fin).
var visual_only := false

var _mesh: Node3D
const SPINNING := ["Candycane.gltf", "Caveman_Axe.gltf"] ## modèles lancés qui tournoient en vol
var spin := 0.0 ## tours par seconde du visuel autour de la verticale (modèles lancés)


static func spawn_homing(src: Unit, tgt: Unit, dmg: float, spd: float, col: Color) -> Projectile:
	var p := Projectile.new()
	p.source = src
	p.source_team = src.team
	p.target = tgt
	p.damage = dmg
	p.speed = spd
	p.color = col
	p.position = src.global_position + Vector3(0, src.height * 0.8, 0)
	Game.fx_root.add_child(p)
	NetEvents.projectile(p)
	return p


static func spawn_skillshot(src: Unit, from: Vector3, dir: Vector3, dist: float, spd: float, w: float, dmg: float, col: Color) -> Projectile:
	var p := Projectile.new()
	p.source = src
	p.source_team = src.team
	p.skillshot = true
	p.direction = dir.normalized()
	p.max_distance = dist
	p.speed = spd
	p.width = w
	p.damage = dmg
	p.color = col
	p.position = from
	Game.fx_root.add_child(p)
	NetEvents.projectile(p)
	return p


func _ready() -> void:
	# Différé : le lanceur règle look / scale_factor juste après spawn_*(), qui ajoute déjà le nœud.
	_build_mesh.call_deferred()


func _build_mesh() -> void:
	Sfx.on_shot(self)
	if look == "hook":
		# Grappin du Clanker : pince, chaîne et treuil animés à part (y compris le retour).
		GrappleFx.attach(self)
		return
	if look == "arrow":
		# Vraie flèche (la pointe du modèle est vers -Y : couchée vers l'avant).
		_mesh = Node3D.new()
		var shaft := SpellFx.ARROW.instantiate() as Node3D
		shaft.rotation.x = -PI * 0.5
		shaft.scale = Vector3.ONE * 1.5 * scale_factor
		_mesh.add_child(shaft)
		add_child(_mesh)
		if scale_factor >= 3.0:
			# Trait géant (Tir du traqueur) : la flèche flamboie et traîne un sillage de lumière.
			var length := 0.75 * 1.5 * scale_factor
			var streak := MeshInstance3D.new()
			streak.mesh = Unit.cyl_mesh(0.02, 0.32, length * 2.2, 8)
			streak.material_override = Effects._glow(color, 0.55, 2.4)
			streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			streak.rotation.x = -PI * 0.5
			streak.position.z = -length * 1.1
			_mesh.add_child(streak)
			var head := MeshInstance3D.new()
			head.mesh = Unit.sphere_mesh(0.4)
			head.material_override = Effects._glow(TeleportFx.glow_color(color, 0.6), 0.6, 2.6)
			head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head.position.z = length * 0.45
			_mesh.add_child(head)
			var light := TeleportFx.light(color, 6.0, 3.0)
			light.position = Vector3.ZERO
			add_child(light)
		if skillshot:
			_orient(direction)
		_add_trail()
		return
	if look == "fire":
		# Boule de feu : cœur incandescent enveloppé de flammes qui s'étirent derrière elle.
		var ball := MeshInstance3D.new()
		ball.mesh = Unit.sphere_mesh(0.3 * scale_factor)
		ball.material_override = Unit.make_mat(Color(1.0, 0.8, 0.4), 5.0)
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh = ball
		add_child(_mesh)
		var fire := SpellFx._fire(self, 0.15 * scale_factor, color, 46, 0.6, 0.75 * scale_factor)
		fire.local_coords = false
		fire.position = Vector3.ZERO
		fire.lifetime = 0.45
		fire.emitting = true
		var light := TeleportFx.light(color, 5.0, 2.5)
		light.position = Vector3.ZERO
		add_child(light)
		return
	if look == "hellfire":
		# Boule de feu du Démon : modèle animé (noyau, queue de flammes), voir DemonFx.
		_mesh = DemonFx.fireball(scale_factor)
		add_child(_mesh)
		if skillshot:
			_orient(direction)
		return
	# `look` peut aussi être le chemin d'un modèle (sucre d'orge, train jouet…).
	if look.begins_with("res://"):
		_mesh = Node3D.new()
		var model := (load(look) as PackedScene).instantiate() as Node3D
		model.scale = Vector3.ONE * scale_factor
		_mesh.add_child(model)
		add_child(_mesh)
		if skillshot:
			_orient(direction)
		for name in SPINNING:
			if look.ends_with(name):
				spin = 2.5
		_add_trail()
		return
	var mi := MeshInstance3D.new()
	match look:
		"bullet":
			# Balle traçante : trait fin et long, lumineux.
			mi.mesh = Unit.box_mesh(Vector3(0.06, 0.06, 1.3) * scale_factor)
		"orb":
			mi.mesh = Unit.sphere_mesh(0.35 * scale_factor)
		"net":
			mi.mesh = Unit.box_mesh(Vector3(1.2, 0.05, 1.2) * scale_factor)
		_:
			mi.mesh = Unit.box_mesh(Vector3(0.08, 0.08, 0.7) * scale_factor)
	mi.material_override = Unit.make_mat(color, 2.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh = mi
	add_child(_mesh)
	_add_trail()
	if skillshot:
		_orient(direction)


## Traînée lumineuse derrière le projectile, et halo autour des orbes.
func _add_trail() -> void:
	var size := (0.24 if skillshot else 0.15) * clampf(scale_factor, 0.8, 1.6)
	var trail := TeleportFx.particles(14 if skillshot else 7, 0.35, TeleportFx.glow_color(color, 0.35), size)
	trail.local_coords = false
	add_child(trail)
	if look == "orb":
		var halo := MeshInstance3D.new()
		halo.mesh = Unit.sphere_mesh(0.35 * scale_factor)
		halo.material_override = Effects._glow(color, 0.35)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.scale = Vector3.ONE * 1.8
		add_child(halo)


func _orient(dir: Vector3) -> void:
	if _mesh != null and dir.length_squared() > 0.0001:
		_mesh.rotation = Vector3(0, atan2(dir.x, dir.z), 0)
		_mesh.rotation.x = -asin(clampf(dir.normalized().y, -1.0, 1.0))


func _physics_process(delta: float) -> void:
	if spin != 0.0 and _mesh != null and _mesh.get_child_count() > 0:
		(_mesh.get_child(0) as Node3D).rotate_y(TAU * spin * delta)
	if skillshot:
		_move_skillshot(delta)
	else:
		_move_homing(delta)


func _move_homing(delta: float) -> void:
	if not is_instance_valid(target) or target.dead:
		queue_free()
		return
	var goal := target.global_position + Vector3(0, target.height * 0.6, 0)
	var to := goal - global_position
	var step := speed * Game.PACE_PROJECTILE * delta
	if interceptable and not visual_only:
		var reach := minf(step, to.length())
		var blocker := Projectile.first_hero_between(global_position, global_position + to.normalized() * reach,
			source_team, target, width * 0.5)
		if blocker != null:
			global_position = blocker.global_position + Vector3(0, blocker.height * 0.6, 0)
			target = blocker
			_strike()
			return
	if to.length() <= step + 0.2:
		_strike()
		return
	global_position += to.normalized() * step
	_orient(to)


## Arrivée d'une tête chercheuse sur `target` : dégâts, effets à l'impact, puis elle disparaît.
func _strike() -> void:
	Sfx.on_projectile_hit(self)
	if visual_only:
		queue_free()
		return
	if is_attack and is_instance_valid(source):
		source.attack_hit(target, damage)
	else:
		target.take_damage(damage, source if is_instance_valid(source) else null)
	if on_hit.is_valid():
		on_hit.call(target)
	queue_free()


## Premier héros adverse de l'équipe `team` posté sur le segment a-b (vu de dessus), à moins de
## `half_width` de la ligne, autre que `except` ; null si la voie est libre.
static func first_hero_between(a: Vector3, b: Vector3, team: int, except: Unit, half_width: float) -> Hero:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var span := b2 - a2
	var length := span.length()
	if length < 0.01:
		return null
	var dir := span / length
	var best: Hero = null
	var best_along := INF
	for h in Game.heroes:
		if h == except or h.dead or h.team == team or not h.targetable or h.invulnerable:
			continue
		var rel := Vector2(h.global_position.x, h.global_position.z) - a2
		var along := rel.dot(dir)
		if along < 0.0 or along > length or along >= best_along:
			continue
		if absf(rel.dot(Vector2(-dir.y, dir.x))) <= half_width + h.radius:
			best = h
			best_along = along
	return best


func _move_skillshot(delta: float) -> void:
	var step := speed * Game.PACE_PROJECTILE * delta
	global_position += direction * step
	travelled += step
	if visual_only:
		if travelled >= max_distance:
			queue_free()
		return
	var hits := Game.find_units(global_position, width, _can_hit)
	for u in hits:
		hit_registry[u] = true
		if damage > 0.0:
			u.take_damage(damage, source if is_instance_valid(source) else null)
		if slow > 0.0:
			u.apply_slow(slow, slow_duration)
		if on_hit.is_valid():
			on_hit.call(u)
		Effects.burst(u.global_position + Vector3(0, u.height * 0.6, 0), color, 0.6)
		if not pierce:
			_end()
			return
	if travelled >= max_distance:
		_end()


func _end() -> void:
	if on_end.is_valid():
		on_end.call(global_position)
	queue_free()


func _can_hit(u: Unit) -> bool:
	if heroes_only and u.kind != Unit.Kind.HERO:
		return false
	if not can_hit_structures and (u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS):
		return false
	if u == source or (u.team == source_team and (not hits_allies or u.kind == Unit.Kind.WARD)):
		return false
	return not hit_registry.has(u) and u.targetable and not u.invulnerable
