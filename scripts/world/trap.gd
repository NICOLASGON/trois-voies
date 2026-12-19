class_name Trap
extends Node3D
## Piège posé au sol par l'Ingénieur. Invisible pour l'équipe adverse ; s'arme après un court délai,
## puis se déclenche sur le premier héros ou monstre ennemi qui marche dessus : dégâts et immobilisation.
## Les sbires ne le déclenchent pas.
## En réseau, seule l'équipe qui l'a posé en reçoit l'apparition ; son déclenchement est montré à
## tous ceux qui voient l'endroit (copies visuelles : spawn_visual, spring_visual).

const ARM_TIME := 1.0
const TRIGGER_RADIUS := 1.2

var owner_hero: Hero
var team := 0
var damage := 60.0
var root_duration := 1.5
var lifetime := 60.0

var sprung := false
var net_tid := 0 ## identifiant réseau (hôte)
var visual_only := false ## copie d'un client : ni armement ni déclenchement
var trigger_radius := TRIGGER_RADIUS

var _armed_in := ARM_TIME
var _jaws: Array[MeshInstance3D] = []


static func spawn(hero: Hero, pos: Vector3, dmg: float, root_s: float) -> Trap:
	var t := Trap.new()
	t.owner_hero = hero
	t.team = hero.team
	t.damage = dmg
	t.root_duration = root_s
	t.position = Vector3(pos.x, 0.0, pos.z)
	Game.fx_root.add_child(t)
	NetEvents.trap(t)
	return t


## Copie visuelle d'un piège (client) : posée au sol, sans règle.
static func spawn_visual(pos: Vector3, team_id: int) -> Trap:
	var t := Trap.new()
	t.visual_only = true
	t.team = team_id
	t.lifetime = 120.0
	t.position = Vector3(pos.x, 0.0, pos.z)
	Game.fx_root.add_child(t)
	return t


## Sorte de piège annoncée aux clients (voir NetWorld) : "" pour le piège à ressort.
func net_kind() -> String:
	return ""


func _ready() -> void:
	add_to_group("traps")
	_build()
	_update_visibility()


## Visuel du piège (surchargé par les autres sortes de pièges).
func _build() -> void:
	var metal := Unit.make_mat(Color(0.45, 0.45, 0.5))
	var plate := MeshInstance3D.new()
	plate.mesh = Unit.cyl_mesh(0.7, 0.75, 0.08, 20)
	plate.material_override = metal
	plate.position.y = 0.05
	add_child(plate)
	for side in [-1.0, 1.0]:
		var jaw := MeshInstance3D.new()
		jaw.mesh = Unit.box_mesh(Vector3(1.3, 0.25, 0.06))
		jaw.material_override = metal
		jaw.position = Vector3(0, 0.15, side * 0.55)
		add_child(jaw)
		_jaws.append(jaw)
	var light := MeshInstance3D.new()
	light.mesh = Unit.sphere_mesh(0.1)
	light.material_override = Unit.make_mat(Game.TEAM_COLORS[team], 3.0)
	light.position.y = 0.15
	add_child(light)


func _update_visibility() -> void:
	visible = Game.local_hero == null or Game.local_team == team


func _physics_process(delta: float) -> void:
	if visual_only:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	if _armed_in > 0.0:
		_armed_in -= delta
		return
	var victim := _find_victim()
	if victim != null:
		_spring(victim)


## Unité qui déclenche le piège à cet instant, ou null (surchargé par les autres sortes de pièges).
func _find_victim() -> Unit:
	return Game.closest_unit(global_position, trigger_radius, _triggers)


func _triggers(u: Unit) -> bool:
	return u.team != team and (u.kind == Unit.Kind.HERO or u.kind == Unit.Kind.MONSTER) and u.targetable and not u.invulnerable


func _spring(victim: Unit) -> void:
	set_physics_process(false)
	sprung = true
	NetEvents.trap_spring(self)
	victim.take_damage(damage, owner_hero if is_instance_valid(owner_hero) else null)
	victim.apply_root(root_duration)
	Effects.burst(victim.global_position + Vector3(0, 0.6, 0), Color(0.8, 0.8, 0.85), 1.2)
	spring_visual()


## Mâchoires qui se referment, puis le piège disparaît (visuel seulement).
func spring_visual() -> void:
	sprung = true
	visible = true
	Sfx.at("spring", global_position)
	var tw := create_tween().set_parallel(true)
	for jaw in _jaws:
		tw.tween_property(jaw, "position:z", 0.0, 0.08)
		tw.tween_property(jaw, "rotation:x", 0.0, 0.08)
	tw.chain().tween_interval(root_duration)
	tw.chain().tween_callback(queue_free)
