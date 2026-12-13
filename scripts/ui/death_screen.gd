class_name DeathScreen
extends Control
## Écran de mort du joueur : la partie passe en gris sous un voile rougi (`veil`, posé sous le HUD),
## et au centre le médaillon grisé du héros, ceint d'un anneau d'or qui se remplit jusqu'au retour,
## le compte à rebours, l'auteur du coup fatal et l'état du rachat.

const FADE_IN := 0.6
const FADE_OUT := 0.35
const MEDAL_R := 58.0
const RING_R := 72.0

## Voile plein écran (shader death_veil), à placer sous les autres éléments du HUD.
var veil: ColorRect

var _alpha := 0.0
var _total := 1.0 ## durée totale de l'attente, relevée à la mort
var _was_dead := false
var _killer := ""
var _killer_col := UiStyle.CREAM
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroPortraits.setup_canvas(self)
	veil = ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/death_veil.gdshader")
	veil.material = mat
	veil.visible = false
	Game.hero_killed.connect(_on_hero_killed)


func _on_hero_killed(victim: Hero, killer: Node) -> void:
	if victim != Game.local_hero:
		return
	if killer is Hero:
		_killer = (killer as Hero).display_name
		_killer_col = UiStyle.ROYAL.lightened(0.3) if (killer as Hero).team == Game.BLUE else UiStyle.CRIMSON.lightened(0.25)
	else:
		_killer = "les défenses ennemies"
		_killer_col = UiStyle.CREAM


func _process(delta: float) -> void:
	_t += delta
	var p := Game.local_hero
	var dead := p != null and p.dead and not Game.ended
	if dead and not _was_dead:
		_total = maxf(p.respawn_left, 1.0)
		Sfx.ui("announce_you_died")
		if _killer == "":
			_killer = "les défenses ennemies"
	if not dead and _was_dead:
		_killer = ""
	_was_dead = dead
	if dead:
		_total = maxf(_total, p.respawn_left)
	_alpha = move_toward(_alpha, 1.0 if dead else 0.0, delta / (FADE_IN if dead else FADE_OUT))
	veil.visible = _alpha > 0.0
	(veil.material as ShaderMaterial).set_shader_parameter("amount", _alpha)
	visible = _alpha > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	var p := Game.local_hero
	if p == null:
		return
	var a := _alpha
	var c := Vector2(size.x * 0.5, size.y * 0.38)
	var left := maxf(p.respawn_left, 0.0)
	var frac := clampf(1.0 - left / _total, 0.0, 1.0)
	var final := left <= 3.0

	# Ombre ovale derrière l'ensemble, pleine au centre et fondue au bord (lisibilité sur le décor)
	var oc := c + Vector2(0, 40.0)
	var rad := Vector2(430.0, 250.0)
	var mid := Color(0, 0, 0, 0.5 * a)
	var clear := Color(0, 0, 0, 0)
	var n_seg := 48
	for k in n_seg:
		var d0 := Vector2.from_angle(TAU * k / n_seg) * rad
		var d1 := Vector2.from_angle(TAU * (k + 1) / n_seg) * rad
		draw_polygon(PackedVector2Array([oc, oc + d0 * 0.55, oc + d1 * 0.55]), PackedColorArray([mid, mid, mid]))
		draw_polygon(PackedVector2Array([oc + d0 * 0.55, oc + d0, oc + d1, oc + d1 * 0.55]), PackedColorArray([mid, clear, clear, mid]))

	# Titre, qui descend légèrement en apparaissant, entre deux filets
	var ty := c.y - RING_R - 34.0 - (1.0 - a) * 14.0
	UiStyle.draw_text(self, Vector2(c.x - 300, ty), "Vous avez péri", 44, Color(UiStyle.CRIMSON.lightened(0.2), a),
		600, HORIZONTAL_ALIGNMENT_CENTER, 7, UiStyle.title())
	var tw := UiStyle.text_width("Vous avez péri", 44, UiStyle.title())
	for sgn in [-1.0, 1.0]:
		UiStyle.draw_divider(self, Vector2(c.x + sgn * (tw * 0.5 + 70.0), ty - 14.0), 52.0, Color(UiStyle.GOLD_DARK, a), 4.0)

	# Halo sombre derrière le médaillon
	for k in 6:
		draw_circle(c, RING_R + 30.0 - k * 6.0, Color(0, 0, 0, 0.09 * a), true, -1.0, true)

	# Anneau : piste de fer, puis arc d'or qui se remplit (pulse dans les dernières secondes)
	var pulse := 0.5 + 0.5 * sin(_t * TAU * 1.6) if final else 0.0
	draw_arc(c, RING_R, 0.0, TAU, 96, Color(UiStyle.INK, a), 11.0, true)
	draw_arc(c, RING_R, 0.0, TAU, 96, Color(UiStyle.IRON, a), 7.0, true)
	if frac > 0.002:
		var a0 := -PI * 0.5
		var a1 := a0 + TAU * frac
		var gold := UiStyle.GOLD.lerp(UiStyle.GOLD_LIGHT, pulse)
		draw_arc(c, RING_R, a0, a1, maxi(int(96 * frac), 4), Color(gold.darkened(0.35), a), 7.0, true)
		draw_arc(c, RING_R - 1.0, a0, a1, maxi(int(96 * frac), 4), Color(gold, a), 3.5, true)
		var tip := c + Vector2.from_angle(a1) * RING_R
		draw_circle(tip, 9.0 + pulse * 4.0, Color(UiStyle.GOLD_LIGHT, 0.18 * a), true, -1.0, true)
		UiStyle.draw_diamond(self, tip, 6.0, Color(UiStyle.GOLD_LIGHT, a))
	# graduations : une par seconde jusqu'à 40, sinon toutes les 5 s
	var step := 1.0 if _total <= 40.0 else 5.0
	var n := int(_total / step)
	for k in n:
		var d := Vector2.from_angle(-PI * 0.5 + TAU * k * step / _total)
		draw_line(c + d * (RING_R - 3.0), c + d * (RING_R + 3.0), Color(UiStyle.INK, 0.6 * a), 1.2, true)

	# Médaillon grisé du héros
	HeroPortraits.draw_medallion(self, UiIcons.hero_id(p), p.team, c, MEDAL_R, p.color,
		UiStyle.IRON_LIGHT.lightened(0.25), true, a)

	# Compte à rebours sur une plaque, sous le médaillon
	var plate := Rect2(c.x - 62.0, c.y + RING_R - 4.0, 124.0, 52.0)
	UiStyle.draw_plate(self, plate, UiStyle.IRON, UiStyle.IRON_DEEP, 8.0, UiStyle.GOLD_DARK, 2.0, true, a)
	var num_col := UiStyle.CREAM.lerp(UiStyle.GOLD_LIGHT, pulse) if final else UiStyle.CREAM
	var num_size := 40 + int(pulse * 6.0)
	UiStyle.draw_text(self, Vector2(plate.position.x, plate.end.y - 12.0), "%d" % ceili(left), num_size,
		Color(num_col, a), plate.size.x, HORIZONTAL_ALIGNMENT_CENTER, 6, UiStyle.numeric())

	var y := plate.end.y + 28.0
	UiStyle.draw_text(self, Vector2(c.x - 300, y), "avant le retour au combat", 20, Color(UiStyle.MUTED, a),
		600, HORIZONTAL_ALIGNMENT_CENTER, 4, UiStyle.italic())

	# Coup fatal
	if _killer != "":
		y += 30.0
		var lead := "Coup fatal : "
		var f := UiStyle.body_bold()
		var w0 := UiStyle.text_width(lead, 19, f)
		var w1 := UiStyle.text_width(_killer, 19, f)
		var x := c.x - (w0 + w1) * 0.5
		UiStyle.draw_text(self, Vector2(x, y), lead, 19, Color(UiStyle.MUTED, a), -1, HORIZONTAL_ALIGNMENT_LEFT, 4, f)
		UiStyle.draw_text(self, Vector2(x + w0, y), _killer, 19, Color(_killer_col, a), -1, HORIZONTAL_ALIGNMENT_LEFT, 4, f)

	# Rachat : touche, mention et prix (ou recharge)
	y += 40.0
	_draw_buyback(p, Vector2(c.x, y), a)


