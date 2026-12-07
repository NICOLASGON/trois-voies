// Étoile scintillante à quatre branches (particules féériques), toujours face à la caméra.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

void vertex() {
	mat4 world = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	world = world * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * world;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float rays = 0.018 / (abs(p.x) * abs(p.y) + 0.018);
	float core = smoothstep(0.35, 0.0, r);
	float twinkle = 0.7 + 0.3 * sin(TIME * 9.0 + COLOR.r * 40.0);
	ALBEDO = COLOR.rgb * 1.6;
	ALPHA = clamp((rays * (1.0 - r) + core) * twinkle, 0.0, 1.0) * COLOR.a * (1.0 - smoothstep(0.75, 1.0, r));
}
