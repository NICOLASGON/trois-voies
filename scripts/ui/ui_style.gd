class_name UiStyle
extends RefCounted
## Système de design de l'interface, de direction artistique médiévale : manuscrit enluminé,
## parchemin patiné, fer forgé et bronze noirci, filets et écoinçons dorés à la feuille,
## émaux (sang-de-bœuf pour l'équipe rouge, lapis pour la bleue).
##
## Tout est vectoriel et dessiné dans le code (aucune texture importée, hormis un grain de
## papier généré une fois) : l'interface reste nette quelle que soit la résolution.
##
## Contenu :
##   - palette ;
##   - typographie (Cinzel pour les titres et les chiffres, EB Garamond pour le texte courant,
##     Cinzel Decorative pour les grands titres ; polices système à empattements en secours) ;
##   - thème global des contrôles standards (liste déroulante, infobulles) ;
##   - aides de dessin : plaques chanfreinées, panneaux ornés, parchemin, écoinçons, filets,
##     jauges émaillées, écus, pièces d'or, texte à contour.

# --- Palette -------------------------------------------------------------------------

const INK := Color("16110d")            ## contours, ombres, texte sur parchemin
const IRON_DEEP := Color("1a1614")      ## fer noirci (creux, alvéoles)
const IRON := Color("2c2622")           ## fer forgé
const IRON_LIGHT := Color("51473f")     ## arêtes du fer
const LEATHER := Color("2d2019")        ## fond des panneaux sombres (cuir brun)
const LEATHER_DEEP := Color("1c1410")
const PARCHMENT := Color("eadcb8")      ## parchemin
const PARCHMENT_DARK := Color("cbb486")
const SEPIA := Color("6a5238")          ## texte secondaire sur parchemin
const INK_TEXT := Color("2b1d11")       ## texte principal sur parchemin
const GOLD := Color("e4bf63")           ## feuille d'or
const GOLD_LIGHT := Color("f8e6a8")
const GOLD_DARK := Color("8f6b2b")
const BRONZE := Color("5d4726")         ## bronze noirci (cadres au repos)
const OXBLOOD := Color("6b1a19")        ## émail rouge profond
const CRIMSON := Color("b0382e")        ## rubriques, équipe rouge
const LAPIS := Color("1c3a80")          ## émail bleu profond
const ROYAL := Color("3d6fd2")          ## équipe bleue
const CREAM := Color("f4ead0")          ## texte principal sur fond sombre
const MUTED := Color("b9aa8c")          ## texte secondaire sur fond sombre
const HP := Color("58b548")             ## émail vert des points de vie
const MANA := Color("3c84e8")           ## émail bleu du mana
const XP := Color("b990ea")             ## améthyste de l'expérience
const BLUE := Color("6fa4f4")           ## bleu lisible sur fond sombre (alliés)
const RED := Color("ea6452")            ## rouge lisible sur fond sombre (ennemis)

const FONT_DIR := "res://assets/fonts/"
const SERIF_FALLBACK: Array[String] = ["Cinzel", "Trajan Pro", "Palatino", "Palatino Linotype", "Book Antiqua", "Georgia", "Times New Roman", "serif"]

static var _theme: Theme
static var _fonts := {}
static var _font_files := {}
static var _grain: ImageTexture


# --- Typographie -----------------------------------------------------------------------

## Capitales romaines gravées (Cinzel) : titres, noms, chiffres.
static func display() -> Font:
	return _font("display", "Cinzel.ttf", 700)


## Chiffres et valeurs lus en plein combat (or, vie, recharges) : Garamond très gras à chiffres
## alignés (le « 1 » de Cinzel, tracé comme un I romain, se confond avec la lettre).
static func numeric() -> Font:
	return _font("numeric", "EBGaramond.ttf", 800)


## Capitales ornées (Cinzel Decorative) : grands titres de cérémonie.
static func title() -> Font:
	return _font("title", "CinzelDecorative-Bold.ttf", 0)


## Texte courant (EB Garamond), chiffres alignés.
static func body() -> Font:
	return _font("body", "EBGaramond.ttf", 500)


