class_name ProtoBolso
extends RefCounted
## Mãos nos bolsos da calça: por cima da pose do rig, leva os pulsos à boca do bolso e
## deixa os dedos dentro da coxa (escondidos pelo tecido).
const PULSO := Vector3(0.180, -0.075, 0.05)     # do quadril (lado esquerdo; o direito espelha)
const COTOVELO := Vector3(0.52, 0.20, -0.42)
const DEDOS := Vector3(-0.22, -0.93, -0.22)      # para onde a mão aponta

static func aplicar(rig: GhostRig, peso := 1.0, pulso := PULSO, dedos := DEDOS) -> void:
	var q: Transform3D = rig.G[GhostRig.HIPS]
	var esc := 1.0
	for lado in 2:
		var s := 1.0 if lado == 0 else -1.0
		var a: int = GhostRig.L_ARM if lado == 0 else GhostRig.R_ARM
		var e := Vector3(s, 1, 1)
		var alvo := q * (pulso * e * esc)
		# a coxa leva a mão junto na passada
		var coxa: Basis = rig.G[GhostRig.L_UP if lado == 0 else GhostRig.R_UP].basis
		var meio := Basis(Quaternion(q.basis.orthonormalized()).slerp(Quaternion(coxa.orthonormalized()), 0.8))
		alvo = q * (Vector3(0.09 * s, -0.05, 0)) + meio * ((pulso - Vector3(0.09, -0.05, 0)) * e)
		var antes: Vector3 = rig.G[a + 2].origin
		rig._ik(a, a + 1, a + 2, antes.lerp(alvo, peso), q * (COTOVELO * e), Vector3(0, -s, 0), 0.0)
		# a mão continua o antebraço e dobra para dentro do bolso
		var base: Basis = rig.G[a + 1].basis
		rig._global(a + 2, GhostRig._alinhar(base, Vector3(s, 0, 0), meio * (dedos * e), peso))

## Dedos encolhidos: estão dentro do bolso e não podem furar a calça na passada.
static func abrir_dedos(rig: GhostRig, dentro := true) -> void:
	for i in range(GhostRig.R_TOE + 1, rig.skel.get_bone_count()):
		var nm := rig.skel.get_bone_name(i)
		if nm.contains("Hand") and nm.ends_with("1"):
			rig.skel.set_bone_pose_scale(i, Vector3.ONE * ((0.12 if nm.contains("Thumb") else 0.45) if dentro else 1.0))
