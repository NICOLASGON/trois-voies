class_name Minion
extends Unit
## Sbire : suit sa voie et attaque le premier ennemi qui passe à portée.

const AGGRO_RANGE := 8.0
const LEASH := 12.0
const HERO_CHASE := 6.0  ## distance maximale parcourue à la poursuite d'un héros
const HERO_IGNORE := 2.0 ## secondes sans viser de héros après en avoir lâché un
const DRAW_RADIUS := 9.0 ## un héros qui frappe un héros attire les sbires adverses dans ce rayon
const DRAW_TIME := 2.0 ## durée pendant laquelle les sbires attirés s'acharnent sur lui

var lane := "mid"
var path: Array[Vector3] = []
var waypoint := 0
var is_caster := false
var _chase_from := Vector3.ZERO
var _ignore_heroes_until := 0.0
var _drawn_until := -1.0 ## attiré par un héros (voir draw_aggro) : on ne le lâche pas avant


func setup(t: int, lane_name: String, caster: bool) -> void:
	team = t
	lane = lane_name
	path = Game.lane_path(lane, team)
	# La voie s'arrête au seuil de la base ennemie, hors de portée d'aggro du donjon :
	# on prolonge jusqu'à lui pour que la vague (et les bots qui la suivent) aille l'attaquer.
	path.append(Game.NEXUS_POS[1 - team])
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


## Attirer les sbires (DotA) : un héros qui frappe d'une attaque de base un héros ennemi retourne
## contre lui les sbires de ce héros qui sont à proximité. Sert à rééquilibrer la voie.
static func draw_aggro(attacker: Unit) -> void:
	for u in Game.find_units(attacker.global_position, DRAW_RADIUS, func(v: Unit) -> bool:
			return v is Minion and v.team != attacker.team and v.team != Game.NEUTRAL and not v.dead):
		var m := u as Minion
		if not m._can_aggro(attacker):
			continue
		if m.target != attacker:
			m._chase_from = m.global_position
		m.target = attacker
		m._drawn_until = Game.time + DRAW_TIME


func _think() -> void:
	if Game.time < _drawn_until and is_valid_target(target) and target.kind == Kind.HERO:
		if flat_distance(target) <= LEASH:
			return # attiré : il poursuit le héros jusqu'à la fin de DRAW_TIME
		target = null
	if is_valid_target(target):
		if target.kind == Kind.HERO:
			# Un héros n'est qu'une cible par défaut : dès qu'un sbire ou un bâtiment est à portée,
			# on y retourne ; un héros qui fuit est lâché vite, et la vague reprend sa voie.
			var other := Game.closest_unit(global_position, AGGRO_RANGE, _can_aggro_non_hero)
			if other != null:
				target = other
			elif flat_distance(target) > AGGRO_RANGE + target.radius or flat_dist_to(_chase_from) > HERO_CHASE:
				target = null
				_ignore_heroes_until = Game.time + HERO_IGNORE
		elif flat_distance(target) > LEASH:
			target = null
	if not is_valid_target(target):
		target = Game.closest_unit(global_position, AGGRO_RANGE, _can_aggro_non_hero)
		if target == null and Game.time >= _ignore_heroes_until:
			target = Game.closest_unit(global_position, AGGRO_RANGE, _can_aggro)
			if target != null:
				_chase_from = global_position
	if target == null:
		_follow_lane()


func _can_aggro(u: Unit) -> bool:
	return u.team != team and u.team != Game.NEUTRAL and u.targetable and not u.invulnerable and u.visible_to[team]


func _can_aggro_non_hero(u: Unit) -> bool:
	return u.kind != Kind.HERO and _can_aggro(u)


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