static func body_bold() -> Font:
	return _font("body_bold", "EBGaramond.ttf", 700)


static func italic() -> Font:
	return _font("italic", "EBGaramond-Italic.ttf", 500)


## Compatibilité : police par défaut et police grasse.
static func font() -> Font:
	return body()


static func font_bold() -> Font:
	return display()


static func _font(key: String, file: String, weight: int) -> Font:
	if _fonts.has(key):
		return _fonts[key]
	var f: Font
	var base := _font_file(file)
	if base == null:
		# Secours : police système à empattements.
		var sys := SystemFont.new()
		sys.font_names = PackedStringArray(SERIF_FALLBACK)
		sys.font_weight = weight if weight > 0 else 700
		sys.font_italic = file.contains("Italic")
		sys.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f = sys
	else:
		var ts := TextServerManager.get_primary_interface()
		var fv := FontVariation.new()
		fv.base_font = base
		if weight > 0:
			fv.variation_opentype = {ts.name_to_tag("wght"): weight}
		# Chiffres alignés (Garamond propose par défaut des chiffres elzéviriens, moins lisibles en jeu).
		fv.opentype_features = {ts.name_to_tag("lnum"): 1}
		if key == "title":
			# Cinzel Decorative lie volontiers les capitales entre elles : on garde les lettres distinctes.
			for feat in ["liga", "dlig", "clig", "calt"]:
				fv.opentype_features[ts.name_to_tag(feat)] = 0
		f = fv
	_fonts[key] = f
	return f


## Charge une police du dépôt : ressource importée si elle existe, sinon lecture directe du .ttf.
static func _font_file(file: String) -> FontFile:
	if _font_files.has(file):
		return _font_files[file]
	var path := FONT_DIR + file
	var ff: FontFile = null
	if ResourceLoader.exists(path):
		ff = load(path) as FontFile
	if ff == null and FileAccess.file_exists(path):
		ff = FontFile.new()
		if ff.load_dynamic_font(path) != OK:
			ff = null
	_font_files[file] = ff
	return ff


static func label_settings(size: int, color := CREAM, outline := 5, f: Font = null) -> LabelSettings:
	var ls := LabelSettings.new()
	ls.font = f if f != null else display()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = outline
	ls.outline_color = INK
	ls.shadow_size = 0 if outline == 0 else 2
	ls.shadow_color = Color(0, 0, 0, 0.45)
	ls.shadow_offset = Vector2(0, 2)
	return ls


# --- Thème global --------------------------------------------------------------------------

