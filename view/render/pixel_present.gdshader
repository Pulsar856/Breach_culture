// Présentation « pixel art » : la scène 3D est rendue en basse résolution (SubViewport) puis
// agrandie d'un facteur entier sans lissage. Ici, chaque pixel bas-résolution est ramené à la
// palette commune (celle de la maquette), avec un tramage ordonné léger : lumières et dégradés
// deviennent des paliers tramés, comme en pixel art dessiné. Vignettage en bord d'écran.
shader_type canvas_item;

uniform sampler2D palette_tex : filter_nearest;   // N×1, couleurs sRGB
uniform int palette_size = 32;
uniform float dither_amount = 0.03;               // amplitude du tramage (0 = aplats francs)
uniform float vignette = 0.4;
uniform vec2 low_res = vec2(400.0, 225.0);         // taille du rendu bas-résolution
uniform float mix_original = 0.0;                  // 1 = sans palette (diagnostic)
// Flou de bascule (« tilt-shift ») au dézoom : haut et bas de l'écran flous, bande centrale nette,
// comme la profondeur de champ d'une maquette photographiée. 0 = désactivé (zoom rapproché).
uniform float tilt_blur = 0.0;
uniform float tilt_focus = 0.5;                    // hauteur (UV.y) de la bande nette
uniform float tilt_band = 0.12;                    // demi-largeur de la bande nette

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec2 px = floor(UV * low_res);
	vec3 c = texture(TEXTURE, (px + 0.5) / low_res).rgb;
	vec2 cc = UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.12, 0.5, dot(cc, cc));
	int bi = int(mod(px.y, 4.0)) * 4 + int(mod(px.x, 4.0));
	vec3 q = c + (BAYER[bi] / 16.0 - 0.47) * dither_amount;
	// Couleur la plus proche (distance pondérée, proche de la perception).
	vec3 best = q;
	float bd = 1e9;
	for (int i = 0; i < palette_size; i++) {
		vec3 p = texelFetch(palette_tex, ivec2(i, 0), 0).rgb;
		vec3 d = q - p;
		float rm = (q.r + p.r) * 0.5;
		float dist = (2.0 + rm) * d.r * d.r + 4.0 * d.g * d.g + (3.0 - rm) * d.b * d.b;
		if (dist < bd) {
			bd = dist;
			best = p;
		}
	}
	vec3 outc = mix(best, c, mix_original);
	if (tilt_blur > 0.0) {
		float w = smoothstep(tilt_band, tilt_band + 0.3, abs(UV.y - tilt_focus)) * tilt_blur;
		if (w > 0.01) {
			// Disque de 12 échantillons (texels bas-résolution), rayon proportionnel au flou.
			vec2 ts = 1.0 / low_res;
			vec3 acc = vec3(0.0);
			for (int k = 0; k < 12; k++) {
				float a = float(k) * 2.39996;
				float r = sqrt((float(k) + 0.5) / 12.0) * 5.0 * w;
				acc += texture(TEXTURE, UV + vec2(cos(a), sin(a)) * r * ts).rgb;
			}
			outc = mix(outc, acc / 12.0, clamp(w * 1.4, 0.0, 1.0));
		}
	}
	COLOR = vec4(outc, 1.0);
}
