// Case visée : cadre cyan net (texels) + voile léger, pulsation lente. Non éclairé.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 color : source_color = vec4(0.22, 0.94, 0.75, 1.0); // #38f0c0
uniform float texel_density = 16.0;
void fragment() {
	vec2 t = floor(UV * texel_density);
	float d = min(min(t.x, texel_density - 1.0 - t.x), min(t.y, texel_density - 1.0 - t.y));
	float corner = step(min(abs(t.x - 7.5), abs(t.y - 7.5)), 3.5); // coins marqués, milieux des bords plus discrets
	float frame = d < 1.0 ? mix(1.0, 0.45, corner) : 0.0;
	float pulse = 0.75 + 0.25 * sin(TIME * 4.0);
	ALBEDO = color.rgb * (frame * 1.6 + 0.10) * pulse;
}