## Boîte plate : fer sombre, filet doré. Sert aux contrôles standards (liste, menu, infobulle) ;
## les panneaux et boutons du jeu sont dessinés à la main (voir draw_plate, draw_panel).
static func flat_box(bg: Color, border: Color, margin_h := 14, margin_v := 8, border_w := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(2)
	s.content_margin_left = margin_h
	s.content_margin_right = margin_h
	s.content_margin_top = margin_v
	s.content_margin_bottom = margin_v
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 5
	s.shadow_offset = Vector2(0, 3)
	s.anti_aliasing = true
	return s


## Thème global (appliqué à la fenêtre racine : tous les contrôles en héritent).
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = body()
	t.default_font_size = 17

	for type in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, flat_box(IRON, BRONZE))
		t.set_stylebox("hover", type, flat_box(IRON.lightened(0.06), GOLD))
		t.set_stylebox("pressed", type, flat_box(IRON_DEEP, GOLD_DARK))
		t.set_stylebox("disabled", type, flat_box(Color(IRON_DEEP, 0.8), IRON_LIGHT))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_color("font_color", type, CREAM)
		t.set_color("font_hover_color", type, GOLD_LIGHT)
		t.set_color("font_pressed_color", type, GOLD)
		t.set_color("font_focus_color", type, CREAM)
		t.set_color("font_hover_pressed_color", type, GOLD)
		t.set_color("font_disabled_color", type, MUTED.darkened(0.3))
		t.set_font("font", type, display())
		t.set_font_size("font_size", type, 15)

	t.set_stylebox("panel", "PanelContainer", flat_box(LEATHER, BRONZE, 18, 18))
	t.set_stylebox("panel", "Panel", flat_box(LEATHER, BRONZE, 18, 18))
	t.set_stylebox("panel", "PopupMenu", flat_box(LEATHER_DEEP, GOLD_DARK, 6, 6))
	t.set_stylebox("hover", "PopupMenu", flat_box(Color(GOLD, 0.16), Color(GOLD, 0.0), 6, 4, 0))
	t.set_font("font", "PopupMenu", display())
	t.set_font_size("font_size", "PopupMenu", 15)
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", GOLD_LIGHT)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", flat_box(LEATHER_DEEP, GOLD_DARK, 10, 6))
	t.set_color("font_color", "TooltipLabel", CREAM)

	# Champs de saisie (nom du joueur, adresse IP, discussion) : alvéole de fer, filet de bronze.
	var field := flat_box(Color(IRON_DEEP, 0.95), BRONZE, 12, 8)
	field.shadow_size = 0
	var field_focus := flat_box(Color(IRON_DEEP, 0.98), GOLD, 12, 8)
	field_focus.shadow_size = 0
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", field)
	t.set_font("font", "LineEdit", body())
	t.set_font_size("font_size", "LineEdit", 19)
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.55))
	t.set_color("caret_color", "LineEdit", GOLD_LIGHT)
	t.set_color("selection_color", "LineEdit", Color(GOLD, 0.3))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_font("normal_font", "RichTextLabel", body())
	t.set_font("bold_font", "RichTextLabel", body_bold())
	t.set_font("italics_font", "RichTextLabel", italic())
	t.set_font_size("normal_font_size", "RichTextLabel", 17)
	t.set_font_size("bold_font_size", "RichTextLabel", 17)
	t.set_font_size("italics_font_size", "RichTextLabel", 16)
	t.set_color("default_color", "RichTextLabel", CREAM)
	var grabber := flat_box(BRONZE, GOLD_DARK, 0, 0)
	grabber.shadow_size = 0
	var track := flat_box(Color(IRON_DEEP, 0.6), Color(BRONZE, 0.4), 0, 0)
	track.shadow_size = 0
	for sb in ["VScrollBar"]:
		t.set_stylebox("scroll", sb, track)
		t.set_stylebox("grabber", sb, grabber)
		t.set_stylebox("grabber_highlight", sb, grabber)
		t.set_stylebox("grabber_pressed", sb, grabber)

	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 4)
	_theme = t
	return t


# --- Formes de base -----------------------------------------------------------------------

## Rectangle aux coins chanfreinés (octogone), dans le sens horaire depuis le haut à gauche.
static func chamfer_poly(r: Rect2, c: float) -> PackedVector2Array:
	c = clampf(c, 0.0, minf(r.size.x, r.size.y) * 0.5)
	var p := r.position
	var e := r.end
	if c <= 0.01:
		return PackedVector2Array([p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)])
	return PackedVector2Array([
		Vector2(p.x + c, p.y), Vector2(e.x - c, p.y), Vector2(e.x, p.y + c), Vector2(e.x, e.y - c),
		Vector2(e.x - c, e.y), Vector2(p.x + c, e.y), Vector2(p.x, e.y - c), Vector2(p.x, p.y + c)])


## Remplit un rectangle chanfreiné d'un dégradé vertical.
static func fill_chamfer(ci: CanvasItem, r: Rect2, c: float, top: Color, bottom: Color) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var pts := chamfer_poly(r, c)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(top.lerp(bottom, (p.y - r.position.y) / r.size.y))
	ci.draw_polygon(pts, cols)


