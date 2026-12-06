class_name Fountain
extends Node3D
## Zone sacrée de l'église (l'équivalent de la fontaine des MOBA) :
## soigne rapidement les héros alliés et foudroie les ennemis qui s'y aventurent.
## Le bâtiment (l'église) est posé par BaseBuilder ; la zone n'a pas de marque au sol.

const BEAM_HEIGHT := 9.0 ## point de départ des rayons : le haut du clocher

var team := 0
var _tick := 0.0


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
		elif u.team != Game.NEUTRAL and not u.dead:
			# Rayon de lumière depuis le clocher vers chaque intrus (héros comme sbires).
			Effects.light_beam(global_position + Vector3(0, BEAM_HEIGHT, 0), u.global_position + Vector3(0, u.height * 0.5, 0))
			u.take_damage(400.0, null, true)
