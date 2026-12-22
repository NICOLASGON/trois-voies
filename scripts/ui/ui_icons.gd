class_name UiIcons
extends RefCounted
## Pictogrammes vectoriels dessinés dans le code, partagés par toute l'interface :
##   - objets de la boutique (draw_item), en couleurs, dans un repère 100 × 100 ;
##   - emblèmes héraldiques des héros (draw_emblem), d'une seule teinte, à poser sur un écu ;
##   - alvéole d'objet (draw_socket).
## Les fonctions posent leur propre transformation : ne pas les appeler sous draw_set_transform.

const STEEL := Color("c9d2dc")
const STEEL_DARK := Color("7f8b99")
const LEATHER := Color("7a4e2c")
const LEATHER_DARK := Color("4f3019")
const WOOD := Color("8a5a2e")
const COPPER := Color("c8763a")
## Teintes des familles d'objets : Agilité en verts, Intelligence en bleus (Force : UiStyle.CRIMSON / OXBLOOD).
const AGI := Color("3f8a3a")
const AGI_LIGHT := Color("7fc46a")
const AGI_DARK := Color("245026")
const INT := Color("1c3a80")
const INT_GEM := Color("3d6fd2")
const INT_LIGHT := Color("7fb4ff")


## Alvéole sertie d'or où repose un objet (boutique, inventaire).
static func draw_socket(ci: CanvasItem, r: Rect2, filled: bool, hot := false) -> void:
	var rim := UiStyle.GOLD if hot else (UiStyle.GOLD_DARK if filled else UiStyle.BRONZE)
	var top := Color("3a2c22") if filled else UiStyle.IRON_DEEP
	var bottom := Color("1d1511") if filled else Color("120f0d")
	UiStyle.draw_plate(ci, r, top, bottom, minf(5.0, r.size.x * 0.14), rim, 1.5 if r.size.x < 44.0 else 2.0, false)
	# ombre intérieure du haut : l'alvéole paraît creusée
	var inner := r.grow(-4.0)
	ci.draw_polygon(PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), Vector2(inner.end.x, inner.position.y + inner.size.y * 0.35), Vector2(inner.position.x, inner.position.y + inner.size.y * 0.35)]),
		PackedColorArray([Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))


## Forme pleine cernée d'encre.
static func _shape(ci: CanvasItem, pts: PackedVector2Array, fill: Color, w := 3.0, outline := UiStyle.INK) -> void:
	if w > 0.0:
		var loop := pts.duplicate()
		loop.append(pts[0])
		ci.draw_polyline(loop, outline, w * 2.0, true)
	ci.draw_colored_polygon(pts, fill)


static func _disc(ci: CanvasItem, c: Vector2, r: float, fill: Color, w := 3.0) -> void:
	if w > 0.0:
		ci.draw_circle(c, r + w, UiStyle.INK, true, -1.0, true)
	ci.draw_circle(c, r, fill, true, -1.0, true)


static func _rot(pts: PackedVector2Array, angle: float, pivot := Vector2(50, 50)) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(pivot + (p - pivot).rotated(angle))
	return out


static func _begin(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_set_transform(r.position, 0.0, r.size / 100.0)


static func _end(ci: CanvasItem) -> void:
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- Objets -----------------------------------------------------------------------------------

## Dessine l'icône de l'objet `id` (voir Items.DATA) dans `r`. `dim` l'éteint (inabordable).
static func draw_item(ci: CanvasItem, id: String, r: Rect2, dim := false) -> void:
	_begin(ci, r)
	match id:
		"fer":
			_item_fer(ci)
		"plume":
			_item_plume(ci)
		"grimoire":
			_item_grimoire(ci)
		"diademe":
			_item_diademe(ci)
		"anneau":
			_item_anneau(ci)
		"fiole":
			_item_fiole(ci)
		"sword":
			_item_sword(ci)
		"mail":
			_item_mail(ci)
		"gants":
			_item_gants(ci)
		"boots":
			_boot(ci, true)
		"ruby":
			_item_ruby(ci)
		"orb":
			_item_orb(ci)
		"masse":
			_item_masse(ci)
		"griffe":
			_item_griffe(ci)
		"sceptre":
			_item_sceptre(ci)
		"larme":
			_item_larme(ci)
		"brassard":
			_item_brassard(ci)
		"cognee":
			_item_cognee(ci)
		"maillet":
			_item_maillet(ci)
		"haubert":
			_item_haubert(ci)
		"heart":
			_item_heart(ci)
		"bandeau":
			_item_bandeau(ci)
		"masque":
			_item_masque(ci)
		"cape":
			_item_cape(ci)
		"croc":
			_item_croc(ci)
		"jumelles":
			_item_jumelles(ci)
		"talisman":
			_item_talisman(ci)
		"encensoir":
			_item_encensoir(ci)
		"codex":
			_item_codex(ci)
		"ronces":
			_item_ronces(ci)
		"couronne":
			_item_couronne(ci)
		"errant":
			_item_errant(ci)
		"scapulaire":
			_item_scapulaire(ci)
		"reliquaire":
			_item_reliquaire(ci)
		"passage":
			_item_passage(ci)
		"blade":
			_item_blade(ci)
		"lanterne":
			_item_lanterne(ci)
		"cierge":
			_item_cierge(ci)
		_:
			_disc(ci, Vector2(50, 50), 22.0, UiStyle.GOLD)
	_end(ci)
	if dim:
		ci.draw_rect(r, Color(0.07, 0.05, 0.04, 0.55))


## Botte de cuir à revers doré ; `wings` ajoute les ailettes des Bottes de marche.
static func _boot(ci: CanvasItem, wings: bool) -> void:
	if wings:
		# ailettes (la vitesse)
		var wing := Color("efe6cf")
		_shape(ci, PackedVector2Array([Vector2(40, 40), Vector2(10, 22), Vector2(20, 38), Vector2(6, 40), Vector2(20, 50), Vector2(12, 58), Vector2(40, 58)]), wing)
		ci.draw_line(Vector2(38, 44), Vector2(18, 34), Color("b9ab8a"), 2.0, true)
		ci.draw_line(Vector2(38, 52), Vector2(16, 46), Color("b9ab8a"), 2.0, true)
	# tige et pied
	var boot := PackedVector2Array([Vector2(38, 16), Vector2(64, 16), Vector2(63, 50), Vector2(72, 58), Vector2(86, 64), Vector2(92, 74), Vector2(90, 82), Vector2(32, 82), Vector2(31, 62), Vector2(38, 50)])
	_shape(ci, boot, LEATHER)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(38, 16), Vector2(48, 16), Vector2(47, 50), Vector2(40, 62), Vector2(40, 82), Vector2(32, 82), Vector2(31, 62), Vector2(38, 50)]), LEATHER.lightened(0.18))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(63, 52), Vector2(72, 58), Vector2(86, 64), Vector2(92, 74), Vector2(90, 82), Vector2(60, 82), Vector2(74, 72)]), LEATHER_DARK)
	# semelle, revers doré, boucle
	_shape(ci, PackedVector2Array([Vector2(28, 80), Vector2(93, 80), Vector2(93, 88), Vector2(28, 88)]), Color("2a1c12"), 2.0)
	_shape(ci, PackedVector2Array([Vector2(34, 12), Vector2(68, 12), Vector2(67, 26), Vector2(35, 26)]), UiStyle.GOLD, 2.5)
	ci.draw_line(Vector2(36, 15), Vector2(66, 15), UiStyle.GOLD_LIGHT, 2.0)
	ci.draw_line(Vector2(36, 52), Vector2(66, 56), UiStyle.INK, 5.0, true)
	ci.draw_line(Vector2(37, 52), Vector2(65, 56), UiStyle.GOLD_DARK, 2.5, true)


## Épée droite, pointe en haut ; `tilt` l'incline.
static func _sword(ci: CanvasItem, tilt: float, blade_w: float, steel: Color, steel_dark: Color, guard_w: float) -> void:
	var w := blade_w
	var blade := PackedVector2Array([Vector2(50, 2), Vector2(50 + w, 16), Vector2(50 + w, 64), Vector2(50 - w, 64), Vector2(50 - w, 16)])
	_shape(ci, _rot(blade, tilt), steel)
	ci.draw_colored_polygon(_rot(PackedVector2Array([Vector2(50, 2), Vector2(50 + w, 16), Vector2(50 + w, 64), Vector2(50, 64)]), tilt), steel_dark)
	var fuller := _rot(PackedVector2Array([Vector2(50, 18), Vector2(50, 58)]), tilt)
	ci.draw_line(fuller[0], fuller[1], Color(1, 1, 1, 0.55), 1.6, true)
	# garde
	var guard := PackedVector2Array([Vector2(50 - guard_w, 62), Vector2(50 + guard_w, 62), Vector2(50 + guard_w + 3, 66), Vector2(50 + guard_w, 70), Vector2(50 - guard_w, 70), Vector2(50 - guard_w - 3, 66)])
	_shape(ci, _rot(guard, tilt), UiStyle.GOLD)
	var gl := _rot(PackedVector2Array([Vector2(50 - guard_w, 64), Vector2(50 + guard_w, 64)]), tilt)
	ci.draw_line(gl[0], gl[1], UiStyle.GOLD_LIGHT, 1.6, true)
	# fusée et pommeau
	_shape(ci, _rot(PackedVector2Array([Vector2(46, 70), Vector2(54, 70), Vector2(54, 86), Vector2(46, 86)]), tilt), LEATHER_DARK)
	for k in 3:
		var band := _rot(PackedVector2Array([Vector2(46, 74 + k * 4.5), Vector2(54, 72.5 + k * 4.5)]), tilt)
		ci.draw_line(band[0], band[1], LEATHER.lightened(0.2), 1.4, true)
	var pommel := _rot(PackedVector2Array([Vector2(50, 91)]), tilt)[0]
	_disc(ci, pommel, 5.5, UiStyle.GOLD)


static func _item_sword(ci: CanvasItem) -> void:
	_sword(ci, PI * 0.25, 5.5, STEEL, STEEL_DARK, 15.0)


