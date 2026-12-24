class_name WaterSurfaceSampler
extends RefCounted
## Altura visual da onda num ponto: a MESMA conta do shader (shaders/agua.gdshaderinc).
## Serve só para o balanço do corpo boiando e para pôr efeitos na superfície. As regras
## (nadar, respirar, afogar) usam a altura parada da região, igual em qualquer qualidade.

static func onda(x: float, z: float, t: float, amp: float) -> float:
	if amp <= 0.0:
		return 0.0
	return amp * (sin(x * 0.11 + z * 0.05 + t * 0.9) * 0.5 + sin(z * 0.17 - x * 0.06 + t * 1.25) * 0.3 \
		+ sin((x + z) * 0.33 + t * 2.1) * 0.2)
