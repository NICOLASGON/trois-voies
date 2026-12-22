class_name FogOfWar
extends Node
## Brouillard de guerre, avec ligne de vue et niveaux de terrain.
## - Calcule, pour chaque équipe, quelles unités elle voit : il faut être dans le rayon de vision
##   d'un allié (ou de l'église) ET que rien de haut (arbres, colline, crête, rempart) ne coupe
##   la ligne entre les deux (JungleLayout.sight_clear). On se cache donc en passant derrière
##   les arbres, pas autrement.
## - Hautes terres : depuis le bas, on ne voit pas ce qui se trouve sur un plateau ; depuis le
##   plateau, on voit en contrebas. Il faut une unité en haut pour y voir.
## - Masque les unités ennemies et neutres hors de la vue du joueur (écran, mini-carte, barres
##   de vie).
## - Produit la carte de vision utilisée par le shader plein écran et la mini-carte : chaque
##   source de vision y dessine son polygone de visibilité (rayons arrêtés par les obstacles).
## - Masque les effets (sorts, projectiles, zones, téléportations) posés hors de la vue du joueur :
##   voir « Effets » plus bas. Ceux de son équipe et ses retours d'interface restent montrés.
## - En altitude (Unit.aloft), une unité voit par-dessus tout ce qui se trouve dans son rayon, et rien
##   ne la cache à un adversaire dont elle est dans le rayon.
## Les bâtiments (tours, donjons) restent toujours visibles.

const RES := 256 ## taille de la carte de vision (1 pixel ≈ 0,8 unité)
const UPDATE_INTERVAL := 0.1
const FOUNTAIN_VISION := 16.0
const RAYS_HERO := 96 ## rayons du polygone de vision d'un héros
const RAYS_OTHER := 40 ## … et des autres sources (sbires, tours, tourelles)
const FX_TEAM := &"fx_team" ## méta d'un effet : équipe de son auteur (-1 inconnue, FX_ALWAYS toujours montré)
const FX_ALWAYS := -2
const FX_HIDDEN := &"fx_hidden" ## méta d'un visuel d'effet masqué par le brouillard

var texture: Texture2D
var _viewport: SubViewport
var _canvas: VisionCanvas
var _timer := 0.0
var _frame := 0
var _quad: MeshInstance3D
var _polys := {} ## identifiant de source -> polygone de vision (pixels de la carte)
var _dirs := {} ## nombre de rayons -> directions unitaires
var _headless := false
var _sources: Array = [[], []] ## sources de vision de chaque équipe au dernier calcul
var _fx_cells := {} ## case de la carte -> vue par le joueur (mémoire de _cell_seen, vidée à chaque calcul)


## Dessine les polygones de vision dans la carte (éventails de triangles autour de chaque source).
class VisionCanvas extends Node2D:
	var fans: Array[PackedVector2Array] = []
	var _indices := {}

	func _draw() -> void:
		var item := get_canvas_item()
		draw_rect(Rect2(0, 0, FogOfWar.RES, FogOfWar.RES), Color(0, 0, 0, 1))
		var clear := PackedColorArray([Color(0, 0, 0, 0)])
		for pts in fans:
			var n := pts.size() - 1
			if not _indices.has(n):
				var idx := PackedInt32Array()
				for i in n:
					idx.append_array([0, i + 1, (i + 1) % n + 1])
				_indices[n] = idx
			RenderingServer.canvas_item_add_triangle_array(item, _indices[n], pts, clear)


func _ready() -> void:
	JungleLayout.build()
	_headless = DisplayServer.get_name() == "headless"
	_viewport = SubViewport.new()
	_viewport.name = "VisionMap"
	_viewport.size = Vector2i(RES, RES)
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.msaa_2d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_viewport)
	_canvas = VisionCanvas.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fog_vision.gdshader")
	_canvas.material = mat
	_viewport.add_child(_canvas)
	texture = _viewport.get_texture()
	for n in [RAYS_HERO, RAYS_OTHER]:
		var dirs := PackedVector2Array()
		for i in n:
			dirs.append(Vector2.from_angle(TAU * i / n))
		_dirs[n] = dirs
	_update()
	_refresh_vision_map()
	if Game.fx_root != null and not _headless:
		Game.fx_root.child_entered_tree.connect(_on_fx_added)
		# juste avant le rendu : un effet né pendant l'image est masqué avant d'avoir été dessiné
		RenderingServer.frame_pre_draw.connect(_cull_effects)


## Crée le quad de post-traitement, enfant de la caméra.
func attach_to_camera(cam: Camera3D) -> void:
	_quad = MeshInstance3D.new()
	_quad.name = "FogQuad"
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	_quad.mesh = q
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/fog.gdshader")
	mat.set_shader_parameter("fog_tex", texture)
	mat.set_shader_parameter("map_half", Game.MAP_HALF)
	mat.set_shader_parameter("strength", 0.86)
	mat.render_priority = 100
	_quad.material_override = mat
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.extra_cull_margin = 16384.0
	_quad.position = Vector3(0, 0, -1)
	cam.add_child(_quad)