static func _item_blade(ci: CanvasItem) -> void:
	# halo doré de la lame du vaillant
	ci.draw_circle(Vector2(50, 40), 40.0, Color(1.0, 0.85, 0.4, 0.14), true, -1.0, true)
	ci.draw_circle(Vector2(50, 40), 27.0, Color(1.0, 0.85, 0.4, 0.16), true, -1.0, true)
	# garde ailée
	for sgn in [-1.0, 1.0]:
		var wing := PackedVector2Array([Vector2(50 + sgn * 8, 60), Vector2(50 + sgn * 26, 50), Vector2(50 + sgn * 40, 54), Vector2(50 + sgn * 31, 60), Vector2(50 + sgn * 36, 68), Vector2(50 + sgn * 22, 66), Vector2(50 + sgn * 8, 72)])
		_shape(ci, wing, UiStyle.GOLD)
		ci.draw_line(Vector2(50 + sgn * 12, 62), Vector2(50 + sgn * 30, 55), UiStyle.GOLD_LIGHT, 1.8, true)
	_sword(ci, 0.0, 7.5, Color("f4ecd2"), Color("cfc296"), 9.0)
	# rubis du pommeau et éclats
	_disc(ci, Vector2(50, 66), 4.0, UiStyle.CRIMSON, 2.0)
	_sparkle(ci, Vector2(76, 22), 9.0)
	_sparkle(ci, Vector2(22, 34), 6.0)


static func _sparkle(ci: CanvasItem, c: Vector2, r: float) -> void:
	var k := r * 0.22
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(k, -k), c + Vector2(r, 0), c + Vector2(k, k), c + Vector2(0, r), c + Vector2(-k, k), c + Vector2(-r, 0), c + Vector2(-k, -k)]), Color(1, 0.97, 0.82, 0.95))


static func _item_ruby(ci: CanvasItem) -> void:
	# pierre taillée : table, couronne et culasse en pointe
	var tl := Vector2(32, 16)
	var tr := Vector2(68, 16)
	var gl := Vector2(12, 38)
	var gr := Vector2(88, 38)
	var ml := Vector2(36, 38)
	var mr := Vector2(64, 38)
	var tip := Vector2(50, 92)
	ci.draw_circle(Vector2(50, 48), 42.0, Color(0.95, 0.2, 0.25, 0.12), true, -1.0, true)
	_shape(ci, PackedVector2Array([tl, tr, gr, tip, gl]), Color("a01f2b"))
	# couronne
	ci.draw_colored_polygon(PackedVector2Array([tl, ml, gl]), Color("e2586a"))
	ci.draw_colored_polygon(PackedVector2Array([tl, tr, mr, ml]), Color("f08a96"))
	ci.draw_colored_polygon(PackedVector2Array([tr, gr, mr]), Color("b82a3c"))
	# culasse
	ci.draw_colored_polygon(PackedVector2Array([gl, ml, tip]), Color("c22f41"))
	ci.draw_colored_polygon(PackedVector2Array([ml, mr, tip]), Color("96192a"))
	ci.draw_colored_polygon(PackedVector2Array([mr, gr, tip]), Color("5e0d18"))
	var edge := Color(0.25, 0.02, 0.06, 0.6)
	for seg in [[gl, gr], [tl, ml], [tr, mr], [ml, tip], [mr, tip]]:
		ci.draw_line(seg[0], seg[1], edge, 1.2, true)
	ci.draw_line(Vector2(35, 19), Vector2(65, 19), Color(1, 1, 1, 0.55), 1.6, true)
	_sparkle(ci, Vector2(30, 30), 8.0)


static func _item_mail(ci: CanvasItem) -> void:
	var body := PackedVector2Array([Vector2(32, 12), Vector2(42, 12), Vector2(50, 20), Vector2(58, 12), Vector2(68, 12), Vector2(92, 30), Vector2(82, 48), Vector2(70, 40), Vector2(70, 90), Vector2(30, 90), Vector2(30, 40), Vector2(18, 48), Vector2(8, 30)])
	_shape(ci, body, STEEL_DARK)
	# mailles : rangées d'anneaux en quinconce
	for row in 10:
		var y := 26.0 + row * 6.6
		for col in 7:
			var x := 31.0 + col * 6.6 + (3.3 if row % 2 == 1 else 0.0)
			if x > 69.0:
				continue
			ci.draw_arc(Vector2(x, y), 3.0, 0.0, PI, 6, STEEL.lightened(0.1), 1.3, true)
	for sgn in [-1.0, 1.0]:
		for k in 3:
			ci.draw_arc(Vector2(50 + sgn * (27 + k * 5.0), 32 + k * 3.2), 3.0, 0.0, PI, 6, STEEL.lightened(0.1), 1.3, true)
	# reflet, col et ourlet dorés
	ci.draw_colored_polygon(PackedVector2Array([Vector2(30, 40), Vector2(37, 34), Vector2(37, 90), Vector2(30, 90)]), Color(1, 1, 1, 0.16))
	ci.draw_polyline(PackedVector2Array([Vector2(33, 13), Vector2(42, 13), Vector2(50, 21), Vector2(58, 13), Vector2(67, 13)]), UiStyle.INK, 6.0, true)
	ci.draw_polyline(PackedVector2Array([Vector2(33, 13), Vector2(42, 13), Vector2(50, 21), Vector2(58, 13), Vector2(67, 13)]), UiStyle.GOLD, 3.0, true)
	_shape(ci, PackedVector2Array([Vector2(29, 84), Vector2(71, 84), Vector2(71, 91), Vector2(29, 91)]), UiStyle.GOLD, 2.0)


static func _item_orb(ci: CanvasItem) -> void:
	# socle griffu
	_shape(ci, PackedVector2Array([Vector2(36, 76), Vector2(64, 76), Vector2(72, 92), Vector2(28, 92)]), UiStyle.GOLD_DARK)
	ci.draw_line(Vector2(31, 90), Vector2(69, 90), UiStyle.GOLD, 2.0)
	# halo et sphère
	ci.draw_circle(Vector2(50, 44), 40.0, Color(0.35, 0.6, 1.0, 0.16), true, -1.0, true)
	_disc(ci, Vector2(50, 44), 30.0, Color("173a8c"))
	ci.draw_circle(Vector2(47, 41), 24.0, Color("2558c4"), true, -1.0, true)
	ci.draw_circle(Vector2(44, 37), 16.0, Color("3d7fe6"), true, -1.0, true)
	ci.draw_circle(Vector2(41, 33), 8.0, Color("7fb4ff"), true, -1.0, true)
	# volutes de mana
	ci.draw_arc(Vector2(52, 48), 15.0, PI * 0.1, PI * 0.95, 14, Color(0.75, 0.9, 1.0, 0.75), 2.2, true)
	ci.draw_arc(Vector2(56, 40), 9.0, PI * 1.2, PI * 2.1, 10, Color(0.75, 0.9, 1.0, 0.6), 1.8, true)
	ci.draw_circle(Vector2(38, 30), 3.6, Color(1, 1, 1, 0.9), true, -1.0, true)
	# griffes
	for sgn in [-1.0, 1.0]:
		_shape(ci, PackedVector2Array([Vector2(50 + sgn * 14, 78), Vector2(50 + sgn * 27, 64), Vector2(50 + sgn * 29, 52), Vector2(50 + sgn * 33, 66), Vector2(50 + sgn * 22, 80)]), UiStyle.GOLD, 2.0)


static func _item_heart(ci: CanvasItem) -> void:
	var pts := PackedVector2Array()
	for k in 40:
		var t := TAU * k / 40.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(Vector2(50.0 + x * 2.45, 46.0 - y * 2.45))
	ci.draw_circle(Vector2(50, 48), 42.0, Color(0.9, 0.25, 0.2, 0.13), true, -1.0, true)
	_shape(ci, pts, Color("8f1a22"))
	# lobe éclairé
	var lobe := PackedVector2Array()
	for p in pts:
		lobe.append(Vector2(50, 44) + (p - Vector2(50, 46)) * 0.8 + Vector2(-3, -2))
	ci.draw_colored_polygon(lobe, Color("c0303a"))
	ci.draw_circle(Vector2(33, 30), 7.5, Color("ec7b7b"), true, -1.0, true)
	ci.draw_circle(Vector2(31, 28), 3.2, Color(1, 0.9, 0.88, 0.9), true, -1.0, true)
	# veines et cerclage d'or : le cœur d'un géant, cerclé comme un tonneau
	ci.draw_polyline(PackedVector2Array([Vector2(60, 26), Vector2(64, 40), Vector2(58, 52), Vector2(62, 64)]), Color(0.35, 0.03, 0.06, 0.7), 2.0, true)
	ci.draw_polyline(PackedVector2Array([Vector2(64, 40), Vector2(74, 44)]), Color(0.35, 0.03, 0.06, 0.7), 1.6, true)
	ci.draw_polyline(PackedVector2Array([Vector2(13, 44), Vector2(30, 51), Vector2(50, 54), Vector2(70, 51), Vector2(87, 44)]), UiStyle.INK, 9.0, true)
	ci.draw_polyline(PackedVector2Array([Vector2(13, 44), Vector2(30, 51), Vector2(50, 54), Vector2(70, 51), Vector2(87, 44)]), UiStyle.GOLD, 5.0, true)
	ci.draw_polyline(PackedVector2Array([Vector2(14, 42.5), Vector2(30, 49.5), Vector2(50, 52.5), Vector2(70, 49.5), Vector2(86, 42.5)]), UiStyle.GOLD_LIGHT, 1.4, true)
	_disc(ci, Vector2(50, 54), 4.0, UiStyle.GOLD_LIGHT, 2.0)


# --- Objets du catalogue : aides ----------------------------------------------------------------

## Trait cerné d'encre.
static func _stroke(ci: CanvasItem, a: Vector2, b: Vector2, col: Color, w: float) -> void:
	ci.draw_line(a, b, UiStyle.INK, w + 4.5, true)
	ci.draw_line(a, b, col, w, true)


