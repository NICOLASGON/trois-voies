class_name JungleLayout
extends RefCounted
## Plan de la jungle, sur une grille de 200 × 200 cellules (1 cellule = 1 unité de carte).
##
## La jungle est une masse de forêt dense : tout l'intérieur de l'anneau des voies est plein
## d'arbres, sauf ce qui est creusé dedans : abords des voies et de la rivière, sentiers sinueux,
## clairières des camps, fosses des monstres épiques. Des bouquets d'arbres isolés, au milieu
## de petites trouées, permettent de tourner autour pour rompre la ligne de vue.
## Certaines zones sont des hautes terres (niveau 1) : on n'y voit pas depuis le bas.
## Le plan est décrit pour le quadrant de référence (jungle bleue, côté voie du haut) puis
## reproduit par symétrie dans les trois autres (mêmes symétries que MapBuilder.transform_point).
##
## La grille sert à tout le monde :
## - MapBuilder en tire les collisions, le relief, les arbres et le sol ; Minimap, son fond ;
## - FogOfWar s'en sert pour la ligne de vue (cellules opaques, niveaux de terrain).

const N := 200 ## cellules par côté
const HALF := 100.0

const FREE := 0
const TALL := 1 ## forêt, colline, crête : bloque le passage et la vue
const LOW := 2 ## chaos rocheux bas, escarpement : bloque le passage, pas la vue

const LANE_CLEAR := 7.5 ## demi-largeur dégagée autour des voies
const RIVER_CLEAR := 7.5 ## demi-largeur dégagée autour de la rivière
const PIT_RADIUS := 11.5 ## fosse des monstres épiques, sur la rivière
const BASE_CLEAR := 52.0 ## rien au-delà de cette coordonnée dans le coin de la base
const WARP := 1.1 ## amplitude de l'ondulation des lisières
const SIGHT_MARGIN := 1.5 ## marge entre la distance de cellule à cellule et la distance réelle
const SIGHT_SKIP := 1.0 ## début et fin d'un rayon où l'on ignore les cellules opaques
const SIGHT_DEPTH := 1.3 ## profondeur éclairée dans une lisière (on voit le premier rang d'arbres)
const TREE_RIDGE_MAX := 0.8 ## au-delà de cette part de crête rocheuse, une cellule pleine n'est pas boisée

## Clairières du quadrant de référence : [centre, rayon]. Les deux premières sont celles des camps.
const CLEARINGS := [
	[Vector2(-58, 12), 7.5],
	[Vector2(-50, -22), 7.0],
	[Vector2(-38, 2), 6.2],
	[Vector2(-68, -8), 4.6],
	[Vector2(-50, 23), 5.6],
	[Vector2(-69, -43), 4.8],
]

## Sentiers du quadrant de référence : [demi-largeur, points]. Ils sont lissés puis ondulés.
const CORRIDORS := [
	[2.8, [Vector2(-80, 9), Vector2(-71, 15), Vector2(-64, 10), Vector2(-58, 12)]],
	[2.6, [Vector2(-58, 12), Vector2(-62, 2), Vector2(-54, -8), Vector2(-56, -16), Vector2(-50, -22)]],
	[2.8, [Vector2(-50, -22), Vector2(-45, -30), Vector2(-39, -33)]],
	[2.6, [Vector2(-50, -22), Vector2(-59, -29), Vector2(-66, -21), Vector2(-73, -27), Vector2(-80, -24)]],
	[2.8, [Vector2(-58, 12), Vector2(-52, 16), Vector2(-50, 23), Vector2(-45, 31), Vector2(-39, 35)]],
	[2.6, [Vector2(-58, 12), Vector2(-50, 7), Vector2(-45, 10), Vector2(-38, 2), Vector2(-31, -2), Vector2(-25, 2), Vector2(-17, 0)]],
	[2.5, [Vector2(-50, -22), Vector2(-42, -18), Vector2(-41, -9), Vector2(-38, 2)]],
	[2.5, [Vector2(-38, 2), Vector2(-37, 11), Vector2(-31, 15), Vector2(-28, 21)]],
	[2.5, [Vector2(-31, -2), Vector2(-30, -9), Vector2(-25, -13), Vector2(-22, -14)]],
	[2.6, [Vector2(-80, -49), Vector2(-74, -41), Vector2(-69, -43), Vector2(-63, -49), Vector2(-56, -45)]],
	[2.4, [Vector2(-69, -43), Vector2(-64, -36), Vector2(-68, -30), Vector2(-66, -21)]],
	[2.6, [Vector2(-80, 37), Vector2(-71, 33), Vector2(-64, 37), Vector2(-57, 29), Vector2(-50, 23)]],
	[2.8, [Vector2(-62, 2), Vector2(-66, -3), Vector2(-68, -8)]],
	[2.6, [Vector2(-50, -22), Vector2(-51.5, -28), Vector2(-52.5, -33.5)]],
]

