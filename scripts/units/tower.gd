class_name Tower
extends Unit
## Tour de défense. Invulnérable tant que la tour précédente de sa voie est debout.
## Priorité : héros ennemi qui attaque un héros allié > sbires > héros.

var lane := "mid"
var tier := 1
var requires: Tower = null

var _crystal: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D


func setup(t: int, lane_name: String, tier_n: int, previous: Tower) -> void:
	team = t
	lane = lane_name
	tier = tier_n
	requires = previous
	kind = Kind.TOWER
	display_name = "Tour"
	can_move = false
	max_hp = 3000.0 if tier == 1 else 3500.0
	armor = 20.0
	attack_damage = 160.0
	attack_range = 9.0
	attack_speed = 0.85
	ranged = true
	projectile_speed = 34.0
	radius = 1.5
	height = 7.4
	think_interval = 0.2
	vision_radius = 12.0


func _ready() -> void:
	super._ready()
	Game.towers.append(self)


func _think() -> void:
	invulnerable = requires != null and is_instance_valid(requires) and not requires.dead
	var reach := attack_range + radius
	var aggressor := Game.closest_unit(global_position, reach, func(u: Unit) -> bool:
		return _hostile(u) and u.kind == Kind.HERO and u.hero_aggression_until > Game.time)
	if aggressor != null:
		target = aggressor
		return
	if is_valid_target(target) and flat_distance(target) <= reach + target.radius:
		return
	target = Game.closest_unit(global_position, reach, func(u: Unit) -> bool:
		return _hostile(u) and u.kind == Kind.MINION)
	if target == null:
		target = Game.closest_unit(global_position, reach, _hostile)


func _hostile(u: Unit) -> bool:
	return u.team != team and u.team != Game.NEUTRAL and u.targetable and not u.invulnerable and u.visible_to[team]


func _process(_delta: float) -> void:
	if dead or _ring == null:
		return
	var p := Game.local_hero
	var show := p != null and not p.dead and p.flat_distance(self) < attack_range + radius + 6.0
	_ring.visible = show
	if show:
		var aimed := target == p
		_ring_mat.albedo_color = Color(1, 0.2, 0.15, 0.8) if aimed else (Color(1, 0.4, 0.3, 0.45) if team != p.team else Color(0.4, 0.7, 1.0, 0.35))


func _attack_anim() -> void:
	NetEvents.anim(self, "attack", 0.0)
	if _crystal == null:
		return
	var tw := create_tween()
	tw.tween_property(_crystal, "scale", Vector3.ONE * 1.4, 0.06)
	tw.tween_property(_crystal, "scale", Vector3.ONE, 0.2)


func _on_death() -> void:
	# La tour reste sur place, en ruine.
	Game.unregister(self)
	_play_death_visual()


func _death_visual() -> void:
	_ring.visible = false
	_crystal.visible = false
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(1.1, 0.25, 1.1), 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	Effects.burst(global_position + Vector3(0, 3, 0), Game.TEAM_COLORS[team], 4.0)


func _build_visual() -> void:
	var c: Color = Game.TEAM_COLORS[team]
	var building := (load("res://assets/buildings/building_tower_A_%s.gltf" % ("blue" if team == Game.BLUE else "red")) as PackedScene).instantiate() as Node3D
	building.scale = Vector3.ONE * 3.0
	body.add_child(building)
	_crystal = _add_mesh(Unit.sphere_mesh(0.45), c, Vector3(0, 7.3, 0), 3.0)
	# Cercle de portée (visible quand le joueur approche)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.0
	torus.rings = 64
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var r := attack_range + radius
	_ring.scale = Vector3(r, 0.05, r)
	_ring.position.y = 0.15
	_ring.visible = false
	add_child(_ring)
