// Contour de l'organisme (passe suivante de la membrane) : coque inversée légèrement gonflée,
// violet presque noir. Détache nettement l'organisme du substrat (gélose, papier), comme le
// liseré sombre d'un sprite dessiné. Gonflement en espace monde : constant quelle que soit
// l'échelle de l'instance (cordons fins comme noyau).
shader_type spatial;
render_mode unshaded, cull_front, world_vertex_coords, depth_draw_opaque;

uniform vec4 outline_color : source_color = vec4(0.07, 0.03, 0.12, 1.0);
uniform float grow = 0.05;   // ≈ 1 px à 32 px par case

void vertex() {
	VERTEX += normalize(NORMAL) * grow;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
