// Brouillard de guerre en post-traitement : reconstruit la position monde de chaque pixel
// à partir de la profondeur, puis l'assombrit selon la carte de vision (canal alpha = brouillard).
// La carte tient compte de la ligne de vue : la forêt et les reliefs projettent des zones d'ombre.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform float map_half = 100.0;
uniform float strength = 0.86;
uniform vec3 fog_color : source_color = vec3(0.01, 0.012, 0.03);

void vertex() {
	// Quad plein écran, quelle que soit la caméra.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	// Vulkan et Metal : profondeur de 0 à 1. OpenGL (rendu Compatibilité) : de -1 à 1, sans quoi
	// la position reconstruite est fausse et tout l'écran passe pour « hors de vue ».
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz + map_half) / (2.0 * map_half);
	float fog = 1.0;
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		// La carte de vision a des bords francs (polygones de ligne de vue) : on les adoucit
		// par une moyenne de 9 échantillons autour du point.
		vec2 px = 1.6 / vec2(textureSize(fog_tex, 0));
		fog = 0.0;
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				fog += texture(fog_tex, uv + vec2(float(i), float(j)) * px).a;
			}
		}
		fog /= 9.0;
	}
	ALBEDO = fog_color;
	ALPHA = fog * strength;
}