## Ligne brisée cernée d'encre.
static func _path(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	ci.draw_polyline(pts, UiStyle.INK, w + 4.5, true)
	ci.draw_polyline(pts, col, w, true)


## Cabochon : pierre ronde avec son reflet.
static func _gem(ci: CanvasItem, c: Vector2, r: float, col: Color, w := 2.0) -> void:
	_disc(ci, c, r, col.darkened(0.25), w)
	ci.draw_circle(c + Vector2(-r * 0.12, -r * 0.12), r * 0.72, col, true, -1.0, true)
	ci.draw_circle(c + Vector2(-r * 0.35, -r * 0.35), r * 0.28, Color(1, 1, 1, 0.8), true, -1.0, true)


static func _halo(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, Color(col, 0.13), true, -1.0, true)
	ci.draw_circle(c, r * 0.68, Color(col, 0.15), true, -1.0, true)


## Arc d'ellipse (angles en radians), pour les cercles vus de trois quarts.
static func _ellipse(c: Vector2, rx: float, ry: float, a0: float, a1: float, steps := 20) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in steps + 1:
		var a := lerpf(a0, a1, float(k) / steps)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Contour en fuseau (plume, feuille) de `a` à `b`, de demi-largeur `w`.
static func _spindle(a: Vector2, b: Vector2, w: float, steps := 10) -> PackedVector2Array:
	var n := (b - a).orthogonal().normalized()
	var left := PackedVector2Array([a])
	var right := PackedVector2Array()
	for k in range(1, steps):
		var t := float(k) / steps
		var off := n * w * pow(sin(PI * t), 0.75)
		left.append(a.lerp(b, t) + off)
		right.append(a.lerp(b, t) - off)
	left.append(b)
	right.reverse()
	left.append_array(right)
	return left


static func _v(pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in range(0, pts.size(), 2):
		out.append(Vector2(pts[k], pts[k + 1]))
	return out


# --- Composants ---------------------------------------------------------------------------------

static func _item_fer(ci: CanvasItem) -> void:
	# manchette, cerclée d'émail rouge
	_shape(ci, _v([32, 62, 68, 62, 76, 93, 24, 93]), STEEL_DARK)
	_shape(ci, _v([27, 78, 73, 78, 75, 88, 25, 88]), UiStyle.CRIMSON, 2.0)
	ci.draw_line(Vector2(29, 80), Vector2(71, 80), Color(1, 0.7, 0.6, 0.6), 1.5, true)
	# poing fermé : quatre phalanges, pouce replié
	_shape(ci, _v([18, 30, 26, 14, 74, 14, 82, 30, 82, 56, 72, 68, 28, 68, 18, 56]), STEEL)
	ci.draw_colored_polygon(_v([18, 44, 82, 44, 82, 56, 72, 68, 28, 68, 18, 56]), STEEL_DARK)
	for x: float in [34.0, 50.0, 66.0]:
		ci.draw_line(Vector2(x, 15), Vector2(x, 44), UiStyle.INK, 2.6, true)
	ci.draw_line(Vector2(19, 44), Vector2(81, 44), UiStyle.INK, 2.6, true)
	for x: float in [26.0, 42.0, 58.0, 74.0]:
		ci.draw_circle(Vector2(x, 23), 3.0, Color(1, 1, 1, 0.5), true, -1.0, true)
	_shape(ci, _v([14, 50, 36, 46, 56, 52, 54, 64, 34, 68, 14, 64]), STEEL.lightened(0.15), 2.5)


static func _item_plume(ci: CanvasItem) -> void:
	var a := Vector2(24, 78)
	var b := Vector2(88, 8)
	_stroke(ci, Vector2(8, 95), a, Color("efe6cf"), 3.0)
	var vane := _spindle(a, b, 21.0, 12)
	_shape(ci, vane, AGI)
	# moitié éclairée, rachis et barbes
	var half := PackedVector2Array([a])
	for k in range(1, 12):
		half.append(vane[k])
	half.append(b)
	ci.draw_colored_polygon(half, AGI_LIGHT)
	ci.draw_line(a, b, Color("efe6cf"), 2.4, true)
	for k in 5:
		var p := a.lerp(b, 0.2 + k * 0.15)
		ci.draw_line(p, p + Vector2(13, 3), AGI_DARK, 1.8, true)
		ci.draw_line(p, p + Vector2(-3, -13), AGI, 1.8, true)
	# entailles du bord
	ci.draw_colored_polygon(PackedVector2Array([Vector2(66, 60), Vector2(54, 54), Vector2(70, 50)]), UiStyle.INK)


## Livre fermé, incliné : couverture `cover`, tranche claire, ferrures dorées.
static func _book(ci: CanvasItem, cover: Color, tilt: float) -> void:
	_shape(ci, _rot(_v([22, 14, 78, 14, 82, 88, 26, 88]), tilt), Color("efe6cf"))
	_shape(ci, _rot(_v([18, 12, 72, 12, 72, 84, 18, 84]), tilt), cover)
	ci.draw_colored_polygon(_rot(_v([18, 12, 30, 12, 30, 84, 18, 84]), tilt), cover.darkened(0.35))
	for y: float in [24.0, 72.0]:
		var band := _rot(_v([18, y, 72, y]), tilt)
		ci.draw_line(band[0], band[1], UiStyle.GOLD, 2.6, true)
	for p in _rot(_v([67, 17, 67, 79]), tilt):
		ci.draw_circle(p, 3.2, UiStyle.GOLD_LIGHT, true, -1.0, true)


static func _item_grimoire(ci: CanvasItem) -> void:
	_book(ci, INT, -0.16)
	_gem(ci, _rot(_v([50, 48]), -0.16)[0], 9.0, INT_LIGHT)


static func _item_diademe(ci: CanvasItem) -> void:
	var c := Vector2(50, 56)
	ci.draw_polyline(_ellipse(c, 38, 15, PI, TAU), UiStyle.INK, 9.0, true)
	ci.draw_polyline(_ellipse(c, 38, 15, PI, TAU), COPPER.darkened(0.45), 4.5, true)
	# fleuron du front
	_shape(ci, _v([36, 68, 43, 50, 50, 34, 57, 50, 64, 68]), COPPER, 2.5)
	ci.draw_polyline(_ellipse(c, 38, 15, 0, PI), UiStyle.INK, 12.0, true)
	ci.draw_polyline(_ellipse(c, 38, 15, 0, PI), COPPER, 7.0, true)
	ci.draw_polyline(_ellipse(c + Vector2(0, -2), 38, 15, 0.25, PI - 0.25), COPPER.lightened(0.4), 1.6, true)
	_gem(ci, Vector2(50, 58), 5.5, UiStyle.GOLD_LIGHT, 1.5)
	for x: float in [22.0, 78.0]:
		ci.draw_circle(Vector2(x, 65), 2.4, COPPER.lightened(0.45), true, -1.0, true)


static func _item_anneau(ci: CanvasItem) -> void:
	var c := Vector2(48, 60)
	_halo(ci, c, 38.0, AGI_LIGHT)
	ci.draw_arc(c, 24.0, 0, TAU, 40, UiStyle.INK, 17.0, true)
	ci.draw_arc(c, 24.0, 0, TAU, 40, WOOD, 12.0, true)
	ci.draw_arc(c, 27.0, PI * 0.9, PI * 1.7, 16, WOOD.lightened(0.35), 2.2, true)
	ci.draw_arc(c, 21.0, 0.1, PI * 0.8, 16, LEATHER_DARK, 2.0, true)
	# rameau qui repousse
	_stroke(ci, Vector2(58, 38), Vector2(66, 24), WOOD, 2.5)
	_shape(ci, _spindle(Vector2(64, 28), Vector2(92, 8), 9.0, 8), AGI_LIGHT, 2.2)
	ci.draw_line(Vector2(66, 26), Vector2(88, 11), AGI_DARK, 1.5, true)
	_shape(ci, _spindle(Vector2(60, 34), Vector2(40, 12), 6.5, 8), AGI, 2.2)


static func _item_fiole(ci: CanvasItem) -> void:
	var c := Vector2(50, 62)
	_halo(ci, c, 38.0, INT_LIGHT)
	# col, panse de verre, bouchon de liège
	_shape(ci, _v([42, 20, 58, 20, 58, 44, 42, 44]), Color("cfe3ea"))
	_disc(ci, c, 27.0, Color("cfe3ea"))
	ci.draw_colored_polygon(_v([44, 22, 56, 22, 56, 44, 44, 44]), Color("cfe3ea"))
	var liquid := _ellipse(c, 23.5, 23.5, -0.25, PI + 0.25, 18)
	ci.draw_colored_polygon(liquid, Color("3d7fe6"))
	ci.draw_line(liquid[0], liquid[18], INT_LIGHT, 2.4, true)
	ci.draw_arc(c, 21.0, PI * 1.05, PI * 1.45, 8, Color(1, 1, 1, 0.85), 3.0, true)
	ci.draw_circle(Vector2(58, 72), 3.0, Color(1, 1, 1, 0.55), true, -1.0, true)
	_shape(ci, _v([40, 8, 60, 8, 58, 22, 42, 22]), WOOD, 2.5)
	_stroke(ci, Vector2(40, 30), Vector2(60, 30), UiStyle.GOLD, 2.5)


static func _item_gants(ci: CanvasItem) -> void:
	# crispin évasé à liseré doré
	_shape(ci, _v([30, 62, 66, 62, 76, 93, 20, 93]), LEATHER_DARK)
	ci.draw_line(Vector2(23, 88), Vector2(73, 88), UiStyle.GOLD, 2.6, true)
	ci.draw_line(Vector2(31, 66), Vector2(65, 66), UiStyle.GOLD_DARK, 2.0, true)
	# doigts, pouce, paume
	var tops: Array[float] = [20.0, 9.0, 12.0, 22.0]
	for k in 4:
		var x := 29.0 + k * 9.6
		_shape(ci, _v([x, 46, x, tops[k] + 4, x + 4.4, tops[k], x + 8.8, tops[k] + 4, x + 8.8, 46]), LEATHER, 2.5)
	_shape(ci, _v([64, 48, 80, 32, 88, 38, 78, 58, 66, 66]), LEATHER, 2.5)
	_shape(ci, _v([29, 42, 67, 42, 67, 66, 29, 66]), LEATHER, 2.5)
	ci.draw_colored_polygon(_v([29, 42, 38, 42, 38, 66, 29, 66]), LEATHER.lightened(0.2))
	for k in 3:
		ci.draw_line(Vector2(38.6 + k * 9.6, 30), Vector2(38.6 + k * 9.6, 46), LEATHER_DARK, 1.6, true)
	ci.draw_polyline(_v([42, 62, 50, 54, 58, 62]), UiStyle.GOLD_DARK, 1.8, true)


static func _item_masse(ci: CanvasItem) -> void:
	_stroke(ci, Vector2(14, 92), Vector2(56, 44), WOOD, 7.0)
	_stroke(ci, Vector2(26, 78), Vector2(36, 67), UiStyle.CRIMSON, 8.0)
	_disc(ci, Vector2(12, 94), 5.0, UiStyle.GOLD, 2.0)
	# tête : boule de fer hérissée de pointes
	var c := Vector2(64, 34)
	for k in 8:
		var d := Vector2.from_angle(TAU * k / 8.0 + 0.2)
		var n := d.orthogonal()
		_shape(ci, PackedVector2Array([c + d * 33.0, c + d * 16.0 + n * 8.0, c + d * 16.0 - n * 8.0]), STEEL, 2.5)
	_disc(ci, c, 21.0, STEEL_DARK)
	ci.draw_circle(c + Vector2(-4, -4), 15.0, Color("9aa5b2"), true, -1.0, true)
	ci.draw_circle(c + Vector2(-8, -8), 6.0, Color(1, 1, 1, 0.5), true, -1.0, true)
	ci.draw_arc(c, 21.0, 0.3, PI * 0.8, 12, UiStyle.OXBLOOD, 3.0, true)


static func _item_griffe(ci: CanvasItem) -> void:
	var claw := _v([16, 76, 13, 52, 24, 30, 44, 14, 68, 10, 86, 22, 94, 44, 91, 64, 83, 44, 70, 31, 55, 29, 43, 37, 37, 52, 40, 80])
	_shape(ci, claw, Color("ece4c8"))
	ci.draw_colored_polygon(_v([40, 80, 37, 52, 43, 37, 55, 29, 70, 31, 83, 44, 91, 64, 78, 47, 66, 38, 55, 37, 47, 44, 44, 56, 46, 79]), Color("b9ab8a"))
	ci.draw_polyline(_v([19, 50, 29, 31, 46, 19, 66, 16, 82, 26]), Color(1, 1, 1, 0.75), 2.0, true)
	# ligature de cuir vert
	_shape(ci, _v([8, 68, 44, 72, 46, 92, 10, 90]), AGI)
	ci.draw_line(Vector2(10, 74), Vector2(44, 78), AGI_LIGHT, 2.2, true)
	ci.draw_line(Vector2(11, 84), Vector2(45, 87), AGI_DARK, 2.2, true)
	_disc(ci, Vector2(27, 81), 3.6, UiStyle.GOLD, 1.5)


static func _item_sceptre(ci: CanvasItem) -> void:
	_halo(ci, Vector2(66, 30), 34.0, INT_LIGHT)
	_stroke(ci, Vector2(14, 92), Vector2(54, 44), UiStyle.GOLD_DARK, 6.0)
	ci.draw_line(Vector2(15, 89), Vector2(53, 43), UiStyle.GOLD, 2.0, true)
	_disc(ci, Vector2(13, 93), 5.0, UiStyle.GOLD, 2.0)
	_stroke(ci, Vector2(34, 73), Vector2(40, 66), INT, 9.0)
	# croissant d'or qui porte l'œil de l'augure
	var c := Vector2(66, 30)
	ci.draw_arc(c, 23.0, PI * 0.1, PI * 1.4, 24, UiStyle.INK, 11.0, true)
	ci.draw_arc(c, 23.0, PI * 0.1, PI * 1.4, 24, UiStyle.GOLD, 6.5, true)
	ci.draw_arc(c, 25.0, PI * 0.5, PI * 1.2, 12, UiStyle.GOLD_LIGHT, 1.6, true)
	_gem(ci, c, 13.0, INT_GEM, 2.5)


static func _item_larme(ci: CanvasItem) -> void:
	var c := Vector2(50, 60)
	_halo(ci, c, 42.0, UiStyle.GOLD_LIGHT)
	var drop := PackedVector2Array([Vector2(50, 4)])
	drop.append_array(_ellipse(c, 28, 28, -PI * 0.5 + 0.95, PI * 1.5 - 0.95, 24))
	_shape(ci, drop, UiStyle.GOLD)
	var inner := PackedVector2Array([Vector2(49, 16)])
	inner.append_array(_ellipse(c + Vector2(-2, -1), 21, 22, -PI * 0.5 + 0.9, PI * 1.5 - 0.9, 20))
	ci.draw_colored_polygon(inner, UiStyle.GOLD_LIGHT)
	_sparkle(ci, Vector2(48, 58), 19.0)
	_sparkle(ci, Vector2(80, 22), 7.0)
	_sparkle(ci, Vector2(18, 34), 5.0)


# --- Force ----------------------------------------------------------------------------------------

static func _item_brassard(ci: CanvasItem) -> void:
	_shape(ci, _v([22, 12, 78, 12, 70, 90, 30, 90]), LEATHER)
	ci.draw_colored_polygon(_v([22, 12, 36, 12, 40, 90, 30, 90]), LEATHER.lightened(0.2))
	ci.draw_colored_polygon(_v([66, 12, 78, 12, 70, 90, 62, 90]), LEATHER_DARK)
	# bandes cloutées et laçage
	_shape(ci, _v([20, 10, 80, 10, 78, 24, 22, 24]), UiStyle.GOLD_DARK, 2.5)
	_shape(ci, _v([28, 78, 72, 78, 70, 92, 30, 92]), UiStyle.GOLD_DARK, 2.5)
	for k in 4:
		ci.draw_circle(Vector2(29 + k * 14.0, 17), 2.6, UiStyle.GOLD_LIGHT, true, -1.0, true)
		ci.draw_circle(Vector2(34 + k * 10.6, 85), 2.4, UiStyle.GOLD_LIGHT, true, -1.0, true)
	for y: float in [34.0, 68.0]:
		ci.draw_line(Vector2(40, y), Vector2(60, y), LEATHER_DARK, 2.0, true)
	# cabochon d'émail rouge
	_disc(ci, Vector2(50, 51), 14.0, UiStyle.GOLD, 2.5)
	_gem(ci, Vector2(50, 51), 9.5, UiStyle.CRIMSON, 1.5)


static func _item_cognee(ci: CanvasItem) -> void:
	var t := -0.5
	_shape(ci, _rot(_v([46, 10, 54, 10, 55, 96, 45, 96]), t), WOOD)
	var hl := _rot(_v([48, 46, 48, 92]), t)
	ci.draw_line(hl[0], hl[1], WOOD.lightened(0.3), 1.6, true)
	_shape(ci, _rot(_v([44, 48, 56, 48, 56, 58, 44, 58]), t), UiStyle.CRIMSON, 2.5)
	# fer barbu, tranchant clair
	var head := _v([44, 14, 56, 14, 70, 6, 86, 10, 96, 30, 92, 52, 80, 62, 70, 44, 56, 40, 44, 40])
	_shape(ci, _rot(head, t), STEEL_DARK)
	ci.draw_colored_polygon(_rot(_v([70, 6, 86, 10, 96, 30, 92, 52, 80, 62, 84, 44, 84, 26]), t), STEEL)
	var edge := _rot(_v([86, 11, 95, 30, 91, 51, 81, 60]), t)
	ci.draw_polyline(edge, Color(1, 1, 1, 0.75), 1.8, true)
	_shape(ci, _rot(_v([44, 20, 56, 20, 56, 34, 44, 34]), t), UiStyle.OXBLOOD, 2.0)


static func _item_maillet(ci: CanvasItem) -> void:
	var t := 0.3
	_shape(ci, _rot(_v([46, 40, 54, 40, 55, 96, 45, 96]), t), WOOD)
	_shape(ci, _rot(_v([44, 62, 56, 62, 56, 80, 44, 80]), t), UiStyle.CRIMSON, 2.5)
	for k in 2:
		var b := _rot(_v([44, 68 + k * 6.0, 56, 66 + k * 6.0]), t)
		ci.draw_line(b[0], b[1], UiStyle.OXBLOOD, 1.8, true)
	# tête de pierre cerclée de fer
	_shape(ci, _rot(_v([14, 10, 86, 10, 90, 16, 90, 42, 86, 48, 14, 48, 10, 42, 10, 16]), t), Color("a39c8a"))
	ci.draw_colored_polygon(_rot(_v([10, 32, 90, 32, 90, 42, 86, 48, 14, 48, 10, 42]), t), Color("7a7466"))
	for x: float in [12.0, 70.0]:
		_shape(ci, _rot(_v([x, 9, x + 18, 9, x + 18, 49, x, 49]), t), STEEL_DARK, 2.0)
		var r := _rot(_v([x + 9, 18, x + 9, 40]), t)
		ci.draw_circle(r[0], 2.6, STEEL, true, -1.0, true)
		ci.draw_circle(r[1], 2.6, STEEL, true, -1.0, true)
	var crack := _rot(_v([40, 12, 46, 24, 42, 30, 50, 44]), t)
	ci.draw_polyline(crack, Color(0.2, 0.17, 0.13, 0.7), 1.6, true)


static func _item_haubert(ci: CanvasItem) -> void:
	_item_mail(ci)
	# tabard rouge à croix d'or
	_shape(ci, _v([36, 14, 42, 13, 50, 21, 58, 13, 64, 14, 68, 92, 32, 92]), UiStyle.CRIMSON, 2.5)
	ci.draw_colored_polygon(_v([58, 13, 64, 14, 68, 92, 58, 92]), UiStyle.OXBLOOD)
	_stroke(ci, Vector2(50, 34), Vector2(50, 78), UiStyle.GOLD, 5.0)
	_stroke(ci, Vector2(39, 48), Vector2(61, 48), UiStyle.GOLD, 5.0)
	ci.draw_line(Vector2(50, 35), Vector2(50, 77), UiStyle.GOLD, 5.0, true)
	_stroke(ci, Vector2(31, 64), Vector2(69, 64), LEATHER_DARK, 3.0)


# --- Agilité --------------------------------------------------------------------------------------

static func _item_bandeau(ci: CanvasItem) -> void:
	var c := Vector2(42, 44)
	ci.draw_polyline(_ellipse(c, 32, 14, PI, TAU), UiStyle.INK, 11.0, true)
	ci.draw_polyline(_ellipse(c, 32, 14, PI, TAU), AGI_DARK, 6.5, true)
	# pans qui flottent derrière le nœud
	_shape(ci, _v([72, 46, 96, 62, 90, 76, 84, 68, 70, 54]), AGI)
	_shape(ci, _v([68, 50, 82, 88, 70, 92, 68, 80, 60, 56]), AGI_LIGHT)
	ci.draw_polyline(_ellipse(c, 32, 14, 0, PI), UiStyle.INK, 17.0, true)
	ci.draw_polyline(_ellipse(c, 32, 14, 0, PI), AGI, 12.0, true)
	ci.draw_polyline(_ellipse(c + Vector2(0, -3), 32, 14, 0.3, PI - 0.3), AGI_LIGHT, 2.4, true)
	_disc(ci, Vector2(72, 48), 7.5, AGI_LIGHT, 2.5)
	ci.draw_circle(Vector2(72, 48), 3.0, AGI_DARK, true, -1.0, true)


static func _item_masque(ci: CanvasItem) -> void:
	var fur := Color("5c6660")
	_shape(ci, _v([12, 6, 34, 24, 50, 20, 66, 24, 88, 6, 88, 44, 68, 68, 60, 92, 40, 92, 32, 68, 12, 44]), fur)
	ci.draw_colored_polygon(_v([50, 20, 66, 24, 88, 6, 88, 44, 68, 68, 60, 92, 50, 92]), fur.darkened(0.3))
	# oreilles, museau clair, truffe
	ci.draw_colored_polygon(_v([18, 16, 30, 28, 20, 34]), Color("2a2d2b"))
	ci.draw_colored_polygon(_v([82, 16, 70, 28, 80, 34]), Color("1c1e1d"))
	ci.draw_colored_polygon(_v([42, 56, 58, 56, 60, 90, 40, 90]), Color("b9c0b6"))
	_shape(ci, _v([42, 82, 58, 82, 54, 92, 46, 92]), UiStyle.INK, 0.0)
	# yeux verts
	for sgn: float in [-1.0, 1.0]:
		var eye := PackedVector2Array([Vector2(50 + sgn * 10, 50), Vector2(50 + sgn * 30, 34), Vector2(50 + sgn * 32, 44), Vector2(50 + sgn * 20, 54)])
		_shape(ci, eye, AGI_LIGHT, 2.2)
		ci.draw_circle(Vector2(50 + sgn * 22, 45), 3.0, UiStyle.INK, true, -1.0, true)
	ci.draw_polyline(_v([40, 28, 50, 36, 60, 28]), AGI, 2.6, true)


static func _item_cape(ci: CanvasItem) -> void:
	var cloth := Color("2f6f3a")
	_shape(ci, _v([50, 4, 66, 14, 72, 34, 92, 82, 76, 90, 64, 82, 50, 92, 36, 82, 24, 90, 8, 82, 28, 34, 34, 14]), cloth)
	ci.draw_colored_polygon(_v([50, 4, 66, 14, 72, 34, 92, 82, 76, 90, 64, 82, 58, 44]), AGI_DARK)
	ci.draw_polyline(_v([30, 40, 18, 78]), AGI_LIGHT, 2.0, true)
	ci.draw_polyline(_v([44, 52, 40, 80]), Color(AGI_LIGHT, 0.6), 1.8, true)
	# ouverture du capuchon, fermail
	_shape(ci, _v([50, 13, 60, 20, 62, 34, 50, 44, 38, 34, 40, 20]), Color("0f1a12"), 2.0)
	_disc(ci, Vector2(50, 48), 5.0, UiStyle.GOLD, 2.0)
	# brume au bas de la cape
	for p: Array in [[20, 84, 13], [42, 90, 11], [64, 88, 13], [84, 86, 10]]:
		ci.draw_circle(Vector2(p[0], p[1]), p[2], Color(0.86, 0.95, 0.88, 0.5), true, -1.0, true)


static func _item_croc(ci: CanvasItem) -> void:
	# poignée gainée de vert, garde d'or
	_stroke(ci, Vector2(12, 90), Vector2(32, 68), AGI, 8.0)
	for k in 3:
		var p := Vector2(15 + k * 6.0, 87 - k * 6.6)
		ci.draw_line(p + Vector2(-4, -4), p + Vector2(4, 4), AGI_DARK, 2.0, true)
	_disc(ci, Vector2(11, 91), 5.0, UiStyle.GOLD, 2.0)
	# croc courbe d'ivoire
	_shape(ci, _v([28, 56, 44, 72, 64, 58, 80, 38, 90, 6, 70, 28, 50, 44]), Color("ece4c8"))
	ci.draw_colored_polygon(_v([44, 72, 64, 58, 80, 38, 90, 6, 76, 34, 60, 52, 38, 64]), Color("b9ab8a"))
	ci.draw_polyline(_v([34, 55, 52, 42, 70, 27]), Color(1, 1, 1, 0.7), 1.8, true)
	_stroke(ci, Vector2(22, 50), Vector2(50, 78), UiStyle.GOLD, 5.0)
	# goutte de venin
	_shape(ci, _v([88, 22, 93, 32, 88, 38, 83, 32]), AGI_LIGHT, 2.0)


static func _item_jumelles(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 46), 40.0, AGI_LIGHT)
	_sword(ci, -PI * 0.2, 5.0, STEEL, STEEL_DARK, 10.0)
	_sword(ci, PI * 0.2, 5.0, STEEL, STEEL_DARK, 10.0)
	# pommeaux d'émeraude et lien qui unit les deux lames
	for sgn: float in [-1.0, 1.0]:
		_gem(ci, _rot(_v([50, 91]), sgn * PI * 0.2)[0], 5.5, AGI_LIGHT, 2.0)
	_shape(ci, _v([50, 38, 60, 50, 50, 62, 40, 50]), AGI, 2.5)
	ci.draw_colored_polygon(_v([50, 38, 60, 50, 50, 50]), AGI_LIGHT)


# --- Intelligence -----------------------------------------------------------------------------------

static func _item_talisman(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 62), 36.0, INT_LIGHT)
	ci.draw_polyline(_v([16, 4, 44, 44, 50, 46, 56, 44, 84, 4]), UiStyle.INK, 6.0, true)
	ci.draw_polyline(_v([16, 4, 44, 44, 50, 46, 56, 44, 84, 4]), UiStyle.GOLD, 2.6, true)
	# monture en losange, pierre bleue
	_shape(ci, _v([50, 34, 76, 62, 50, 94, 24, 62]), UiStyle.GOLD)
	ci.draw_colored_polygon(_v([50, 34, 76, 62, 50, 94]), UiStyle.GOLD_DARK)
	ci.draw_line(Vector2(48, 39), Vector2(28, 61), UiStyle.GOLD_LIGHT, 1.8, true)
	_gem(ci, Vector2(50, 63), 13.0, INT_GEM, 2.5)


