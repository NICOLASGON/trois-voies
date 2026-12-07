// Zones de sort dessinées au sol, à la couleur du sort.
//   mode 0 : zone annoncée : le remplissage gagne le bord à mesure que `progress` passe de 0 à 1 (impact).
//   mode 1 : zone persistante : volutes lentes et ondes douces.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform int mode = 0;
uniform vec3 tint : source_color = vec3(1.0, 0.6, 0.2);
uniform float progress = 0.0;
uniform float fade = 1.0;
uniform float radius = 3.0; // en mètres : garde des liserés d'épaisseur constante

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float rim = smoothstep(1.0 - 0.14 / radius, 1.0 - 0.05 / radius, r);
	float a;
	float glow;
	if (mode == 0) {
		float fill = smoothstep(progress + 0.01, progress - 0.03, r);
		float front = smoothstep(0.1 / radius * 3.0, 0.0, abs(r - progress)) * step(progress, 0.995);
		float urgency = 0.75 + 0.25 * sin(TIME * (6.0 + 14.0 * progress));
		a = 0.03 + fill * 0.09 * urgency + front * 0.4 + rim * 0.6;
		glow = rim + front;
	} else {
		float swirl = sin(ang * 5.0 + r * 5.0 - TIME * 0.9) * 0.5 + 0.5;
		swirl = swirl * swirl * swirl * smoothstep(0.05, 0.4, r) * (1.0 - r * 0.5);
		float w = fract(r * 1.5 - TIME * 0.3);
		float wave = smoothstep(0.0, 0.06, w) * smoothstep(0.2, 0.06, w);
		a = 0.03 + swirl * 0.07 + wave * 0.05 + rim * 0.45;
		glow = rim + swirl * 0.4;
	}
	ALBEDO = mix(tint, vec3(1.0), clamp(glow * 0.35, 0.0, 0.6)) * 1.3;
	ALPHA = clamp(a, 0.0, 1.0) * fade;
}
