class_name KillFeedback
extends Control
## Retour visuel des éliminations de héros :
##  - cartouche animé « tueur ⚔ victime » en haut de l'écran (couleurs d'équipe) ;
##  - si c'est le joueur qui tue : grand titre (ÉLIMINATION !, DOUBLÉ !, …) sur un éclat de rayons,
##    « +N or », pièces qui volent de la victime jusqu'au compteur d'or, liseré doré sur l'écran ;
##  - si le joueur meurt : liseré rouge.
## Tout est dessiné dans _draw() à partir de petites listes d'effets qui vieillissent.

const BANNER_TIME := 3.4
const TITLE_TIME := 2.3
const STREAK_WINDOW := 10.0
const STREAK_NAMES := ["ÉLIMINATION !", "DOUBLÉ !", "TRIPLÉ !", "QUADRUPLÉ !", "PENTAKILL !"]
## Voix de l'annonceur, une par titre de STREAK_NAMES (sons de Sfx).
const STREAK_VOICES := ["announce_elimination", "announce_double", "announce_triple", "announce_quadra", "announce_penta"]

var hero_panel: HeroPanel

var _banners: Array[Dictionary] = []
var _titles: Array[Dictionary] = []
var _coins: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _streak := 0
var _last_kill_time := -100.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroPortraits.setup_canvas(self)
	# prépare d'avance les portraits de tous les héros de la partie (bannières d'élimination)
	for h in Game.heroes:
		HeroPortraits.texture(UiIcons.hero_id(h), h.team)


func on_kill(victim: Hero, killer: Hero) -> void:
	var player := Game.local_hero
	var my_team := player.team if player != null else Game.BLUE
	var kname := killer.display_name if killer != null else "Les défenses"
	var kcol := _team_color(killer.team if killer != null else 1 - victim.team, my_team)
	_banners.push_front({"killer": kname, "kcol": kcol, "victim": victim.display_name,
		"vcol": _team_color(victim.team, my_team), "age": 0.0, "mine": killer == player and player != null,
		"kid": UiIcons.hero_id(killer) if killer != null else "", "kteam": killer.team if killer != null else -1,
		"vid": UiIcons.hero_id(victim), "vteam": victim.team})
	while _banners.size() > 4:
		_banners.pop_back()

	if killer != null and killer == player:
		_streak = _streak + 1 if Game.time - _last_kill_time <= STREAK_WINDOW else 1
		_last_kill_time = Game.time
		# Même calcul que Game._on_hero_death : prime + bonus du premier sang.
		var first_blood: bool = Game.kills[0] + Game.kills[1] == 1
		var gold := Game.HERO_KILL_GOLD + (100 if first_blood else 0)
		var title: String = STREAK_NAMES[mini(_streak, STREAK_NAMES.size()) - 1]
		var voice: String = STREAK_VOICES[mini(_streak, STREAK_VOICES.size()) - 1]
		if first_blood and _streak == 1:
			title = "PREMIER SANG !"
			voice = "announce_first_blood"
		Sfx.ui(voice)
		_titles.clear()
		_titles.append({"text": title, "sub": "+%d or" % gold, "age": 0.0})
		_flashes.append({"color": UiStyle.GOLD, "age": 0.0, "dur": 0.7})
		_spawn_coins(victim, clampi(8 + gold / 40, 8, 20))
	elif victim == player:
		_flashes.append({"color": UiStyle.RED, "age": 0.0, "dur": 0.9})


func _team_color(team: int, my_team: int) -> Color:
	if team == Game.NEUTRAL:
		return UiStyle.GOLD
	return UiStyle.BLUE if team == my_team else UiStyle.RED


func _spawn_coins(victim: Hero, n: int) -> void:
	var from := size / 2.0
	var cam := Game.camera
	if cam != null:
		var wp := victim.global_position + Vector3(0, victim.height * 0.6, 0)
		if not cam.is_position_behind(wp):
			from = cam.unproject_position(wp)
	var to := _gold_target()
	for i in n:
		var spread := Vector2(randf_range(-90, 90), randf_range(-130, -40))
		_coins.append({"from": from + Vector2(randf_range(-12, 12), randf_range(-12, 12)),
			"ctrl": from + spread, "to": to, "age": -i * 0.045, "dur": randf_range(0.7, 0.95),
			"spin": randf_range(8.0, 14.0)})


func _gold_target() -> Vector2:
	if hero_panel != null:
		return hero_panel.get_global_rect().position - get_global_rect().position + hero_panel.gold_anchor()
	return Vector2(size.x / 2.0, size.y - 60.0)


