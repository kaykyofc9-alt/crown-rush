class_name ClipeMixamo
extends Resource
## Clipe do Mixamo já convertido para o esqueleto do Ghost (22 ossos, ver GhostRig).
## Guarda, por quadro, a rotação GLOBAL de cada osso no espaço do personagem (o repouso do
## Ghost é identidade) e a posição do quadril. Gerado por tools/mixamo/converter_mixamo.gd.

const OSSOS := 22

@export var fps := 30.0
@export var quadros := 0
@export var laco := true
@export var rot := PackedFloat32Array()      # quadros * 22 * 4 (x, y, z, w)
@export var quadril := PackedVector3Array()  # quadros
@export var vel := Vector3.ZERO              # velocidade média do clipe original (m/s, espaço do personagem)

func duracao() -> float:
	return float(quadros - (0 if laco else 1)) / fps

## Amostra o clipe no tempo t (segundos). Preenche "saida" com 22 Quaternions e devolve o quadril.
func amostrar(t: float, saida: Array) -> Vector3:
	var d := duracao()
	var f := t * fps
	if laco:
		f = fposmod(f, float(quadros))
	else:
		f = clampf(f, 0.0, float(quadros - 1))
	var a := int(f)
	var b := (a + 1) % quadros if laco else mini(a + 1, quadros - 1)
	var u := f - float(a)
	var ia := a * OSSOS * 4
	var ib := b * OSSOS * 4
	for i in OSSOS:
		var k := i * 4
		var qa := Quaternion(rot[ia + k], rot[ia + k + 1], rot[ia + k + 2], rot[ia + k + 3])
		var qb := Quaternion(rot[ib + k], rot[ib + k + 1], rot[ib + k + 2], rot[ib + k + 3])
		saida[i] = qa.slerp(qb, u)
	if d <= 0.0:
		return quadril[0]
	return quadril[a].lerp(quadril[b], u)
