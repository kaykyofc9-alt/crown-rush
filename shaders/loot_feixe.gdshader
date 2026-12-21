shader_type spatial;
// Feixe de luz do loot: forte embaixo e some no alto, mais denso no meio (borda macia),
// faixas subindo e faíscas que sobem. Tudo no shader (nada na CPU).
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 cor : source_color = vec4(0.8, 0.8, 0.85, 1.0);
uniform float forca = 1.0;
varying float alt;

void vertex() {
	alt = clamp(VERTEX.y / 2.6 + 0.5, 0.0, 1.0);   // 0 = chão, 1 = topo
}

float h21(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

void fragment() {
	float semente = fract(sin(dot(NODE_POSITION_WORLD.xz, vec2(12.9, 78.2))) * 437.5);
	float t = TIME + semente * 10.0;
	float meio = pow(abs(dot(NORMAL, VIEW)), 1.6);
	float sobe = pow(1.0 - alt, 1.7);
	float faixas = 0.7 + 0.3 * sin(alt * 14.0 - t * 3.0 + UV.x * 6.28318 * 2.0);
	vec2 cel = floor(vec2(UV.x * 18.0, alt * 26.0 - t * 2.2));
	float faisca = step(0.975, h21(cel + semente)) * (1.0 - alt);
	float a = (meio * sobe * faixas * 0.6 + faisca * 0.9) * forca;
	ALBEDO = mix(cor.rgb, vec3(1.0), faisca * 0.6 + meio * sobe * 0.2) * 1.3;
	ALPHA = clamp(a, 0.0, 1.0);
}
