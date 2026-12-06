class_name BaseBuilder
extends RefCounted
## Construit une base : village médiéval entièrement clos par une enceinte fortifiée.
## Seules trois portes, de la largeur d'une voie, permettent d'entrer : une par voie,
## chacune flanquée de deux tours de garde. Au fond de la base, l'église (lieu de soin et
## de réapparition) ; au centre, le donjon (l'objectif à détruire).
##
## Tout est décrit pour la base bleue (coin en bas à gauche) ; la base rouge en est
## le symétrique par rapport au centre de la carte (x, z) → (-x, -z), tourné de 180°.
## Les murs et les bâtiments sont des obstacles (pris en compte par la navigation).

const DIR := "res://assets/buildings/"
const WALL_SCALE := 3.0 ## un tronçon de mur KayKit fait 2 × 0,8 × 1,1 unités
const WALL_THICKNESS := 0.8 * WALL_SCALE
const WALL_HEIGHT := 1.1 * WALL_SCALE
const GATE_TOWER_OFFSET := 5.0 ## distance entre le centre d'une porte et ses tours (passage de 7 unités)
const CHURCH_SCALE := 5.0
const RAMPART := 58.0 ## coordonnée des remparts (x = -58 et z = 58 pour la base bleue)

## Centre des portes de la base bleue, par voie.
const GATES := {
	"top": Vector2(-81.25, 58.0),
	"mid": Vector2(-62.75, 62.75), # porte d'angle : entre les deux remparts
	"bot": Vector2(-58.0, 81.25),
}

## Tours du donjon de la base bleue (tier 3), une par voie, à une dizaine d'unités du donjon.
const NEXUS_TOWERS := {
	"top": Vector2(-80.0, 70.0),
	"mid": Vector2(-72.5, 72.5),
	"bot": Vector2(-70.0, 80.0),
}

## Ateliers de siège de la base bleue, un par voie : [position, orientation en degrés].
## L'avant du bâtiment (où est garée la catapulte) donne sur la rue de la voie.
const WORKSHOPS := {
	"top": [Vector2(-89.0, 64.5), 90.0],
	"mid": [Vector2(-63.0, 72.0), 225.0],
	"bot": [Vector2(-64.0, 88.5), 180.0],
}

## Tronçons de rempart [début, fin] de la base bleue (les tours de garde couvrent les jonctions).
## Le rempart nord (z = 58) et le rempart est (x = -58) vont jusqu'aux bordures de la carte :
## l'enceinte est fermée partout sauf aux trois portes.
const WALL_SEGMENTS := [
	[Vector2(-100.0, 58.0), Vector2(-86.25, 58.0)],
	[Vector2(-76.25, 58.0), Vector2(-65.0, 58.0)],
	[Vector2(-58.0, 65.0), Vector2(-58.0, 76.25)],
	[Vector2(-58.0, 86.25), Vector2(-58.0, 100.0)],
]

## Tours de garde de part et d'autre des portes (passage d'environ 7 unités entre leurs socles).
const GATE_TOWERS := [
	Vector2(-86.25, 58.0), Vector2(-76.25, 58.0), # porte de la voie du haut
	Vector2(-65.0, 58.0), Vector2(-58.0, 65.0), # porte d'angle (voie du milieu)
	Vector2(-58.0, 76.25), Vector2(-58.0, 86.25), # porte de la voie du bas
]

## Bâtiments du village : [modèle (sans couleur), position, rotation en degrés, échelle].
## Les rues vers les portes, le donjon et l'église restent dégagés.
const VILLAGE := [
	["building_barracks", Vector2(-95.0, 63.5), 90.0, 3.5],
	["building_home_B", Vector2(-95.5, 70.0), 90.0, 3.5],
	["building_windmill", Vector2(-95.0, 77.0), 90.0, 3.5],
	["building_home_A", Vector2(-73.0, 62.0), 135.0, 3.5],
	["building_market", Vector2(-64.0, 95.0), 180.0, 3.5],
	["building_tavern", Vector2(-71.0, 95.0), 180.0, 3.5],
	["building_home_A", Vector2(-77.5, 95.0), 180.0, 3.5],
	["building_well", Vector2(-70.5, 87.5), 0.0, 3.5],
	["building_archeryrange", Vector2(-88.5, 73.0), 90.0, 3.5],
]

## Arbres du village : [modèle, position, échelle]. Petit obstacle au pied du tronc.
const TREES := [
	["tree_single_A", Vector2(-76.5, 66.0), 5.0],
	["trees_A_medium", Vector2(-60.5, 97.5), 3.0],
	["tree_single_B", Vector2(-84.0, 97.5), 5.0],
	["tree_single_A", Vector2(-98.0, 59.5), 4.5],
	["tree_single_A", Vector2(-66.0, 60.5), 4.0],
]