## Plaque chanfreinée : ombre portée, contour encre, liseré métallique biseauté, fond en dégradé.
## C'est la brique de base de toute l'interface (boutons, alvéoles, cartouches).
static func draw_plate(ci: CanvasItem, r: Rect2, top: Color, bottom: Color, chamfer := 6.0,
		rim := GOLD, rim_w := 2.0, shadow := true, alpha := 1.0) -> void:
	if shadow:
		for k in 3:
			fill_chamfer(ci, Rect2(r.position + Vector2(0, 2.0 + k), r.size).grow(1.0 + k * 1.5), chamfer + k,
				Color(0, 0, 0, 0.16 * alpha), Color(0, 0, 0, 0.16 * alpha))
	var ink := Color(INK, alpha)
	fill_chamfer(ci, r, chamfer, ink, ink)
	var inset := 1.0
	if rim_w > 0.0:
		# Biseau : clair en haut, sombre en bas.
		fill_chamfer(ci, r.grow(-inset), chamfer - 0.5, Color(rim.lightened(0.35), alpha), Color(rim.darkened(0.45), alpha))
		inset += rim_w
		fill_chamfer(ci, r.grow(-inset), chamfer - inset * 0.5, ink, ink)
		inset += 1.0
	fill_chamfer(ci, r.grow(-inset), chamfer - inset * 0.5, Color(top, top.a * alpha), Color(bottom, bottom.a * alpha))


## Grain de papier / de cuir, répétable, généré une seule fois (valeurs claires à moduler).
static func grain() -> Texture2D:
	if _grain != null:
		return _grain
	var n := FastNoiseLite.new()
	n.seed = 1187
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.018
	n.fractal_octaves = 4
	n.fractal_gain = 0.55
	var src := n.get_seamless_image(256, 256)
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for y in 256:
		for x in 256:
			var v := src.get_pixel(x, y).r
			var g := lerpf(0.8, 1.0, v) + rng.randf_range(-0.025, 0.025)
			img.set_pixel(x, y, Color(g, g, g, 1.0))
	_grain = ImageTexture.create_from_image(img)
	return _grain


## Applique le grain (modulé par `tint`) sur un rectangle.
static func draw_grain(ci: CanvasItem, r: Rect2, tint: Color) -> void:
	ci.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ci.draw_texture_rect_region(grain(), r, Rect2(r.position, r.size), tint)


## Dégradé d'un bord vers l'intérieur (assombrit les bords d'un parchemin, vignettes…).
static func draw_edge_shade(ci: CanvasItem, r: Rect2, w: float, color: Color) -> void:
	var o := color
	var i := Color(color, 0.0)
	var p := r.position
	var e := r.end
	w = minf(w, minf(r.size.x, r.size.y) * 0.5)
	ci.draw_polygon(PackedVector2Array([p, Vector2(e.x, p.y), Vector2(e.x - w, p.y + w), Vector2(p.x + w, p.y + w)]), PackedColorArray([o, o, i, i]))
	ci.draw_polygon(PackedVector2Array([Vector2(p.x, e.y), e, Vector2(e.x - w, e.y - w), Vector2(p.x + w, e.y - w)]), PackedColorArray([o, o, i, i]))
	ci.draw_polygon(PackedVector2Array([p, Vector2(p.x, e.y), Vector2(p.x + w, e.y - w), Vector2(p.x + w, p.y + w)]), PackedColorArray([o, o, i, i]))
	ci.draw_polygon(PackedVector2Array([Vector2(e.x, p.y), e, Vector2(e.x - w, e.y - w), Vector2(e.x - w, p.y + w)]), PackedColorArray([o, o, i, i]))


# --- Panneaux -------------------------------------------------------------------------------

