// Sol en feu du Souffle du dragon : terre noircie, veines de braise qui couvent, bords rongés.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.5, 0.14);
uniform vec2 size = vec2(6.0, 4.0); // largeur, longueur (m)
uniform float heat = 0.0;           // 0 : éteint, 1 : ardent
uniform float fade = 0.0;           // opacité d'ensemble

varying vec2 ground; // position au sol (m) : le motif se poursuit d'un tronçon à l'autre

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float n = noise(ground * 1.3) * 0.6 + noise(ground * 3.1) * 0.4;
	float side = (0.5 - abs(UV.x - 0.5)) * size.x; // distance aux bords longs (m)
	float edge = smoothstep(0.0, 0.55, side - n * 0.35);
	float vein = 1.0 - smoothstep(0.0, 0.16, abs(noise(ground * 1.7 + vec2(0.0, TIME * 0.15)) - 0.5));
	float glow = clamp(vein * 0.9 + n * 0.5, 0.0, 1.0) * heat * (0.8 + 0.2 * sin(TIME * 7.0 + n * 12.0));
	float rim = smoothstep(0.55, 0.1, side) * edge * heat;
	ALBEDO = mix(vec3(0.06, 0.035, 0.03), tint * 1.7, clamp(glow + rim, 0.0, 1.0));
	ALPHA = edge * fade * mix(0.6, 0.85, clamp(glow + rim, 0.0, 1.0));
}
