class_name JungleCamp
extends Node3D
## Camp de la jungle : fait apparaître ses monstres, puis les fait réapparaître
## un certain temps après la mort du dernier.

## Tous les camps de la partie (pour l'IA, qui choisit lequel aller nettoyer).
static var all: Array[JungleCamp] = []

var types: Array[String] = []
var respawn_delay := 75.0
var first_spawn := 20.0 ## délai avant la première apparition
var timer := 20.0 ## temps restant avant la prochaine apparition
var monsters: Array[Monster] = []


func setup(monster_types: Array, spawn_delay: float, delay: float) -> void:
	for t in monster_types:
		types.append(t)
	first_spawn = spawn_delay
	timer = spawn_delay
	respawn_delay = delay


func _enter_tree() -> void:
	if not all.has(self):
		all.append(self)


func _exit_tree() -> void:
	all.erase(self)


## Camp d'un monstre épique (Golem de givre, Golem de givre ancien).
func is_epic() -> bool:
	return types.has("dragon") or types.has("baron")


func _physics_process(delta: float) -> void:
	if not monsters.is_empty():
		return
	timer -= delta
	if timer <= 0.0:
		_spawn()


func _spawn() -> void:
	for i in types.size():
		var m := Monster.new()
		m.setup(types[i])
		m.camp = self
		var offset := Vector3.ZERO
		if i > 0:
			var a := TAU * (i - 1) / maxf(1.0, types.size() - 1) + 0.6
			offset = Vector3(cos(a), 0, sin(a)) * 2.2
		m.home = global_position + offset
		m.position = m.home
		m.died.connect(_on_monster_died)
		Game.entity_root.add_child(m)
		monsters.append(m)


func _on_monster_died(m: Unit, _killer: Node) -> void:
	monsters.erase(m)
	if monsters.is_empty():
		timer = respawn_delay


## Quand un monstre est attaqué, tout le camp riposte.
func aggro(src: Unit) -> void:
	for m in monsters:
		m.aggro(src)