static func _item_encensoir(ci: CanvasItem) -> void:
	# chaînes et anneau
	for x: float in [28.0, 50.0, 72.0]:
		ci.draw_line(Vector2(50, 8), Vector2(x, 50), UiStyle.INK, 5.0, true)
		ci.draw_line(Vector2(50, 8), Vector2(x, 50), UiStyle.GOLD, 2.0, true)
	_disc(ci, Vector2(50, 8), 4.5, UiStyle.GOLD, 2.0)
	# volutes de fumée bleue
	ci.draw_arc(Vector2(14, 40), 9.0, -PI * 0.5, PI * 0.6, 12, Color(INT_LIGHT, 0.85), 3.0, true)
	ci.draw_arc(Vector2(16, 22), 8.0, PI * 0.5, PI * 1.6, 12, Color(INT_LIGHT, 0.7), 2.6, true)
	ci.draw_arc(Vector2(86, 36), 9.0, PI * 0.4, PI * 1.5, 12, Color(INT_LIGHT, 0.85), 3.0, true)
	ci.draw_arc(Vector2(84, 18), 8.0, -PI * 0.6, PI * 0.5, 12, Color(INT_LIGHT, 0.7), 2.6, true)
	# couvercle ajouré, coupe et pied
	_shape(ci, _v([26, 58, 32, 44, 50, 38, 68, 44, 74, 58]), UiStyle.GOLD_DARK)
	for x: float in [38.0, 50.0, 62.0]:
		ci.draw_circle(Vector2(x, 50), 3.4, INT_LIGHT, true, -1.0, true)
	_shape(ci, _v([22, 58, 78, 58, 72, 76, 58, 84, 64, 94, 36, 94, 42, 84, 28, 76]), UiStyle.GOLD)
	ci.draw_colored_polygon(_v([50, 58, 78, 58, 72, 76, 58, 84, 64, 94, 50, 94]), UiStyle.GOLD_DARK)
	ci.draw_line(Vector2(24, 61), Vector2(76, 61), UiStyle.GOLD_LIGHT, 2.0, true)
	_gem(ci, Vector2(50, 70), 5.0, INT_GEM, 1.5)


