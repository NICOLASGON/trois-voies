// Eau de la rivière : deux couches de bruit qui défilent, reflets brillants et légère lueur.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, depth_draw_opaque;

uniform vec3 deep_color : source_color = vec3(0.07, 0.2, 0.28);
uniform vec3 shallow_color : source_color = vec3(0.14, 0.34, 0.42);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float speed = 0.025;
uniform float half_width = 5.2; // demi-largeur de l'eau (la rivière suit la diagonale x = z)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.045;
	float n1 = textureLod(noise_tex, uv + vec2(TIME * speed, TIME * speed * 0.6), 3.0).r;
	float n2 = textureLod(noise_tex, uv * 1.8 - vec2(TIME * speed * 0.7, -TIME * speed), 3.0).r;
	float n = (n1 + n2) * 0.5;
	// Plus clair près des berges, variations douces au centre.
	float dc = abs(world_pos.x - world_pos.z) * 0.7071 / half_width;
	ALBEDO = mix(deep_color, shallow_color, clamp(smoothstep(0.35, 0.7, n) * 0.35 + smoothstep(0.55, 1.0, dc) * 0.6, 0.0, 1.0));
	vec3 nm1 = texture(normal_tex, uv * 1.3 + vec2(TIME * speed, 0.0)).rgb;
	vec3 nm2 = texture(normal_tex, uv * 2.1 - vec2(0.0, TIME * speed * 1.2)).rgb;
	NORMAL_MAP = normalize(mix(nm1, nm2, 0.5));
	NORMAL_MAP_DEPTH = 0.4;
	ROUGHNESS = 0.22;
	SPECULAR = 0.45;
	EMISSION = shallow_color * 0.06 * smoothstep(0.6, 0.9, n);
	// Bords fondus et irréguliers
	float d = abs(world_pos.x - world_pos.z) * 0.7071 + (n - 0.5) * 1.6;
	ALPHA = smoothstep(half_width, half_width - 1.4, d) * 0.92;
}
