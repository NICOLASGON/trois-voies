class_name Monster
extends Unit
## Monstre neutre de la jungle. Passif tant qu'on ne l'attaque pas ; rentre à son camp si sa cible
## s'éloigne trop, sans se soigner : les PV perdus le restent. Frappé sur le chemin du retour par un
## assaillant resté à portée du camp, il reprend le combat.

var camp: JungleCamp = null
var home := Vector3.ZERO
var leash := 13.0
var returning := false
var team_gold := 0 ## or donné à toute l'équipe du tueur (objectifs)
var species := "small"


func setup(type: String) -> void:
	species = type
	team = Game.NEUTRAL
	kind = Kind.MONSTER
	think_interval = 0.25
	match type:
		"small":
			display_name = "Rôdeur squelette"
			max_hp = 380.0; attack_damage = 14.0; attack_range = 1.0; attack_speed = 0.9
			move_speed = 5.0; gold_value = 22; xp_value = 30; radius = 0.55; height = 1.1
		"big":
			display_name = "Guerrier squelette"
			max_hp = 1000.0; attack_damage = 32.0; attack_range = 1.4; attack_speed = 0.8; armor = 10.0
			move_speed = 5.0; gold_value = 65; xp_value = 85; radius = 1.0; height = 2.0
		"dragon":
			display_name = "le Golem de givre"
			max_hp = 3800.0; attack_damage = 90.0; attack_range = 2.5; attack_speed = 0.6; armor = 30.0
			move_speed = 4.0; gold_value = 100; xp_value = 300; radius = 1.6; height = 3.0
			team_gold = 200; leash = 10.0
		"baron":
			display_name = "le Golem de givre ancien"
			max_hp = 6000.0; attack_damage = 130.0; attack_range = 3.0; attack_speed = 0.5; armor = 40.0
			move_speed = 4.0; gold_value = 150; xp_value = 500; radius = 1.8; height = 3.6
			team_gold = 300; leash = 10.0
	Game.scale_creep(self, "epic" if type in ["dragon", "baron"] else "monster")
	apply_character_scale()


func _think() -> void:
	if returning:
		if flat_dist_to(home) < 1.5:
			returning = false
			stop_moving()
			face(global_position + Vector3(0, 0, 1))
		elif not moving:
			_set_move(home)
		return
	if target != null:
		if not is_valid_target(target) or _beyond_leash(target):
			go_home()
	elif flat_dist_to(home) > 3.0:
		go_home() # cible morte ou perdue de vue loin du camp


func net_desc() -> Dictionary:
	return {"k": "monster", "species": species, "home": home}


func go_home() -> void:
	target = null
	returning = true
	_set_move(home)


## Vrai si `u` est trop loin du camp pour être poursuivi.
func _beyond_leash(u: Unit) -> bool:
	return Vector2(u.global_position.x - home.x, u.global_position.z - home.z).length() > leash


func _on_damaged(_amount: float, source: Node) -> void:
	if not (source is Unit):
		return
	if camp != null:
		camp.aggro(source as Unit)
	else:
		aggro(source as Unit)


func aggro(src: Unit) -> void:
	if target == null and is_valid_target(src) and not _beyond_leash(src):
		returning = false
		target = src


## Modèles et animations de chaque espèce : [fichier, échelle, accessoires gardés, arme ajoutée, animation d'attaque].
const LOOKS := {
	"small": ["Skeleton_Rogue", 0.5, ["Skeleton_Rogue_Hood", "Skeleton_Rogue_Cape"], "", "Unarmed_Melee_Attack_Punch_A"],
	"big": ["Skeleton_Warrior", 0.75, ["Skeleton_Warrior_Helmet"], "res://assets/props/sword_1handed.gltf", "1H_Melee_Attack_Chop"],
	"dragon": ["series5/FrostGolem", 0.95, [], "res://assets/characters/series5/weapons/FrostGolem_Axe.gltf", "1H_Melee_Attack_Chop"],
	"baron": ["series5/FrostGolem", 1.15, [], "res://assets/characters/series5/weapons/FrostGolem_Axe_Large.gltf", "2H_Melee_Attack_Chop"],
}


func _build_visual() -> void:
	var look: Array = LOOKS[species]
	model = CharacterModel.new("res://assets/characters/%s.glb" % look[0], look[1])
	model.keep.assign(look[2])
	var idle := "2H_Melee_Idle" if species == "baron" else "Idle"
	model.roles = {"idle": idle, "move": "Running_A", "attack": look[4], "death": "Death_A"}
	body.add_child(model)
	if look[3] != "":
		model.attach_prop("handslot_r", look[3])
	if species == "small" or species == "big":
		model.roles.death = "Death_C_Skeletons"


## Les golems de givre (boss) ralentissent leurs cibles à chaque coup.
func _on_attack_hit(t: Unit, dealt: float) -> void:
	super._on_attack_hit(t, dealt)
	if species == "dragon" or species == "baron":
		t.apply_slow(0.3 if species == "baron" else 0.2, 1.0)