## Panneau sombre : cuir brun grenu dans un cadre de bronze noirci, filet doré intérieur,
## écoinçons. `ornament` règle la taille des écoinçons (0 = aucun).
static func draw_dark_panel(ci: CanvasItem, r: Rect2, ornament := 16.0, alpha := 1.0, chamfer := 5.0) -> void:
	draw_plate(ci, r, Color(LEATHER, 0.97), Color(LEATHER_DEEP, 0.98), chamfer, GOLD_DARK, 2.0, true, alpha)
	var inner := r.grow(-5.0)
	ci.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ci.draw_texture_rect_region(grain(), inner, Rect2(inner.position, inner.size), Color(0.55, 0.42, 0.32, 0.22 * alpha))
	# reflet du haut et assombrissement des bords
	ci.draw_polygon(PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), Vector2(inner.end.x, inner.position.y + 26), Vector2(inner.position.x, inner.position.y + 26)]),
		PackedColorArray([Color(1, 0.9, 0.7, 0.07 * alpha), Color(1, 0.9, 0.7, 0.07 * alpha), Color(1, 0.9, 0.7, 0.0), Color(1, 0.9, 0.7, 0.0)]))
	draw_edge_shade(ci, inner, 22.0, Color(0, 0, 0, 0.3 * alpha))
	# filet doré intérieur
	var line := r.grow(-7.5)
	ci.draw_rect(line, Color(GOLD_DARK, 0.75 * alpha), false, 1.0)
	if ornament > 0.0:
		draw_corners(ci, line, ornament, Color(GOLD, alpha))


## Feuille de parchemin dans un cadre de fer et d'or : registres, menus de cérémonie.
static func draw_parchment_panel(ci: CanvasItem, r: Rect2, ornament := 26.0, frame := 9.0) -> void:
	# cadre
	draw_plate(ci, r, IRON, IRON_DEEP, 7.0, GOLD_DARK, 2.0)
	var page := r.grow(-frame - 3.0)
	ci.draw_rect(page.grow(2.0), INK)
	ci.draw_rect(page.grow(1.0), GOLD_DARK)
	draw_parchment(ci, page)
	# double filet à l'encre, comme une réglure de manuscrit
	ci.draw_rect(page.grow(-9.0), Color(SEPIA, 0.55), false, 1.0)
	ci.draw_rect(page.grow(-12.0), Color(CRIMSON, 0.35), false, 1.0)
	if ornament > 0.0:
		draw_corners(ci, page.grow(-9.0), ornament, Color(SEPIA, 0.9))
	# clous dorés aux coins du cadre
	for c in [r.position + Vector2(8, 8), Vector2(r.end.x - 8, r.position.y + 8), r.end - Vector2(8, 8), Vector2(r.position.x + 8, r.end.y - 8)]:
		draw_diamond(ci, c, 4.5, GOLD)


## Surface de parchemin seule (grain, taches, bords brunis).
static func draw_parchment(ci: CanvasItem, r: Rect2, tint := PARCHMENT) -> void:
	ci.draw_rect(r, tint)
	ci.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	ci.draw_texture_rect_region(grain(), r, Rect2(r.position * 0.6, r.size * 0.6), Color(0.62, 0.45, 0.22, 0.34))
	ci.draw_texture_rect_region(grain(), r, Rect2(r.position * 2.3 + Vector2(90, 40), r.size * 2.3), Color(0.45, 0.3, 0.12, 0.12))
	draw_edge_shade(ci, r, 46.0, Color(0.42, 0.26, 0.08, 0.3))
	draw_edge_shade(ci, r, 10.0, Color(0.3, 0.17, 0.05, 0.28))


# --- Ornements -----------------------------------------------------------------------------

static func draw_diamond(ci: CanvasItem, c: Vector2, rad: float, color: Color, outline := true) -> void:
	if outline:
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad - 1.5), c + Vector2(rad + 1.5, 0), c + Vector2(0, rad + 1.5), c + Vector2(-rad - 1.5, 0)]), Color(INK, color.a))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, 0), c + Vector2(0, rad), c + Vector2(-rad, 0)]), color)
	if rad >= 3.5:
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -rad), c + Vector2(rad, 0), c + Vector2(-rad, 0)]), Color(color.lightened(0.35), color.a))


## Écoinçons : aux quatre coins de `r`, une équerre aux bouts fleuris et une volute en quart de cercle.
static func draw_corners(ci: CanvasItem, r: Rect2, s: float, color: Color) -> void:
	var corners := [[r.position, Vector2(1, 1)], [Vector2(r.end.x, r.position.y), Vector2(-1, 1)],
		[r.end, Vector2(-1, -1)], [Vector2(r.position.x, r.end.y), Vector2(1, -1)]]
	for c in corners:
		_draw_corner(ci, c[0], c[1], s, color)