## Chaos rocheux bas (îlots au milieu d'une clairière) : [centre, rayon].
const LOW_ROCKS := [
	[Vector2(-38, 2), 1.8],
	[Vector2(-50, 23), 1.6],
]

## Bouquets d'arbres isolés : [centre, rayon de la trouée, rayon du bouquet]. La trouée est
## creusée dans la forêt, le bouquet planté au milieu : on peut en faire le tour.
const CLUMPS := [
	[Vector2(-76.2, -6.5), 5.6, 1.3], # bord de la voie du haut
	[Vector2(-76.2, 24.5), 5.6, 1.3],
	[Vector2(-40.5, 26.5), 5.6, 1.3], # bord de la voie du milieu
	[Vector2(-22.5, -5), 5.6, 1.3], # pointe de la jungle, entre rivière et voie du milieu
	[Vector2(-70.5, -57), 5.6, 1.3], # berge de la rivière
	[Vector2(-30.5, -0.5), 5.6, 1.3], # sentier du centre
	[Vector2(-67, 34.5), 5.6, 1.3], # sentier de la base
	[Vector2(-73.5, -26), 5.6, 1.3], # entrée depuis la voie du haut
	[Vector2(-64.5, 18), 5.6, 1.3], # derrière le grand camp
	[Vector2(-43.5, 13), 5.6, 1.3], # recoin du sentier du centre
]

## Hautes terres : capsules [a, b, rayon]. Le petit camp est sur un plateau, prolongé par une
## corniche qui surplombe la fosse du monstre épique ; la clairière secrète est aussi en hauteur.
const HIGH_GROUND := [
	[Vector2(-50, -22), Vector2(-50, -22), 8.4],
	[Vector2(-50, -22), Vector2(-52.5, -33.5), 5.3],
	[Vector2(-68, -8), Vector2(-68, -8), 5.8],
]
const LEDGE := Vector2(-52.5, -33.5) ## corniche au-dessus de la fosse
const LEDGE_RADIUS := 4.4
const LEDGE_CLIFF := 2.0 ## épaisseur de l'escarpement entre la corniche et la fosse
const PIT := Vector2(-40, -40)

static var built := false
static var cells := PackedByteArray() ## FREE, TALL ou LOW
static var level := PackedByteArray() ## niveau du terrain : 0 = bas, 1 = hautes terres
static var clump := PackedByteArray() ## 1 = bouquet d'arbres isolé (grands arbres bien visibles)
static var edge_dist := PackedFloat32Array() ## cellules pleines : distance à la cellule libre la plus proche
## Distance à la cellule opaque la plus proche (0 = opaque), selon le niveau de l'observateur :
## vu d'en bas, les hautes terres sont opaques elles aussi.
static var opaque_dist: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
## Distance au centre de la cellule boisée la plus proche (forêt ou bouquet d'arbres ; les crêtes
## de roche nue et les chaos rocheux n'en sont pas) : voir tree_distance.
static var tree_dist := PackedFloat32Array()
static var plateau := PackedFloat32Array() ## hauteur du relief loin de la lisière
static var ridge := PackedFloat32Array() ## 0..1 : crête rocheuse
static var grove := PackedFloat32Array() ## 0..1 : bosquet de plaine (peu de relief, arbres serrés)

static var _warp: FastNoiseLite
static var _relief: FastNoiseLite
static var _lane_segs: Array[PackedVector2Array] = []
static var _paths: Array = [] ## sentiers lissés : [demi-largeur, points, rectangle englobant]