func _process(delta: float) -> void:
	var busy := not (_banners.is_empty() and _titles.is_empty() and _coins.is_empty() and _sparks.is_empty() and _flashes.is_empty())
	if not busy:
		return
	for b in _banners:
		b.age += delta
	_banners = _banners.filter(func(b: Dictionary) -> bool: return b.age < BANNER_TIME)
	for t in _titles:
		t.age += delta
	_titles = _titles.filter(func(t: Dictionary) -> bool: return t.age < TITLE_TIME)
	for f in _flashes:
		f.age += delta
	_flashes = _flashes.filter(func(f: Dictionary) -> bool: return f.age < f.dur)
	for s in _sparks:
		s.age += delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s.age < 0.35)
	var arrived := 0
	for c in _coins:
		c.age += delta
		if c.age >= c.dur:
			arrived += 1
			_sparks.append({"pos": c.to, "age": 0.0})
	_coins = _coins.filter(func(c: Dictionary) -> bool: return c.age < c.dur)
	if arrived > 0 and hero_panel != null:
		hero_panel.pulse_gold()
	queue_redraw()


func _draw() -> void:
	for f in _flashes:
		_draw_vignette(f.color, 1.0 - f.age / f.dur)
	for t in _titles:
		_draw_title(t)
	for i in _banners.size():
		_draw_banner(_banners[i], i)
	for c in _coins:
		_draw_coin(c)
	for s in _sparks:
		var k: float = s.age / 0.35
		draw_arc(s.pos, 6.0 + 18.0 * k, 0, TAU, 24, Color(UiStyle.GOLD_LIGHT, 1.0 - k), 2.0, true)


# --- Bannière ----------------------------------------------------------------