static func _item_codex(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 36), 36.0, Color("ff9a3c"))
	# livre ouvert : reliure bleue, pages
	_shape(ci, _v([4, 54, 50, 64, 96, 54, 96, 88, 50, 98, 4, 88]), INT)
	_shape(ci, _v([10, 48, 50, 58, 90, 48, 90, 80, 50, 90, 10, 80]), Color("efe6cf"), 2.0)
	ci.draw_colored_polygon(_v([50, 58, 90, 48, 90, 80, 50, 90]), Color("d6c8a4"))
	ci.draw_line(Vector2(50, 58), Vector2(50, 90), UiStyle.SEPIA, 2.0, true)
	for k in 3:
		ci.draw_line(Vector2(17, 58 + k * 7.0), Vector2(43, 64.5 + k * 7.0), Color(UiStyle.SEPIA, 0.7), 1.5, true)
		ci.draw_line(Vector2(57, 64.5 + k * 7.0), Vector2(83, 58 + k * 7.0), Color(UiStyle.SEPIA, 0.7), 1.5, true)
	# flamme qui monte des pages
	_shape(ci, _v([50, 2, 62, 20, 60, 30, 70, 26, 68, 46, 50, 60, 32, 46, 30, 30, 40, 34, 40, 18]), Color("e8622a"), 2.5)
	ci.draw_colored_polygon(_v([50, 22, 58, 38, 56, 48, 50, 54, 44, 48, 42, 38]), Color("ffd35a"))
	ci.draw_circle(Vector2(78, 14), 2.6, Color("ffb347"), true, -1.0, true)
	ci.draw_circle(Vector2(22, 20), 2.2, Color("ffb347"), true, -1.0, true)


