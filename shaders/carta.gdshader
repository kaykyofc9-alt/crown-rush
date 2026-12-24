shader_type canvas_item;
// Carta do mapa com a tempestade por cima: tudo num desenho só, sem recorte nem linhas soltas.
// UV fora de 0..1 é mar aberto.
uniform vec3 mar : source_color = vec3(0.110, 0.353, 0.612);
uniform vec3 zona;            // centro e raio atuais (0..1); raio <= 0 = ainda não existe
uniform vec3 proxima;         // idem, próxima zona
uniform float px = 0.001;     // tamanho de um pixel em unidades do mapa
uniform float grossura = 2.0; // linha da zona, em pixels

void fragment() {
	vec2 d = abs(UV - 0.5) - 0.5;
	vec3 c = mix(texture(TEXTURE, clamp(UV, 0.0, 1.0)).rgb, mar, step(0.0, max(d.x, d.y)));
	if (zona.z > 0.0) {
		float f = (distance(UV, zona.xy) - zona.z) / px;
		c = mix(c, vec3(0.42, 0.16, 0.62), 0.42 * smoothstep(-0.5, 0.5, f));
		c = mix(c, vec3(0.86, 0.55, 1.0), 1.0 - smoothstep(grossura * 0.5 - 0.5, grossura * 0.5 + 0.7, abs(f)));
	}
	if (proxima.z > 0.0) {
		float f = (distance(UV, proxima.xy) - proxima.z) / px;
		c = mix(c, vec3(1.0), 1.0 - smoothstep(grossura * 0.4 - 0.5, grossura * 0.4 + 0.7, abs(f)));
	}
	COLOR.rgb = c;
}
