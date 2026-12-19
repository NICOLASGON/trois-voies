class_name Claymore
extends Trap
## Mine claymore posée par le Sniper, tournée dans le sens de la visée. Invisible pour l'équipe
## adverse (boîtier et laser), elle s'arme après un court délai : son laser de détection s'allume
## alors vers l'avant. Elle explose dès qu'un héros ou un monstre ennemi coupe le laser ou s'approche
## du boîtier : dégâts et ralentissement à tous les ennemis pris dans le souffle, autour de la mine,
## et dans la gerbe d'éclats projetée le long du laser (sbires compris, mais eux ne la déclenchent pas).
## Même cycle de vie et même diffusion en réseau qu'un piège (voir Trap et NetWorld).

const KIND := "claymore"
const OLIVE := Color(0.33, 0.38, 0.2)
const BLAST := Color(1.0, 0.62, 0.22)
const SLOW_TIME := 2.0
const SIZE := 2.4 ## grossissement du boîtier
const LASER := Color(1.0, 0.16, 0.1)
## Longueur du laser de détection (m). Il porte bien plus loin que le souffle autour de la mine :
## celui qui le coupe au loin est pris dans la gerbe d'éclats (voir BLAST_LANE).
const BEAM_LENGTH := 8.75
const BLAST_LANE := 1.2 ## demi-largeur de la gerbe d'éclats projetée le long du laser (m)
const BEAM_HEIGHT := 0.36 * SIZE
const BEAM_START := 0.07 * SIZE ## le laser sort de la face avant du boîtier

var blast_radius := 3.0
var slow := 0.3

var _beam: Node3D
var _halo: MeshInstance3D
var _age := 0.0


## `yaw` : sens du laser (rotation autour de la verticale, 0 vers +Z).
static func plant(hero: Hero, pos: Vector3, yaw: float, dmg: float, radius: float, slow_amount: float) -> Claymore:
	var c := Claymore.new()
	c.owner_hero = hero
	c.team = hero.team
	c.damage = dmg
	c.blast_radius = radius
	c.slow = slow_amount
	c.lifetime = 120.0
	c.trigger_radius = 1.9
	c.position = Vector3(pos.x, 0.0, pos.z)
	c.rotation.y = yaw
	Game.fx_root.add_child(c)
	NetEvents.trap(c)
	return c


## Copie visuelle d'une claymore (client) : posée au sol, sans règle.
static func visual(pos: Vector3, team_id: int, yaw: float) -> Claymore:
	var c := Claymore.new()
	c.visual_only = true
	c.team = team_id
	c.lifetime = 240.0
	c.position = Vector3(pos.x, 0.0, pos.z)
	c.rotation.y = yaw
	Game.fx_root.add_child(c)
	return c


func net_kind() -> String:
	return KIND


## Gros boîtier kaki bombé sur deux paires de pattes, face avant vers +Z, et son laser.
func _build() -> void:
	var housing := Node3D.new()
	housing.scale = Vector3.ONE * SIZE
	add_child(housing)
	var shell := Unit.make_mat(OLIVE)
	var dark := Unit.make_mat(OLIVE.darkened(0.45))
	for k in 3:
		# trois pans : le boîtier est légèrement cintré vers l'avant
		var pane := MeshInstance3D.new()
		pane.mesh = Unit.box_mesh(Vector3(0.24, 0.3, 0.09))
		pane.material_override = shell
		var side := k - 1.0
		pane.position = Vector3(side * 0.22, 0.36, -absf(side) * 0.035)
		pane.rotation.y = -side * 0.3
		housing.add_child(pane)
	var cap := MeshInstance3D.new()
	cap.mesh = Unit.box_mesh(Vector3(0.5, 0.05, 0.1))
	cap.material_override = dark
	cap.position = Vector3(0, 0.53, -0.01)
	housing.add_child(cap)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := MeshInstance3D.new()
			leg.mesh = Unit.cyl_mesh(0.018, 0.018, 0.34, 5)
			leg.material_override = dark
			leg.position = Vector3(sx * 0.2, 0.12, sz * 0.09)
			leg.rotation.x = sz * 0.5
			housing.add_child(leg)
	var light := MeshInstance3D.new()
	light.mesh = Unit.sphere_mesh(0.045)
	light.material_override = Unit.make_mat(Game.TEAM_COLORS[team], 3.0)
	light.position = Vector3(0, 0.58, 0)
	housing.add_child(light)
	# œil du laser, au milieu de la face avant
	var eye := MeshInstance3D.new()
	eye.mesh = Unit.sphere_mesh(0.035)
	eye.material_override = Unit.make_mat(LASER, 3.0)
	eye.position = Vector3(0, 0.36, 0.05)
	housing.add_child(eye)
	_build_beam()


