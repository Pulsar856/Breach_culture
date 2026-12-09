// Surfaces du labo (look dev HD-2D) : motifs 100 % procéduraux, texels nets (16 px / case).
// Un seul shader, un motif par terrain. Les cases sont dessinées en MultiMesh (un appel de rendu
// par terrain et hauteur) ; l'état de chaque case passe par INSTANCE_CUSTOM :
//   r = reveal    : 0 = case inconnue (brouillard de guerre, aucun indice du substrat), 1 = révélée
//   g = edge_mask : bords à souligner (bit 1 = -x, 2 = +x, 4 = -z, 8 = +z), là où le voisin diffère
// (pas d'`instance uniform` : en rendu Compatibility/web, leur nombre est plafonné très bas.)
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 0 sol carrelé · 1 paillasse · 2 étagère métal · 3 gélose · 4 papier · 5 condensation
// 6 mur · 7 tôle (gaine) · 8 neutre
uniform int pattern = 8;
uniform vec4 base_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float texel_density = 32.0;   // = PPU du rendu pixel art
uniform float glow = 0.0;          // auto-éclairement léger : les substrats restent lisibles de nuit
uniform vec4 fog_color : source_color = vec4(0.20, 0.19, 0.38, 1.0);
uniform float self_lit = 0.2;   // auto-éclairement des textures pixel art : couleurs de palette lisibles de nuit

uniform bool use_custom = true;
// Textures pixel art (assets/pixel/tiles, 16 px par case). Si présentes, elles remplacent le
// motif procédural de la face correspondante ; chants et brouillard de guerre restent gérés ici.
uniform sampler2D top_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D side_tex : source_color, filter_nearest, repeat_enable;
uniform bool use_top_tex = false;
uniform bool use_side_tex = false;
uniform float top_variants = 1.0;   // variantes côte à côte dans top_tex, tirées par case
uniform vec4 edge_color : source_color = vec4(0.25, 0.94, 1.0, 1.0);   // false hors MultiMesh (gaine, grille) : case révélée, sans bord

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 cell_state;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	cell_state = use_custom ? INSTANCE_CUSTOM.rg : vec2(1.0, 0.0);
}

// Distance (en texels) au bord souligné le plus proche de la case, sur la face du dessus.
float edge_texels(vec2 cell_uv, int mask) {
	float d = 99.0;
	if ((mask & 1) != 0) d = min(d, cell_uv.x);
	if ((mask & 2) != 0) d = min(d, 1.0 - cell_uv.x);
	if ((mask & 4) != 0) d = min(d, cell_uv.y);
	if ((mask & 8) != 0) d = min(d, 1.0 - cell_uv.y);
	return d * texel_density;
}