static func _item_ronces(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 20), 28.0, INT_LIGHT)
	_stroke(ci, Vector2(50, 30), Vector2(50, 95), UiStyle.GOLD_DARK, 6.0)
	ci.draw_line(Vector2(48.5, 32), Vector2(48.5, 94), UiStyle.GOLD, 1.8, true)
	# ronce enroulée autour de la hampe, épines
	var vine := PackedVector2Array()
	for k in 25:
		vine.append(Vector2(50 + 13.0 * sin(k * 0.62), 92 - k * 2.5))
	_path(ci, vine, Color("4a5a24"), 3.6)
	for k in [2, 7, 12, 17, 22]:
		var p: Vector2 = vine[k]
		var d := signf(p.x - 50.0)
		_shape(ci, PackedVector2Array([p + Vector2(0, -4), p + Vector2(d * 15, -9), p + Vector2(0, 4)]), Color("6f8a2c"), 2.0)
	# pierre taillée sertie d'or
	_shape(ci, _v([50, 0, 68, 18, 50, 40, 32, 18]), INT_GEM)
	ci.draw_colored_polygon(_v([50, 0, 68, 18, 50, 18]), INT_LIGHT)
	ci.draw_colored_polygon(_v([50, 18, 68, 18, 50, 40]), INT)
	_stroke(ci, Vector2(38, 34), Vector2(62, 34), UiStyle.GOLD, 3.0)


static func _item_couronne(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 46), 42.0, INT_LIGHT)
	_shape(ci, _v([12, 80, 10, 30, 28, 52, 38, 16, 50, 48, 62, 16, 72, 52, 90, 30, 88, 80]), UiStyle.GOLD)
	ci.draw_colored_polygon(_v([50, 48, 62, 16, 72, 52, 90, 30, 88, 80, 50, 80]), UiStyle.GOLD_DARK.lightened(0.15))
	# bandeau, fleurons et pierres bleues
	_shape(ci, _v([10, 70, 90, 70, 90, 88, 10, 88]), UiStyle.GOLD, 2.5)
	ci.draw_line(Vector2(12, 73), Vector2(88, 73), UiStyle.GOLD_LIGHT, 2.0, true)
	ci.draw_line(Vector2(12, 86), Vector2(88, 86), UiStyle.GOLD_DARK, 2.0, true)
	for p: Array in [[10, 28, 4.5], [38, 13, 5.5], [62, 13, 5.5], [90, 28, 4.5]]:
		_gem(ci, Vector2(p[0], p[1]), p[2], INT_LIGHT, 2.0)
	_gem(ci, Vector2(50, 79), 7.0, INT_GEM, 2.0)
	for x: float in [26.0, 74.0]:
		_gem(ci, Vector2(x, 79), 4.5, INT_GEM, 1.5)


# --- Divers -----------------------------------------------------------------------------------------

static func _item_errant(ci: CanvasItem) -> void:
	_boot(ci, false)
	# éperon d'or et les trois pierres des attributs sur le revers
	_stroke(ci, Vector2(32, 70), Vector2(16, 66), UiStyle.GOLD, 3.5)
	var star := PackedVector2Array()
	for k in 12:
		star.append(Vector2(13, 65) + Vector2.from_angle(TAU * k / 12.0) * (11.0 if k % 2 == 0 else 4.5))
	_shape(ci, star, UiStyle.GOLD_LIGHT, 2.0)
	_shape(ci, _v([32, 8, 70, 8, 69, 30, 33, 30]), UiStyle.GOLD, 2.5)
	var gems: Array[Color] = [UiStyle.CRIMSON, AGI_LIGHT, INT_GEM]
	for k in 3:
		_gem(ci, Vector2(40 + k * 11.0, 19), 4.8, gems[k], 1.5)


static func _item_lanterne(ci: CanvasItem) -> void:
	var c := Vector2(50, 56)
	_halo(ci, c, 42.0, Color("ffd27a"))
	# anneau de suspension, chapeau, cage de fer, vitre où brûle la flamme
	ci.draw_arc(Vector2(50, 12), 7.0, 0, TAU, 16, UiStyle.INK, 6.0, true)
	ci.draw_arc(Vector2(50, 12), 7.0, 0, TAU, 16, STEEL_DARK, 3.0, true)
	_shape(ci, _v([50, 16, 76, 34, 24, 34]), STEEL_DARK)
	_shape(ci, _v([30, 34, 70, 34, 66, 80, 34, 80]), Color("ffe9b0"))
	ci.draw_colored_polygon(_v([36, 40, 64, 40, 61, 76, 39, 76]), Color("ffc65a"))
	_shape(ci, _v([50, 46, 58, 62, 50, 74, 42, 62]), Color("ff8a2a"), 1.5)
	ci.draw_colored_polygon(_v([50, 56, 54, 64, 50, 71, 46, 64]), Color("fff3c4"))
	_stroke(ci, Vector2(50, 34), Vector2(50, 80), STEEL_DARK, 2.0)
	_shape(ci, _v([26, 80, 74, 80, 70, 92, 30, 92]), STEEL_DARK)
	_stroke(ci, Vector2(30, 86), Vector2(70, 86), UiStyle.GOLD, 2.0)


static func _item_cierge(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 30), 40.0, INT_LIGHT)
	# bobèche de fer, cierge de cire pâle, flamme bleue
	_shape(ci, _v([28, 82, 72, 82, 66, 92, 34, 92]), STEEL_DARK)
	_shape(ci, _v([40, 40, 60, 40, 60, 82, 40, 82]), Color("efe6cf"))
	ci.draw_colored_polygon(_v([52, 42, 58, 42, 58, 80, 52, 80]), Color("d6caa8"))
	_stroke(ci, Vector2(50, 40), Vector2(50, 32), UiStyle.INK, 2.0)
	_shape(ci, _v([50, 6, 60, 24, 50, 36, 40, 24]), INT_GEM, 2.0)
	ci.draw_colored_polygon(_v([50, 16, 55, 26, 50, 33, 45, 26]), Color("e6f2ff"))
	_stroke(ci, Vector2(34, 86), Vector2(66, 86), UiStyle.GOLD, 2.0)


static func _item_scapulaire(ci: CanvasItem) -> void:
	var linen := Color("e6dabb")
	# cordons, carré d'étoffe du dos, carré de devant
	ci.draw_polyline(_v([32, 46, 26, 16, 40, 4, 60, 4, 74, 16, 68, 46]), UiStyle.INK, 6.5, true)
	ci.draw_polyline(_v([32, 46, 26, 16, 40, 4, 60, 4, 74, 16, 68, 46]), WOOD, 3.0, true)
	_shape(ci, _v([38, 8, 62, 8, 62, 26, 38, 26]), linen.darkened(0.25), 2.5)
	_shape(ci, _v([22, 40, 78, 40, 78, 86, 50, 97, 22, 86]), linen)
	ci.draw_colored_polygon(_v([66, 40, 78, 40, 78, 86, 50, 97, 60, 84]), linen.darkened(0.18))
	ci.draw_polyline(_v([27, 45, 73, 45, 73, 83, 50, 92, 27, 83, 27, 45]), UiStyle.GOLD_DARK, 2.0, true)
	# sceau de conjuration : cercle et croix pattée
	ci.draw_arc(Vector2(50, 64), 15.0, 0, TAU, 28, UiStyle.OXBLOOD, 3.0, true)
	ci.draw_line(Vector2(50, 53), Vector2(50, 76), UiStyle.OXBLOOD, 4.0, true)
	ci.draw_line(Vector2(40, 62), Vector2(60, 62), UiStyle.OXBLOOD, 4.0, true)


static func _item_reliquaire(ci: CanvasItem) -> void:
	_halo(ci, Vector2(50, 56), 42.0, UiStyle.GOLD_LIGHT)
	# croix du faîte, toit en bâtière, coffret, pieds
	_stroke(ci, Vector2(50, 4), Vector2(50, 26), UiStyle.GOLD_LIGHT, 4.0)
	_stroke(ci, Vector2(42, 11), Vector2(58, 11), UiStyle.GOLD_LIGHT, 4.0)
	ci.draw_line(Vector2(50, 5), Vector2(50, 25), UiStyle.GOLD_LIGHT, 4.0, true)
	for x: float in [22.0, 78.0]:
		_disc(ci, Vector2(x, 90), 5.0, UiStyle.GOLD_DARK, 2.5)
	_shape(ci, _v([14, 50, 86, 50, 86, 88, 14, 88]), UiStyle.GOLD)
	ci.draw_colored_polygon(_v([62, 50, 86, 50, 86, 88, 62, 88]), UiStyle.GOLD_DARK.lightened(0.12))
	_shape(ci, _v([8, 50, 26, 24, 74, 24, 92, 50]), UiStyle.GOLD_DARK)
	ci.draw_line(Vector2(27, 27), Vector2(73, 27), UiStyle.GOLD_LIGHT, 2.0, true)
	for k in 4:
		ci.draw_line(Vector2(32 + k * 12.0, 28), Vector2(24 + k * 17.0, 48), Color(UiStyle.GOLD, 0.8), 1.6, true)
	# niche vitrée où luit la relique
	_shape(ci, _v([38, 84, 38, 66, 44, 58, 56, 58, 62, 66, 62, 84]), Color("3a1512"), 2.5)
	ci.draw_circle(Vector2(50, 72), 7.0, Color(1.0, 0.9, 0.6, 0.5), true, -1.0, true)
	_sparkle(ci, Vector2(50, 72), 8.0)
	for x: float in [24.0, 76.0]:
		_gem(ci, Vector2(x, 69), 4.0, UiStyle.CRIMSON, 1.5)


