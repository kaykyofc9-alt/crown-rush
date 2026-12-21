shader_type spatial;
// Brilho do loot no chão: halo macio, aro com tracinhos girando e anel que se expande.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 cor : source_color = vec4(0.8, 0.8, 0.85, 1.0);
uniform float forca = 1.0;   // raridade: mais forte nas armas raras

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float semente = fract(sin(dot(NODE_POSITION_WORLD.xz, vec2(12.9, 78.2))) * 437.5);
	float t = TIME + semente * 10.0;
	float halo = exp(-r * r * 6.0) * 0.45;
	// aro com tracinhos girando
	float ang = atan(d.y, d.x) / 6.28318 + 0.5;
	float tracos = step(0.45, fract(ang * 10.0 + t * 0.15));
	float aro = (1.0 - smoothstep(0.0, 0.035, abs(r - 0.52))) * mix(0.35, 0.9, tracos);
	// anel que sai do centro e some
	float fase = fract(t * 0.55);
	float onda = (1.0 - smoothstep(0.0, 0.07, abs(r - fase * 0.95))) * (1.0 - fase) * 0.8;
	float a = (halo + aro + onda) * (1.0 - smoothstep(0.9, 1.0, r)) * forca;
	ALBEDO = mix(cor.rgb, vec3(1.0), 0.25 * halo) * 1.4;
	ALPHA = clamp(a, 0.0, 1.0);
}
