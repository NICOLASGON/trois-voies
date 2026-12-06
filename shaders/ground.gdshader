// Sol de la carte : herbe procédurale, avec chemins de terre, places et rues pavées lus dans
// un masque peint au chargement (R = terre, G = place du village, B = pavés). Les bords sont
// irréguliers grâce au bruit, pour des chemins arrondis et naturels.
// La texture de la jungle (1 texel par unité) assombrit le sous-bois (R), donne aux hautes
// terres un sol sec et pierreux (G) et dalle leurs rampes d'accès (B).
shader_type spatial;
render_mode specular_schlick_ggx;
// Sol mat : très peu de reflets.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D jungle_tex : filter_linear, repeat_disable;
uniform float map_half = 100.0;
uniform float mask_extent = 106.0;

uniform vec3 grass_a : source_color = vec3(0.2, 0.32, 0.15);
uniform vec3 grass_b : source_color = vec3(0.33, 0.43, 0.19);
uniform vec3 grass_d : source_color = vec3(0.14, 0.22, 0.1);
uniform vec3 dirt_a : source_color = vec3(0.41, 0.35, 0.27);
uniform vec3 dirt_b : source_color = vec3(0.52, 0.45, 0.35);
uniform vec3 dirt_edge : source_color = vec3(0.3, 0.31, 0.2);
uniform vec3 plaza_a : source_color = vec3(0.42, 0.42, 0.32);
uniform vec3 plaza_b : source_color = vec3(0.5, 0.47, 0.36);
uniform vec3 stone_a : source_color = vec3(0.47, 0.45, 0.41);
uniform vec3 stone_b : source_color = vec3(0.6, 0.57, 0.51);
uniform vec3 stone_joint : source_color = vec3(0.27, 0.26, 0.24);
uniform vec3 underwood : source_color = vec3(0.07, 0.11, 0.06);
uniform vec3 highland_a : source_color = vec3(0.4, 0.4, 0.24);
uniform vec3 highland_b : source_color = vec3(0.5, 0.46, 0.33);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Pavés : grille décalée d'une rangée sur deux, joints sombres.
float cobbles(vec2 p) {
	vec2 q = p * 1.1;
	q.x += step(1.0, mod(floor(q.y), 2.0)) * 0.5;
	vec2 f = fract(q);
	vec2 d = min(f, 1.0 - f);
	return smoothstep(0.02, 0.09, min(d.x, d.y));
}

void fragment() {
	vec2 p = world_pos.xz;
	float big = texture(noise_tex, p * 0.03).r;
	float mid = texture(noise_tex, p * 0.11 + vec2(0.37, 0.71)).r;
	float fine = texture(noise_tex, p * 0.35).r;
	float grain = texture(noise_tex, p * 1.3).r;

	vec3 grass = mix(grass_a, grass_b, smoothstep(0.32, 0.72, big * 0.7 + mid * 0.3));
	grass = mix(grass, grass_d, smoothstep(0.55, 0.85, fine) * 0.35);
	grass *= 0.92 + 0.14 * grain;

	vec3 dirt = mix(dirt_a, dirt_b, smoothstep(0.3, 0.75, mid));
	dirt *= 0.92 + 0.14 * grain + 0.1 * fine;

	vec3 plaza = mix(plaza_a, plaza_b, smoothstep(0.3, 0.75, mid)) * (0.88 + 0.24 * grain);

	float stones = cobbles(p + vec2(fine, mid) * 0.3);
	vec3 stone = mix(stone_a, stone_b, fract(sin(dot(floor(p * 1.1), vec2(12.9898, 78.233))) * 43758.5453));
	stone = mix(stone_joint, stone * (0.9 + 0.2 * grain), stones);

	vec2 muv = (p + mask_extent) / (2.0 * mask_extent);
	vec3 m = texture(mask_tex, muv).rgb;
	// Bord irrégulier : le bruit déplace le seuil.
	// Bruit flou (niveau de mipmap élevé) : bords ondulés mais nets, sans grain.
	float w1 = textureLod(noise_tex, p * 0.05 + vec2(0.13, 0.57), 4.0).r;
	float w2 = textureLod(noise_tex, p * 0.16 + vec2(0.71, 0.29), 3.0).r;
	float wobble = (w1 - 0.5) * 0.5 + (w2 - 0.5) * 0.25;
	float dirt_w = smoothstep(0.46, 0.54, m.r + wobble);
	float edge = smoothstep(0.25, 0.45, m.r + wobble) * (1.0 - dirt_w);
	float plaza_w = smoothstep(0.4, 0.6, m.g + wobble * 0.6);
	float stone_w = smoothstep(0.45, 0.55, m.b + wobble * 0.4);

	// Jungle : sous-bois sombre sous la forêt, hautes terres sèches et pierreuses, rampes dallées.
	vec3 jg = texture(jungle_tex, (p + map_half) / (2.0 * map_half)).rgb;
	float wood_w = smoothstep(0.3, 0.7, jg.r + wobble * 0.8);
	float high_w = smoothstep(0.4, 0.6, jg.g + wobble * 0.3);
	float ramp_w = smoothstep(0.35, 0.6, jg.b + wobble * 0.5) * (1.0 - high_w);
	vec3 highland = mix(highland_a, highland_b, smoothstep(0.35, 0.7, mid)) * (0.86 + 0.28 * grain);
	highland = mix(highland, stone * 0.9, smoothstep(0.62, 0.8, fine) * 0.7);

	vec3 col = grass;
	col = mix(col, mix(col, dirt_edge, 0.6), edge);
	col = mix(col, dirt, dirt_w);
	col = mix(col, plaza, plaza_w);
	col = mix(col, stone, stone_w);
	col = mix(col, highland, high_w * 0.9);
	col = mix(col, stone * 0.85, ramp_w);
	col = mix(col, underwood * (0.8 + 0.4 * grain), wood_w * 0.85);
	ALBEDO = col;

	vec3 nm = texture(normal_tex, p * 0.21).rgb;
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), stone_w * 0.6);
	NORMAL_MAP_DEPTH = mix(0.55, 0.9, dirt_w) + stone_w * 0.6;
	SPECULAR = 0.2;
	ROUGHNESS = mix(0.95, 0.8, stone_w);
}