func _draw_buyback(p: Hero, c: Vector2, a: float) -> void:
	var f := UiStyle.body_bold()
	var cd := p.buyback_cooldown_left()
	if cd > 0.0:
		UiStyle.draw_text(self, Vector2(c.x - 300, c.y), "Rachat en recharge  ·  %d s" % ceili(cd), 18,
			Color(UiStyle.MUTED.darkened(0.15), a), 600, HORIZONTAL_ALIGNMENT_CENTER, 4, f)
		return
	var key := HeroPanel.key_label(KEY_B)
	var cost := ceili(p.buyback_cost())
	var afford := p.gold >= cost
	var label := "Rachat"
	var price := "%d" % cost
	var kw := maxf(UiStyle.text_width(key, 17, f) + 16.0, 30.0)
	var lw := UiStyle.text_width(label, 19, f)
	var pw := UiStyle.text_width(price, 19, UiStyle.numeric())
	var total := kw + 10.0 + lw + 14.0 + 20.0 + 4.0 + pw
	var x := c.x - total * 0.5
	# touche en relief
	var kr := Rect2(x, c.y - 21.0, kw, 28.0)
	UiStyle.draw_plate(self, kr, UiStyle.IRON_LIGHT, UiStyle.IRON, 4.0, UiStyle.BRONZE, 1.5, false, a)
	UiStyle.draw_text(self, Vector2(kr.position.x, kr.end.y - 8.0), key, 17, Color(UiStyle.GOLD_LIGHT, a),
		kw, HORIZONTAL_ALIGNMENT_CENTER, 3, f)
	x += kw + 10.0
	UiStyle.draw_text(self, Vector2(x, c.y), label, 19, Color(UiStyle.CREAM if afford else UiStyle.MUTED, a),
		-1, HORIZONTAL_ALIGNMENT_LEFT, 4, f)
	x += lw + 14.0
	UiStyle.draw_coin(self, Vector2(x + 10.0, c.y - 7.0), 9.0, a if afford else a * 0.5)
	x += 24.0
	UiStyle.draw_text(self, Vector2(x, c.y), price, 19, Color(UiStyle.GOLD if afford else UiStyle.CRIMSON.lightened(0.2), a),
		-1, HORIZONTAL_ALIGNMENT_LEFT, 4, UiStyle.numeric())
