// Dôme de bouclier : bulle translucide, vive sur les bords, parcourue d'ondes montantes.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.6, 0.8, 1.0);
uniform float fade = 1.0;
uniform float hit = 0.0; // éclat à l'apparition

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float band = smoothstep(0.75, 1.0, sin(UV.y * 26.0 + TIME * 2.5) * 0.5 + 0.5);
	float cells = smoothstep(0.9, 1.0, sin(UV.x * 50.0) * sin(UV.y * 25.0) * 0.5 + 0.5);
	ALBEDO = mix(tint, vec3(1.0), rim * 0.5 + hit * 0.5) * 1.7;
	ALPHA = clamp(rim * 0.95 + 0.05 + band * 0.12 + cells * 0.15 + hit * 0.5, 0.0, 1.0) * fade;
}
