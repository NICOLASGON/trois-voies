// Voile de mort : désature et assombrit la partie, bords rougis. `amount` règle l'intensité (0 à 1).
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
uniform vec3 edge_tint : source_color = vec3(0.32, 0.03, 0.02);

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 sepia = vec3(grey) * vec3(1.0, 0.93, 0.86) * 0.62;
	vec2 d = SCREEN_UV - 0.5;
	float vig = smoothstep(0.25, 0.75, length(d * vec2(1.25, 1.0)));
	vec3 col = mix(c, sepia, amount * 0.9);
	col = mix(col, edge_tint * 0.6, vig * amount * 0.75);
	COLOR = vec4(col, 1.0);
}
