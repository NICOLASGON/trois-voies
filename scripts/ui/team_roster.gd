class_name TeamRoster
extends Control
## Liste des héros d'une équipe, les uns sous les autres, dans un coin haut de l'écran :
## médaillon, nom, niveau, T/M/A et barre de vie. `mirrored` : la liste est adossée au bord
## droit (médaillon à droite, textes alignés à droite).
## La vie d'un adversaire n'est montrée que tant que l'équipe locale le voit (brouillard de guerre).

const ROW_H := 60.0
const ROW_GAP := 4.0
const WIDTH := 250.0
const MEDAL_R := 26.0

var team := Game.BLUE
var mirrored := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	HeroPortraits.setup_canvas(self)


func _process(_delta: float) -> void:
	queue_redraw()


## Hauteur occupée par la liste (pour placer ce qui vient dessous).
func content_height() -> float:
	var n := 0
	for h in Game.heroes:
		if is_instance_valid(h) and h.team == team:
			n += 1
	return maxf(n * (ROW_H + ROW_GAP) - ROW_GAP, 0.0)


func _draw() -> void:
	var tc: Color = UiStyle.BLUE if team == Game.BLUE else UiStyle.RED
	var enamel: Color = UiStyle.LAPIS if team == Game.BLUE else UiStyle.OXBLOOD
	var align := HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
	var text_x := 6.0 if mirrored else MEDAL_R * 2.0 + 12.0
	var text_w := WIDTH - MEDAL_R * 2.0 - 18.0
	var y := 0.0
	for h in Game.heroes:
		if not is_instance_valid(h) or h.team != team:
			continue
		var mine := h == Game.local_hero
		var r := Rect2(0, y, WIDTH, ROW_H)
		draw_rect(r, Color(UiStyle.INK, 0.5))
		if h.dead:
			draw_rect(r, Color(0.05, 0.045, 0.04, 0.55)) # carte éteinte : plus d'émail d'équipe
		else:
			draw_rect(r, Color(enamel, 0.42 if mine else 0.26))
		var edge := UiStyle.GOLD if mine else Color(UiStyle.GOLD_DARK, 0.6)
		draw_rect(r, Color(UiStyle.IRON_LIGHT, 0.7) if h.dead else edge, false, 1.5 if mine else 1.0)

		var c := Vector2(WIDTH - MEDAL_R - 5.0 if mirrored else MEDAL_R + 5.0, y + ROW_H * 0.5)
		HeroPortraits.draw_medallion(self, UiIcons.hero_id(h), h.team, c, MEDAL_R, h.color,
			UiStyle.GOLD if h.is_human() else UiStyle.GOLD_DARK, h.dead)

		var name_col := UiStyle.GOLD_LIGHT if h.is_human() else UiStyle.CREAM
		if h.dead:
			name_col = UiStyle.MUTED
		UiStyle.draw_text(self, Vector2(text_x, y + 20.0), h.display_name, 15, name_col, text_w, align, 3, UiStyle.body_bold())
		UiStyle.draw_text(self, Vector2(text_x, y + 38.0), "Niv. %d   ·   %d / %d / %d" % [h.level, h.kills, h.deaths, h.assists], 13,
			UiStyle.MUTED.darkened(0.25) if h.dead else tc.lightened(0.45), text_w, align, 3, UiStyle.numeric())

		# barre de vie (adversaires : seulement s'ils sont en vue)
		if not h.dead and (h.team == Game.local_team or h.visible_to[Game.local_team]):
			var bar := Rect2(text_x, y + ROW_H - 12.0, text_w, 6.0)
			draw_rect(bar.grow(1.0), UiStyle.INK)
			draw_rect(bar, UiStyle.IRON_DEEP)
			var f := clampf(h.hp / maxf(h.max_hp, 1.0), 0.0, 1.0)
			var fill := Rect2(bar.position, Vector2(bar.size.x * f, bar.size.y))
			if mirrored:
				fill.position.x = bar.end.x - fill.size.x
			draw_rect(fill, UiStyle.HP if h.team == Game.local_team else UiStyle.RED)
		if h.dead:
			# voile sombre sur toute la carte, puis le compte à rebours de réapparition par-dessus
			draw_rect(r, Color(0, 0, 0, 0.5))
			UiStyle.draw_text(self, Vector2(c.x - MEDAL_R, c.y + 8.0), str(maxi(ceili(h.respawn_left), 0)), 23,
				UiStyle.RED.lightened(0.3), MEDAL_R * 2.0, HORIZONTAL_ALIGNMENT_CENTER, 5, UiStyle.numeric())
			UiStyle.draw_text(self, Vector2(text_x, y + ROW_H - 6.0), "Mort·e", 12, UiStyle.RED, text_w, align, 3, UiStyle.italic())
		y += ROW_H + ROW_GAP