## Clôtures en bois [début, fin] : enclos du moulin.
const FENCES := [
	[Vector2(-99.5, 84.0), Vector2(-91.5, 84.0)],
]

## Accessoires : [modèle, position, échelle].
const PROPS := [
	["barrel", Vector2(-90.5, 67.0), 7.0], ["barrel", Vector2(-91.2, 67.8), 7.0],
	["crate_A_big", Vector2(-90.0, 61.0), 7.0], ["crate_B_small", Vector2(-91.0, 60.5), 7.0],
	["resource_lumber", Vector2(-97.0, 81.0), 6.0], ["bucket_arrows", Vector2(-91.5, 63.0), 6.0],
	["barrel", Vector2(-67.0, 91.0), 7.0], ["crate_A_big", Vector2(-60.5, 91.5), 7.0],
	["crate_B_small", Vector2(-61.5, 92.5), 7.0], ["barrel", Vector2(-74.0, 91.0), 7.0],
	["resource_lumber", Vector2(-84.0, 61.5), 6.0], ["crate_A_big", Vector2(-84.5, 67.5), 7.0],
	["bucket_arrows", Vector2(-85.0, 77.5), 6.0], ["bucket_arrows", Vector2(-84.3, 78.2), 6.0],
	["barrel", Vector2(-75.5, 87.5), 7.0], ["barrel", Vector2(-75.0, 88.5), 7.0], ["crate_A_big", Vector2(-80.5, 92.0), 7.0],
	["rock_single_C", Vector2(-59.8, 94.0), 7.0], ["rock_single_A", Vector2(-60.2, 59.8), 8.0],
	["rock_single_C", Vector2(-98.5, 88.0), 7.0], ["barrel", Vector2(-93.0, 82.5), 7.0],
	["crate_B_small", Vector2(-66.0, 84.5), 7.0], ["barrel", Vector2(-65.2, 85.3), 7.0],
]

## Chemins pavés du village (purement décoratifs) : du château vers les portes et la fontaine.
const STREETS := [
	[Vector2(-80.0, 80.0), Vector2(-80.0, 68.0)],
	[Vector2(-80.0, 80.0), Vector2(-68.0, 80.0)],
	[Vector2(-80.0, 80.0), Vector2(-70.0, 70.0)],
	[Vector2(-80.0, 80.0), Vector2(-92.0, 92.0)],
]
const STREET_COLOR := Color(0.52, 0.5, 0.46)
## Graine des tirages du décor (orientation des accessoires) : la même carte chez l'hôte et
## chez les clients (envoyée par l'hôte à la poignée de main, voir Net.map_seed).
static var map_seed := 1337


static func mirror(v: Vector2, team: int) -> Vector2:
	return v if team == Game.BLUE else -v


static func to3(v: Vector2, y := 0.0) -> Vector3:
	return Vector3(v.x, y, v.y)


## Position d'une tour intérieure (tier 2) : juste devant la porte de sa voie, côté extérieur.
static func gate_tower_position(team: int, lane: String) -> Vector3:
	var gate: Vector2 = GATES[lane]
	var outward := Vector2(1, -1).normalized() if lane == "mid" else (Vector2(0, -1) if lane == "top" else Vector2(1, 0))
	return to3(mirror(gate + outward * 6.0, team))


