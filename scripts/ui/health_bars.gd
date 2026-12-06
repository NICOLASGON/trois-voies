class_name HealthBars
extends Control
## Dessine les barres de vie de toutes les unités, projetées à l'écran.

const PLAYER_COLOR := UiStyle.HP
const ALLY_COLOR := Color("4f8ff0")
const ENEMY_COLOR := Color("e04a3c")
const NEUTRAL_COLOR := Color("e0a83a")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam := Game.camera
	if cam == null:
		return
	var view := get_viewport_rect().grow(60.0)
	var hovered: Unit = null
	var pc := get_tree().current_scene.get_node_or_null("PlayerController") as PlayerController
	if pc != null:
		hovered = pc.hovered
	for u in Game.units:
		if u.dead or not u.targetable or u.fog_hidden:
			continue
		var wp := u.global_position + Vector3(0, u.height + 0.5, 0)
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		if not view.has_point(sp):
			continue
		_draw_bar(u, sp, u == hovered)


func _draw_bar(u: Unit, sp: Vector2, hovered: bool) -> void:
	var w := 34.0
	var h := 4.0
	match u.kind:
		Unit.Kind.HERO:
			w = 80.0; h = 9.0
		Unit.Kind.TOWER:
			w = 90.0; h = 7.0
		Unit.Kind.NEXUS:
			w = 120.0; h = 9.0
		Unit.Kind.MONSTER:
			w = 50.0 if u.radius < 1.5 else 110.0
			h = 5.0 if u.radius < 1.5 else 8.0
	var col := _color_for(u)
	if u.invulnerable:
		col = col.lerp(Color(0.6, 0.6, 0.6), 0.6)
	var r := Rect2(sp.x - w / 2.0, sp.y - h, w, h)
	var frac := clampf(u.hp / u.max_hp, 0.0, 1.0)
	if h >= 7.0:
		# Unités majeures : jauge émaillée cerclée de bronze (d'or au survol).
		if hovered:
			draw_rect(r.grow(4.5), UiStyle.CREAM)
		UiStyle.draw_gauge(self, r.grow(2.0), frac, col, UiStyle.GOLD if hovered else UiStyle.GOLD_DARK, false)
	else:
		# Sbires et petits monstres : barre nue, cernée d'encre.
		draw_rect(r.grow(2.5 if hovered else 1.5), UiStyle.CREAM if hovered else UiStyle.INK)
		draw_rect(r.grow(1.0), UiStyle.INK)
		draw_rect(r, Color("1d1815"))
		if frac > 0.0:
			draw_rect(Rect2(r.position, Vector2(w * frac, h)), col)
			draw_rect(Rect2(r.position, Vector2(w * frac, 1.0)), col.lightened(0.35))

	if u is Hero:
		var hero := u as Hero
		# Graduations tous les 100 PV
		var step := 100.0 / hero.max_hp * w
		if step > 3.0:
			var x := r.position.x + step
			while x < r.end.x - 1.0:
				draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + h * 0.5), Color(0, 0, 0, 0.6), 1.0)
				x += step
		var mr := Rect2(r.position.x - 2.0, r.end.y + 3.0, w + 4.0, 5.0)
		draw_rect(mr, UiStyle.INK)
		var mana_frac := clampf(hero.mana / hero.max_mana, 0.0, 1.0) if hero.max_mana > 0.0 else 0.0
		draw_rect(Rect2(mr.position + Vector2(1, 1), Vector2((mr.size.x - 2.0) * mana_frac, 3.0)), UiStyle.MANA)
		draw_rect(Rect2(mr.position + Vector2(1, 1), Vector2((mr.size.x - 2.0) * mana_frac, 1.0)), UiStyle.MANA.lightened(0.35))
		# Niveau dans un losange de fer serti d'or
		var lc := Vector2(r.position.x - 15.0, r.get_center().y + 2.0)
		UiStyle.draw_diamond(self, lc, 11.5, UiStyle.GOLD_DARK)
		UiStyle.draw_diamond(self, lc, 9.5, UiStyle.IRON_DEEP, false)
		UiStyle.draw_text(self, Vector2(lc.x - 12.0, lc.y + 4.5), str(hero.level), 13, UiStyle.CREAM, 24.0, HORIZONTAL_ALIGNMENT_CENTER, 0, UiStyle.numeric())
		if Net.is_online() and hero.is_human():
			# joueur humain en réseau : son nom en or, plus grand, au-dessus de celui du héros
			UiStyle.draw_text(self, Vector2(r.get_center().x - 110.0, r.position.y - 9.0), hero.display_name, 15,
				UiStyle.GOLD_LIGHT, 220.0, HORIZONTAL_ALIGNMENT_CENTER, 4, UiStyle.body_bold())
		else:
			UiStyle.draw_text(self, Vector2(r.get_center().x - 100.0, r.position.y - 8.0), hero.display_name, 12, UiStyle.CREAM, 200.0, HORIZONTAL_ALIGNMENT_CENTER, 4)
		if hero.shield > 0.0:
			# Bouclier (Rempart) : segment blanc au bout de la barre de vie.
			var sw := minf(w, w * hero.shield / hero.max_hp)
			var sx := minf(r.position.x + w * hero.hp / hero.max_hp, r.end.x - sw)
			draw_rect(Rect2(sx, r.position.y, sw, h), Color(0.95, 0.95, 1.0, 0.85))
		if hero.recall_left > 0.0:
			var rr := Rect2(r.position.x, r.end.y + 12.0, w, 6.0)
			UiStyle.draw_gauge(self, rr.grow(1.0), 1.0 - hero.recall_left / Hero.RECALL_TIME, Color(0.55, 0.85, 1.0), UiStyle.GOLD_DARK, false)
	elif u.kind == Unit.Kind.MONSTER and u.radius >= 1.5:
		UiStyle.draw_text(self, Vector2(r.position.x - 60.0, r.position.y - 8.0), u.display_name.to_upper(), 12, NEUTRAL_COLOR.lightened(0.3), w + 120.0, HORIZONTAL_ALIGNMENT_CENTER, 4)


func _color_for(u: Unit) -> Color:
	if u == Game.local_hero:
		return PLAYER_COLOR
	if u.team == Game.NEUTRAL:
		return NEUTRAL_COLOR
	var my_team := Game.local_team
	return ALLY_COLOR if u.team == my_team else ENEMY_COLOR