## Affiche ou masque le voile du brouillard à l'écran (les règles de vision restent actives).
func set_veil_visible(on: bool) -> void:
	if _quad != null:
		_quad.visible = on


func _physics_process(delta: float) -> void:
	_frame += 1
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_update()
	_refresh_vision_map()


# --- Qui voit qui -------------------------------------------------------------

func _update() -> void:
	var sources: Array = [[], []] # par équipe : [x, z, rayon, rayon sans obstacle]
	for t in 2:
		var fp: Vector3 = Game.FOUNTAIN_POS[t]
		sources[t].append([fp.x, fp.z, FOUNTAIN_VISION, JungleLayout.clearance(fp.x, fp.z)])
	for u in Game.units:
		if u.dead or u.vision_radius <= 0.0 or u.team == Game.NEUTRAL:
			continue
		var p := u.global_position
		# en altitude, rien ne gêne la vue (marge : rayon des unités vues au bord)
		sources[u.team].append([p.x, p.z, u.vision_radius, u.vision_radius + 10.0 if u.aloft else JungleLayout.clearance(p.x, p.z)])

	# Révélation de l'invisible : par équipe, [x, z, rayon].
	var reveal: Array = [[], []]
	for u in Game.units:
		if not u.dead and u.true_sight > 0.0 and u.team != Game.NEUTRAL:
			reveal[u.team].append([u.global_position.x, u.global_position.z, u.true_sight])

	_sources = sources
	_fx_cells.clear()
	# Chez un client, l'hôte fait foi pour ce que voit l'équipe du joueur (il ne transmet pas la
	# position des unités cachées : leur marionnette garde une position périmée).
	var client := Net.is_client()
	for u in Game.units:
		for t in 2:
			if u.team == t or u.kind == Unit.Kind.TOWER or u.kind == Unit.Kind.NEXUS:
				u.visible_to[t] = true
				continue
			if client and t == Game.local_team:
				u.visible_to[t] = not u.net_hidden
				continue
			if u.stealth and not _revealed(u.global_position, reveal[t]):
				u.visible_to[t] = false
				continue
			u.visible_to[t] = _seen(u.global_position, u.radius, sources[t], u.aloft)

	# Ce que voit le joueur
	var pt := Game.local_team
	for u in Game.units:
		u.set_fog_hidden(not u.visible_to[pt])


## Vrai si le point est dans le rayon d'une source de révélation (unités invisibles).
func _revealed(p: Vector3, srcs: Array) -> bool:
	for s in srcs:
		var dx: float = p.x - s[0]
		var dz: float = p.z - s[1]
		if dx * dx + dz * dz <= s[2] * s[2]:
			return true
	return false


## Vrai si l'équipe `team` voit le point `p` (filtrage des événements localisés en réseau).
func point_visible(team: int, p: Vector3) -> bool:
	return team >= 0 and team < 2 and _seen(p, 0.5, _sources[team])


## Vrai si une source voit le point : dans son rayon, sans obstacle haut entre les deux,
## et pas en contrebas d'un plateau où se tient la cible.
func _seen(p: Vector3, r: float, srcs: Array, high := false) -> bool:
	for s in srcs:
		var sx: float = s[0]
		var sz: float = s[1]
		var rr: float = s[2] + r
		var dx := p.x - sx
		var dz := p.z - sz
		var d2 := dx * dx + dz * dz
		if d2 > rr * rr:
			continue
		var open := maxf(s[3], 0.0)
		if high or d2 <= open * open or JungleLayout.sight_clear(sx, sz, p.x, p.z):
			return true
	return false


# --- Carte de vision ------------------------------------------------------------

## Met à jour les polygones de vision de l'équipe du joueur et redessine la carte. Le calcul
## est étalé : le héros du joueur est rafraîchi une image sur deux, les autres héros une sur
## trois, les sbires une sur six, et les sources immobiles une seule fois.
func _refresh_vision_map() -> void:
	if _headless:
		return
	var pt := Game.local_team
	var polys := {}
	var fp: Vector3 = Game.FOUNTAIN_POS[pt]
	polys[0] = _polys[0] if _polys.has(0) else _vision_polygon(fp.x, fp.z, FOUNTAIN_VISION, RAYS_OTHER)
	for u in Game.units:
		if u.dead or u.team != pt or u.vision_radius <= 0.0:
			continue
		var id := u.get_instance_id()
		var period := 6
		if not u.can_move:
			period = 0
		elif u == Game.local_hero:
			period = 2
		elif u.kind == Unit.Kind.HERO:
			period = 3
		if _polys.has(id) and (period == 0 or (_frame + id) % period != 0):
			polys[id] = _polys[id]
		else:
			var p := u.global_position
			polys[id] = _vision_polygon(p.x, p.z, u.vision_radius, RAYS_HERO if u.kind == Unit.Kind.HERO else RAYS_OTHER, u.aloft)
	_polys = polys
	_canvas.fans.assign(polys.values())
	_canvas.queue_redraw()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Polygone de visibilité d'une source : centre, puis un point par rayon, arrêté au premier obstacle haut.
