class_name Nexus
extends Unit
## Donjon : cœur de la base (le « nexus » des MOBA). Attaquable dès qu'une des trois tours du donjon
## de son équipe est tombée. Sa destruction met fin à la partie.

var guards: Array[Tower] = []
var _keep: Node3D


func setup(t: int) -> void:
	team = t
	kind = Kind.NEXUS
	display_name = "Donjon"
	can_move = false
	max_hp = 5500.0
	armor = 20.0
	attack_damage = 0.0
	attack_range = 0.0
	radius = 3.2
	height = 14.0
	vision_radius = 14.0
	true_sight = 14.0
	hp_regen = 4.0
	think_interval = 0.3


func _ready() -> void:
	super._ready()
	Game.nexuses.append(self)


func _think() -> void:
	invulnerable = guards.all(func(g: Tower) -> bool: return is_instance_valid(g) and not g.dead)


func _process_combat(_delta: float) -> void:
	pass


func _on_death() -> void:
	Game.unregister(self)
	_play_death_visual()


## Le donjon s'effondre.
func _death_visual() -> void:
	Effects.burst(global_position + Vector3(0, 6, 0), Game.TEAM_COLORS[team], 12.0)
	var tw := create_tween()
	tw.tween_property(body, "scale", Vector3(1.15, 0.3, 1.15), 1.2).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(body, "rotation:z", 0.08, 1.2)


func _build_visual() -> void:
	_keep = (load("res://assets/buildings/building_castle_%s.gltf" % ("blue" if team == Game.BLUE else "red")) as PackedScene).instantiate() as Node3D
	_keep.scale = Vector3.ONE * 3.4
	# Le donjon fait face au centre de la carte.
	_keep.rotation.y = PI * 0.75 if team == Game.BLUE else -PI * 0.25
	body.add_child(_keep)
