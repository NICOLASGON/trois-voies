class_name Workshop
extends Tower
## Atelier de siège : construit les catapultes (super-sbires) de sa voie. Un par voie et par base.
## Ne tire pas. Invulnérable tant que la tour de la porte de sa voie est debout ; une fois l'atelier
## détruit, son équipe n'envoie plus de catapultes sur cette voie (voir Main._physics_process).
## C'est une Tower de tier 4 : bâtiment pour les règles (ciblage, or, obstacle), jamais tour de
## front pour les bots (ils prennent la tour vivante de plus petit tier).

const TIER := 4

var yaw_deg := 0.0 ## orientation du bâtiment (la catapulte garée est devant, côté rue)


func setup(t: int, lane_name: String, _tier_n: int, previous: Tower) -> void:
	super.setup(t, lane_name, TIER, previous)
	display_name = "Atelier de siège"
	max_hp = 2500.0
	armor = 15.0
	attack_damage = 0.0
	attack_range = 0.0
	attack_speed = 0.0
	radius = 2.6
	height = 5.0
	vision_radius = 8.0


func _think() -> void:
	invulnerable = requires != null and is_instance_valid(requires) and not requires.dead
	target = null


func _process_combat(_delta: float) -> void:
	pass


func _death_visual() -> void:
	Effects.burst(global_position + Vector3(0, 2.5, 0), Game.TEAM_COLORS[team], 4.0)
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(1.1, 0.3, 1.1), 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


func _build_visual() -> void:
	var color := "blue" if team == Game.BLUE else "red"
	var pivot := Node3D.new()
	pivot.rotation.y = deg_to_rad(yaw_deg)
	body.add_child(pivot)
	var forge := (load("res://assets/buildings/building_blacksmith_%s.gltf" % color) as PackedScene).instantiate() as Node3D
	forge.scale = Vector3.ONE * 3.5
	pivot.add_child(forge)
	# Une catapulte en construction, garée devant la forge.
	var cata := (load("res://assets/siege/siege-catapult.glb") as PackedScene).instantiate() as Node3D
	cata.scale = Vector3.ONE * 1.7
	cata.position = Vector3(0.0, 0.0, 3.6)
	pivot.add_child(cata)
