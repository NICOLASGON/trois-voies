class_name SiegeMinion
extends Minion
## Catapulte : super-sbire, comme dans DotA. Construite par l'atelier de siège de sa voie : une
## vague sur trois en compte une, tant que l'atelier est debout (voir Main._physics_process).
## Lente, résistante, portée supérieure à celle des tours ; ses rochers écrasent les bâtiments.
## Modèle : Kenney Castle Kit (CC0), bras et roues animés.

const STRUCTURE_MULT := 2.5 ## dégâts contre les tours et le donjon
const MODEL_SCALE := 2.4
## Le bas des roues du modèle descend à -0,149 sous sa base : on le remonte d'autant.
const WHEEL_LIFT := 0.149 * MODEL_SCALE

var _rig: Node3D
var _arm: Node3D
var _wheels: Array[Node3D] = []


func setup_siege(t: int, lane_name: String) -> void:
	setup(t, lane_name, false)
	display_name = "Catapulte"
	visual_scale = 1.0
	max_hp = 1100.0
	armor = 10.0
	attack_damage = 55.0
	attack_range = 9.5
	attack_speed = 0.4
	ranged = true
	projectile_speed = 20.0
	move_speed = 3.6
	gold_value = 70
	xp_value = 80
	radius = 1.2
	height = 2.8
	vision_radius = 11.0
	Game.scale_creep(self, "minion")


func net_desc() -> Dictionary:
	return {"k": "siege", "team": team, "lane": lane}


func _modify_damage_dealt(victim: Unit, amount: float, _dkind: DamageKind) -> float:
	if victim.kind == Kind.TOWER or victim.kind == Kind.NEXUS:
		return amount * STRUCTURE_MULT
	return amount


func _attack(t: Unit) -> void:
	attack_cooldown = 1.0 / get_attack_speed()
	_attack_anim()
	var p := Projectile.spawn_homing(self, t, get_attack_damage(), projectile_speed, Color(0.42, 0.37, 0.32))
	p.is_attack = true
	p.look = "orb"
	p.scale_factor = 1.3
	p.position = global_position + Vector3(0, height, 0)


func _attack_anim() -> void:
	NetEvents.anim(self, "attack", 0.0)
	if _arm == null:
		return
	# Le bras bascule vers l'avant (lancer), puis revient lentement en position armée.
	var tw := create_tween()
	tw.tween_property(_arm, "rotation:z", -1.5, 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(_arm, "rotation:z", 0.0, 0.7).set_trans(Tween.TRANS_SINE)


func _process(delta: float) -> void:
	if dead or _wheels.is_empty():
		return
	# Roues : rotation proportionnelle à la vitesse réelle (rayon 0,2 avant mise à l'échelle).
	var spin := velocity.length() * delta / (0.2 * MODEL_SCALE)
	if spin > 0.0:
		for w in _wheels:
			w.rotation.z -= spin


func _death_visual() -> void:
	Effects.burst(global_position + Vector3(0, 1.2, 0), Color(0.55, 0.4, 0.25), 2.0)
	if _rig != null:
		_rig.visible = false
	var wreck := (load("res://assets/siege/siege-catapult-demolished.glb") as PackedScene).instantiate() as Node3D
	wreck.scale = Vector3.ONE * MODEL_SCALE
	wreck.rotation.y = -PI / 2.0
	body.add_child(wreck)
	var tw := create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(body, "position:y", -1.5, 0.8)
	if simulated:
		tw.tween_callback(queue_free)


func _build_visual() -> void:
	# Le modèle avance selon son axe X : on le tourne pour qu'il regarde l'axe Z de l'unité.
	_rig = (load("res://assets/siege/siege-catapult.glb") as PackedScene).instantiate() as Node3D
	_rig.scale = Vector3.ONE * MODEL_SCALE
	_rig.rotation.y = -PI / 2.0
	_rig.position.y = WHEEL_LIFT
	body.add_child(_rig)
	for n in _rig.find_children("*", "Node3D", true, false):
		if n.name == "catapult":
			_arm = n
		elif String(n.name).begins_with("wheel"):
			_wheels.append(n)
	# Couleur d'équipe : anneau au sol et fanion sur le châssis.
	var c: Color = Game.TEAM_COLORS[team]
	var ring := TorusMesh.new()
	ring.inner_radius = 1.25
	ring.outer_radius = 1.35
	_add_mesh(ring, c.darkened(0.3), Vector3(0, 0.05, 0), 0.0).scale = Vector3(1, 0.3, 1)
	_add_mesh(Unit.cyl_mesh(0.04, 0.04, 1.6), Color(0.35, 0.24, 0.14), Vector3(0.75, 1.9 + WHEEL_LIFT, -0.9))
	_add_mesh(Unit.box_mesh(Vector3(0.05, 0.45, 0.6)), c, Vector3(0.75, 2.45 + WHEEL_LIFT, -0.6), 0.3)