void fragment() {
	bool top = wnrm.y > 0.5;
	// Coordonnées de surface : xz sur le dessus, plan vertical sur les côtés.
	vec2 p = top ? wpos.xz : (abs(wnrm.x) > 0.5 ? vec2(wpos.z, -wpos.y) : vec2(wpos.x, -wpos.y));
	vec2 tx = floor(p * texel_density);                 // texel entier (pixel art)
	vec2 cell = floor(p + 0.5);                          // les cases sont centrées sur les entiers
	vec2 cuv = (tx + 0.5) / texel_density - cell + 0.5; // 0..1 dans la case, quantifié
	float n = h21(tx);                                   // bruit par texel
	float n2 = vnoise(tx * 0.25);                        // bruit doux (4 texels)
	vec3 col = base_color.rgb;
	float rough = 0.8;
	float metal = 0.0;
	float spec = 0.5;
	float emit = glow;
	int m = int(cell_state.y + 0.5);
	float edge = top ? edge_texels(cuv, m) : 99.0;

	bool textured = (top && use_top_tex) || (!top && use_side_tex);
	if (textured) {
		if (top) {
			float v = floor(h21(cell * 3.1 + 0.7) * top_variants);
			col = texture(top_tex, vec2((cuv.x + v) / top_variants, cuv.y)).rgb;
		} else {
			col = texture(side_tex, vec2(fract(p.x), fract(p.y))).rgb;
		}
		rough = pattern == 3 || pattern == 5 ? 0.1 : 0.6;
		spec = pattern == 3 || pattern == 5 ? 0.8 : 0.4;
		metal = pattern == 2 ? 0.4 : 0.0;
		emit = glow + self_lit;
		if (top && (pattern == 1 || pattern == 2)) {
			// chant lumineux biseauté : reflet clair, filet cyan, ombre portée (lecture des niveaux)
			if (edge < 1.0) { col = mix(edge_color.rgb, vec3(1.0), 0.55); emit = max(emit, 0.7); }
			else if (edge < 2.0) { col = edge_color.rgb; emit = max(emit, 0.45); }
			else if (edge < 4.0) col *= 0.62;
		}
	} else if (pattern == 0) {
		// Dalles de vinyle : joint d'un texel, teinte par dalle, mouchetis discret.
		float tint = h21(cell * 1.7) * 0.08 - 0.04;
		col *= 1.0 + tint + (n2 - 0.5) * 0.08;
		if (n > 0.965) col *= 1.35;
		float joint = min(min(cuv.x, 1.0 - cuv.x), min(cuv.y, 1.0 - cuv.y)) * texel_density;
		if (top && joint < 1.0) col *= 0.55;
		rough = 0.55 + n2 * 0.2;
	} else if (pattern == 1) {
		// Paillasse : plateau résine moucheté, joints de dalle discrets, nervure claire sur le chant ;
		// côtés = portes de placard.
		col *= 0.82 + n2 * 0.22 + (n - 0.5) * 0.1;
		if (n > 0.97) col *= 0.75;
		float seam_t = min(cuv.x, 1.0 - cuv.x) * texel_density;
		if (top && seam_t < 0.5 && mod(cell.x, 2.0) == 0.0) col *= 0.8;
		rough = 0.32 + n2 * 0.15;
		spec = 0.6;
		if (top) {
			if (edge < 1.0) col = mix(col, vec3(0.85, 0.9, 0.95), 0.55);
			else if (edge < 2.0) col *= 0.7;
		} else {
			float u = fract(p.x);
			float seam = min(u, 1.0 - u) * texel_density;
			col *= 0.62;
			if (seam < 1.0) col *= 0.5;
			float v = fract(p.y);
			if (abs(u - 0.5) < 0.12 && v > 0.2 && v < 0.27) col = vec3(0.75, 0.8, 0.85); // poignée
		}
	} else if (pattern == 2) {
		// Étagère : tôle perforée (un trou tous les 4 texels), métal satiné.
		metal = 0.55;
		rough = 0.42;
		vec2 g = mod(tx, 4.0);
		if (top && g.x == 1.0 && g.y == 1.0) col *= 0.35;
		col *= 0.95 + (n - 0.5) * 0.06;
		if (top && edge < 1.0) col *= 1.35;
		if (!top) col *= 0.7;
	} else if (pattern == 3) {
		// Gélose : gel brillant, colonies en points, halo plus clair au centre de la boîte.
		rough = 0.08;
		spec = 0.8;
		col *= 0.9 + n2 * 0.18;
		if (n > 0.975) col = mix(col, vec3(1.0, 0.97, 0.85), 0.6);
		emit = glow * (0.8 + 0.4 * n2);
	} else if (pattern == 4) {
		// Papier : fibres, réglure bleue tous les 4 texels, marge rouge.
		col *= 0.95 + (n - 0.5) * 0.05 + (vnoise(vec2(tx.x * 0.15, tx.y * 1.3)) - 0.5) * 0.06;
		if (top && mod(tx.y, 4.0) == 0.0) col = mix(col, vec3(0.45, 0.6, 0.85), 0.45);
		if (top && abs(cuv.x - 0.2) < 0.5 / texel_density) col = mix(col, vec3(0.85, 0.35, 0.35), 0.5);
		rough = 0.9;
		spec = 0.2;
	} else if (pattern == 5) {
		// Condensation : film d'eau et gouttes (une goutte possible par bloc de 4 texels).
		vec2 blk = floor(tx / 4.0);
		vec2 in_blk = mod(tx, 4.0) - 1.5;
		float has = step(0.6, h21(blk + 7.0));
		float drop = has * step(dot(in_blk, in_blk), 1.0);
		col *= 0.55 + n2 * 0.25;
		col = mix(col, vec3(0.85, 0.95, 1.0), drop * 0.45);
		rough = mix(0.12, 0.02, drop);
		spec = 0.9;
		emit = glow * (0.6 + drop);
	} else if (pattern == 6) {
		// Mur peint : chant clair en haut, plinthe sombre, panneaux.
		if (top) {
			col *= 1.4;
		} else {
			float v = -p.y;   // hauteur
			col *= 0.85 + n2 * 0.08;
			if (v < 0.35) col *= 0.55;
			if (min(fract(p.x), 1.0 - fract(p.x)) * texel_density < 0.5 && fract(p.x * 0.25) < 0.26) col *= 0.7;
		}
		rough = 0.9;
	} else if (pattern == 7) {
		// Tôle galvanisée : rainures, reflets froids.
		metal = 0.7;
		rough = 0.35;
		col *= 0.9 + (n - 0.5) * 0.08 + (mod(tx.y + tx.x, 6.0) == 0.0 ? -0.15 : 0.0);
	} else {
		col *= 0.94 + n2 * 0.1;
	}

	// Brouillard de guerre : une case inconnue ne trahit ni son motif ni son éclat.
	float r = clamp(cell_state.x, 0.0, 1.0);
	vec3 fogc = fog_color.rgb * (0.9 + 0.2 * h21(floor(tx / 2.0)));
	// Trame de dalles générique (identique pour tous les substrats) : l'espace se lit sans rien révéler.
	if (top && min(min(cuv.x, 1.0 - cuv.x), min(cuv.y, 1.0 - cuv.y)) * texel_density < 1.0) fogc *= 0.72;
	ALBEDO = mix(fogc, col, r);
	ROUGHNESS = mix(1.0, rough, r);
	METALLIC = metal * r;
	SPECULAR = mix(0.1, spec, r);
	EMISSION = col * emit * r + fogc * 0.5 * (1.0 - r);   // l'inconnu reste une pénombre lisible
}
