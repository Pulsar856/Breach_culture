// Cône de lumière additif sous un néon : donne la « volumétrie » aussi en rendu Compatibility
// (web), où le brouillard volumétrique n'existe pas. Poussières en suspension.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.75, 0.91, 1.0, 1.0);
uniform float intensity = 0.06;
varying vec3 lp;
varying vec3 wp;
void vertex() {
	lp = VERTEX;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float h = clamp(lp.y + 0.5, 0.0, 1.0);           // 1 en haut (néon), 0 au sol
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5); // bords du cône doux
	vec2 g = floor(wp.xz * 16.0 + vec2(0.0, TIME * 3.0)) + floor(wp.y * 16.0);
	float dust = step(0.993, fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453));
	ALBEDO = color.rgb * (intensity * edge * (0.25 + 0.75 * h) + dust * 0.35 * h);
}
