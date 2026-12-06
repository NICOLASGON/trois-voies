// Image rémanente : silhouette lumineuse laissée par une téléportation, qui s'efface (`alpha`).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.7, 0.45, 1.0);
uniform float alpha = 1.0;
uniform float energy = 2.2;

void fragment() {
	float f = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = 0.25 + 0.75 * pow(f, 1.6);
	// Fines lignes de balayage qui montent
	float scan = 0.8 + 0.2 * sin((FRAGCOORD.y + TIME * 90.0) * 0.7);
	ALBEDO = tint * energy;
	ALPHA = clamp(rim * scan * alpha, 0.0, 1.0);
}
