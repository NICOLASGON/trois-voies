// Colonne ou rideau de lumière : cylindre additif strié de filets qui montent, fondu vers le haut.
// `progress` < 1 ne garde que le secteur déjà inscrit du cercle (sens horaire depuis -Z).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.25, 0.55, 1.0);
uniform float intensity = 1.0;
uniform float progress = 1.0;
uniform float streaks = 0.7;
uniform float speed = 1.2;
uniform float top_fade = 1.6;
uniform float energy = 1.5;


varying vec3 local_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float h = clamp(local_pos.y + 0.5, 0.0, 1.0);
	float a01 = fract(atan(local_pos.x, -local_pos.z) / TAU);
	float sector = progress >= 0.999 ? 1.0 : 1.0 - smoothstep(progress - 0.012, progress, a01);
	// Filets verticaux qui défilent vers le haut (le bruit boucle sur le tour du cylindre).
	float ang = a01 * 28.0;
	float n = mix(noise(vec2(ang, h * 2.5 - TIME * speed)), noise(vec2(ang - 28.0, h * 2.5 - TIME * speed)), smoothstep(0.9, 1.0, a01));
	float body = mix(1.0, smoothstep(0.25, 0.85, n) * 1.6, streaks);
	float rim = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.8);
	float a = intensity * pow(1.0 - h, top_fade) * body * rim * sector * smoothstep(0.0, 0.04, h + 0.04);
	ALBEDO = tint * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
