class_name LaserSight
extends Node3D
## Laser de visée du Sniper (Ligne de mire) : fin rayon rouge tendu de la bouche du fusil à la
## cible verrouillée, qui la suit tant que dure la visée. Le rayon s'arrête sur le premier héros
## adverse qui se met en travers : c'est lui que la balle frappera (voir Projectile.interceptable).
## Tout le monde le voit, même dans le brouillard : il trahit le tireur et prévient la cible.
## Si la cible disparaît dans le brouillard, le verrou tient : pour ceux qui ne la voient plus, le
## rayon reste pointé là où elle a été vue en dernier, sans révéler où elle est passée.
## Purement visuel ; lancé par SpellFx.laser_sight, arrêté par SpellFx.laser_stop ou à la fin de
## `duration`.

const HALF_WIDTH := 0.45 ## demi-largeur de la ligne de tir (comme la balle)

static var _active := {} ## identifiant de la cible -> LaserSight

var target: Unit
var source: Unit
var from := Vector3.ZERO ## origine de repli, quand le tireur n'est pas vu d'ici
var offset := Vector3.ZERO ## bouche du fusil dans le repère du corps du tireur
var color := Color(1.0, 0.15, 0.1)
var duration := 1.5

var _left := 0.0
var _core: MeshInstance3D
var _halo: MeshInstance3D
var _dot: MeshInstance3D
var _ring: MeshInstance3D
var _light: OmniLight3D
var _seen_at := Vector3.INF ## dernier point où la cible visée a été vue d'ici


static func start(tgt: Unit, src: Unit, origin: Vector3, muzzle: Vector3, col: Color, time: float) -> void:
	stop(tgt)
	if not is_instance_valid(tgt) or Game.fx_root == null:
		return
	var l := LaserSight.new()
	l.target = tgt
	l.source = src
	l.from = origin
	l.offset = muzzle
	l.color = col
	l.duration = time
	FogOfWar.always_show(l)
	Game.fx_root.add_child(l)
	_active[tgt.get_instance_id()] = l


static func stop(tgt: Unit) -> void:
	if not is_instance_valid(tgt):
		return
	var l: Variant = _active.get(tgt.get_instance_id())
	_active.erase(tgt.get_instance_id())
	if is_instance_valid(l):
		(l as LaserSight).queue_free()


func _ready() -> void:
	_left = duration
	_core = _beam(Effects._glow(color.lerp(Color(1, 1, 1), 0.35), 0.95, 3.0))
	_halo = _beam(Effects._glow(color, 0.3, 2.0))
	_dot = MeshInstance3D.new()
	_dot.mesh = Unit.sphere_mesh(0.16)
	_dot.material_override = Effects._glow(color.lerp(Color(1, 1, 1), 0.25), 0.95, 3.2)
	_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dot)
	_ring = MeshInstance3D.new()
	_ring.mesh = Effects._torus()
	_ring.material_override = Effects._glow(color, 0.8, 2.2)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_light = TeleportFx.light(color, 3.0, 1.6)
	add_child(_light)
	_place()


func _beam(mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Unit.cyl_mesh(1.0, 1.0, 1.0, 6)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _exit_tree() -> void:
	if is_instance_valid(target) and _active.get(target.get_instance_id()) == self:
		_active.erase(target.get_instance_id())


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 or not is_instance_valid(target) or target.dead:
		queue_free()
		return
	_place()


## Bouche du fusil : sur le tireur s'il est vu d'ici, sinon au point annoncé par l'hôte.
func _origin() -> Vector3:
	if is_instance_valid(source) and not source.fog_hidden and source.body != null:
		return source.body.global_transform * offset
	return from


func _place() -> void:
	var a := _origin()
	var hit: Unit = target
	if is_instance_valid(source):
		var blocker := Projectile.first_hero_between(a, target.global_position, source.team, target, HALF_WIDTH)
		if blocker != null and not blocker.fog_hidden:
			hit = blocker
	var ground := hit.global_position
	if hit == target:
		if not target.fog_hidden or _seen_at == Vector3.INF:
			_seen_at = ground
		ground = _seen_at
	var b := ground + Vector3(0, hit.height * 0.55, 0)
	var span := b - a
	var length := span.length()
	if length < 0.05:
		return
	# Le rayon s'épaissit et palpite quand le tir approche.
	var urgency := 1.0 - clampf(_left / maxf(duration, 0.01), 0.0, 1.0)
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 1000.0 * (10.0 + 30.0 * urgency))
	var w := (0.018 + 0.03 * urgency) * pulse
	var orient := Basis(Quaternion(Vector3.UP, span / length)) if absf(span.y / length) < 0.999 else Basis()
	var mid := a + span * 0.5
	_core.global_transform = Transform3D(orient * Basis.from_scale(Vector3(w, length, w)), mid)
	_halo.global_transform = Transform3D(orient * Basis.from_scale(Vector3(w * 3.5, length, w * 3.5)), mid)
	_dot.global_position = b
	_dot.scale = Vector3.ONE * (0.8 + 0.8 * urgency) * pulse
	_light.global_position = b
	var r := (hit.radius + 0.5) * (1.25 - 0.45 * urgency)
	_ring.global_transform = Transform3D(Basis.from_scale(Vector3(r, 0.25, r)), Vector3(ground.x, 0.14, ground.z))
