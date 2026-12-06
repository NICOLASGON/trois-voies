class_name Minion
extends Unit
## Sbire : suit sa voie et attaque le premier ennemi qui passe à portée.

const AGGRO_RANGE := 8.0
const LEASH := 12.0

var lane := "mid"
var path: Array[Vector3] = []
var waypoint := 0
var is_caster := false


func setup(t: int, lane_name: String, caster: bool) -> void:
	team = t
	lane = lane_name
	path = Game.lane_path(lane, team)
	is_caster = caster
	kind = Kind.MINION
	think_interval = 0.3
	vision_radius = 9.0
	move_speed = 4.6
	height = 1.55
	if caster:
		display_name = "Sbire lanceur"
		max_hp = 300.0
		attack_damage = 24.0
		attack_range = 5.0
		attack_speed = 0.75
		ranged = true
		gold_value = 16
		xp_value = 28
		radius = 0.45
	else:
		display_name = "Sbire de mêlée"
		max_hp = 460.0
		attack_damage = 13.0
		attack_range = 0.9
		attack_speed = 1.1
		gold_value = 21
		xp_value = 33
		radius = 0.5
	Game.scale_creep(self, "minion")
	apply_character_scale()


func _think() -> void:
	if target != null and is_valid_target(target) and flat_distance(target) > LEASH:
		target = null
	if not is_valid_target(target):
		target = Game.closest_unit(global_position, AGGRO_RANGE, _can_aggro)
	if target == null:
		_follow_lane()


func _can_aggro(u: Unit) -> bool:
	return u.team != team and u.team != Game.NEUTRAL and u.targetable and not u.invulnerable and u.visible_to[team]


func _follow_lane() -> void:
	while waypoint < path.size() - 1 and flat_dist_to(path[waypoint]) < 3.0:
		waypoint += 1
	var goal := path[waypoint]
	if not moving or move_goal.distance_to(goal) > 0.5:
		_set_move(goal)


func net_desc() -> Dictionary:
	return {"k": "minion", "team": team, "lane": lane, "caster": is_caster}


## Avancement le long de la voie (utile pour savoir où se trouve le front).
func progress() -> float:
	if waypoint == 0:
		return 0.0
	var a := path[waypoint - 1]
	var b := path[waypoint]
	var seg := a.distance_to(b)
	return waypoint - 1 + clampf(1.0 - flat_dist_to(b) / seg, 0.0, 1.0)


func _build_visual() -> void:
	var c: Color = Game.TEAM_COLORS[team]
	if is_caster:
		model = CharacterModel.new("res://assets/characters/Skeleton_Mage.glb", 0.6)
		model.keep.assign(["Skeleton_Mage_Hat"])
		model.roles = {"idle": "Idle", "move": "Running_A", "attack": "Spellcast_Shoot", "death": "Death_C_Skeletons"}
	else:
		model = CharacterModel.new("res://assets/characters/Skeleton_Minion.glb", 0.66)
		model.roles = {"idle": "Idle", "move": "Running_A", "attack": "1H_Melee_Attack_Chop", "death": "Death_C_Skeletons"}
	body.add_child(model)
	model.attach_prop("handslot_r", "res://assets/props/staff.gltf" if is_caster else "res://assets/props/sword_1handed.gltf")
	# Pas de teinte d'équipe sur le modèle : fin anneau sombre au sol + couleur de la barre de vie.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.51
	ring.outer_radius = 0.55
	_add_mesh(ring, c.darkened(0.5), Vector3(0, 0.05, 0), 0.0).scale = Vector3(1, 0.3, 1)