static func _draw_corner(ci: CanvasItem, o: Vector2, d: Vector2, s: float, color: Color) -> void:
	var w := 1.5 if s >= 14.0 else 1.0
	# équerre épaissie
	ci.draw_polyline(PackedVector2Array([o + Vector2(s, 0) * d, o, o + Vector2(0, s) * d]), color, w + 1.0, true)
	# volute : quart de cercle concave reliant les deux bras
	var arc := PackedVector2Array()
	for k in 13:
		var a := PI * 0.5 * k / 12.0
		arc.append(o + Vector2(s * 0.72 - cos(a) * s * 0.72 + 0.0, s * 0.72 - sin(a) * s * 0.72) * d)
	# (centre en (0.72 s, 0.72 s), passe par (0, 0.72 s) et (0.72 s, 0))
	ci.draw_polyline(arc, color, w, true)
	# fleurons aux extrémités et perle sur la diagonale
	var rad := maxf(s * 0.11, 1.6)
	draw_diamond(ci, o + Vector2(s, 0) * d, rad, color, false)
	draw_diamond(ci, o + Vector2(0, s) * d, rad, color, false)
	if s >= 14.0:
		draw_diamond(ci, o + Vector2(s * 0.44, s * 0.44) * d, rad * 1.25, color, false)
		ci.draw_circle(o + Vector2(s * 0.72, s * 0.72) * d, rad * 0.6, color)


## Filet horizontal orné : losange central, perles, traits effilés vers les bouts.
static func draw_divider(ci: CanvasItem, c: Vector2, half_w: float, color: Color, gem := 4.0) -> void:
	var clear := Color(color, 0.0)
	for sgn in [-1.0, 1.0]:
		var a := c + Vector2(sgn * (gem + 9.0), 0)
		var b := c + Vector2(sgn * half_w, 0)
		ci.draw_polygon(PackedVector2Array([a + Vector2(0, -0.9), b + Vector2(0, -0.4), b + Vector2(0, 0.4), a + Vector2(0, 0.9)]),
			PackedColorArray([color, clear, clear, color]))
		draw_diamond(ci, c + Vector2(sgn * (gem + 6.0), 0), gem * 0.45, color, false)
	draw_diamond(ci, c, gem, color, false)


## Filet vertical orné (séparateur de sections).
static func draw_vdivider(ci: CanvasItem, c: Vector2, half_h: float, color: Color) -> void:
	var clear := Color(color, 0.0)
	for sgn in [-1.0, 1.0]:
		var a := c + Vector2(0, sgn * 6.0)
		var b := c + Vector2(0, sgn * half_h)
		ci.draw_polygon(PackedVector2Array([a + Vector2(-0.8, 0), b + Vector2(-0.4, 0), b + Vector2(0.4, 0), a + Vector2(0.8, 0)]),
			PackedColorArray([color, clear, clear, color]))
	draw_diamond(ci, c, 3.0, color, false)


