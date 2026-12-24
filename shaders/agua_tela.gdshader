// Véu da câmera mergulhada: cor da água, bordas mais escuras e faixas de luz ondulando.
// Não lê a tela (seria caro no celular); é um retângulo só, desligado fora da água.
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D ruido : filter_linear_mipmap, repeat_enable;
uniform vec4 cor : source_color = vec4(0.05, 0.36, 0.46, 1.0);
uniform float forca = 0.0;
uniform float fundo = 0.0;   // 0 rente à superfície .. 1 fundo
uniform float tempo = 0.0;
void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float borda = smoothstep(0.35, 1.5, length(u));
	float n = texture(ruido, vec2(UV.x * 0.5 + UV.y * 0.18 + tempo * 0.018, tempo * 0.012)).r;
	float raio = smoothstep(0.52, 0.78, n) * (1.0 - UV.y) * (1.0 - fundo);
	vec3 c = mix(cor.rgb, cor.rgb * 0.35, borda) + raio * 0.35;
	COLOR = vec4(c, forca * clamp(0.12 + borda * 0.36 + fundo * 0.12 + raio * 0.18, 0.0, 0.9));
}
