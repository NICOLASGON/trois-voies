// Sol texturé procédural : mélange de deux teintes par bruit en coordonnées monde,
// détail fin + relief simulé par carte normale. Projection triplanaire simple (dessus / côtés).
shader_type spatial;
render_mode specular_schlick_ggx;
// Sol mat : très peu de reflets.

uniform vec3 color_a : source_color = vec3(0.24, 0.34, 0.2);
uniform vec3 color_b : source_color = vec3(0.32, 0.42, 0.22);
uniform vec3 color_detail : source_color = vec3(0.18, 0.26, 0.14);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float scale = 0.03;
uniform float detail_scale = 0.35;
uniform float detail_strength = 0.35;
uniform float normal_depth = 0.6;
uniform float roughness_value = 0.95;
uniform float slope_mix = 0.0; // 1 = pentes en roche (collines)
// Couleur de sommet (relief de la jungle) : R = crête rocheuse, G = bosquet de plaine (sol plus sombre).
uniform vec3 rock_a : source_color = vec3(0.3, 0.29, 0.26);
uniform vec3 rock_b : source_color = vec3(0.42, 0.4, 0.36);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 zone;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	zone = COLOR.rg;
}

vec2 proj_uv(vec3 p, vec3 n) {
	vec3 an = abs(n);
	if (an.y >= an.x && an.y >= an.z) return p.xz;
	if (an.x >= an.z) return p.zy;
	return p.xy;
}

void fragment() {
	vec2 p = proj_uv(world_pos, world_normal);
	float big = texture(noise_tex, p * scale).r;
	float mid = texture(noise_tex, p * scale * 3.7 + vec2(0.37, 0.71)).r;
	float fine = texture(noise_tex, p * detail_scale).r;
	vec3 col = mix(color_a, color_b, smoothstep(0.32, 0.72, big * 0.7 + mid * 0.3));
	col = mix(col, color_detail, smoothstep(0.55, 0.85, fine) * detail_strength);
	col *= 0.9 + 0.2 * fine;
	col *= 1.0 - 0.35 * zone.y;
	if (slope_mix > 0.0) {
		vec3 rock = mix(rock_a, rock_b, smoothstep(0.3, 0.7, mid)) * (0.8 + 0.4 * fine);
		float flat_w = smoothstep(0.55, 0.8, normalize(world_normal).y + (big - 0.5) * 0.3);
		flat_w *= 1.0 - zone.x * smoothstep(0.25, 0.6, mid + zone.x * 0.35);
		col = mix(col, mix(rock, col, flat_w), slope_mix);
	}
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, p * detail_scale * 0.6).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	SPECULAR = 0.2;
	ROUGHNESS = roughness_value;
}
