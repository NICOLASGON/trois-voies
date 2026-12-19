class_name CharacterModel
extends Node3D
## Modèle 3D animé (packs KayKit, CC0) : charge le .glb, masque les accessoires inutiles,
## et enchaîne les animations selon l'état de l'unité (repos, course, attaque, mort…).
##
## Les animations sont désignées par rôle ; chaque rôle correspond à un nom d'animation du modèle :
##   idle, move, attack, death, et tout rôle d'action supplémentaire (cast, dodge, channel…).

const BLEND := 0.15
## Modèle dont on emprunte les animations quand le modèle chargé n'en fournit pas
## (personnages KayKit Mystery Monthly : même squelette que les Adventurers, sans animations de combat).
const DEFAULT_ANIM_SOURCE := "res://assets/characters/Knight.glb"

## Bibliothèques empruntées déjà converties, par source et squelette cible.
static var _borrowed := {}

var scene_path := ""
var anim_source := "" ## source d'animations imposée ; vide = DEFAULT_ANIM_SOURCE si le modèle n'a pas d'animations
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
	_borrow_animations()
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
## `blend` : durée du fondu depuis l'animation en cours (0 : coupe franche).
func play_action(role: String, duration := -1.0, blend := 0.08) -> void:
	if _locked or player == null:
		return
	var anim_name: String = roles.get(role, "")
	if not player.has_animation(anim_name):
		return
	var length := player.get_animation(anim_name).length
	var speed := 1.0
	if duration > 0.0 and length > duration:
		speed = length / duration
	_play(anim_name, blend, speed)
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


## Ajoute au modèle les animations d'un autre modèle KayKit (celles qu'il n'a pas déjà).
func _borrow_animations() -> void:
	if skeleton == null:
		return
	var source := anim_source
	if source == "":
		if player != null and not player.get_animation_list().is_empty():
			return
		source = DEFAULT_ANIM_SOURCE
	if player == null:
		player = AnimationPlayer.new()
		player.name = "AnimationPlayer"
		_root.add_child(player)
	var target_path := String(player.get_node(player.root_node).get_path_to(skeleton))
	var key := "%s|%s|%d" % [source, target_path, skeleton.get_bone_count()]
	if not _borrowed.has(key):
		_borrowed[key] = _convert_library(source, target_path)
	var borrowed: AnimationLibrary = _borrowed[key]
	if borrowed == null:
		return
	if not player.has_animation_library(""):
		player.add_animation_library("", AnimationLibrary.new())
	var lib := player.get_animation_library("")
	for anim_name in borrowed.get_animation_list():
		if not lib.has_animation(anim_name):
			lib.add_animation(anim_name, borrowed.get_animation(anim_name))


## Copie les animations de `source` pour le squelette du modèle : réécrit le chemin du squelette,
## retire les os absents (contrôles d'IK) et recale les translations sur les proportions du modèle.
func _convert_library(source: String, target_path: String) -> AnimationLibrary:
	var packed := load(source) as PackedScene
	if packed == null:
		return null
	var src := packed.instantiate() as Node3D
	var src_player := src.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var src_skel := src.find_child("Skeleton3D", true, false) as Skeleton3D
	if src_player == null or src_skel == null:
		src.free()
		return null
	var src_path := String(src_player.get_node(src_player.root_node).get_path_to(src_skel))
	# Rapport de taille (rig Medium = 1, rig Large plus grand), mesuré sur la hauteur des hanches.
	var ratio := 1.0
	var sh := src_skel.find_bone("hips")
	var th := skeleton.find_bone("hips")
	if sh >= 0 and th >= 0 and src_skel.get_bone_rest(sh).origin.y > 0.0:
		ratio = skeleton.get_bone_rest(th).origin.y / src_skel.get_bone_rest(sh).origin.y
	var lib := AnimationLibrary.new()
	for anim_name in src_player.get_animation_list():
		var anim := src_player.get_animation(anim_name).duplicate(true) as Animation
		for i in range(anim.get_track_count() - 1, -1, -1):
			var path := String(anim.track_get_path(i))
			if not path.begins_with(src_path + ":"):
				continue
			var bone := path.substr(src_path.length() + 1)
			var tb := skeleton.find_bone(bone)
			if tb < 0:
				anim.remove_track(i)
				continue
			anim.track_set_path(i, NodePath(target_path + ":" + bone))
			if anim.track_get_type(i) == Animation.TYPE_POSITION_3D and ratio != 1.0:
				var src_rest := src_skel.get_bone_rest(src_skel.find_bone(bone)).origin
				var dst_rest := skeleton.get_bone_rest(tb).origin
				for k in anim.track_get_key_count(i):
					var p: Vector3 = anim.track_get_key_value(i, k)
					anim.track_set_key_value(i, k, dst_rest + (p - src_rest) * ratio)
		lib.add_animation(anim_name, anim)
	src.free()
	return lib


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
