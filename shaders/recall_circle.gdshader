// Cercle runique du rappel : anneaux, runes et étoile à huit branches qui s'inscrivent au sol
// dans le sens des aiguilles d'une montre, à mesure que `progress` passe de 0 à 1.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.25, 0.55, 1.0); // couleur de l'équipe
uniform vec3 hot : source_color = vec3(1.0, 0.93, 0.72); // coeur des traits (or pâle)
uniform float progress = 0.0; // part du cercle déjà inscrite
uniform float fade = 1.0; // opacité d'ensemble
uniform float flash = 0.0; // éclat final
uniform float fizzle = 0.0; // annulation : les traits se brisent
uniform float energy = 1.7;

const float RUNES = 20.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
	return length(pa - ba * h);
}

// Rune : quatre traits enchaînés entre les points d'une grille 3 x 4, tirés au sort par `id`.
float rune(vec2 g, float id) {
	vec2 cell = vec2(0.062, 0.05);
	vec2 prev = vec2(floor(hash(vec2(id, 1.0)) * 3.0) - 1.0, floor(hash(vec2(id, 2.0)) * 4.0) - 1.5);
	float d = 1e3;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		vec2 nxt = vec2(floor(hash(vec2(id, 3.0 + fi * 2.0)) * 3.0) - 1.0, floor(hash(vec2(id, 4.0 + fi * 2.0)) * 4.0) - 1.5);
		d = min(d, seg(g, prev * cell, nxt * cell));
		prev = nxt;
	}
	return d;
}

vec2 rot(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float square_edge(vec2 p, float s) {
	return abs(max(abs(p.x), abs(p.y)) - s);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float aa = fwidth(p.x) * 1.2 + 0.002;
	// Angle horaire depuis le haut de l'écran (la caméra regarde vers -Z).
	float a01 = fract(atan(p.x, -p.y) / TAU);
	float prog = clamp(progress, 0.0, 1.0);
	float filled = prog >= 0.999 ? 1.0 : 1.0 - smoothstep(prog - 0.012, prog, a01);

	// Distances aux traits
	float d_outer = min(abs(r - 0.92), abs(r - 0.66));
	float d_fine = min(abs(r - 0.955), abs(r - 0.625));
	float cell = a01 * RUNES;
	float id = floor(cell);
	vec2 g = vec2((fract(cell) - 0.5) * (TAU * r / RUNES), r - 0.79);
	float d_rune = rune(g, id);
	float rune_on = smoothstep(0.0, 0.03, prog - (id + 0.5) / RUNES) * step(0.68, r) * step(r, 0.90);
	if (prog >= 0.999) {
		rune_on = step(0.68, r) * step(r, 0.90);
	}
	vec2 q = rot(p, TIME * 0.12);
	float d_star = min(square_edge(q, 0.44), square_edge(rot(q, 0.7853982), 0.44));
	d_star = max(d_star, r - 0.625);
	float d_inner = min(abs(r - 0.30), abs(r - 0.25));

	float w = 0.011;
	float l_ring = 1.0 - smoothstep(w, w + aa, d_outer);
	float l_fine = (1.0 - smoothstep(w * 0.45, w * 0.45 + aa, d_fine)) * 0.7;
	float l_rune = (1.0 - smoothstep(w * 0.8, w * 0.8 + aa, d_rune)) * rune_on;
	float l_star = (1.0 - smoothstep(w * 0.7, w * 0.7 + aa, d_star)) * step(r, 0.63) * 0.85;
	float l_inner = (1.0 - smoothstep(w * 0.6, w * 0.6 + aa, d_inner)) * 0.8;
	float lines = max(max(l_ring, l_fine), max(l_star, l_inner)) * filled;
	lines = max(lines, l_rune);
	// Halo doux autour des traits
	float d_all = min(min(d_outer, d_star), d_inner);
	float halo = exp(-d_all * 26.0) * filled * 0.45 + exp(-d_rune * 40.0) * rune_on * 0.3;
	// Tracé en attente : les deux grands anneaux restent devinables.
	float ghost = (1.0 - smoothstep(w * 0.6, w * 0.6 + aa, d_outer)) * (1.0 - filled) * 0.16;
	// Voile lumineux à l'intérieur du cercle, plus dense à mesure que le rappel avance.
	float disc = (1.0 - smoothstep(0.2, 0.92, r)) * (0.04 + 0.08 * prog) + step(r, 0.92) * step(0.66, r) * filled * 0.10;
	// Ondes qui convergent vers le centre
	float wave = pow(0.5 + 0.5 * sin(r * 26.0 + TIME * 4.0), 6.0) * step(r, 0.62) * (0.03 + 0.09 * prog);
	// Tête du tracé : une pointe incandescente court le long de la bande runique.
	float arc = min(abs(a01 - prog), 1.0 - abs(a01 - prog)) * TAU * r;
	float head = exp(-arc * arc * 260.0) * smoothstep(0.58, 0.66, r) * (1.0 - smoothstep(0.92, 1.0, r));
	head *= step(0.001, prog) * (1.0 - step(0.999, prog));

	float core = clamp(lines + head * 1.5, 0.0, 1.0);
	vec3 col = mix(tint, hot, clamp(core * 0.42 + flash * 0.25 + head, 0.0, 1.0));
	float alpha = clamp(lines + halo + ghost + disc + wave + head, 0.0, 1.0);
	// Annulation : les traits grésillent et se morcellent.
	if (fizzle > 0.0) {
		float n = hash(vec2(floor(a01 * 170.0), 7.0));
		alpha *= step(fizzle, n * 0.9 + 0.1);
		col = mix(col, vec3(dot(col, vec3(0.33))), fizzle * 0.6);
	}
	alpha *= 1.0 - smoothstep(0.96, 1.0, r);
	ALBEDO = col * energy * (0.6 + 0.6 * core + flash * 0.9 + head * 2.0);
	ALPHA = clamp(alpha * (1.0 + flash * 0.35), 0.0, 1.0) * fade;
}
