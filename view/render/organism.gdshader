// Membrane de l'organisme : translucide (cœur chaud, bord clair), légère ondulation,
// impulsions qui courent le long des cordons proportionnellement au flux transporté.
// Alpha prémultiplié : l'alpha n'occulte que le fond, la lueur propre de la membrane s'ajoute
// entière (gel lumineux plutôt que plastique terne sur un sol sombre).
// Les cordons sont dessinés en MultiMesh (deux appels de rendu pour tout le réseau) ; flux, phase
// et type de pièce passent par INSTANCE_CUSTOM. Pas d'`instance uniform` : leur nombre est
// plafonné très bas en rendu Compatibility (web). Teinte, lueur, opacité et respiration sont
// réglées par matériau (cordons, front, noyau, pseudopode, une par forme).
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 core_color : source_color = vec4(1.0, 0.6, 0.84, 1.0);      // #ff9ad6 : cœur rose
uniform vec4 flesh_color : source_color = vec4(0.91, 0.25, 0.5, 1.0);    // #e8407f : chair magenta (tranche sur la gélose jaune)
uniform vec4 rim_color : source_color = vec4(1.0, 0.9, 0.96, 1.0);      // #ffe6f4
uniform vec4 pulse_color : source_color = vec4(1.0, 0.6, 0.84, 1.0);     // #ff9ad6
uniform float pulse_speed = 1.4;
uniform float wobble = 0.025;
uniform float base_alpha = 0.78;

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_amount = 0.0;
uniform float glow = 0.35;
uniform float opacity = 1.0;
uniform float throb = 0.0;      // amplitude de la respiration (noyau, formes différenciées)

// INSTANCE_CUSTOM (si use_custom) : r = flux 0..1 (intensité des impulsions), g = phase,
// b = 1 pour un segment (impulsion le long de y local, enfant -> parent).
// Sinon : flux et phase du matériau, phase décalée par la position.
uniform bool use_custom = false;
uniform float flux_default = 0.0;

varying vec3 lp;
varying vec3 wp;
varying vec3 inst;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	inst = use_custom ? INSTANCE_CUSTOM.rgb : vec3(flux_default, origin.x * 0.7 + origin.z * 1.3, 0.0);
	float flux = inst.x;
	float phase = inst.y;
	float axial = inst.z;
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 5.1 + TIME * 1.7 + phase) * sin(wp.z * 4.3 - TIME * 1.3 + phase * 0.5);
	float br = sin(TIME * 1.3 + phase) * throb;
	if (axial > 0.5) {
		// Cordon : étranglé entre deux nœuds, renflé là où passe l'impulsion (péristaltisme).
		float k = fract(VERTEX.y - TIME * pulse_speed + phase);
		float bulge = smoothstep(0.55, 0.95, k) * (1.0 - smoothstep(0.95, 1.0, k)) * flux;
		float pinch = 1.0 - 0.12 * sin(3.14159 * (VERTEX.y + 0.5));
		VERTEX.xz *= pinch * (1.0 + 0.35 * bulge);
	}
	VERTEX += NORMAL * (wobble * w + br * 0.5);
}

void fragment() {
	float flux = inst.x;
	float phase = inst.y;
	float axial = inst.z;
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.2);
	// Veinures : bruit sinusoïdal lent en espace monde (lisible, pas de texture).
	float vein = sin(wp.x * 9.0 + sin(wp.z * 7.0 + TIME * 0.6) * 1.5) * sin(wp.z * 8.0 - TIME * 0.4);
	vein = smoothstep(0.75, 0.95, vein);
	vec3 body = mix(core_color.rgb, flesh_color.rgb, clamp(fres * 1.3 + vein * 0.3, 0.0, 1.0));
	body = mix(body, tint.rgb, tint_amount);
	float pulse = 0.0;
	if (axial > 0.5) {
		float k = fract(lp.y - TIME * pulse_speed + phase);
		pulse = smoothstep(0.55, 0.95, k) * (1.0 - smoothstep(0.95, 1.0, k)) * flux;
	} else {
		pulse = (0.5 + 0.5 * sin(TIME * pulse_speed * 2.0 + phase)) * flux * 0.6;
	}
	ALBEDO = body;
	ROUGHNESS = 0.35;
	SPECULAR = 0.35;
	// Membrane plus dense sur le bord (rim) : lecture « gel translucide ».
	ALPHA = clamp(mix(base_alpha, 0.97, fres) * opacity, 0.0, 1.0);
	// Pseudo-diffusion sous la surface : le cœur émet sa propre couleur, le bord s'éclaircit.
	EMISSION = body * glow * (0.6 + 0.4 * vein) + rim_color.rgb * fres * glow + pulse_color.rgb * pulse * 3.0;
}