## Laser de détection : un trait rouge vers l'avant, terminé par un point. Éteint tant que la
## mine n'est pas armée (voir _process).
func _build_beam() -> void:
	_beam = Node3D.new()
	_beam.position = Vector3(0, BEAM_HEIGHT, BEAM_START)
	_beam.visible = false
	add_child(_beam)
	var span := BEAM_LENGTH - BEAM_START
	for pass_i in 2:
		var mi := MeshInstance3D.new()
		var r := 0.022 if pass_i == 0 else 0.085
		mi.mesh = Unit.cyl_mesh(r, r, span, 6)
		mi.material_override = Effects._glow(LASER.lerp(Color(1, 1, 1), 0.08), 0.95, 2.4) if pass_i == 0 \
			else Effects._glow(LASER, 0.4, 2.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.x = PI * 0.5 # le cylindre, vertical, est couché le long de +Z
		mi.position.z = span * 0.5
		_beam.add_child(mi)
		if pass_i == 1:
			_halo = mi
	var tip := MeshInstance3D.new()
	tip.mesh = Unit.sphere_mesh(0.1)
	tip.material_override = Effects._glow(LASER.lerp(Color(1, 1, 1), 0.1), 0.95, 2.6)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tip.position.z = span
	_beam.add_child(tip)


## Le laser clignote pendant l'armement, puis reste allumé avec un léger battement.
func _process(delta: float) -> void:
	if _beam == null or sprung:
		return
	_age += delta
	if _age < ARM_TIME:
		_beam.visible = _age > ARM_TIME * 0.4 and int(_age * 14.0) % 2 == 0
		return
	_beam.visible = true
	var pulse := 0.85 + 0.15 * sin(_age * 5.0)
	_halo.scale = Vector3(pulse, 1.0, pulse)


## Déclenchée par qui s'approche du boîtier, ou par qui coupe le laser devant lui.
func _find_victim() -> Unit:
	var near := super._find_victim()
	if near != null:
		return near
	var a := Vector2(global_position.x, global_position.z)
	var fwd := _forward()
	var dir := Vector2(fwd.x, fwd.z)
	var best: Unit = null
	var best_along := INF
	for u in Game.units:
		if u.dead or not _triggers(u):
			continue
		var rel := Vector2(u.global_position.x, u.global_position.z) - a
		var along := rel.dot(dir)
		if along < 0.0 or along > BEAM_LENGTH + u.radius or along >= best_along:
			continue
		if absf(rel.dot(Vector2(-dir.y, dir.x))) <= u.radius:
			best = u
			best_along = along
	return best


func _spring(_victim: Unit) -> void:
	set_physics_process(false)
	sprung = true
	NetEvents.trap_spring(self)
	var at := global_position
	var src: Hero = owner_hero if is_instance_valid(owner_hero) else null
	var fwd := _forward()
	Effects.explosion(at, blast_radius, BLAST)
	SpellFx.steam(at, blast_radius * 0.5, Color(0.5, 0.48, 0.44), 0.4)
	# gerbe d'éclats : un éclair à la face avant, puis des impacts tout le long du laser
	SpellFx.muzzle(at + Vector3(0, BEAM_HEIGHT, 0), fwd, BLAST)
	var bursts := 5
	for k in bursts:
		Effects.burst(at + fwd * (BEAM_LENGTH * (k + 1.0) / bursts) + Vector3(0, 0.5, 0), BLAST, 1.5)
	var hit: Array[Unit] = []
	for u in Game.units:
		if not u.dead and _blasted(u) and _in_blast(u, at, fwd):
			hit.append(u)
	for u in hit:
		u.take_damage(damage, src)
		u.apply_slow(slow, SLOW_TIME)
	spring_visual()


## Sens du laser, à plat.
func _forward() -> Vector3:
	var z := global_transform.basis.z
	return Vector3(z.x, 0.0, z.z).normalized()


## Vrai si `u` est pris dans l'explosion : le souffle autour de la mine, ou la gerbe d'éclats le
## long du laser.
func _in_blast(u: Unit, at: Vector3, fwd: Vector3) -> bool:
	var rel := Vector2(u.global_position.x - at.x, u.global_position.z - at.z)
	if rel.length() <= blast_radius + u.radius:
		return true
	var dir := Vector2(fwd.x, fwd.z)
	var along := rel.dot(dir)
	return along >= 0.0 and along <= BEAM_LENGTH + u.radius \
		and absf(rel.dot(Vector2(-dir.y, dir.x))) <= BLAST_LANE + u.radius


func _blasted(u: Unit) -> bool:
	return u.team != team and u.kind != Unit.Kind.TOWER and u.kind != Unit.Kind.NEXUS and u.kind != Unit.Kind.WARD \
		and u.targetable and not u.invulnerable


## La mine disparaît dans son explosion (l'effet lui-même est diffusé à part).
func spring_visual() -> void:
	sprung = true
	visible = false
	queue_free()
