class_name RecallFx
extends Node3D
## Canalisation du rappel, autour du héros : un cercle runique s'inscrit au sol dans le sens
## des aiguilles d'une montre (c'est la jauge du rappel), un rideau de lumière monte du tracé,
## des lucioles s'élèvent et une colonne de lumière s'intensifie jusqu'au départ.
## L'effet suit le brouillard de guerre : il n'est montré que si le joueur voit le héros.

const RADIUS := 2.6 ## rayon du grand anneau du cercle
const INTRO := 0.35 ## apparition en fondu

var hero: Hero = null
var tint := Color.WHITE

var _circle: MeshInstance3D
var _curtain: MeshInstance3D
var _core: MeshInstance3D
var _motes: GPUParticles3D
var _light: OmniLight3D
var _age := 0.0
var _ended := false


func _init(h: Hero = null) -> void:
	hero = h
	if h != null:
		tint = Game.TEAM_COLORS[h.team]


func _ready() -> void:
	var bright := TeleportFx.glow_color(tint, 0.2)
	_circle = TeleportFx.circle(RADIUS, tint)
	add_child(_circle)
	_curtain = TeleportFx.beam(RADIUS, 1.5, bright, 0.0)
	add_child(_curtain)
	_core = TeleportFx.beam(1.0, 9.0, bright, 0.0)
	(_core.material_override as ShaderMaterial).set_shader_parameter("streaks", 0.55)
	(_core.material_override as ShaderMaterial).set_shader_parameter("top_fade", 1.2)
	add_child(_core)
	_motes = TeleportFx.particles(56, 1.7, bright, 0.26)
	var pm := _motes.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = RADIUS * 0.95
	pm.emission_ring_inner_radius = 0.5
	pm.emission_ring_height = 0.1
	pm.direction = Vector3.UP
	pm.spread = 8.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0, 1.4, 0)
	pm.radial_accel_min = -1.6
	pm.radial_accel_max = -0.4
	pm.tangential_accel_min = 0.6
	pm.tangential_accel_max = 1.6
	_motes.position.y = 0.15
	_motes.amount_ratio = 0.3
	add_child(_motes)
	_light = TeleportFx.light(bright, 7.0, 0.0)
	add_child(_light)
	_apply()


func _process(delta: float) -> void:
	if _ended or hero == null:
		return
	_age += delta
	visible = not hero.fog_hidden
	_apply()


func _apply() -> void:
	var p := clampf(1.0 - hero.recall_left / Hero.RECALL_TIME, 0.0, 1.0)
	var intro := clampf(_age / INTRO, 0.0, 1.0)
	# Dernier souffle avant le départ : tout s'embrase.
	var surge := smoothstep(0.88, 1.0, p)
	var cm := _circle.material_override as ShaderMaterial
	cm.set_shader_parameter("progress", p)
	cm.set_shader_parameter("fade", intro)
	cm.set_shader_parameter("flash", surge * 0.6)
	var h := lerpf(1.2, 3.4, p)
	_curtain.scale.y = h
	_curtain.position.y = h * 0.5 + 0.05
	var wm := _curtain.material_override as ShaderMaterial
	wm.set_shader_parameter("progress", p)
	wm.set_shader_parameter("intensity", intro * (0.2 + 0.3 * p + 0.3 * surge))
	(_core.material_override as ShaderMaterial).set_shader_parameter("intensity", intro * (0.04 + 0.32 * p * p + 0.7 * surge))
	_core.scale.x = lerpf(1.25, 0.95, p)
	_core.scale.z = _core.scale.x
	_motes.amount_ratio = 0.3 + 0.7 * p
	_motes.speed_scale = 0.8 + 0.9 * p
	_light.light_energy = intro * (0.3 + 2.4 * p + 3.0 * surge)


## Détache l'effet du héros (qui va bouger ou disparaître) pour le laisser s'éteindre sur place.
func _release(lifetime: float) -> void:
	_ended = true
	if is_inside_tree() and Game.fx_root != null and get_parent() != Game.fx_root:
		reparent(Game.fx_root, true)
	_motes.emitting = false
	var tw := create_tween()
	tw.tween_interval(lifetime)
	tw.tween_callback(queue_free)


func _fade_beams(duration: float) -> void:
	var tw := create_tween().set_parallel(true)
	for mi: MeshInstance3D in [_curtain, _core]:
		var from: float = (mi.material_override as ShaderMaterial).get_shader_parameter("intensity")
		TeleportFx.tween_param(tw, mi.material_override, "intensity", from, 0.0, duration)
	tw.tween_property(_light, "light_energy", 0.0, duration)


## Rappel abouti : le cercle s'embrase puis se referme sur le point de départ.
func complete() -> void:
	if _ended:
		return
	_release(1.8)
	_fade_beams(0.25)
	var cm := _circle.material_override as ShaderMaterial
	cm.set_shader_parameter("progress", 1.0)
	cm.set_shader_parameter("flash", 0.8)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_circle, "scale", Vector3.ONE * 0.12, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	TeleportFx.tween_param(tw, cm, "fade", 1.0, 0.0, 0.2).set_delay(0.24)


## Rappel interrompu : le tracé grésille, se morcelle et s'éteint, quelques braises retombent.
func fizzle() -> void:
	if _ended:
		return
	var p := clampf(1.0 - hero.recall_left / Hero.RECALL_TIME, 0.0, 1.0)
	_release(1.8)
	_fade_beams(0.22)
	var cm := _circle.material_override as ShaderMaterial
	var tw := create_tween().set_parallel(true)
	TeleportFx.tween_param(tw, cm, "fizzle", 0.0, 0.95, 0.45)
	TeleportFx.tween_param(tw, cm, "fade", 1.0, 0.0, 0.5).set_ease(Tween.EASE_IN)
	# Braises grises et pâles, d'autant plus nombreuses que le tracé était avancé.
	var ember := tint.lerp(Color(0.75, 0.75, 0.8), 0.55)
	var e := TeleportFx.sparks(self, Vector3(0, 0.3, 0), ember, 10 + int(18.0 * p), 4.5, 0.7, Vector3.UP, 80.0, Vector3(0, -7.0, 0), 0.17)
	(e.process_material as ParticleProcessMaterial).emission_sphere_radius = RADIUS * 0.8