## Jauge émaillée (vie, mana…) : gorge de fer, émail en dégradé avec reflet, liseré de bronze.
static func draw_gauge(ci: CanvasItem, r: Rect2, frac: float, color: Color, rim := GOLD_DARK, caps := true, from := 0.0) -> void:
	ci.draw_rect(r.grow(1.0), INK)
	ci.draw_rect(r, rim)
	var inner := r.grow(-1.0)
	ci.draw_rect(inner, INK)
	inner = inner.grow(-1.0)
	ci.draw_polygon(PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]),
		PackedColorArray([Color("0d0a09"), Color("0d0a09"), Color("26201c"), Color("26201c")]))
	frac = clampf(frac, 0.0, 1.0)
	from = clampf(from, 0.0, frac)
	if frac > 0.0:
		var fw := maxf(inner.size.x * (frac - from), 1.0)
		var f := Rect2(Vector2(minf(inner.position.x + inner.size.x * from, inner.end.x - fw), inner.position.y), Vector2(fw, inner.size.y))
		var mid := f.position.y + f.size.y * 0.45
		var light := color.lightened(0.28)
		var dark := color.darkened(0.42)
		ci.draw_polygon(PackedVector2Array([f.position, Vector2(f.end.x, f.position.y), Vector2(f.end.x, mid), Vector2(f.position.x, mid)]),
			PackedColorArray([light, light, color, color]))
		ci.draw_polygon(PackedVector2Array([Vector2(f.position.x, mid), Vector2(f.end.x, mid), f.end, Vector2(f.position.x, f.end.y)]),
			PackedColorArray([color, color, dark, dark]))
		if f.size.y >= 5.0:
			# reflet de l'émail et arête lumineuse au bout du remplissage
			ci.draw_rect(Rect2(f.position + Vector2(0, 1), Vector2(f.size.x, maxf(f.size.y * 0.16, 1.0))), Color(1, 1, 1, 0.3))
			if frac < 0.995:
				ci.draw_rect(Rect2(f.end.x - 1.5, f.position.y, 1.5, f.size.y), Color(1, 1, 1, 0.45))
	if caps and r.size.y >= 10.0:
		var rad := r.size.y * 0.36
		draw_diamond(ci, Vector2(r.position.x, r.get_center().y), rad, GOLD)
		draw_diamond(ci, Vector2(r.end.x, r.get_center().y), rad, GOLD)