## Cartouche de fer aux bouts en pointe : tueur, épées croisées, victime.
func _draw_banner(b: Dictionary, slot: int) -> void:
	var age: float = b.age
	var appear := clampf(age / 0.28, 0.0, 1.0)
	var scale := lerpf(0.6, 1.0, _ease_back(appear))
	var alpha := clampf((BANNER_TIME - age) / 0.4, 0.0, 1.0) * clampf(age / 0.12, 0.0, 1.0)
	var f := UiStyle.display()
	var fs := 18 if slot == 0 else 14
	var kw := f.get_string_size(b.killer, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var vw := f.get_string_size(b.victim, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var icon_w := 58.0 if slot == 0 else 46.0
	var side := maxf(kw, vw) + 34.0 # épées toujours au centre
	var w := side * 2.0 + icon_w
	var h := 44.0 if slot == 0 else 32.0
	var y := 84.0 + slot * 40.0 + (0.0 if slot == 0 else 10.0)
	var center := Vector2(size.x / 2.0, y + h / 2.0)
	draw_set_transform(center, 0.0, Vector2.ONE * scale)
	var r := Rect2(-w / 2.0, -h / 2.0, w, h)
	var rim: Color = UiStyle.GOLD if b.mine else UiStyle.GOLD_DARK
	UiStyle.draw_plate(self, r, Color(UiStyle.LEATHER, 0.96), Color(UiStyle.LEATHER_DEEP, 0.96), h / 2.0, rim, 2.0, true, alpha)
	# voiles aux couleurs des camps, de part et d'autre
	var kc := Color(b.kcol, 0.3 * alpha)
	var vc := Color(b.vcol, 0.3 * alpha)
	var inner := r.grow(-5.0)
	var ih := inner.size.y / 2.0
	draw_polygon(PackedVector2Array([Vector2(inner.position.x, 0), Vector2(inner.position.x + ih, -ih), Vector2(-icon_w * 0.5, -ih), Vector2(-icon_w * 0.5, ih), Vector2(inner.position.x + ih, ih)]),
		PackedColorArray([kc, kc, Color(kc, 0.0), Color(kc, 0.0), kc]))
	draw_polygon(PackedVector2Array([Vector2(inner.end.x, 0), Vector2(inner.end.x - ih, ih), Vector2(icon_w * 0.5, ih), Vector2(icon_w * 0.5, -ih), Vector2(inner.end.x - ih, -ih)]),
		PackedColorArray([vc, vc, Color(vc, 0.0), Color(vc, 0.0), vc]))
	var base_y := fs * 0.36
	UiStyle.draw_text(self, Vector2(-icon_w * 0.5 - side + 8.0, base_y), b.killer, fs, Color(b.kcol.lightened(0.5), alpha), side - 14.0, HORIZONTAL_ALIGNMENT_CENTER, 4)
	UiStyle.draw_text(self, Vector2(icon_w * 0.5 + 6.0, base_y), b.victim, fs, Color(b.vcol.lightened(0.5), alpha), side - 14.0, HORIZONTAL_ALIGNMENT_CENTER, 4)
	UiStyle.draw_crossed_swords(self, Vector2.ZERO, h * 0.36, UiStyle.GOLD_LIGHT if b.mine else UiIcons.STEEL, alpha)
	# portraits en médaillon aux deux bouts : le tueur à gauche, la victime (grisée) à droite
	var mr := h * 0.5 + 3.0
	if String(b.kid) != "":
		HeroPortraits.draw_medallion(self, b.kid, b.kteam, Vector2(-w * 0.5 - 16.0, 0), mr, b.kcol, (b.kcol as Color).lightened(0.2), false, alpha)
	HeroPortraits.draw_medallion(self, b.vid, b.vteam, Vector2(w * 0.5 + 16.0, 0), mr, b.vcol, UiStyle.IRON_LIGHT.lightened(0.3), true, alpha)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- Titre du joueur -------------------------------------------------------------

func _draw_title(t: Dictionary) -> void:
	var age: float = t.age
	var alpha := clampf((TITLE_TIME - age) / 0.5, 0.0, 1.0)
	var punch := clampf(age / 0.3, 0.0, 1.0)
	var scale := lerpf(2.0, 1.0, _ease_back(punch)) + age * 0.025
	var center := Vector2(size.x / 2.0, size.y * 0.27)
	# Gloire : fins rayons dorés qui tournent lentement
	var rays := 24
	var rot := age * 0.35
	var rr := 190.0 * clampf(age / 0.25, 0.0, 1.0)
	for i in rays:
		var a0 := rot + TAU * i / rays
		var len := rr * (1.0 if i % 2 == 0 else 0.62)
		var pts := PackedVector2Array([center, center + Vector2.from_angle(a0 - 0.035) * len, center + Vector2.from_angle(a0 + 0.035) * len])
		draw_polygon(pts, PackedColorArray([Color(UiStyle.GOLD_LIGHT, 0.3 * alpha), Color(UiStyle.GOLD, 0.0), Color(UiStyle.GOLD, 0.0)]))
	draw_set_transform(center, 0.0, Vector2.ONE * scale)
	UiStyle.draw_text(self, Vector2(-500, 14), t.text, 50, Color(UiStyle.GOLD, alpha), 1000, HORIZONTAL_ALIGNMENT_CENTER, 10, UiStyle.title())
	UiStyle.draw_divider(self, Vector2(0, 34), 190.0, Color(UiStyle.GOLD_LIGHT, alpha), 5.0)
	if t.sub != "":
		var sw := UiStyle.text_width(t.sub, 24, UiStyle.numeric())
		UiStyle.draw_coin(self, Vector2(-sw * 0.5 - 6.0, 62), 10.0, alpha)
		UiStyle.draw_text(self, Vector2(-sw * 0.5 + 12.0, 71), t.sub, 24, Color(UiStyle.CREAM, alpha), -1, HORIZONTAL_ALIGNMENT_LEFT, 6, UiStyle.numeric())
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# --- Pièces, liseré ---------------------------------------------------------------

func _draw_coin(c: Dictionary) -> void:
	if c.age < 0.0:
		return
	var k := clampf(c.age / c.dur, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k) # accélère puis ralentit
	var p: Vector2 = (c.from as Vector2).lerp(c.ctrl, e).lerp((c.ctrl as Vector2).lerp(c.to, e), e)
	var rad := lerpf(9.0, 6.0, k)
	var squash := absf(cos(c.age * c.spin)) * 0.75 + 0.25
	draw_set_transform(p, 0.0, Vector2(squash, 1.0))
	UiStyle.draw_coin(self, Vector2.ZERO, rad)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_vignette(color: Color, strength: float) -> void:
	var w := 140.0
	var s := size
	var outer := Color(color, 0.45 * strength)
	var inner := Color(color, 0.0)
	# haut, bas, gauche, droite : dégradés du bord vers l'intérieur
	_grad(Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x - w, w), Vector2(w, w), outer, inner)
	_grad(Vector2(0, s.y), Vector2(s.x, s.y), Vector2(s.x - w, s.y - w), Vector2(w, s.y - w), outer, inner)
	_grad(Vector2(0, 0), Vector2(0, s.y), Vector2(w, s.y - w), Vector2(w, w), outer, inner)
	_grad(Vector2(s.x, 0), Vector2(s.x, s.y), Vector2(s.x - w, s.y - w), Vector2(s.x - w, w), outer, inner)


func _grad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, outer: Color, inner: Color) -> void:
	draw_polygon(PackedVector2Array([a, b, c, d]), PackedColorArray([outer, outer, inner, inner]))


static func _ease_back(x: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)
