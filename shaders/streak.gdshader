// Traînée d'une téléportation : ruban additif entre le départ (UV.x = 0) et l'arrivée (UV.x = 1).
// `t` passe de 0 à 1 : la traînée s'efface en partant du point de départ.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.7, 0.45, 1.0);
uniform float t = 0.0;
uniform float energy = 2.6;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float across = 1.0 - abs(UV.y - 0.5) * 2.0;
	float core = pow(across, 6.0);
	float soft = pow(across, 2.0) * 0.35;
	// Filaments le long du ruban
	float fil = hash(vec2(floor(UV.y * 22.0), 3.0));
	float lines = step(0.55, fil) * across * 0.35 * (0.6 + 0.4 * sin(UV.x * 40.0 + fil * 30.0 - TIME * 30.0));
	float along = smoothstep(t * 1.25 - 0.25, t * 1.25, UV.x) * (0.35 + 0.65 * UV.x);
	float tips = smoothstep(0.0, 0.05, UV.x) * smoothstep(0.0, 0.04, 1.0 - UV.x);
	float a = (core + soft + lines) * along * tips * (1.0 - t * t);
	ALBEDO = mix(tint, vec3(1.0), core * 0.6) * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
