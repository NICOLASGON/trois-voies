class_name OrnatePanel
extends PanelContainer
## Conteneur dessiné à la main : panneau de cuir sombre cerclé de bronze (par défaut)
## ou feuille de parchemin encadrée de fer (`parchment`). Voir UiStyle.draw_dark_panel.

var parchment := false
var ornament := 22.0


func _init(is_parchment := false, margin := 36) -> void:
	parchment = is_parchment
	var empty := StyleBoxEmpty.new()
	empty.set_content_margin_all(margin)
	add_theme_stylebox_override("panel", empty)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if parchment:
		UiStyle.draw_parchment_panel(self, r, ornament)
	else:
		UiStyle.draw_dark_panel(self, r, ornament, 1.0, 8.0)