## Sentiers lissés du quadrant de référence : [demi-largeur, PackedVector2Array] (pour peindre le sol).
static func smoothed_corridors() -> Array:
	_prepare()
	return _paths


static func build() -> void:
	if built:
		return
	built = true
	_prepare()
	var total := N * N
	cells.resize(total)
	cells.fill(FREE)
	level.resize(total)
	level.fill(0)
	clump.resize(total)
	clump.fill(0)
	plateau.resize(total)
	plateau.fill(0.0)
	ridge.resize(total)
	ridge.fill(0.0)
	grove.resize(total)
	grove.fill(0.0)

	# 1) Quadrant de référence, puis symétries.
	for cz in N:
		var z := cz + 0.5 - HALF
		for cx in N / 2:
			var x := cx + 0.5 - HALF
			if x >= -absf(z):
				continue
			var p := Vector2(x, z)
			var v := _eval(p)
			var i := cz * N + cx
			cells[i] = v & 3
			clump[i] = 1 if v & 4 else 0
			level[i] = _eval_level(p)
			if v & 3 != FREE:
				_eval_relief(p, i, v & 3)
			if v & 4:
				plateau[i] = 0.5
				ridge[i] = 0.0
				grove[i] = 1.0
	for cz in N:
		var z := cz + 0.5 - HALF
		for cx in N:
			var x := cx + 0.5 - HALF
			if x < -absf(z):
				continue
			var r := to_ref(Vector2(x, z))
			if r.x >= -absf(r.y):
				continue # sur une diagonale : voie ou rivière, toujours libre
			var i := cz * N + cx
			var j := int(floor(r.y + HALF)) * N + int(floor(r.x + HALF))
			cells[i] = cells[j]
			level[i] = level[j]
			clump[i] = clump[j]
			plateau[i] = plateau[j]
			ridge[i] = ridge[j]
			grove[i] = grove[j]

	_prune()

	# 2) Distances : relief (depuis la lisière) et ligne de vue (jusqu'au premier obstacle haut).
	var free_seed := PackedByteArray()
	free_seed.resize(total)
	var opaque_seed := PackedByteArray()
	opaque_seed.resize(total)
	for i in total:
		free_seed[i] = 1 if cells[i] == FREE else 0
		opaque_seed[i] = 1 if cells[i] == TALL else 0
		if cells[i] == TALL:
			level[i] = 0
	var tree_seed := PackedByteArray()
	tree_seed.resize(total)
	for i in total:
		tree_seed[i] = 1 if cells[i] == TALL and ridge[i] < TREE_RIDGE_MAX else 0
	tree_dist = _chamfer(tree_seed)
	_add_ramparts(opaque_seed)
	edge_dist = _chamfer(free_seed)
	opaque_dist[1] = _chamfer(opaque_seed)
	for i in total:
		if level[i] == 1:
			opaque_seed[i] = 1
	opaque_dist[0] = _chamfer(opaque_seed)
	_check_camps()


## Ramène un point de la carte dans le quadrant de référence.
static func to_ref(p: Vector2) -> Vector2:
	if p.x < -absf(p.y):
		return p
	if p.y > absf(p.x):
		return Vector2(-p.y, -p.x)
	if p.x > absf(p.y):
		return -p
	return Vector2(p.y, p.x)


static func cell_of(x: float, z: float) -> int:
	return clampi(int(floor(z + HALF)), 0, N - 1) * N + clampi(int(floor(x + HALF)), 0, N - 1)


static func is_free(x: float, z: float) -> bool:
	return cells[cell_of(x, z)] == FREE


## Niveau du terrain en ce point : 0 = bas, 1 = hautes terres.
static func level_at(x: float, z: float) -> int:
	return level[cell_of(x, z)]


## Distance (approchée, en unités de carte) du point au bord de la zone boisée la plus proche :
## 0 dans la forêt, environ 0,5 au pied des premiers arbres. Sert au camouflage du Sniper.
static func tree_distance(x: float, z: float) -> float:
	return maxf(tree_dist[cell_of(x, z)] - 0.5, 0.0)


## Rayon dans lequel rien ne peut gêner la vue depuis ce point.
static func clearance(x: float, z: float) -> float:
	var c := cell_of(x, z)
	return opaque_dist[level[c]][c] - SIGHT_MARGIN


## Vrai si l'observateur en A voit le point B : rien de haut ne coupe la ligne entre les deux,
## et B n'est pas sur des hautes terres alors que A est en bas.
static func sight_clear(ax: float, az: float, bx: float, bz: float) -> bool:
	var from_level := level[cell_of(ax, az)]
	if from_level < level[cell_of(bx, bz)]:
		return false
	var field := opaque_dist[from_level]
	var dx := bx - ax
	var dz := bz - az
	var length := sqrt(dx * dx + dz * dz)
	if length <= 2.0 * SIGHT_SKIP:
		return true
	dx /= length
	dz /= length
	var end := length - SIGHT_SKIP
	var t := SIGHT_SKIP
	while t < end:
		var d := field[cell_of(ax + dx * t, az + dz * t)]
		if d <= 0.0:
			return false
		t += maxf(0.5, d - SIGHT_MARGIN)
	return true


## Distance parcourue par un rayon de vision avant d'être arrêté (au plus `max_dist`).
static func ray_reach(ox: float, oz: float, dx: float, dz: float, max_dist: float) -> float:
	var field := opaque_dist[level[cell_of(ox, oz)]]
	var t := SIGHT_SKIP
	while t < max_dist:
		var d := field[cell_of(ox + dx * t, oz + dz * t)]
		if d <= 0.0:
			return minf(max_dist, t + SIGHT_DEPTH)
		t += maxf(0.5, d - SIGHT_MARGIN)
	return max_dist


## Image de la jungle pour la mini-carte : forêt, crêtes, rochers et hautes terres (le reste est transparent).
static func minimap_image() -> Image:
	build()
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var forest := Color(0.055, 0.1, 0.06)
	var deep := Color(0.035, 0.07, 0.045)
	var rock := Color(0.27, 0.26, 0.22)
	var high := Color(0.5, 0.47, 0.3, 0.75)
	for cz in N:
		for cx in N:
			var i := cz * N + cx
			match cells[i]:
				TALL:
					var c := forest.lerp(deep, clampf((edge_dist[i] - 1.0) / 4.0, 0.0, 1.0))
					img.set_pixel(cx, cz, c.lerp(rock, ridge[i] * 0.55))
				LOW:
					img.set_pixel(cx, cz, rock)
				_:
					if level[i] == 1:
						img.set_pixel(cx, cz, high)
	return img


# --- Construction ---------------------------------------------------------------

static func _prepare() -> void:
	if _warp != null:
		return
	_warp = FastNoiseLite.new()
	_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_warp.frequency = 0.085
	_warp.fractal_octaves = 2
	_warp.seed = 311
	_relief = FastNoiseLite.new()
	_relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_relief.frequency = 0.042
	_relief.fractal_octaves = 2
	_relief.seed = 77
	_lane_segs.clear()
	for lane in Game.LANE_NAMES:
		var pts := PackedVector2Array()
		for v in Game.LANE_PATHS[lane]:
			pts.append(Vector2(v.x, v.z))
		_lane_segs.append(pts)
	_paths.clear()
	for c in CORRIDORS:
		var pts := _chaikin(PackedVector2Array(c[1]), 2)
		var box := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			box = box.expand(p)
		_paths.append([c[0], pts, box.grow(float(c[0]) + 0.5)])


static func _chaikin(pts: PackedVector2Array, iterations: int) -> PackedVector2Array:
	var cur := pts
	for _it in iterations:
		var out := PackedVector2Array([cur[0]])
		for i in range(cur.size() - 1):
			out.append(cur[i].lerp(cur[i + 1], 0.25))
			out.append(cur[i].lerp(cur[i + 1], 0.75))
		out.append(cur[cur.size() - 1])
		cur = out
	return cur


