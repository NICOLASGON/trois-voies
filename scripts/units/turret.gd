class_name Turret
extends Unit
## Tourelle automatique de l'Ingénieur. Immobile, durée de vie limitée.
## Comptée comme un sbire (les tours et les sbires ennemis la ciblent, elle rapporte un peu d'or).
## Priorité : héros ennemi qui frappe l'ingénieur ou un allié proche > cible de l'ingénieur > le plus proche.
## La version lourde (Canon d'artillerie) tire des obus qui touchent une zone.

var owner_hero: Hero
var heavy := false
var lifetime := 25.0
var splash_radius := 2.5

var _head: Node3D


## `hp`, `ad` et `life` viennent du rang du sort de l'Ingénieur (voir Engineer._place_turret).
func setup(hero: Hero, is_heavy: bool, hp_max: float, ad: float, life: float) -> void:
	owner_hero = hero
	heavy = is_heavy
	team = hero.team
	kind = Kind.MINION
	can_move = false
	ranged = true
	think_interval = 0.2
	if heavy:
		display_name = "Canon d'artillerie"
		max_hp = hp_max
		armor = 30.0
		attack_damage = ad
		attack_range = 10.0
		attack_speed = 0.5
		projectile_speed = 22.0
		lifetime = life
		radius = 1.1
		height = 2.2
		vision_radius = 12.0
		gold_value = 60
	else:
		display_name = "Tourelle"
		max_hp = hp_max
		armor = 15.0
		attack_damage = ad
		attack_range = 7.0
		attack_speed = 1.1
		projectile_speed = 36.0
		lifetime = life
		radius = 0.7
		height = 1.4
		vision_radius = 9.0
		gold_value = 15
	xp_value = 10


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if dead:
		return
	if simulated:
		lifetime -= delta
		if lifetime <= 0.0:
			expire()
			return
	# Chez un client, la cible vient de l'instantané (drapeau F_TARGET).
	if _head != null and is_instance_valid(target) and not target.dead:
		var d := target.global_position - global_position
		_head.rotation.y = lerp_angle(_head.rotation.y, atan2(d.x, d.z), minf(1.0, delta * 12.0))


func net_desc() -> Dictionary:
	return {"k": "turret", "owner": owner_hero.net_id if is_instance_valid(owner_hero) else 0, "heavy": heavy,
		"hp": max_hp, "ad": attack_damage, "life": lifetime}


## Fin de vie (ou remplacée) : disparaît sans rien rapporter à l'adversaire.
func expire() -> void:
	if dead:
		return
	gold_value = 0
	xp_value = 0
	Effects.burst(global_position + Vector3(0, 1, 0), Color(0.7, 0.7, 0.7), 1.2)
	die(null)


func _think() -> void:
	var reach := attack_range + radius
	# Protège l'ingénieur : héros ennemi qui vient de frapper un héros allié.
	var aggressor := Game.closest_unit(global_position, reach, func(u: Unit) -> bool:
		return _hostile(u) and u.kind == Kind.HERO and u.hero_aggression_until > Game.time)
	if aggressor != null:
		target = aggressor
		return
	if is_instance_valid(owner_hero) and not owner_hero.dead and owner_hero.is_valid_target(owner_hero.target) \
			and _hostile(owner_hero.target) and flat_distance(owner_hero.target) <= reach + owner_hero.target.radius:
		target = owner_hero.target
		return
	if is_valid_target(target) and flat_distance(target) <= reach + target.radius:
		return
	target = Game.closest_unit(global_position, reach, _hostile)


func _hostile(u: Unit) -> bool:
	return u.team != team and u.team != Game.NEUTRAL and u.targetable and not u.invulnerable and u.visible_to[team]


func _attack(t: Unit) -> void:
	attack_cooldown = 1.0 / get_attack_speed()
	_attack_anim()
	var src: Unit = owner_hero if is_instance_valid(owner_hero) else self
	var p := Projectile.spawn_homing(src, t, 0.0 if heavy else attack_damage, projectile_speed, _projectile_color())
	p.position = global_position + Vector3(0, height * 0.8, 0)
	if heavy:
		p.look = "orb"
		var dmg := attack_damage
		var my_team := team
		p.on_hit = func(hit: Unit) -> void:
			var center := hit.global_position
			Effects.explosion(center, splash_radius, Color(1.0, 0.55, 0.2))
			for u in Game.find_units(center, splash_radius, func(v: Unit) -> bool:
					return v.team != my_team and v.team != Game.NEUTRAL and v.targetable and not v.invulnerable):
				u.take_damage(dmg, src if is_instance_valid(src) else null)


func _projectile_color() -> Color:
	return Color(1.0, 0.6, 0.2)


func _attack_anim() -> void:
	NetEvents.anim(self, "attack", 0.0)
	if _head == null:
		return
	var tw := create_tween()
	tw.tween_property(_head, "scale", Vector3(1.0, 1.0, 0.8), 0.05)
	tw.tween_property(_head, "scale", Vector3.ONE, 0.15)


func _on_death() -> void:
	Game.unregister(self)
	_play_death_visual()


func _death_visual() -> void:
	Effects.burst(global_position + Vector3(0, 1, 0), Color(1.0, 0.6, 0.2), 1.5)
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(1.2, 0.05, 1.2), 0.3)
	if simulated:
		tw.tween_callback(queue_free)


func _build_visual() -> void:
	var team_c: Color = Game.TEAM_COLORS[team]
	var metal := Color(0.38, 0.38, 0.42)
	var wood := Color(0.45, 0.3, 0.16)
	var s := 1.6 if heavy else 1.0
	# Trépied
	for k in 3:
		var a := TAU * k / 3.0
		var leg := _add_mesh(Unit.box_mesh(Vector3(0.12, 1.0, 0.12) * s), wood, Vector3(cos(a) * 0.35, 0.45, sin(a) * 0.35) * s)
		leg.rotation = Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35)
	_add_mesh(Unit.cyl_mesh(0.45, 0.5, 0.15), team_c, Vector3(0, 0.95 * s, 0), 0.6).scale = Vector3.ONE * s
	# Tête orientable : boîtier + canon
	_head = Node3D.new()
	_head.position.y = 1.15 * s
	body.add_child(_head)
	_add_mesh(Unit.box_mesh(Vector3(0.6, 0.45, 0.7) * s), metal, Vector3.ZERO, 0.0, _head)
	var barrel := _add_mesh(Unit.cyl_mesh(0.1 * s * (1.8 if heavy else 1.0), 0.12 * s * (1.8 if heavy else 1.0), 0.9 * s), Color(0.2, 0.2, 0.22), Vector3(0, 0.05, 0.6) * s, 0.0, _head)
	barrel.rotation.x = PI / 2.0
	_add_mesh(Unit.sphere_mesh(0.09 * s), Color(1.0, 0.6, 0.2), Vector3(0, 0.3 * s, -0.2 * s), 3.0, _head)