static func _item_passage(ci: CanvasItem) -> void:
	var glow := Color("b79cf2")
	_halo(ci, Vector2(50, 52), 44.0, glow)
	# galet irrégulier
	var stone := PackedVector2Array()
	for k in 24:
		var a := TAU * k / 24.0
		var rad := 1.0 + 0.07 * sin(a * 3.0 + 0.5) + 0.05 * sin(a * 5.0)
		stone.append(Vector2(50, 54) + Vector2(cos(a) * 40.0, sin(a) * 33.0) * rad)
	_shape(ci, stone, Color("8f8b84"))
	ci.draw_colored_polygon(_ellipse(Vector2(46, 48), 33, 25, 0, TAU, 24), Color("aaa69d"))
	ci.draw_arc(Vector2(50, 54), 34.0, PI * 1.1, PI * 1.5, 10, Color(1, 1, 1, 0.45), 2.4, true)
	ci.draw_line(Vector2(70, 74), Vector2(80, 66), Color(0.3, 0.28, 0.26, 0.7), 1.6, true)
	# trou où tourne la lueur du passage
	var c := Vector2(50, 54)
	_disc(ci, c, 15.0, Color("1c1230"), 2.5)
	ci.draw_circle(c, 11.0, Color(glow, 0.55), true, -1.0, true)
	ci.draw_arc(c, 9.0, 0.0, PI * 1.2, 14, Color(1, 1, 1, 0.9), 2.2, true)
	ci.draw_arc(c, 4.5, PI, PI * 2.3, 10, Color(1, 1, 1, 0.9), 1.8, true)
	_sparkle(ci, Vector2(82, 22), 7.0)
	_sparkle(ci, Vector2(16, 28), 5.0)


# --- Recette et attributs ---------------------------------------------------------------------------

## Parchemin roulé scellé de cire rouge : la recette payante d'un objet assemblé.
static func draw_recette(ci: CanvasItem, r: Rect2, dim := false) -> void:
	_begin(ci, r)
	var t := -0.14
	_shape(ci, _rot(_v([22, 20, 78, 20, 78, 80, 22, 80]), t), UiStyle.PARCHMENT)
	for k in 4:
		var l := _rot(_v([30, 34 + k * 9.0, 70 if k < 3 else 52, 34 + k * 9.0]), t)
		ci.draw_line(l[0], l[1], Color(UiStyle.SEPIA, 0.75), 2.0, true)
	# rouleaux du haut et du bas
	for y: float in [10.0, 76.0]:
		_shape(ci, _rot(_v([14, y + 4, 18, y, 82, y, 86, y + 4, 86, y + 10, 82, y + 14, 18, y + 14, 14, y + 10]), t), UiStyle.PARCHMENT_DARK)
		var hl := _rot(_v([19, y + 4, 81, y + 4]), t)
		ci.draw_line(hl[0], hl[1], Color(1, 0.97, 0.85, 0.7), 2.0, true)
	# sceau de cire et ses rubans
	var c := _rot(_v([68, 70]), t)[0]
	_shape(ci, PackedVector2Array([c + Vector2(-6, 6), c + Vector2(-10, 26), c + Vector2(-3, 21), c + Vector2(2, 28), c + Vector2(4, 8)]), UiStyle.OXBLOOD, 2.0)
	_disc(ci, c, 12.0, UiStyle.CRIMSON, 2.5)
	ci.draw_arc(c, 7.5, 0, TAU, 20, UiStyle.OXBLOOD, 2.0, true)
	ci.draw_arc(c, 10.0, PI * 1.05, PI * 1.5, 8, Color(1, 0.8, 0.75, 0.6), 2.0, true)
	_end(ci)
	if dim:
		ci.draw_rect(r, Color(0.07, 0.05, 0.04, 0.55))


## Petit glyphe d'une seule teinte pour un attribut : "str" (enclume), "agi" (plume), "int" (étoile).
static func draw_attr(ci: CanvasItem, attr: String, r: Rect2, c: Color) -> void:
	_begin(ci, r)
	match attr:
		"str":
			ci.draw_colored_polygon(_v([4, 16, 96, 16, 96, 36, 68, 48, 64, 64, 84, 76, 84, 90, 16, 90, 16, 76, 36, 64, 32, 48, 4, 36]), c)
		"agi":
			ci.draw_colored_polygon(_spindle(Vector2(26, 76), Vector2(94, 6), 24.0, 10), c)
			ci.draw_line(Vector2(6, 96), Vector2(34, 68), c, 9.0, true)
		"int":
			var star := PackedVector2Array()
			for k in 16:
				var rad := 48.0 if k % 4 == 0 else (16.0 if k % 2 == 1 else 28.0)
				star.append(Vector2(50, 50) + Vector2.from_angle(TAU * k / 16.0 - PI * 0.5) * rad)
			ci.draw_colored_polygon(star, c)
		_:
			ci.draw_circle(Vector2(50, 50), 30.0, c)
	_end(ci)


# --- Emblèmes des héros -------------------------------------------------------------------------

## Identifiant (voir Game.HEROES) d'un héros en jeu.
static func hero_id(h: Hero) -> String:
	if h is Mage:
		return "mage"
	if h is Barbarian:
		return "barbarian"
	if h is Hunter:
		return "hunter"
	if h is Sniper:
		return "sniper"
	if h is Soldier:
		return "soldier"
	if h is Engineer:
		return "engineer"
	if h is Vampire:
		return "vampire"
	if h is Witch:
		return "witch"
	if h is Tiefling:
		return "tiefling"
	if h is Caveman:
		return "caveman"
	if h is Clanker:
		return "clanker"
	if h is Golem:
		return "golem"
	if h is Demon:
		return "demon"
	if h is Dragon:
		return "dragon"
	if h is Druid:
		return "druid"
	if h is Mech:
		return "mech"
	if h is BlackKnight:
		return "blackknight"
	if h is Elf:
		return "elf"
	if h is Hiker:
		return "hiker"
	return "archer"


