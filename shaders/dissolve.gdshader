// Dissolution d'un personnage en lumière : la matière s'efface des pieds vers la tête
// (`progress` de 0 à 1), avec un liseré incandescent sur le front de dissolution.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 emission : source_color = vec3(0.0);
uniform vec3 edge_color : source_color = vec3(0.4, 0.7, 1.0);
uniform float progress = 0.0;
uniform float base_y = 0.0;
uniform float height = 3.2;
uniform float edge_energy = 7.0;

varying vec3 world_pos;

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = noise3(world_pos * 5.0) * 0.6 + noise3(world_pos * 13.0) * 0.4;
	float h = clamp((world_pos.y - base_y) / height, 0.0, 1.0) * 0.72 + n * 0.28;
	float cut = progress * 1.16 - 0.08;
	if (h < cut) {
		discard;
	}
	float edge = 1.0 - smoothstep(0.0, 0.09, h - cut);
	edge *= smoothstep(0.0, 0.04, progress);
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = albedo.rgb * tex.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	// Le corps entier blanchit un peu avant de disparaître.
	EMISSION = emission + edge_color * (edge * edge_energy + progress * 0.9);
}
