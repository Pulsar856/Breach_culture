// Post-traitement léger (calque 2D sous le HUD) : vignettage, grain, aberration chromatique
// sur les bords seulement. Le centre de l'écran (zone de jeu) reste intact.
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.55;
uniform float grain = 0.035;
uniform float aberration = 1.5; // en pixels, dans les coins de l'écran
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 off = c * r2 * 4.0 * aberration * SCREEN_PIXEL_SIZE;
	vec3 col;
	col.r = texture(screen, uv + off).r;
	col.g = texture(screen, uv).g;
	col.b = texture(screen, uv - off).b;
	col *= 1.0 - vignette * smoothstep(0.08, 0.5, r2);
	float n = fract(sin(dot(floor(FRAGCOORD.xy / 2.0) + fract(TIME) * 61.0, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain;
	COLOR = vec4(col, 1.0);
}