## Écu héraldique (contour de bouclier), remplissage `field`, liseré `rim`.
static func shield_poly(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cx := r.get_center().x
	var hw := r.size.x * 0.5
	var top := r.position.y
	var h := r.size.y
	pts.append(Vector2(cx - hw, top))
	pts.append(Vector2(cx + hw, top))
	pts.append(Vector2(cx + hw, top + h * 0.42))
	# flanc droit, courbé vers la pointe
	for k in range(1, 9):
		var t := k / 9.0
		pts.append(Vector2(cx + hw * cos(t * PI * 0.5), top + h * 0.42 + h * 0.58 * sin(t * PI * 0.5)))
	pts.append(Vector2(cx, top + h))
	for k in range(8, 0, -1):
		var t := k / 9.0
		pts.append(Vector2(cx - hw * cos(t * PI * 0.5), top + h * 0.42 + h * 0.58 * sin(t * PI * 0.5)))
	pts.append(Vector2(cx - hw, top + h * 0.42))
	return pts


static func draw_shield(ci: CanvasItem, r: Rect2, field: Color, rim := GOLD, rim_w := 2.5, alpha := 1.0) -> void:
	ci.draw_colored_polygon(shield_poly(r.grow(1.5)), Color(INK, alpha))
	if rim_w > 0.0:
		ci.draw_colored_polygon(shield_poly(r), Color(rim, alpha))
		ci.draw_colored_polygon(shield_poly(r.grow(-rim_w)), Color(INK, alpha))
		r = r.grow(-rim_w - 1.0)
	var pts := shield_poly(r)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(Color(field.lightened(0.12).lerp(field.darkened(0.4), (p.y - r.position.y) / r.size.y), alpha))
	ci.draw_polygon(pts, cols)
	# reflet sur le flanc gauche
	ci.draw_polyline(PackedVector2Array([r.position + Vector2(2.5, 3), r.position + Vector2(2.5, r.size.y * 0.42)]), Color(1, 1, 1, 0.14 * alpha), 2.0)


## Pièce d'or frappée d'une croix.
static func draw_coin(ci: CanvasItem, c: Vector2, rad: float, alpha := 1.0) -> void:
	ci.draw_circle(c, rad + 1.5, Color(INK, alpha), true, -1.0, true)
	ci.draw_circle(c, rad, Color(GOLD_DARK, alpha), true, -1.0, true)
	ci.draw_circle(c + Vector2(0, -rad * 0.08), rad * 0.9, Color(GOLD, alpha), true, -1.0, true)
	ci.draw_arc(c, rad * 0.64, 0, TAU, 20, Color(GOLD_DARK, alpha), maxf(rad * 0.12, 1.0), true)
	var k := rad * 0.36
	ci.draw_line(c - Vector2(k, 0), c + Vector2(k, 0), Color(GOLD_DARK, alpha), maxf(rad * 0.18, 1.0))
	ci.draw_line(c - Vector2(0, k), c + Vector2(0, k), Color(GOLD_DARK, alpha), maxf(rad * 0.18, 1.0))
	ci.draw_arc(c, rad * 0.86, PI * 1.05, PI * 1.6, 8, Color(GOLD_LIGHT, 0.9 * alpha), maxf(rad * 0.14, 1.0), true)


## Deux épées croisées (pictogramme de l'élimination, du combat).
static func draw_crossed_swords(ci: CanvasItem, c: Vector2, r: float, blade: Color, alpha := 1.0) -> void:
	var ink := Color(INK, alpha)
	var bl := Color(blade, alpha)
	var gd := Color(GOLD, alpha)
	for sgn in [-1.0, 1.0]:
		var d := Vector2(sgn, -1.0).normalized()
		var perp := Vector2(-d.y, d.x)
		var tip := c + d * r
		var base := c - d * r * 0.5
		var w := maxf(r * 0.1, 1.4)
		var blade_pts := PackedVector2Array([tip, tip - d * w * 2.4 + perp * w, base + perp * w, base - perp * w, tip - d * w * 2.4 - perp * w])
		ci.draw_polyline(PackedVector2Array([blade_pts[0], blade_pts[1], blade_pts[2], blade_pts[3], blade_pts[4], blade_pts[0]]), ink, 2.5, true)
		ci.draw_colored_polygon(blade_pts, bl)
		var guard_c := c - d * r * 0.5
		ci.draw_line(guard_c - perp * r * 0.3, guard_c + perp * r * 0.3, ink, w * 1.6 + 2.0, true)
		ci.draw_line(guard_c - perp * r * 0.27, guard_c + perp * r * 0.27, gd, w * 1.6, true)
		ci.draw_line(guard_c, c - d * r * 0.82, ink, w * 1.4 + 2.0, true)
		ci.draw_line(guard_c, c - d * r * 0.82, Color(Color("6b4a2c"), alpha), w * 1.4, true)
		ci.draw_circle(c - d * r * 0.88, w * 1.5 + 1.0, ink, true, -1.0, true)
		ci.draw_circle(c - d * r * 0.88, w * 1.5, gd, true, -1.0, true)


# --- Texte ---------------------------------------------------------------------------------

## Texte avec contour encre (lisible sur la 3D). `f` : police (Cinzel par défaut).
static func draw_text(ci: CanvasItem, pos: Vector2, text: String, size: int, color := CREAM, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT, outline := 4, f: Font = null) -> void:
	if f == null:
		f = display()
	if outline > 0:
		ci.draw_string_outline(f, pos, text, align, width, size, outline, Color(INK, color.a))
	ci.draw_string(f, pos, text, align, width, size, color)


## Texte « gravé » sur parchemin ou métal : sans contour, avec un léger reflet décalé.
static func draw_engraved(ci: CanvasItem, pos: Vector2, text: String, size: int, color := INK_TEXT, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT, f: Font = null, light := Color(1, 1, 1, 0.35)) -> void:
	if f == null:
		f = display()
	ci.draw_string(f, pos + Vector2(0, 1), text, align, width, size, light)
	ci.draw_string(f, pos, text, align, width, size, color)


## Largeur d'un texte.
static func text_width(text: String, size: int, f: Font = null) -> float:
	if f == null:
		f = display()
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Teinte d'un attribut ("str" Force : sang-de-bœuf, "agi" Agilité : vert, "int" Intelligence : lapis),
## lisible sur fond sombre (`on_dark`) ou sur parchemin ; or neutre pour le reste.
static func attr_color(attr: String, on_dark := true) -> Color:
	match attr:
		"str":
			return Color("e87062") if on_dark else Color("8e2a22")
		"agi":
			return Color("8fd070") if on_dark else Color("2f6b2a")
		"int":
			return Color("82b4f6") if on_dark else Color("24509e")
	return GOLD if on_dark else Color("7a5510")
