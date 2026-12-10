// Sprites pixel art éclairés (décor dessiné en natif 32 px, assets/pixel/sprites).
// Chaque sprite porte une normale monde par pixel (<nom>_n.png : dessus, façade, flancs, cylindres) :
// les lumières colorées de la scène l'éclairent face par face, comme une maquette, au lieu d'un
// aplat non éclairé. Un auto-éclairement de base garde les couleurs de palette lisibles de nuit.
// Émission (<nom>_emit.png) : RGB = couleur, alpha = classe d'animation (cf. tools/assets/art32.py) :
//   255 fixe · 200 respire · 150 clignote (LED) · 100 grésille (néon) · 50 écran (balayage).
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest;
uniform sampler2D normal_tex : filter_nearest;
uniform sampler2D emit_tex : source_color, filter_nearest;
uniform bool has_emit = false;
uniform float emit_energy = 2.2;
uniform float self_lit = 0.5;
uniform float anim = 1.0;   // 0 = émission figée (tests, captures comparatives)

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	if (a.a < 0.5) {
		discard;
	}
	ALBEDO = a.rgb;
	vec3 nw = normalize(texture(normal_tex, UV).rgb * 2.0 - 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	vec3 em = a.rgb * self_lit;
	if (has_emit) {
		vec4 e = texture(emit_tex, UV);
		int cls = int(round(e.a * 255.0 / 50.0));
		vec2 tp = floor(UV * vec2(textureSize(emit_tex, 0)));
		float obj = dot(NODE_POSITION_WORLD, vec3(1.7, 0.31, 2.9));
		float seed = h21(floor(tp / 2.0) + obj) * 6.2832;
		float t = TIME * anim;
		float k = 1.0;
		if (cls == 0) {
			k = 0.0;
		} else if (cls == 4) {          // respiration lente, déphasée par zone
			k = 0.82 + 0.22 * sin(t * 1.3 + seed);
		} else if (cls == 3) {          // LED : brefs éclats, rythme propre à chaque LED
			float rate = 0.3 + 0.5 * h21(tp * 0.37 + obj);
			k = fract(t * rate + seed) < 0.16 ? 1.6 : 0.3;
		} else if (cls == 2) {          // néon qui grésille (toute la réglette ensemble)
			float s = sin(t * 7.3 + obj) * sin(t * 2.1 + obj * 3.0) + sin(t * 31.0) * 0.15;
			k = s > 0.82 ? 0.2 : (s > 0.7 ? 0.65 : 1.0);
		} else if (cls == 1) {          // écran : bande de balayage qui descend
			float band = fract(tp.y / 24.0 - t * 0.6);
			k = 0.8 + 0.35 * smoothstep(0.9, 1.0, band);
		}
		em += e.rgb * emit_energy * k;
	}
	EMISSION = em;
}
