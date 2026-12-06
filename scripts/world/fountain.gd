class_name Fountain
extends Node3D
## Zone sacrée de l'église (l'équivalent de la fontaine des MOBA) :
## soigne rapidement les héros alliés et foudroie les ennemis qui s'y aventurent.

var team := 0
var _tick := 0.0


func _ready() -> void:
	# Le bâtiment (l'église) est posé par BaseBuilder ; ici, seulement l'aura de soin au sol.
	var c: Color = Game.TEAM_COLORS[team]
	var disc := MeshInstance3D.new()
	disc.mesh = Unit.cyl_mesh(Game.FOUNTAIN_RADIUS, Game.FOUNTAIN_RADIUS, 0.05, 48)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(lerpf(c.r, 1.0, 0.5), lerpf(c.g, 0.95, 0.5), lerpf(c.b, 0.7, 0.5), 0.14)
	disc.material_override = m
	disc.position.y = 0.09
	add_child(disc)


func _physics_process(delta: float) -> void:
	if Net.is_client():
		return # soins et foudre : règles de l'hôte
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.5
	for u in Game.find_units(global_position, Game.FOUNTAIN_RADIUS):
		if u.team == team:
			if u is Hero:
				var h := u as Hero
				h.heal(h.max_hp * 0.1)
				h.mana = minf(h.max_mana, h.mana + h.max_mana * 0.1)
		elif u.team != Game.NEUTRAL:
			u.take_damage(400.0, null, true)