static func build(region: Node3D, deco: Node3D, team: int) -> void:
	var color := "blue" if team == Game.BLUE else "red"
	var turn := 0.0 if team == Game.BLUE else 180.0

	for seg in WALL_SEGMENTS:
		_wall_line(region, deco, mirror(seg[0], team), mirror(seg[1], team))

	for p in GATE_TOWERS:
		var pos := mirror(p, team)
		_obstacle(region, pos, Vector2(3.0, 3.0), 6.0)
		_model(deco, DIR + "building_tower_B_%s.gltf" % color, to3(pos), turn, 2.4)
		var flag := _model(deco, DIR + "flag_%s.gltf" % color, to3(pos, 6.0), turn + 90.0, 5.0)
		flag.position.y = 5.9

	# Église : remplace la fontaine (soin des alliés, réapparition), tournée vers la carte.
	var church_pos := mirror(Vector2(Game.FOUNTAIN_POS[0].x, Game.FOUNTAIN_POS[0].z), team)
	var church := _model(deco, DIR + "building_church_%s.gltf" % color, to3(church_pos), 135.0 + turn, CHURCH_SCALE)
	_obstacle(region, church_pos, _footprint(church) * 0.85, 4.0)

	for b in VILLAGE:
		var pos := mirror(b[1], team)
		var path: String = DIR + "%s_%s.gltf" % [b[0], color]
		var node := _model(deco, path, to3(pos), float(b[2]) + turn, float(b[3]))
		var footprint := _footprint(node) * 0.85
		_obstacle(region, pos, footprint, 3.0)

	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed * 2 + team
	for pr in PROPS:
		_model(deco, DIR + "%s.gltf" % pr[0], to3(mirror(pr[1], team)), rng.randf() * 360.0, float(pr[2]))

	for tr in TREES:
		var pos := mirror(tr[1], team)
		_model(deco, DIR + "%s.gltf" % tr[0], to3(pos), rng.randf() * 360.0, float(tr[2]))
		_obstacle(region, pos, Vector2(1.0, 1.0), 3.0)

	for f in FENCES:
		_fence_line(region, deco, mirror(f[0], team), mirror(f[1], team))

	# Les rues pavées sont peintes dans le masque du sol (MapBuilder).


## Ligne de rempart : tronçons KayKit mis bout à bout (étirés pour tomber juste) + une collision.
static func _wall_line(region: Node3D, deco: Node3D, a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	if length < 0.5:
		return
	var dir := (b - a).normalized()
	var angle := -atan2(dir.y, dir.x) # le tronçon est orienté selon son axe X
	var piece := 2.0 * WALL_SCALE
	var n := maxi(1, ceili(length / piece))
	var stretch := length / (n * piece)
	for i in n:
		var c := a + dir * (piece * stretch * (i + 0.5))
		var w := (load(DIR + "wall_straight.gltf") as PackedScene).instantiate() as Node3D
		w.scale = Vector3(WALL_SCALE * stretch, WALL_SCALE, WALL_SCALE)
		w.rotation.y = angle
		w.position = to3(c)
		deco.add_child(w)
	var mid := (a + b) / 2.0
	var sb := _obstacle(region, mid, Vector2(length, WALL_THICKNESS), WALL_HEIGHT)
	sb.rotation.y = angle


## Clôture : piquets KayKit (orientés selon leur axe Z) mis bout à bout + une collision fine.
static func _fence_line(region: Node3D, deco: Node3D, a: Vector2, b: Vector2) -> void:
	const FENCE_SCALE := 3.0
	var length := a.distance_to(b)
	var dir := (b - a).normalized()
	var angle := atan2(dir.x, dir.y)
	var piece := 1.1547 * FENCE_SCALE
	var n := maxi(1, ceili(length / piece))
	var stretch := length / (n * piece)
	for i in n:
		var c := a + dir * (piece * stretch * (i + 0.5))
		var f := (load(DIR + "fence_wood_straight.gltf") as PackedScene).instantiate() as Node3D
		f.scale = Vector3(FENCE_SCALE, FENCE_SCALE, FENCE_SCALE * stretch)
		f.rotation.y = angle
		# Le maillage est décalé d'une unité sur son axe X local : on le recentre sur la ligne.
		f.position = to3(c) + f.basis * Vector3(1.0, 0.0, 0.0)
		deco.add_child(f)
	var sb := _obstacle(region, (a + b) / 2.0, Vector2(length, 0.4), 1.5)
	sb.rotation.y = -atan2(dir.y, dir.x)


## Obstacle invisible (boîte de collision) intégré au maillage de navigation.
static func _obstacle(region: Node3D, pos: Vector2, size: Vector2, h: float) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = to3(pos, h / 2.0)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(size.x, h, size.y)
	cs.shape = bs
	sb.add_child(cs)
	region.add_child(sb)
	Game.walls.append(Rect2(pos - size / 2.0, size))
	return sb


static func _model(parent: Node3D, path: String, pos: Vector3, rot_deg: float, scale_factor: float) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.scale = Vector3.ONE * scale_factor
	node.rotation.y = deg_to_rad(rot_deg)
	node.position = pos
	parent.add_child(node)
	return node


## Emprise au sol (XZ) d'un modèle déjà placé, en tenant compte de son échelle et de sa rotation.
static func _footprint(node: Node3D) -> Vector2:
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf := Transform3D(node.basis, Vector3.ZERO) * _relative_transform(node, m)
		var a := xf * m.mesh.get_aabb()
		box = a if first else box.merge(a)
		first = false
	return Vector2(box.size.x, box.size.z)


static func _relative_transform(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf
