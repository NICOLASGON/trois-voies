class_name MapBuilder
extends RefCounted
## Construit la carte : sol, jungle (forêt dense, relief, hautes terres), rochers, rivière et
## chemins, puis cuit le maillage de navigation (`bake`, à rappeler après tout ajout d'obstacle).
##
## La carte fait 200 × 200 unités. Base bleue en bas à gauche, base rouge en haut à droite.
## La jungle est découpée en 4 quadrants obtenus par symétrie d'un quadrant de référence ;
## son plan (forêt, sentiers, clairières, hautes terres) est décrit par JungleLayout.
## Les chemins (voies, berges, places et rues des villages) sont peints dans un masque lu par
## le shader du sol : bords arrondis et irréguliers, sans bandes rectangulaires.

const LANE := Color(0.5, 0.42, 0.3)   ## couleurs de la mini-carte
const RIVER := Color(0.2, 0.38, 0.55)

## Camps du quadrant de référence.
const QUADRANT_CAMPS := [
	{"pos": Vector2(-58, 12), "types": ["big", "small", "small"]},
	{"pos": Vector2(-50, -22), "types": ["small", "small", "small"]},
]

const TREE_MODELS := [
	"res://assets/buildings/trees_A_medium.gltf",
	"res://assets/buildings/trees_B_medium.gltf",
	"res://assets/buildings/tree_single_A.gltf",
	"res://assets/buildings/tree_single_B.gltf",
]
const ROCK_MODELS := [
	"res://assets/buildings/rock_single_A.gltf",
	"res://assets/buildings/rock_single_C.gltf",
]

const MASK_RES := 512
const MASK_EXTENT := 106.0 ## le masque couvre [-106, 106]²
const WALL_H := 2.5        ## hauteur des collisions des collines
const HILL_K := 0.35       ## exposant de la superellipsoïde (petit = plus carré)
const NAV_ONLY_LAYER := 4  ## couche de collision vue par la cuisson de la navigation, pas par les unités
const BODY_INSET := 0.2    ## retrait des collisions physiques de la jungle par rapport à son emprise
const CHUNK := 50          ## taille des blocs de décor (arbres, relief) pour l'élimination hors champ
const VIEW_TAN := 0.65     ## 1 / tan(plongée de la caméra) : ombre portée à l'écran par un relief
const VIEW_HIDE := 1.2     ## largeur de sentier qu'un arbre a le droit de masquer à la caméra
## Hauteur des modèles d'arbres (échelle 1) et échelle maximale : bouquets puis arbres isolés.
const TREE_HEIGHTS := [1.27, 1.15, 1.09, 1.11]
const TREE_MAX_SCALE := [3.8, 3.8, 5.2, 5.2]
const TREE_WEIGHTS := [0.2, 0.08, 0.42, 0.3]
## Mêmes réglages que main.gd (_matte_imported) pour les maillages utilisés hors de la scène.
const MATTE_ROUGHNESS := 1.0
const MATTE_SPECULAR := 0.12
const MATTE_TONE := Color(0.93, 0.93, 0.93)
const TREE_TONE := Color(0.6, 0.72, 0.62) ## feuillage assombri : la jungle doit rester une masse sombre

## Textures de bruit partagées par tous les matériaux de terrain (générées une seule fois).
## Client réseau : pas de cuisson du maillage de navigation (les marionnettes ne naviguent pas).
static var skip_bake := false
static var _noise_tex: NoiseTexture2D
static var _normal_tex: NoiseTexture2D
static var _mat_cache := {}
static var _mask := PackedByteArray()
static var _batches := {} ## « modèle|bloc » -> transformations (un MultiMesh par clé)
static var _mesh_cache := {}
static var _corner_h := PackedFloat32Array() ## hauteur du relief aux coins des cellules


## Centre de l'enceinte d'une base (carré de 42 × 42 entre le coin de la carte et les remparts).
static func base_center(team: int) -> Vector3:
	return Vector3(-79, 0, 79) if team == Game.BLUE else Vector3(79, 0, -79)


## Symétries : 0 = référence, 1 = jungle bleue côté bas, 2 = jungle rouge côté bas, 3 = jungle rouge côté haut.
static func transform_point(v: Vector2, q: int) -> Vector2:
	match q:
		1:
			return Vector2(-v.y, -v.x)
		2:
			return -v
		3:
			return Vector2(v.y, v.x)
	return v


static func transform_size(s: Vector2, q: int) -> Vector2:
	return Vector2(s.y, s.x) if q == 1 or q == 3 else s


static func build(root: Node3D) -> NavigationRegion3D:
	_mat_cache.clear()
	_batches.clear()
	JungleLayout.build()
	var region := NavigationRegion3D.new()
	region.name = "Navigation"
	var nm := NavigationMesh.new()
	nm.cell_size = 0.5
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.5
	nm.agent_max_climb = 0.25
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1 | NAV_ONLY_LAYER
	# Contours fidèles : par défaut, la simplification peut rogner jusqu'à 0,65 unité dans les
	# angles des obstacles, plus que la marge entre le maillage et le corps des unités.
	nm.edge_max_error = 0.6
	region.navigation_mesh = nm
	root.add_child(region)

	var h := Game.MAP_HALF
	# Sol (le dessus est à y = 0), texturé avec le masque des chemins
	_solid(region, Vector3(0, -0.5, 0), Vector3(2 * h + 12, 1, 2 * h + 12), _ground_mat())

	# Décor sans collision
	var deco := Node3D.new()
	deco.name = "Decor"
	root.add_child(deco)

	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	# Bordures : longues collines boisées
	for b in [[Vector2(0, -h - 3), Vector2(2 * h + 12, 6)], [Vector2(0, h + 3), Vector2(2 * h + 12, 6)],
			[Vector2(-h - 3, 0), Vector2(6, 2 * h + 12)], [Vector2(h + 3, 0), Vector2(6, 2 * h + 12)]]:
		_hill(region, b[0], b[1], 5.0, rng)

	# Jungle : collisions, relief, arbres et rochers tirés du plan
	_jungle_colliders(region)
	_jungle_relief(deco)
	_jungle_trees(rng)

	_river(deco)
	for team in 2:
		BaseBuilder.build(region, deco, team)
	_scatter_rocks()
	_flush_batches(deco)

	bake(region)
	return region


## (Re)cuit le maillage de navigation, puis ne garde que le sol praticable relié au centre de
## la carte. La cuisson produit aussi des polygones perchés sur les obstacles et, comme les
## boîtes de collision sont creuses, des îlots de sol à l'intérieur des massifs et des
## bâtiments : on les retire, pour qu'aucun point « praticable » ne soit une poche fermée.
## À rappeler après tout ajout d'obstacle sous la région (voir main.gd).
static func bake(region: NavigationRegion3D) -> void:
	if skip_bake:
		return
	var nm := region.navigation_mesh
	region.bake_navigation_mesh(false)
	var verts := nm.get_vertices()
	var count := nm.get_polygon_count()
	var polys: Array[PackedInt32Array] = []
	var parent := PackedInt32Array()
	parent.resize(count)
	var edge_owner := {}
	var start := -1
	var start_d := INF
	for i in count:
		var poly := nm.get_polygon(i)
		polys.append(poly)
		parent[i] = i
		var ground := true
		var center := Vector3.ZERO
		for vi in poly:
			center += verts[vi]
			if verts[vi].y > 0.6:
				ground = false
		if not ground:
			parent[i] = -1
			continue
		center /= poly.size()
		var d := center.x * center.x + center.z * center.z
		if d < start_d:
			start_d = d
			start = i
		# Deux polygones qui partagent une arête sont reliés
		for k in poly.size():
			var a := poly[k]
			var b := poly[(k + 1) % poly.size()]
			var key := Vector2i(mini(a, b), maxi(a, b))
			if edge_owner.has(key):
				var ra := _find(parent, i)
				var rb := _find(parent, edge_owner[key])
				if ra != rb:
					parent[ra] = rb
			else:
				edge_owner[key] = i
	if start < 0:
		return
	var main_root := _find(parent, start)
	nm.clear_polygons()
	for i in count:
		if parent[i] >= 0 and _find(parent, i) == main_root:
			nm.add_polygon(polys[i])
	region.navigation_mesh = null
	region.navigation_mesh = nm


static func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


# --- Matériaux ----------------------------------------------------------------

## Libère les textures partagées (à la fermeture).
static func release() -> void:
	_noise_tex = null
	_normal_tex = null
	_mat_cache.clear()


static func _ensure_noise() -> void:
	if _noise_tex != null:
		return
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.012
	fn.fractal_octaves = 5
	fn.seed = 42
	_noise_tex = NoiseTexture2D.new()
	_noise_tex.width = 512
	_noise_tex.height = 512
	_noise_tex.seamless = true
	_noise_tex.generate_mipmaps = true
	_noise_tex.noise = fn
	var fn2 := FastNoiseLite.new()
	fn2.noise_type = FastNoiseLite.TYPE_CELLULAR
	fn2.frequency = 0.04
	fn2.seed = 7
	_normal_tex = NoiseTexture2D.new()
	_normal_tex.width = 512
	_normal_tex.height = 512
	_normal_tex.seamless = true
	_normal_tex.as_normal_map = true
	_normal_tex.bump_strength = 6.0
	_normal_tex.generate_mipmaps = true
	_normal_tex.noise = fn2


## Collines : herbe sur le dessus, roche sur les pentes.
static func _hill_mat() -> ShaderMaterial:
	if _mat_cache.has("hill"):
		return _mat_cache["hill"]
	_ensure_noise()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	m.set_shader_parameter("color_a", Color(0.17, 0.27, 0.12))
	m.set_shader_parameter("color_b", Color(0.27, 0.36, 0.16))
	m.set_shader_parameter("color_detail", Color(0.12, 0.19, 0.09))
	m.set_shader_parameter("detail_scale", 0.4)
	m.set_shader_parameter("normal_depth", 1.0)
	m.set_shader_parameter("slope_mix", 1.0)
	m.set_shader_parameter("noise_tex", _noise_tex)
	m.set_shader_parameter("normal_tex", _normal_tex)
	_mat_cache["hill"] = m
	return m


static func _ground_mat() -> ShaderMaterial:
	_ensure_noise()
	_paint_mask()
	var img := Image.create_from_data(MASK_RES, MASK_RES, false, Image.FORMAT_RGB8, _mask)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	m.set_shader_parameter("noise_tex", _noise_tex)
	m.set_shader_parameter("normal_tex", _normal_tex)
	m.set_shader_parameter("mask_tex", ImageTexture.create_from_image(img))
	m.set_shader_parameter("mask_extent", MASK_EXTENT)
	m.set_shader_parameter("jungle_tex", _jungle_texture())
	return m


## Texture de la jungle lue par le sol : R = sous-bois (sol sombre sous les arbres),
## G = hautes terres (sol sec et pierreux), B = rampes d'accès aux hautes terres (dalles).
static func _jungle_texture() -> ImageTexture:
	var n := JungleLayout.N
	var data := PackedByteArray()
	data.resize(n * n * 3)
	for cz in range(1, n - 1):
		for cx in range(1, n - 1):
			var i := cz * n + cx
			match JungleLayout.cells[i]:
				JungleLayout.TALL:
					data[i * 3] = 255
				JungleLayout.LOW:
					data[i * 3] = 150
			if JungleLayout.level[i] == 1:
				data[i * 3 + 1] = 255
			elif JungleLayout.cells[i] == JungleLayout.FREE:
				# Rampe : cellule libre du bas qui touche les hautes terres
				for j in [i - 1, i + 1, i - n, i + n, i - n - 1, i - n + 1, i + n - 1, i + n + 1, i - 2, i + 2, i - 2 * n, i + 2 * n]:
					if j >= 0 and j < n * n and JungleLayout.level[j] == 1 and JungleLayout.cells[j] == JungleLayout.FREE:
						data[i * 3 + 2] = 255
						break
	return ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data))


# --- Masque des chemins -------------------------------------------------------

static func _paint_mask() -> void:
	_mask = PackedByteArray()
	_mask.resize(MASK_RES * MASK_RES * 3)
	_mask.fill(0)
	# Berges de la rivière (terre), un peu plus larges que l'eau
	_paint_segment(0, Vector2(-104, -104), Vector2(104, 104), 6.4, 1.6)
	# Voies, adoucies pour arrondir les virages
	for lane in Game.LANE_NAMES:
		var pts: Array[Vector2] = []
		for v in Game.lane_path(lane, Game.BLUE):
			pts.append(Vector2(v.x, v.z))
		pts = _chaikin(pts, 3)
		for i in range(pts.size() - 1):
			_paint_segment(0, pts[i], pts[i + 1], 4.3, 2.2)
	# Sentiers de la jungle (étroits) et terre battue des clairières des camps
	for q in 4:
		for path in JungleLayout.smoothed_corridors():
			var pts: PackedVector2Array = path[1]
			for i in range(pts.size() - 1):
				_paint_segment(0, transform_point(pts[i], q), transform_point(pts[i + 1], q), 0.5, 1.2)
		for camp in QUADRANT_CAMPS:
			var cp := transform_point(camp["pos"], q)
			_paint_segment(0, cp, cp, 2.6, 2.6)
	for team in 2:
		var c := base_center(team)
		# Place du village (carré aux coins arrondis)
		_paint_box(1, Vector2(c.x, c.z), Vector2(19.5, 19.5), 6.0, 2.5)
		# Rues pavées
		for st in BaseBuilder.STREETS:
			_paint_segment(2, BaseBuilder.mirror(st[0], team), BaseBuilder.mirror(st[1], team), 2.3, 0.8)
		# Parvis pavé devant l'église
		var fp: Vector3 = Game.FOUNTAIN_POS[team]
		_paint_box(2, Vector2(fp.x, fp.z), Vector2(4.5, 4.5), 3.0, 0.8)


## Lissage de Chaikin (garde les extrémités).
static func _chaikin(pts: Array[Vector2], iterations: int) -> Array[Vector2]:
	var cur := pts
	for _it in iterations:
		var out: Array[Vector2] = [cur[0]]
		for i in range(cur.size() - 1):
			var a := cur[i]
			var b := cur[i + 1]
			out.append(a.lerp(b, 0.25))
			out.append(a.lerp(b, 0.75))
		out.append(cur[cur.size() - 1])
		cur = out
	return cur


static func _to_px(v: float) -> float:
	return (v + MASK_EXTENT) / (2.0 * MASK_EXTENT) * MASK_RES


## Peint une bande arrondie : 1 au centre, 0,5 à `half_w`, 0 à `half_w + falloff`.
static func _paint_segment(ch: int, a: Vector2, b: Vector2, half_w: float, falloff: float) -> void:
	var px := 2.0 * MASK_EXTENT / MASK_RES
	var reach := half_w + falloff
	var x0 := maxi(0, int(_to_px(minf(a.x, b.x) - reach)))
	var x1 := mini(MASK_RES - 1, int(_to_px(maxf(a.x, b.x) + reach)) + 1)
	var y0 := maxi(0, int(_to_px(minf(a.y, b.y) - reach)))
	var y1 := mini(MASK_RES - 1, int(_to_px(maxf(a.y, b.y) + reach)) + 1)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.0001)
	for y in range(y0, y1 + 1):
		var wz := (y + 0.5) * px - MASK_EXTENT
		for x in range(x0, x1 + 1):
			var wx := (x + 0.5) * px - MASK_EXTENT
			var t := clampf(((wx - a.x) * ab.x + (wz - a.y) * ab.y) / len2, 0.0, 1.0)
			var dx := wx - (a.x + ab.x * t)
			var dz := wz - (a.y + ab.y * t)
			var d := sqrt(dx * dx + dz * dz)
			if d < reach:
				_mask_max(ch, x, y, d, half_w, falloff)


## Peint un rectangle aux coins arrondis.
static func _paint_box(ch: int, c: Vector2, half: Vector2, corner: float, falloff: float) -> void:
	var px := 2.0 * MASK_EXTENT / MASK_RES
	var inner := half - Vector2(corner, corner)
	var x0 := maxi(0, int(_to_px(c.x - half.x - falloff)))
	var x1 := mini(MASK_RES - 1, int(_to_px(c.x + half.x + falloff)) + 1)
	var y0 := maxi(0, int(_to_px(c.y - half.y - falloff)))
	var y1 := mini(MASK_RES - 1, int(_to_px(c.y + half.y + falloff)) + 1)
	for y in range(y0, y1 + 1):
		var wz := (y + 0.5) * px - MASK_EXTENT
		for x in range(x0, x1 + 1):
			var wx := (x + 0.5) * px - MASK_EXTENT
			var qx := maxf(absf(wx - c.x) - inner.x, 0.0)
			var qz := maxf(absf(wz - c.y) - inner.y, 0.0)
			_mask_max(ch, x, y, sqrt(qx * qx + qz * qz), corner, falloff)


static func _mask_max(ch: int, x: int, y: int, d: float, half_w: float, falloff: float) -> void:
	var v := int(clampf(0.5 - (d - half_w) / (2.0 * falloff), 0.0, 1.0) * 255.0)
	var idx := (y * MASK_RES + x) * 3 + ch
	if v > _mask[idx]:
		_mask[idx] = v


# --- Collines, bosquets, arbres, rochers ----------------------------------------

## Colline boisée des bordures : collision en boîte, maillage arrondi et bosselé, arbres et rochers.
static func _hill(parent: Node3D, c: Vector2, s: Vector2, height: float, rng: RandomNumberGenerator) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = Vector3(c.x, WALL_H / 2.0, c.y)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(s.x, WALL_H, s.y)
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)

	var half := s / 2.0 + Vector2(0.7, 0.7)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.16
	noise.fractal_octaves = 3
	noise.seed = rng.randi()
	var mi := MeshInstance3D.new()
	mi.mesh = _hill_mesh(c, half, height, noise)
	mi.material_override = _hill_mat()
	mi.position = Vector3(c.x, 0, c.y)
	parent.add_child(mi)

	# Arbres serrés et grands sur le dessus
	var n := int(s.x * s.y / 12.0) + 3
	for i in n:
		var lx := rng.randf_range(-s.x / 2.0 + 0.6, s.x / 2.0 - 0.6)
		var lz := rng.randf_range(-s.y / 2.0 + 0.6, s.y / 2.0 - 0.6)
		var y := _hill_height(Vector2(lx, lz), c, half, height, noise) - 0.25
		var idx := _pick_tree(rng)
		var sc := (rng.randf_range(2.2, 3.0) if idx < 2 else rng.randf_range(3.0, 4.2)) * 1.35
		_tree(idx, Vector3(c.x + lx, y, c.y + lz), sc, rng)
	# Rochers au pied des pentes
	var perim := 2.0 * (s.x + s.y)
	for i in int(perim / 7.0):
		var t := rng.randf() * perim
		var p: Vector2
		if t < s.x:
			p = Vector2(-s.x / 2.0 + t, -s.y / 2.0)
		elif t < s.x + s.y:
			p = Vector2(s.x / 2.0, -s.y / 2.0 + (t - s.x))
		elif t < 2.0 * s.x + s.y:
			p = Vector2(s.x / 2.0 - (t - s.x - s.y), s.y / 2.0)
		else:
			p = Vector2(-s.x / 2.0, s.y / 2.0 - (t - 2.0 * s.x - s.y))
		p *= rng.randf_range(0.82, 0.95)
		_rock(Vector3(c.x + p.x, -0.4, c.y + p.y), rng.randf_range(7.0, 13.0), rng)


## Maillage en « boîte arrondie » (superellipsoïde) déformée par du bruit, plus une jupe sous le sol.
static func _hill_mesh(c: Vector2, half: Vector2, height: float, noise: FastNoiseLite) -> ArrayMesh:
	var rings := 16
	var segs := 56
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings + 2:
		var theta := PI / 2.0 * minf(i, rings) / rings
		for j in segs + 1:
			var phi := TAU * j / segs
			var p: Vector3
			if i <= rings:
				p = _hill_point(theta, phi, c, half, height, noise)
			else:
				p = _hill_point(PI / 2.0, phi, c, half, height, noise) * Vector3(1.03, 0, 1.03) + Vector3(0, -0.8, 0)
			st.set_uv(Vector2(float(j) / segs, float(i) / (rings + 1)))
			st.add_vertex(p)
	for i in rings + 1:
		for j in segs:
			var a := i * (segs + 1) + j
			var b := a + segs + 1
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(b)
			st.add_index(a + 1)
			st.add_index(b + 1)
			st.add_index(b)
	st.generate_normals()
	return st.commit()


static func _hill_point(theta: float, phi: float, c: Vector2, half: Vector2, height: float, noise: FastNoiseLite) -> Vector3:
	var vx := sin(theta) * cos(phi)
	var vy := cos(theta)
	var vz := sin(theta) * sin(phi)
	var x := signf(vx) * pow(absf(vx), HILL_K) * half.x
	var z := signf(vz) * pow(absf(vz), HILL_K) * half.y
	var y := pow(maxf(vy, 0.0), HILL_K) * height
	var n := noise.get_noise_2d(c.x + x, c.y + z)
	var r := 1.0 + n * 0.1
	return Vector3(x * r, y * (1.0 + n * 0.35), z * r)


## Hauteur approximative de la colline en un point local (pour poser les arbres).
static func _hill_height(l: Vector2, c: Vector2, half: Vector2, height: float, noise: FastNoiseLite) -> float:
	var nx := clampf(absf(l.x) / half.x, 0.0, 1.0)
	var nz := clampf(absf(l.y) / half.y, 0.0, 1.0)
	var s := pow(nx, 2.0 / HILL_K) + pow(nz, 2.0 / HILL_K)
	if s >= 1.0:
		return 0.0
	var y := pow(sqrt(1.0 - s), HILL_K) * height
	return y * (1.0 + noise.get_noise_2d(c.x + l.x, c.y + l.y) * 0.35)


# --- Jungle -------------------------------------------------------------------

## Collisions de la jungle : les cellules pleines du plan sont regroupées en rectangles
## (une boîte par rectangle). Deux corps statiques : l'emprise exacte, vue seulement par la
## cuisson de la navigation, et des boîtes un peu en retrait pour la physique des unités. La
## lisière est en escalier : avec ce retrait, une unité qui suit le maillage (marge de 0,5)
## ne vient jamais buter dans un angle.
static func _jungle_colliders(region: Node3D) -> void:
	var n := JungleLayout.N
	var cells := JungleLayout.cells
	var sb := StaticBody3D.new()
	sb.name = "JungleFootprint"
	sb.collision_layer = NAV_ONLY_LAYER
	sb.collision_mask = 0
	region.add_child(sb)
	var solid := StaticBody3D.new()
	solid.name = "JungleColliders"
	solid.collision_layer = 1
	solid.collision_mask = 0
	region.add_child(solid)
	var shapes := {}
	var open := {} # bande [x0, x1[ -> ligne où elle a commencé (fusion des bandes identiques)
	for cz in n + 1:
		var runs := {}
		if cz < n:
			var cx := 0
			while cx < n:
				if cells[cz * n + cx] == JungleLayout.FREE:
					cx += 1
					continue
				var x0 := cx
				while cx < n and cells[cz * n + cx] != JungleLayout.FREE:
					cx += 1
				runs[Vector2i(x0, cx)] = true
		for key: Vector2i in open.keys():
			if runs.has(key):
				continue
			var z0: int = open[key]
			var size := Vector3(key.y - key.x, WALL_H, cz - z0)
			if not shapes.has(size):
				var bs := BoxShape3D.new()
				bs.size = size
				shapes[size] = bs
			var inner := Vector3(size.x - 2.0 * BODY_INSET, WALL_H, size.z - 2.0 * BODY_INSET)
			if not shapes.has(inner):
				var bs := BoxShape3D.new()
				bs.size = inner
				shapes[inner] = bs
			for pair: Array in [[sb, size], [solid, inner]]:
				var cs := CollisionShape3D.new()
				cs.shape = shapes[pair[1]]
				cs.position = Vector3((key.x + key.y) / 2.0 - JungleLayout.HALF, WALL_H / 2.0, (z0 + cz) / 2.0 - JungleLayout.HALF)
				(pair[0] as StaticBody3D).add_child(cs)
			open.erase(key)
		for key: Vector2i in runs:
			if not open.has(key):
				open[key] = cz


## Relief de la jungle : la hauteur monte depuis la lisière jusqu'au plateau de chaque zone
## (crête rocheuse, colline, bosquet de plaine), avec des bosses. Un maillage par bloc de carte.
static func _jungle_relief(deco: Node3D) -> void:
	var n := JungleLayout.N
	var w := n + 1
	var cells := JungleLayout.cells
	_corner_h.resize(w * w)
	_corner_h.fill(0.0)
	var tint := PackedColorArray()
	tint.resize(w * w)
	var bump := FastNoiseLite.new()
	bump.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	bump.frequency = 0.12
	bump.fractal_octaves = 2
	bump.seed = 5
	for cz in range(1, n):
		for cx in range(1, n):
			var i11 := cz * n + cx
			var i01 := i11 - 1
			var i10 := i11 - n
			var i00 := i10 - 1
			if cells[i00] == JungleLayout.FREE or cells[i10] == JungleLayout.FREE \
					or cells[i01] == JungleLayout.FREE or cells[i11] == JungleLayout.FREE:
				continue
			var ed := (JungleLayout.edge_dist[i00] + JungleLayout.edge_dist[i10] + JungleLayout.edge_dist[i01] + JungleLayout.edge_dist[i11]) / 4.0 - 0.5
			var rg := (JungleLayout.ridge[i00] + JungleLayout.ridge[i10] + JungleLayout.ridge[i01] + JungleLayout.ridge[i11]) / 4.0
			var gv := (JungleLayout.grove[i00] + JungleLayout.grove[i10] + JungleLayout.grove[i01] + JungleLayout.grove[i11]) / 4.0
			var top := (JungleLayout.plateau[i00] + JungleLayout.plateau[i10] + JungleLayout.plateau[i01] + JungleLayout.plateau[i11]) / 4.0
			var k := smoothstep(0.0, lerpf(2.5, 2.1, rg), ed)
			var hh := top * k + bump.get_noise_2d(cx, cz) * 0.7 * minf(1.0, ed / 2.0) * (1.0 + rg)
			_corner_h[cz * w + cx] = maxf(hh, 0.15)
			tint[cz * w + cx] = Color(rg, gv, 0.0)

	for bz in n / CHUNK:
		for bx in n / CHUNK:
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var colors := PackedColorArray()
			var indices := PackedInt32Array()
			for cz in range(bz * CHUNK, (bz + 1) * CHUNK):
				for cx in range(bx * CHUNK, (bx + 1) * CHUNK):
					if cells[cz * n + cx] == JungleLayout.FREE:
						continue
					var base := verts.size()
					for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var gx := cx + corner.x
						var gz := cz + corner.y
						var hh := _corner_h[gz * w + gx]
						var jx := fposmod(sin(gx * 127.1 + gz * 311.7) * 43758.5453, 1.0) - 0.5
						var jz := fposmod(sin(gx * 269.5 + gz * 183.3) * 43758.5453, 1.0) - 0.5
						verts.append(Vector3(gx - JungleLayout.HALF + jx * 0.44, hh if hh > 0.0 else -0.12, gz - JungleLayout.HALF + jz * 0.44))
						var hl := _corner_h[gz * w + maxi(gx - 1, 0)]
						var hr := _corner_h[gz * w + mini(gx + 1, n)]
						var hu := _corner_h[maxi(gz - 1, 0) * w + gx]
						var hd := _corner_h[mini(gz + 1, n) * w + gx]
						normals.append(Vector3(hl - hr, 2.0, hu - hd).normalized())
						colors.append(tint[gz * w + gx])
					# Diagonale choisie le long de la plus faible dénivelée (arêtes plus douces)
					if absf(verts[base].y - verts[base + 2].y) <= absf(verts[base + 1].y - verts[base + 3].y):
						indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
					else:
						indices.append_array([base, base + 1, base + 3, base + 1, base + 2, base + 3])
			if verts.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = _hill_mat()
			deco.add_child(mi)


## Hauteur du relief de la jungle en un point (0 hors de la forêt).
static func _relief_height(x: float, z: float) -> float:
	var n := JungleLayout.N
	var w := n + 1
	var fx := clampf(x + JungleLayout.HALF, 0.0, n - 0.001)
	var fz := clampf(z + JungleLayout.HALF, 0.0, n - 0.001)
	var cx := int(fx)
	var cz := int(fz)
	var tx := fx - cx
	var tz := fz - cz
	var i := cz * w + cx
	return lerpf(lerpf(_corner_h[i], _corner_h[i + 1], tx), lerpf(_corner_h[i + w], _corner_h[i + w + 1], tx), tz)


## Arbres et rochers de la jungle. Les arbres sont petits en lisière et grandissent vers
## l'intérieur du massif : vus par la caméra plongeante, ils ne masquent presque pas les sentiers.
static func _jungle_trees(rng: RandomNumberGenerator) -> void:
	var n := JungleLayout.N
	for cz in n:
		for cx in n:
			var i := cz * n + cx
			var kind := JungleLayout.cells[i]
			if kind == JungleLayout.FREE:
				continue
			var x := cx + 0.5 - JungleLayout.HALF
			var z := cz + 0.5 - JungleLayout.HALF
			var px := x + rng.randf_range(-0.45, 0.45)
			var pz := z + rng.randf_range(-0.45, 0.45)
			var hh := _relief_height(px, pz)
			if kind == JungleLayout.LOW:
				if rng.randf() < 0.85:
					_rock(Vector3(px, hh - 0.3, pz), rng.randf_range(9.0, 14.0), rng)
				continue
			var ed := JungleLayout.edge_dist[i]
			var rg := JungleLayout.ridge[i]
			if ed <= 1.01 and rng.randf() < 0.13:
				_rock(Vector3(x + rng.randf_range(-0.4, 0.4), -0.25, z + rng.randf_range(-0.4, 0.4)), rng.randf_range(5.0, 9.0), rng)
			if rng.randf() < 0.2 * rg:
				_rock(Vector3(px, hh - 0.35, pz), rng.randf_range(6.0, 11.0), rng)
			if JungleLayout.clump[i] == 1:
				# Bouquet isolé : arbres hauts et serrés, repère visible autour duquel on tourne
				if rng.randf() < 0.95:
					var single := 2 + rng.randi() % 2
					_tree(single, Vector3(px, hh - 0.2, pz), rng.randf_range(3.3, 4.4) / float(TREE_HEIGHTS[single]), rng)
				continue
			var p := 0.62 + 0.2 * JungleLayout.grove[i] - 0.4 * rg
			if ed > 2.5:
				p *= 0.72
			if rng.randf() >= p:
				continue
			px = x + rng.randf_range(-0.45, 0.45)
			pz = z + rng.randf_range(-0.45, 0.45)
			hh = _relief_height(px, pz)
			var idx := _pick_tree(rng)
			var cap := (VIEW_HIDE + ed - 0.5) / VIEW_TAN - hh
			var th := minf(cap, float(TREE_HEIGHTS[idx]) * float(TREE_MAX_SCALE[idx])) * rng.randf_range(0.78, 1.0)
			_tree(idx, Vector3(px, hh - 0.2, pz), maxf(th, 1.5) / float(TREE_HEIGHTS[idx]), rng)


static func _pick_tree(rng: RandomNumberGenerator) -> int:
	var r := rng.randf()
	for i in TREE_WEIGHTS.size():
		r -= float(TREE_WEIGHTS[i])
		if r <= 0.0:
			return i
	return 0


static func _tree(idx: int, pos: Vector3, sc: float, rng: RandomNumberGenerator) -> void:
	_add_instance(TREE_MODELS[idx], Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), pos))


static func _rock(pos: Vector3, sc: float, rng: RandomNumberGenerator) -> void:
	var stretch := Vector3(sc * rng.randf_range(0.85, 1.15), sc * rng.randf_range(0.7, 1.2), sc * rng.randf_range(0.85, 1.15))
	var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(stretch)
	_add_instance(ROCK_MODELS[rng.randi() % ROCK_MODELS.size()], Transform3D(basis, pos))


# --- Décor instancié (MultiMesh) --------------------------------------------------

## Arbres et rochers ne sont pas des nœuds : leurs transformations sont rangées par modèle et
## par bloc de carte, puis rendues par un MultiMesh par groupe (peu d'appels de dessin, et les
## blocs hors champ ne sont pas dessinés).
static func _add_instance(model: String, xf: Transform3D) -> void:
	var bx := clampi(int((xf.origin.x + 110.0) / CHUNK), 0, 4)
	var bz := clampi(int((xf.origin.z + 110.0) / CHUNK), 0, 4)
	var key := "%s|%d" % [model, bz * 5 + bx]
	if not _batches.has(key):
		_batches[key] = []
	(_batches[key] as Array).append(xf)


static func _flush_batches(parent: Node3D) -> void:
	for key: String in _batches:
		var list: Array = _batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _model_mesh(key.get_slice("|", 0))
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		parent.add_child(mmi)
	_batches.clear()


## Maillage d'un modèle KayKit (premier MeshInstance3D de la scène), matériaux rendus mats.
static func _model_mesh(path: String) -> Mesh:
	if _mesh_cache.has(path):
		return _mesh_cache[path]
	var scene := (load(path) as PackedScene).instantiate()
	var mesh: Mesh = null
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		mesh = (node as MeshInstance3D).mesh
		break
	scene.free()
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or mat.has_meta("matte"):
			continue
		mat.set_meta("matte", true)
		mat.roughness = MATTE_ROUGHNESS
		mat.metallic = 0.0
		mat.metallic_specular = MATTE_SPECULAR
		mat.albedo_color = mat.albedo_color * MATTE_TONE
		if TREE_MODELS.has(path):
			mat.albedo_color = mat.albedo_color * TREE_TONE
	_mesh_cache[path] = mesh
	return mesh


## Rivière : bande d'eau animée aux bords fondus (les berges sont dans le masque du sol).
static func _river(parent: Node3D) -> void:
	_ensure_noise()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("noise_tex", _noise_tex)
	m.set_shader_parameter("normal_tex", _normal_tex)
	var a := Vector3(-104, 0, -104)
	var b := Vector3(104, 0, 104)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12.0, a.distance_to(b))
	mi.mesh = pm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(0, 0.03, 0)
	mi.rotation.y = atan2(b.x - a.x, b.z - a.z)
	parent.add_child(mi)


## Cailloux décoratifs (sans collision) dans les zones libres de la jungle, loin des voies,
## de la rivière, des bases et des camps.
static func _scatter_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 6000:
		tries += 1
		var p := Vector2(rng.randf_range(-95, 95), rng.randf_range(-95, 95))
		if not _rock_spot_ok(p):
			continue
		# Petits groupes de 1 à 3 cailloux
		for k in rng.randi_range(1, 3):
			var o := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) if k > 0 else Vector2.ZERO
			_rock(Vector3(p.x + o.x, -0.1, p.y + o.y), rng.randf_range(3.5, 6.5) / (1.0 + k * 0.35), rng)
		placed += 1


static func _rock_spot_ok(p: Vector2) -> bool:
	if absf(p.x - p.y) / sqrt(2.0) < 7.0:
		return false
	for team in 2:
		var c := base_center(team)
		if absf(p.x - c.x) < 30.0 and absf(p.y - c.z) < 30.0:
			return false
	var v3 := Vector3(p.x, 0, p.y)
	for lane in Game.LANE_NAMES:
		var path := Game.lane_path(lane, Game.BLUE)
		for i in range(path.size() - 1):
			var q := Geometry3D.get_closest_point_to_segment(v3, path[i], path[i + 1])
			if q.distance_to(v3) < 6.5:
				return false
	for o: Vector2 in [Vector2.ZERO, Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2)]:
		if not JungleLayout.is_free(p.x + o.x, p.y + o.y):
			return false
	for camp in QUADRANT_CAMPS:
		for q in 4:
			if transform_point(camp["pos"], q).distance_to(p) < 6.0:
				return false
	return true


static func _solid(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = center
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = Unit.box_mesh(size)
	mi.material_override = mat
	sb.add_child(mi)
	parent.add_child(sb)
