// Indicateurs de visée des sorts, dessinés au sol : bords lumineux et motifs animés.
//   mode 0 : ligne (chevrons qui filent vers la pointe)      mode 1 : éventail (ondes vers l'extérieur)
//   mode 2 : zone ciblée (liseré, tirets tournants, onde)    mode 3 : anneau de portée maximale (pointillé)
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform int mode = 0;
uniform vec3 tint : source_color = vec3(0.55, 0.85, 1.0);
uniform vec2 size = vec2(1.0, 1.0); // ligne : (largeur, longueur) en mètres ; autres : (rayon, -)
uniform float angle = 1.0; // ouverture de l'éventail (radians)

void fragment() {
	float a = 0.0;
	float glow = 0.0;
	if (mode == 0) {
		float along = UV.y * size.y;
		float across = abs(UV.x - 0.5) * 2.0;
		float border = 0.09 / max(size.x, 0.2);
		float edge = smoothstep(1.0 - border * 2.0, 1.0 - border * 0.5, across);
		float ch = fract((along - (1.0 - across) * 0.3 * size.x) * 0.55 - TIME * 1.5);
		float chev = smoothstep(0.0, 0.1, ch) * smoothstep(0.34, 0.1, ch) * (1.0 - edge);
		float tip = smoothstep(size.y - 0.3, size.y - 0.05, along);
		float tail = smoothstep(0.2, 1.2, along);
		a = (0.13 + 0.1 * UV.y + edge * 0.8 + chev * 0.32 + tip * 0.7) * tail;
		glow = edge + tip + chev * 0.6;
	} else if (mode == 1) {
		float r = UV.y;
		float side = abs(UV.x - 0.5) * 2.0;
		float arc = max(r * size.x * angle * 0.5, 0.05); // demi-largeur de l'éventail à ce rayon (m)
		float edge = smoothstep(1.0 - 0.16 / arc, 1.0 - 0.04 / arc, side);
		float rim = smoothstep(1.0 - 0.2 / size.x, 1.0 - 0.05 / size.x, r);
		float w = fract(r * size.x * 0.5 - TIME * 1.3);
		float wave = smoothstep(0.0, 0.1, w) * smoothstep(0.3, 0.1, w);
		a = (0.12 + 0.1 * r + rim * 0.85 + edge * 0.7 + wave * 0.3 * r) * smoothstep(0.03, 0.2, r);
		glow = rim + edge + wave * 0.5;
	} else {
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float ang = atan(p.y, p.x);
		if (r > 1.0) {
			discard;
		}
		if (mode == 2) {
			float rim = smoothstep(1.0 - 0.2 / size.x, 1.0 - 0.07 / size.x, r);
			float ticks = floor(size.x * 5.0 + 8.0);
			float dash = step(0.45, fract(ang / 6.2832 * ticks + TIME * 0.12));
			float inner = smoothstep(0.035, 0.0, abs(r - 0.74) * size.x / max(size.x, 1.0)) * dash;
			float w = fract(-r * 1.6 - TIME * 0.7);
			float wave = smoothstep(0.0, 0.08, w) * smoothstep(0.25, 0.08, w);
			float dot_c = smoothstep(0.14 / size.x, 0.06 / size.x, r);
			a = 0.12 + 0.1 * r * r + rim * 0.85 + inner * 0.55 + wave * 0.16 + dot_c * 0.7;
			glow = rim + inner * 0.6 + dot_c;
		} else {
			float band = smoothstep(1.0 - 0.12 / size.x, 1.0 - 0.06 / size.x, r);
			float ticks = floor(size.x * 4.0);
			float dash = step(0.35, fract(ang / 6.2832 * ticks - TIME * 0.05));
			a = band * dash * 0.5;
			glow = 0.3;
		}
	}
	ALBEDO = mix(tint, vec3(1.0), clamp(glow * 0.4, 0.0, 0.65)) * 1.35;
	ALPHA = clamp(a, 0.0, 1.0);
}
