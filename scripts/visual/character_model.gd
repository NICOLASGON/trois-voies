class_name CharacterModel
extends Node3D
## Modèle 3D animé (packs KayKit, CC0) : charge le .glb, masque les accessoires inutiles,
## et enchaîne les animations selon l'état de l'unité (repos, course, attaque, mort…).
##
## Les animations sont désignées par rôle ; chaque rôle correspond à un nom d'animation du modèle :
##   idle, move, attack, death, et tout rôle d'action supplémentaire (cast, dodge, channel…).

const BLEND := 0.15

var scene_path := ""
var model_scale := 1.0
var keep: Array[String] = [] ## accessoires à garder visibles (les autres sont masqués)
var roles := {
	"idle": "Idle",
	"move": "Running_A",
	"attack": "1H_Melee_Attack_Chop",
	"death": "Death_A",
}

var player: AnimationPlayer
var skeleton: Skeleton3D
var _root: Node3D
var _action_left := 0.0
var _locked := false ## mort : plus de changement d'animation
var _moving := false
var _move_speed := 1.0


func _init(path := "", scale_factor := 1.0) -> void:
	scene_path = path
	model_scale = scale_factor


func _ready() -> void:
	var packed := load(scene_path) as PackedScene
	_root = packed.instantiate() as Node3D
	_root.scale = Vector3.ONE * model_scale
	add_child(_root)
	player = _root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	skeleton = _root.find_child("Skeleton3D", true, false) as Skeleton3D
	for mi in _root.find_children("*", "MeshInstance3D", true, false):
		if mi.get_parent() is BoneAttachment3D and not keep.has(String(mi.name)):
			mi.visible = false
	if player != null:
		for role in ["idle", "move"]:
			var anim_name: String = roles.get(role, "")
			if player.has_animation(anim_name):
				player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		_play(roles.idle, 0.0)
		# Désynchronise les unités identiques.
		player.seek(randf() * 1.5, true)


func _process(delta: float) -> void:
	if _locked or player == null:
		return
	if _action_left > 0.0:
		_action_left -= delta
		if _action_left > 0.0:
			return
	var wanted: String = roles.move if _moving else roles.idle
	if player.current_animation != wanted:
		_play(wanted, BLEND)
	player.speed_scale = _move_speed if _moving else 1.0


## Indique si l'unité se déplace ; `speed_ratio` accélère la course.
func set_moving(moving: bool, speed_ratio := 1.0) -> void:
	_moving = moving
	_move_speed = clampf(speed_ratio, 0.6, 1.8)


## Joue une action une fois. Si `duration` > 0, l'animation est accélérée pour tenir dans ce délai.
func play_action(role: String, duration := -1.0) -> void:
	if _locked or player == null:
		return
	var anim_name: String = roles.get(role, "")
	if not player.has_animation(anim_name):
		return
	var length := player.get_animation(anim_name).length
	var speed := 1.0
	if duration > 0.0 and length > duration:
		speed = length / duration
	_play(anim_name, 0.08, speed)
	_action_left = length / speed


## Joue une animation en boucle tant qu'on ne la remplace pas (ex. canalisation du rappel).
func play_channel(role: String) -> void:
	if _locked or player == null:
		return
	var anim_name: String = roles.get(role, "")
	if not player.has_animation(anim_name):
		return
	player.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
	_play(anim_name, BLEND)
	_action_left = INF


func stop_action() -> void:
	_action_left = 0.0


func play_death() -> void:
	if player == null:
		return
	_locked = true
	_play(roles.death, 0.1)


## Revient à l'état normal (réapparition).
func reset() -> void:
	_locked = false
	_action_left = 0.0
	if player != null:
		_play(roles.idle, 0.0)


func _play(anim_name: String, blend: float, speed := 1.0) -> void:
	if player == null or not player.has_animation(anim_name):
		return
	player.speed_scale = 1.0
	player.play(anim_name, blend, speed)


## Point d'accroche d'un os (ex. "handslot_r") pour y fixer une arme.
## S'il n'existe pas dans le modèle, il est créé sur l'os correspondant ("handslot.r").
func get_slot(slot_name: String) -> Node3D:
	var slot := _root.find_child(slot_name, true, false) as Node3D
	if slot == null and skeleton != null:
		var bone := slot_name.replace("_", ".")
		if skeleton.find_bone(bone) >= 0:
			var ba := BoneAttachment3D.new()
			ba.name = slot_name
			ba.bone_name = bone
			skeleton.add_child(ba)
			slot = ba
	return slot


## Fixe un modèle d'accessoire (gltf) sur un point d'accroche.
func attach_prop(slot_name: String, prop_path: String, xf := Transform3D.IDENTITY) -> Node3D:
	var slot := get_slot(slot_name)
	if slot == null:
		return null
	var prop := (load(prop_path) as PackedScene).instantiate() as Node3D
	prop.transform = xf
	slot.add_child(prop)
	return prop


## Teinte légère aux couleurs d'une équipe, appliquée par-dessus les textures.
func tint(color: Color, amount: float) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, amount)
	for mi in _root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = m