static func _seg_d2(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_squared_to(a + ab * t)


## Nature d'un point du quadrant de référence : FREE, TALL ou LOW, plus 4 pour un bouquet d'arbres isolé.
static func _eval(p: Vector2) -> int:
	# Hors de l'anneau des voies, et dans le coin de la base : rien.
	if p.x <= -86.0 or p.x + p.y <= -156.0:
		return FREE
	if p.x < -BASE_CLEAR and p.y > BASE_CLEAR:
		return FREE
	for c in CLUMPS:
		var d2 := p.distance_squared_to(c[0])
		var tuft: float = c[2]
		var hole: float = c[1]
		if d2 < tuft * tuft:
			return TALL | 4
		if d2 < hole * hole:
			return FREE
	# Lisières ondulées : on évalue le plan en un point déplacé par du bruit.
	var w := p + Vector2(_warp.get_noise_2d(p.x, p.y), _warp.get_noise_2d(p.x + 300.0, p.y - 170.0)) * WARP
	if absf(w.x - w.y) < RIVER_CLEAR * sqrt(2.0):
		return FREE
	var pit_d := w.distance_to(PIT)
	if pit_d < PIT_RADIUS:
		return FREE
	for pts in _lane_segs:
		for i in range(pts.size() - 1):
			if _seg_d2(w, pts[i], pts[i + 1]) < LANE_CLEAR * LANE_CLEAR:
				return FREE
	for r in LOW_ROCKS:
		var rad: float = r[1]
		if p.distance_squared_to(r[0]) < rad * rad:
			return LOW
	# Corniche : escarpement rocheux côté fosse, replat au-dessus.
	if w.distance_to(LEDGE) < LEDGE_RADIUS + 0.8 and pit_d < PIT_RADIUS + LEDGE_CLIFF:
		return LOW
	if w.distance_to(LEDGE) < LEDGE_RADIUS:
		return FREE
	for c in CLEARINGS:
		var rad: float = c[1]
		if w.distance_squared_to(c[0]) < rad * rad:
			return FREE
	for path in _paths:
		if not (path[2] as Rect2).has_point(w):
			continue
		var hw: float = path[0]
		var pts: PackedVector2Array = path[1]
		for i in range(pts.size() - 1):
			if _seg_d2(w, pts[i], pts[i + 1]) < hw * hw:
				return FREE
	return TALL


## Niveau d'un point du quadrant de référence (la fosse, au pied de la corniche, reste en bas).
static func _eval_level(p: Vector2) -> int:
	var w := p + Vector2(_warp.get_noise_2d(p.x, p.y), _warp.get_noise_2d(p.x + 300.0, p.y - 170.0)) * WARP
	if w.distance_to(PIT) < PIT_RADIUS:
		return 0
	for h in HIGH_GROUND:
		var rad: float = h[2]
		if _seg_d2(p, h[0], h[1]) < rad * rad:
			return 1
	return 0


## Type de relief d'une cellule pleine : un bruit lent répartit crêtes rocheuses, collines et bosquets de plaine.
static func _eval_relief(p: Vector2, i: int, v: int) -> void:
	if v == LOW:
		plateau[i] = 1.25
		ridge[i] = 1.0
		return
	# Les hautes terres sont ceintes d'un escarpement rocheux.
	for h in HIGH_GROUND:
		var rad: float = float(h[2]) + 2.4
		if _seg_d2(p, h[0], h[1]) < rad * rad:
			plateau[i] = 4.3
			ridge[i] = 1.0
			return
	var t := _relief.get_noise_2d(p.x, p.y)
	var fine := _warp.get_noise_2d(p.x * 2.3 + 50.0, p.y * 2.3)
	var rg := smoothstep(0.26, 0.44, t)
	var gv := smoothstep(-0.12, -0.34, t)
	ridge[i] = rg
	grove[i] = gv
	plateau[i] = 3.0 + 2.2 * rg - 2.45 * gv + fine * 0.5


## Bouche les poches inaccessibles et les recoins trop étroits pour le maillage de navigation :
## une cellule libre n'est gardée que si elle touche une cellule « praticable » (libre ainsi que
## ses 8 voisines) reliée au centre de la carte. Aucune unité ne peut donc se retrouver enfermée.
static func _prune() -> void:
	var total := N * N
	var nav := PackedByteArray()
	nav.resize(total)
	for cz in range(1, N - 1):
		for cx in range(1, N - 1):
			var i := cz * N + cx
			if cells[i] != FREE:
				continue
			if cells[i - 1] == FREE and cells[i + 1] == FREE and cells[i - N] == FREE and cells[i + N] == FREE \
					and cells[i - N - 1] == FREE and cells[i - N + 1] == FREE and cells[i + N - 1] == FREE and cells[i + N + 1] == FREE:
				nav[i] = 1
	var start := (N / 2) * N + N / 2
	var stack := PackedInt32Array([start])
	nav[start] = 2
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		for j in [i - 1, i + 1, i - N, i + N]:
			if nav[j] == 1:
				nav[j] = 2
				stack.append(j)
	for cz in range(1, N - 1):
		for cx in range(1, N - 1):
			var i := cz * N + cx
			if cells[i] != FREE:
				continue
			if nav[i] == 2 or nav[i - 1] == 2 or nav[i + 1] == 2 or nav[i - N] == 2 or nav[i + N] == 2 \
					or nav[i - N - 1] == 2 or nav[i - N + 1] == 2 or nav[i + N - 1] == 2 or nav[i + N + 1] == 2:
				continue
			cells[i] = TALL
			if plateau[i] <= 0.0:
				plateau[i] = 2.6


## Les remparts et les tours de garde des bases bloquent la vue.
static func _add_ramparts(seed: PackedByteArray) -> void:
	for team in 2:
		for seg in BaseBuilder.WALL_SEGMENTS:
			var a := BaseBuilder.mirror(seg[0], team)
			var b := BaseBuilder.mirror(seg[1], team)
			var steps := int(a.distance_to(b) * 2.0) + 1
			for k in steps + 1:
				var p := a.lerp(b, float(k) / steps)
				for o in [Vector2(-0.45, -0.45), Vector2(0.45, -0.45), Vector2(-0.45, 0.45), Vector2(0.45, 0.45)]:
					seed[cell_of(p.x + o.x, p.y + o.y)] = 1
		for g in BaseBuilder.GATE_TOWERS:
			var c := BaseBuilder.mirror(g, team)
			for oz in [-1.0, 0.0, 1.0]:
				for ox in [-1.0, 0.0, 1.0]:
					seed[cell_of(c.x + ox, c.y + oz)] = 1


## Transformée de distance (chanfrein 1 / √2) : distance de chaque cellule à la graine la plus proche.
static func _chamfer(seed: PackedByteArray) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(N * N)
	for i in N * N:
		d[i] = 0.0 if seed[i] != 0 else 1.0e6
	var diag := sqrt(2.0)
	for cz in N:
		for cx in N:
			var i := cz * N + cx
			var v := d[i]
			if v <= 0.0:
				continue
			if cx > 0:
				v = minf(v, d[i - 1] + 1.0)
			if cz > 0:
				v = minf(v, d[i - N] + 1.0)
				if cx > 0:
					v = minf(v, d[i - N - 1] + diag)
				if cx < N - 1:
					v = minf(v, d[i - N + 1] + diag)
			d[i] = v
	for cz in range(N - 1, -1, -1):
		for cx in range(N - 1, -1, -1):
			var i := cz * N + cx
			var v := d[i]
			if v <= 0.0:
				continue
			if cx < N - 1:
				v = minf(v, d[i + 1] + 1.0)
			if cz < N - 1:
				v = minf(v, d[i + N] + 1.0)
				if cx < N - 1:
					v = minf(v, d[i + N + 1] + diag)
				if cx > 0:
					v = minf(v, d[i + N - 1] + diag)
			d[i] = v
	return d


## Garde-fou : après le bouchage des poches, chaque clairière et chaque sentier doit rester libre
## (donc relié au reste de la carte). Sinon, un sentier est trop étroit quelque part.
static func _check_camps() -> void:
	for c in CLEARINGS:
		var p: Vector2 = c[0]
		if cells[cell_of(p.x + 3.0, p.y)] != FREE:
			push_warning("JungleLayout : la clairière %s n'est plus accessible" % p)
	for path in _paths:
		for p: Vector2 in path[1]:
			var ci := cell_of(p.x, p.y)
			if cells[ci] == TALL and clump[ci] == 0:
				push_warning("JungleLayout : sentier coupé en %s" % p)
				break