## Meuble héraldique du héros `id`, d'une seule teinte `c`, dans `r`.
static func draw_emblem(ci: CanvasItem, id: String, r: Rect2, c: Color) -> void:
	_begin(ci, r)
	match id:
		"archer": # arc bandé et flèche
			var limb := PackedVector2Array()
			for k in 21:
				var t := k / 10.0 - 1.0
				limb.append(Vector2(66.0 - 30.0 * t * t, 50.0 + 40.0 * t))
			ci.draw_polyline(limb, c, 7.0, true)
			ci.draw_polyline(PackedVector2Array([limb[0], Vector2(24, 50), limb[20]]), c, 2.0, true)
			ci.draw_line(Vector2(24, 50), Vector2(82, 50), c, 3.5, true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(96, 50), Vector2(78, 41), Vector2(82, 50), Vector2(78, 59)]), c)
		"mage": # étoile à huit branches sur un bâton
			ci.draw_line(Vector2(50, 50), Vector2(50, 96), c, 6.0, true)
			var star := PackedVector2Array()
			for k in 16:
				var a := TAU * k / 16.0 - PI * 0.5
				var rad := 32.0 if k % 4 == 0 else (11.0 if k % 2 == 1 else 20.0)
				star.append(Vector2(50, 38) + Vector2.from_angle(a) * rad)
			ci.draw_colored_polygon(star, c)
		"barbarian": # hache à deux tranchants
			ci.draw_line(Vector2(50, 8), Vector2(50, 96), c, 7.0, true)
			for sgn in [-1.0, 1.0]:
				var blade := PackedVector2Array([Vector2(50 + sgn * 3, 22)])
				for k in 9:
					var a := lerpf(-PI * 0.36, PI * 0.36, k / 8.0)
					blade.append(Vector2(50 + sgn * (8 + 32.0 * cos(a)), 38 + 30.0 * sin(a)))
				blade.append(Vector2(50 + sgn * 3, 54))
				ci.draw_colored_polygon(blade, c)
		"hunter": # arbalète
			ci.draw_line(Vector2(50, 14), Vector2(50, 94), c, 8.0, true)
			var prod := PackedVector2Array()
			for k in 17:
				var t := k / 8.0 - 1.0
				prod.append(Vector2(50.0 + 40.0 * t, 22.0 + 20.0 * t * t))
			ci.draw_polyline(prod, c, 7.0, true)
			ci.draw_polyline(PackedVector2Array([prod[0], Vector2(50, 58), prod[16]]), c, 2.0, true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(50, 0), Vector2(58, 14), Vector2(42, 14)]), c)
			ci.draw_line(Vector2(38, 78), Vector2(62, 78), c, 5.0, true)
		"sniper": # réticule de lunette sur un fusil couché
			ci.draw_arc(Vector2(50, 40), 26.0, 0, TAU, 40, c, 6.0, true)
			for k in 4:
				var d := Vector2.from_angle(k * PI * 0.5)
				ci.draw_line(Vector2(50, 40) + d * 12.0, Vector2(50, 40) + d * 36.0, c, 5.0, true)
			ci.draw_circle(Vector2(50, 40), 5.0, c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(6, 82), Vector2(30, 80), Vector2(34, 84), Vector2(94, 84), Vector2(94, 89), Vector2(34, 90), Vector2(22, 96), Vector2(6, 94)]), c)
		"soldier": # tour crénelée
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(22, 12), Vector2(34, 12), Vector2(34, 22), Vector2(44, 22), Vector2(44, 12), Vector2(56, 12), Vector2(56, 22), Vector2(66, 22), Vector2(66, 12), Vector2(78, 12),
				Vector2(78, 36), Vector2(70, 42), Vector2(74, 92), Vector2(26, 92), Vector2(30, 42), Vector2(22, 36)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(43, 92), Vector2(43, 70), Vector2(50, 62), Vector2(57, 70), Vector2(57, 92)]), Color(UiStyle.INK, 0.75 * c.a))
		"engineer": # roue dentée
			var cog := PackedVector2Array()
			for k in 32:
				var a := TAU * k / 32.0
				var rad := 42.0 if (k % 4) < 2 else 31.0
				cog.append(Vector2(50, 50) + Vector2.from_angle(a - 0.1) * rad)
			ci.draw_colored_polygon(cog, c)
			ci.draw_circle(Vector2(50, 50), 13.0, Color(UiStyle.INK, 0.75 * c.a), true, -1.0, true)
		"vampire": # chauve-souris aux ailes déployées
			ci.draw_colored_polygon(PackedVector2Array([
				Vector2(50, 34), Vector2(56, 24), Vector2(58, 36), Vector2(70, 26), Vector2(96, 30), Vector2(88, 44), Vector2(92, 60),
				Vector2(80, 54), Vector2(72, 66), Vector2(64, 58), Vector2(50, 76),
				Vector2(36, 58), Vector2(28, 66), Vector2(20, 54), Vector2(8, 60), Vector2(12, 44), Vector2(4, 30), Vector2(30, 26),
				Vector2(42, 36), Vector2(44, 24)]), c)
		"witch": # chapeau pointu de sorcière
			ci.draw_colored_polygon(PackedVector2Array([Vector2(56, 6), Vector2(70, 22), Vector2(64, 30), Vector2(72, 66), Vector2(28, 66), Vector2(46, 22)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(8, 74), Vector2(26, 62), Vector2(74, 62), Vector2(92, 74), Vector2(74, 84), Vector2(26, 84)]), c)
			ci.draw_line(Vector2(30, 60), Vector2(70, 60), Color(UiStyle.INK, 0.75 * c.a), 5.0, true)
		"tiefling": # deux cornes recourbées au-dessus d'une flamme
			for sgn in [-1.0, 1.0]:
				var horn := PackedVector2Array()
				for k in 9:
					var t := k / 8.0
					horn.append(Vector2(50 + sgn * (10 + 30 * t), 52 - 44 * t + 18 * t * t))
				for k in range(8, -1, -1):
					var t := k / 8.0
					horn.append(Vector2(50 + sgn * (10 + 30 * t + 8 * (1.0 - t)), 52 - 44 * t + 18 * t * t + 10 * (1.0 - t)))
				ci.draw_colored_polygon(horn, c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(50, 46), Vector2(62, 70), Vector2(58, 88), Vector2(50, 94), Vector2(42, 88), Vector2(38, 70)]), c)
		"caveman": # massue noueuse
			ci.draw_colored_polygon(PackedVector2Array([Vector2(28, 92), Vector2(38, 96), Vector2(60, 46), Vector2(48, 40)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(44, 44), Vector2(46, 20), Vector2(60, 6), Vector2(78, 10), Vector2(84, 28), Vector2(72, 48), Vector2(58, 52)]), c)
			ci.draw_circle(Vector2(62, 26), 4.0, Color(UiStyle.INK, 0.7 * c.a))
		"clanker": # tête d'automate : boulons et grille de vapeur
			ci.draw_rect(Rect2(24, 22, 52, 50), c)
			ci.draw_rect(Rect2(40, 8, 20, 14), c)
			var ink := Color(UiStyle.INK, 0.75 * c.a)
			ci.draw_circle(Vector2(38, 40), 7.0, ink)
			ci.draw_circle(Vector2(62, 40), 7.0, ink)
			for k in 4:
				ci.draw_line(Vector2(34 + k * 10, 56), Vector2(34 + k * 10, 66), ink, 3.0)
			ci.draw_line(Vector2(50, 72), Vector2(50, 92), c, 8.0)
		"golem": # tête de pierre taillée, yeux en fente, coiffée d'un menhir
			ci.draw_colored_polygon(PackedVector2Array([Vector2(22, 34), Vector2(34, 22), Vector2(68, 20), Vector2(82, 36), Vector2(84, 62), Vector2(70, 82), Vector2(32, 84), Vector2(16, 64)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(40, 20), Vector2(44, 6), Vector2(54, 4), Vector2(58, 20)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(26, 90), Vector2(40, 88), Vector2(42, 96), Vector2(28, 97)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(60, 88), Vector2(74, 90), Vector2(72, 97), Vector2(58, 96)]), c)
			var dark := Color(UiStyle.INK, 0.75 * c.a)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(28, 42), Vector2(46, 46), Vector2(44, 54), Vector2(30, 51)]), dark)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(72, 42), Vector2(54, 46), Vector2(56, 54), Vector2(70, 51)]), dark)
			ci.draw_polyline(PackedVector2Array([Vector2(36, 68), Vector2(44, 72), Vector2(56, 72), Vector2(64, 68)]), dark, 3.0)
		"demon": # crâne cornu couronné d'une flamme
			ci.draw_colored_polygon(_v([30, 46, 38, 36, 62, 36, 70, 46, 70, 64, 62, 74, 60, 90, 40, 90, 38, 74, 30, 64]), c)
			ci.draw_colored_polygon(_v([31, 50, 14, 42, 8, 20, 16, 6, 19, 26, 33, 40]), c)
			ci.draw_colored_polygon(_v([69, 50, 86, 42, 92, 20, 84, 6, 81, 26, 67, 40]), c)
			ci.draw_colored_polygon(_v([40, 34, 36, 22, 43, 26, 44, 12, 50, 20, 55, 4, 60, 18, 64, 24, 60, 34]), c)
			var soot := Color(UiStyle.INK, 0.75 * c.a)
			ci.draw_colored_polygon(_v([36, 52, 47, 56, 45, 64, 37, 60]), soot)
			ci.draw_colored_polygon(_v([64, 52, 53, 56, 55, 64, 63, 60]), soot)
			ci.draw_colored_polygon(_v([50, 66, 53, 72, 47, 72]), soot)
			for k in 3:
				ci.draw_line(Vector2(44 + k * 6, 78), Vector2(44 + k * 6, 90), soot, 2.5)
		"dragon": # tête de dragon de profil, corne et crête
			ci.draw_colored_polygon(_v([46, 96, 34, 78, 36, 58, 48, 44, 44, 34, 26, 34, 10, 28, 8, 18, 22, 14, 40, 10, 62, 14, 74, 28, 76, 52, 70, 76, 74, 96]), c)
			ci.draw_colored_polygon(_v([54, 14, 72, 2, 90, 4, 78, 10, 68, 22]), c)
			for k in 3:
				ci.draw_colored_polygon(_v([74 - k, 32 + k * 18, 91 - k, 36 + k * 18, 74 - k, 46 + k * 18]), c)
			var pupil := Color(UiStyle.INK, 0.75 * c.a)
			ci.draw_circle(Vector2(44, 21), 4.5, pupil)
			ci.draw_circle(Vector2(15, 20), 2.0, pupil)
			ci.draw_line(Vector2(12, 28), Vector2(36, 28), pupil, 2.5)
		"druid": # tête d'ours coiffée de ramures
			for sgn in [-1.0, 1.0]:
				var antler := PackedVector2Array([Vector2(50 + sgn * 12, 40), Vector2(50 + sgn * 20, 24), Vector2(50 + sgn * 36, 16), Vector2(50 + sgn * 40, 2)])
				ci.draw_polyline(antler, c, 6.0)
				ci.draw_line(Vector2(50 + sgn * 20, 24), Vector2(50 + sgn * 17, 6), c, 5.0)
				ci.draw_circle(Vector2(50 + sgn * 27, 45), 10.0, c)
			ci.draw_circle(Vector2(50, 63), 29.0, c)
			var fur := Color(UiStyle.INK, 0.75 * c.a)
			ci.draw_circle(Vector2(39, 57), 4.0, fur)
			ci.draw_circle(Vector2(61, 57), 4.0, fur)
			ci.draw_colored_polygon(_v([42, 68, 58, 68, 50, 77]), fur)
			ci.draw_line(Vector2(50, 76), Vector2(50, 84), fur, 3.0)
		"mech": # canon rotatif : six fûts en couronne
			ci.draw_rect(Rect2(14, 38, 30, 24), c)
			for k in 3:
				ci.draw_line(Vector2(44, 40 + k * 10), Vector2(92, 40 + k * 10), c, 6.0)
			ci.draw_rect(Rect2(54, 34, 8, 32), c)
			ci.draw_line(Vector2(24, 62), Vector2(20, 84), c, 7.0)
		"hiker": # sapin et tente
			ci.draw_colored_polygon(PackedVector2Array([Vector2(30, 8), Vector2(48, 40), Vector2(40, 40), Vector2(54, 66), Vector2(6, 66), Vector2(20, 40), Vector2(12, 40)]), c)
			ci.draw_line(Vector2(30, 66), Vector2(30, 78), c, 6.0)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(70, 40), Vector2(96, 90), Vector2(44, 90)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(70, 62), Vector2(78, 90), Vector2(62, 90)]), Color(UiStyle.INK, 0.75 * c.a))
		"elf": # bonnet de lutin à pompon
			ci.draw_colored_polygon(PackedVector2Array([Vector2(22, 70), Vector2(40, 30), Vector2(62, 14), Vector2(84, 24), Vector2(66, 34), Vector2(78, 70)]), c)
			ci.draw_circle(Vector2(86, 30), 9.0, c)
			ci.draw_rect(Rect2(16, 70, 68, 14), c)
			ci.draw_line(Vector2(20, 66), Vector2(80, 66), Color(UiStyle.INK, 0.75 * c.a), 4.0)
		"blackknight": # heaume fermé à visière fendue, surmonté d'un cimier
			ci.draw_colored_polygon(PackedVector2Array([Vector2(28, 30), Vector2(50, 18), Vector2(72, 30), Vector2(74, 72), Vector2(62, 90), Vector2(38, 90), Vector2(26, 72)]), c)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(46, 20), Vector2(50, 2), Vector2(54, 20)]), c)
			var slit := Color(UiStyle.INK, 0.8 * c.a)
			ci.draw_line(Vector2(32, 48), Vector2(68, 48), slit, 6.0)
			ci.draw_line(Vector2(50, 54), Vector2(50, 82), slit, 3.0)
		_:
			ci.draw_circle(Vector2(50, 50), 24.0, c)
	_end(ci)


## Écu complet d'un héros : champ à sa couleur, meuble doré.
static func draw_crest(ci: CanvasItem, id: String, r: Rect2, field: Color, rim := UiStyle.GOLD) -> void:
	UiStyle.draw_shield(ci, r, field, rim, maxf(r.size.x * 0.035, 2.0))
	var e := r.size.x * 0.58
	var er := Rect2(r.get_center().x - e * 0.5, r.position.y + r.size.y * 0.16, e, e)
	draw_emblem(ci, id, Rect2(er.position + Vector2(0, 1.5), er.size), Color(UiStyle.INK, 0.6))
	draw_emblem(ci, id, er, UiStyle.GOLD_LIGHT)