func _vision_polygon(x: float, z: float, radius: float, rays: int, high := false) -> PackedVector2Array:
	var k := RES / (2.0 * Game.MAP_HALF)
	var h := Game.MAP_HALF
	var pts := PackedVector2Array()
	pts.resize(rays + 1)
	pts[0] = Vector2((x + h) * k, (z + h) * k)
	var open := high or JungleLayout.clearance(x, z) >= radius
	var dirs: PackedVector2Array = _dirs[rays]
	for i in rays:
		var d := dirs[i]
		var reach := radius if open else JungleLayout.ray_reach(x, z, d.x, d.y, radius)
		pts[i + 1] = Vector2((x + d.x * reach + h) * k, (z + d.y * reach + h) * k)
	return pts


# --- Effets ---------------------------------------------------------------------

## Les effets vivent sous Game.fx_root, hors des unités : rien ne les masque avec elles. Avant
## chaque image, tout visuel d'un effet posé hors de la vue du joueur est masqué, et il reparaît
## quand l'endroit est vu. Le masquage se fait visuel par visuel (maillage, particules, texte,
## lumière), pas par effet : un effet à deux bouts (téléportation, projectile en vol) ne montre que
## ce qui est en vue. Il passe par `visible` : retirer le visuel de ses couches de rendu laisse des
## liaisons périmées avec les lumières dans le moteur (« indexing did not unpair geometries »).
## Restent toujours montrés : les effets de l'équipe du joueur (un sort lancé dans le brouillard se
## voit tomber, comme en réseau où l'hôte l'envoie toujours à l'équipe de l'auteur) et les retours
## d'interface (always_show : visée, repère de clic, signaux, textes réservés au joueur).

## Effet toujours montré, même dans le brouillard.
static func always_show(n: Node) -> void:
	n.set_meta(FX_TEAM, FX_ALWAYS)


## Nouvel effet : retient l'équipe de son auteur (sort ou objet en cours, tireur, poseur).
func _on_fx_added(n: Node) -> void:
	if n.has_meta(FX_TEAM):
		return
	var team := NetEvents.actor_team
	if n is Projectile:
		team = (n as Projectile).source_team
	elif n is GroundZone:
		team = (n as GroundZone).team
	elif n is Trap:
		team = (n as Trap).team
	n.set_meta(FX_TEAM, team)


func _cull_effects() -> void:
	if _quad == null or not _quad.visible or Game.fx_root == null or not is_instance_valid(Game.fx_root):
		return # sans voile (--no-fog, démo des effets), tout se voit
	var pt := Game.local_team
	for n in Game.fx_root.get_children():
		var team: int = n.get_meta(FX_TEAM, -1)
		if team != FX_ALWAYS and team != pt:
			_cull_fx(n, pt)


## Un visuel que l'effet tient lui-même caché (apparition différée) n'est pas touché : seul celui
## que le brouillard a masqué (FX_HIDDEN) est remontré.
func _cull_fx(n: Node, team: int) -> void:
	if n is VisualInstance3D:
		var v := n as VisualInstance3D
		if v.has_meta(FX_HIDDEN):
			if _fx_seen(v, team):
				v.remove_meta(FX_HIDDEN)
				v.visible = true
		elif v.visible and not _fx_seen(v, team):
			v.set_meta(FX_HIDDEN, true)
			v.visible = false
	for c in n.get_children():
		_cull_fx(c, team)


## Vrai si l'équipe voit le visuel : son centre, ou pour un maillage étendu (disque de zone, anneau,
## rayon) l'un des bouts de sa boîte englobante. Une zone à cheval sur la lisière se voit donc entière.
func _fx_seen(v: VisualInstance3D, team: int) -> bool:
	var xf := v.global_transform
	if not v is MeshInstance3D:
		return _cell_seen(team, xf.origin)
	var box := v.get_aabb()
	var c := box.get_center()
	if _cell_seen(team, xf * c):
		return true
	var e := box.size * 0.45
	for axis in 3:
		var o := Vector3.ZERO
		o[axis] = e[axis]
		if _cell_seen(team, xf * (c + o)) or _cell_seen(team, xf * (c - o)):
			return true
	return false


## point_visible par case d'une unité de côté, gardé jusqu'au prochain calcul de la vision.
func _cell_seen(team: int, p: Vector3) -> bool:
	var cx := floori(p.x)
	var cz := floori(p.z)
	var key := (cx + 4096) * 8192 + cz + 4096
	var seen: Variant = _fx_cells.get(key)
	if seen == null:
		seen = point_visible(team, Vector3(cx + 0.5, 0.0, cz + 0.5))
		_fx_cells[key] = seen
	return seen
