extends SceneTree
## Converte FBX do Mixamo (baixados pelo usuário) para ClipeMixamo no esqueleto do Ghost.
## Uso: godot --headless --path . --script res://tools/mixamo/converter_mixamo.gd -- <pasta_mixamo> <pasta_extras> <pasta_fonte_antiga> [só_estes,separados,por,vírgula]
## Método: para cada osso, a rotação de mundo do Mixamo relativa ao repouso dele (delta) é
## aplicada ao Ghost depois de alinhar a direção de repouso do osso (os dois estão em T).

const NOMES := ["Hips", "Spine", "Spine1", "Spine2", "Neck", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase"]
const FILHO := [1, 2, 3, 4, 5, -1, 7, 8, 9, -1, 11, 12, 13, -1, 15, 16, 17, -1, 19, 20, 21, -1]
const FPS := 30.0

## nome do clipe no jogo -> [arquivo, pasta (0 = Mixamo anims, 1 = extras), em laço]
const CLIPES := {
	"parado": ["Breathing Idle.fbx", 0, true],
	"andar": ["Walking.fbx", 0, true],
	"andar_tras": ["pacotes/machado/unarmed walk back.fbx", 2, true],
	# "fase": fase do apoio do pé esquerdo no FBX -> onde ela deve cair no jogo (os clipes
	# misturados na diagonal pisam juntos)
	"andar_esq": ["pacotes/locomocao/left strafe walking.fbx", 2, true, {"fase": [0.66, 0.43]}],
	"andar_dir": ["pacotes/locomocao/right strafe walking.fbx", 2, true, {"fase": [0.59, 0.43]}],
	"correr_esq": ["pacotes/locomocao/left strafe.fbx", 2, true, {"fase": [0.47, 0.43]}],
	"correr_dir": ["pacotes/locomocao/right strafe.fbx", 2, true, {"fase": [0.57, 0.43]}],
	"correr": ["Fast Run.fbx", 1, true],
	"correr_tras": ["Running Backward.fbx", 0, true],
	"agachado": ["Idle Crouching.fbx", 0, true],
	# os clipes "sneaking" vêm com o corpo virado ~160°: "alinhar" tira o giro do quadril
	"agachado_esq": ["Crouched Sneaking Left.fbx", 0, true, {"alinhar": true}],
	"agachado_dir": ["Crouched Sneaking Right.fbx", 0, true, {"alinhar": true}],
	"agachado_frente": ["Walk Crouching Forward.fbx", 2, true],
	"agachado_tras": ["mx2/Walk Crouching Backward.fbx", 2, true, {"fase": [0.26, 0.64]}],
	# ("Sprint Forward" é a corrida COM fuzil: sem arma parecia segurar uma arma invisível)
	"correr_rapido": ["pacotes/locomocao/standard run.fbx", 2, true],
	"deitado": ["Prone Idle.fbx", 2, true],
	"deitado_frente": ["Prone Forward.fbx", 2, true],
	"queda": ["Falling Idle.fbx", 2, true, {"tronco": 0.38, "cabeca": 0.85}],
	"morte": ["Dying (1).fbx", 2, false],
	"morte_tras": ["Falling Back Death.fbx", 2, false],
	"granada": ["Throw Grenade.fbx", 0, false],
	"atingido": ["Hit Reaction.fbx", 0, false],
	"levantar": ["Getting Up.fbx", 0, false],
	"correr_picareta": ["Run With Sword.fbx", 1, true],
	"pulo": ["Jump.fbx", 1, false, {"tronco": 0.14, "cabeca": 0.7}],
	"pulo_correndo": ["Jump run.fbx", 1, false, {"tronco": 0.2, "cabeca": 0.7}],
	"golpe": ["Great Sword Slash.fbx", 1, false],
	# pulo andando/correndo sem arma: passada longa para a frente, braços balançando
	"pulo_frente": ["C:/Users/rkaka/Downloads/Running Jump.fbx", -1, false],
	"pouso": ["Hard Landing.fbx", 0, false],
	# queda de muito alto: toca o chão, rola para a frente e sai em pé
	"rolar": ["mx6/Falling To Roll.fbx", 2, false],
	"aplaudir": ["Clapping.fbx", 0, true],
	"rir": ["Laughing.fbx", 0, true],
	"provocar": ["Taunt.fbx", 0, true],
	"vitoria": ["Victory.fbx", 0, false],
	# --- com rifle/fuzil/SMG/escopeta/sniper (pacote Pro Rifle) ---
	"r_parado": ["pacotes/pro_rifle/idle.fbx", 2, true],
	"r_andar": ["pacotes/pro_rifle/walk forward.fbx", 2, true],
	"r_andar_tras": ["pacotes/pro_rifle/walk backward.fbx", 2, true],
	"r_andar_esq": ["pacotes/pro_rifle/walk left.fbx", 2, true],
	"r_andar_dir": ["pacotes/pro_rifle/walk right.fbx", 2, true],
	"r_correr": ["pacotes/pro_rifle/run forward.fbx", 2, true],
	"r_correr_tras": ["pacotes/pro_rifle/run backward.fbx", 2, true],
	"r_correr_esq": ["pacotes/pro_rifle/run left.fbx", 2, true],
	"r_correr_dir": ["pacotes/pro_rifle/run right.fbx", 2, true],
	"r_correr_rapido": ["pacotes/pro_rifle/sprint forward.fbx", 2, true],
	"r_agachado": ["pacotes/pro_rifle/idle crouching.fbx", 2, true],
	"r_agachado_frente": ["pacotes/pro_rifle/walk crouching forward.fbx", 2, true],
	"r_agachado_tras": ["pacotes/pro_rifle/walk crouching backward.fbx", 2, true, {"fase": [0.28, 0.72]}],
	"r_agachado_esq": ["pacotes/pro_rifle/walk crouching left.fbx", 2, true],
	"r_agachado_dir": ["pacotes/pro_rifle/walk crouching right.fbx", 2, true],
	"r_queda": ["pacotes/pro_rifle/jump loop.fbx", 2, true],
	# --- com pistola ---
	"p_parado": ["pacotes/pistola/pistol idle.fbx", 2, true],
	"p_andar": ["pacotes/pistola/pistol walk.fbx", 2, true],
	"p_andar_tras": ["pacotes/pistola/pistol walk backward.fbx", 2, true],
	"p_correr": ["pacotes/pistola/pistol run.fbx", 2, true],
	"p_correr_tras": ["pacotes/pistola/pistol run backward.fbx", 2, true],
	# --- água ---
	"nadar": ["Swimming.fbx", 0, true],
	"boiar": ["Treading Water.fbx", 0, true],
	# --- obstáculos ---
	"vault": ["Vault Over Box.fbx", 0, false],
	"vault_obstaculo": ["mx6/Jump Over Obstacle.fbx", 2, false],
	"escalar": ["mx6/Climbing Up Wall.fbx", 2, false],
	"pendurado": ["Hanging Idle.fbx", 2, true],
}

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var pastas := [args[0], args[1], args[2] if args.size() > 2 else ""]
	var so: PackedStringArray = args[3].split(",") if args.size() > 3 else PackedStringArray()
	var ghost := (load("res://assets/ghost/ghost_jogador.scn") as PackedScene).instantiate()
	var gs := ghost.get_node("Esqueleto") as Skeleton3D
	var off: Array[Vector3] = []
	for i in gs.get_bone_count():
		off.append(gs.get_bone_rest(i).origin)
	DirAccess.make_dir_recursive_absolute("res://assets/ghost/mixamo")
	for nome: String in CLIPES:
		if not so.is_empty() and not so.has(nome):
			continue
		var c: Array = CLIPES[nome]
		# pasta -1: caminho absoluto no próprio nome
		var caminho: String = str(c[0]) if int(c[1]) < 0 else str(pastas[int(c[1])]).path_join(c[0])
		var clipe := _converter(caminho, off, bool(c[2]))
		if clipe == null:
			print("FALHOU ", nome, " ", caminho)
			continue
		var opc: Dictionary = c[3] if c.size() > 3 else {}
		if opc.get("alinhar", false):
			_alinhar(clipe)
		if opc.has("fase"):
			_deslocar(clipe, float(opc.fase[0]) - float(opc.fase[1]))
		if opc.has("tronco"):
			_tronco_reto(clipe, float(opc.tronco))
		if opc.has("cabeca"):
			_cabeca_reta(clipe, float(opc.cabeca))
		var err := ResourceSaver.save(clipe, "res://assets/ghost/mixamo/%s.res" % nome)
		print("CLIPE %s quadros=%d dur=%.2f vel=%s err=%d" % [nome, clipe.quadros, clipe.duracao(), clipe.vel, err])
	ghost.free()
	print("CONVERSAO_FIM")
	quit()

## Clipe em laço: começa "f" (fração) mais adiante; a pose é a mesma, só muda a fase.
func _deslocar(c: ClipeMixamo, f: float) -> void:
	var n := posmod(roundi(f * c.quadros), c.quadros)
	var k := n * 22 * 4
	c.rot = c.rot.slice(k) + c.rot.slice(0, k)
	c.quadril = c.quadril.slice(n) + c.quadril.slice(0, n)

func _q(c: ClipeMixamo, q: int, k: int) -> Quaternion:
	var o := (q * 22 + k) * 4
	return Quaternion(c.rot[o], c.rot[o + 1], c.rot[o + 2], c.rot[o + 3])

func _pq(c: ClipeMixamo, q: int, k: int, v: Quaternion) -> void:
	var o := (q * 22 + k) * 4
	c.rot[o] = v.x
	c.rot[o + 1] = v.y
	c.rot[o + 2] = v.z
	c.rot[o + 3] = v.w

## Tira o giro médio do quadril (em torno de Y): o corpo fica de frente para +Z, como os
## outros clipes. Gira tudo junto (ossos, quadril e velocidade), então a direção do
## deslocamento também gira: o print mostra para onde o clipe anda depois.
func _alinhar(c: ClipeMixamo) -> void:
	var soma := Vector2.ZERO
	for q in c.quadros:
		var f := Basis(_q(c, q, 0)) * Vector3(0, 0, 1)
		soma += Vector2(f.x, f.z).normalized()
	var giro := atan2(soma.x, soma.y)
	var corr := Quaternion(Vector3.UP, -giro)
	for q in c.quadros:
		for k in 22:
			_pq(c, q, k, (corr * _q(c, q, k)).normalized())
		c.quadril[q] = corr * c.quadril[q]
	c.vel = corr * c.vel
	print("  alinhado: giro %.0f°, agora anda para %s" % [rad_to_deg(giro), "a esquerda (+X)" if c.vel.x > 0 else "a direita (-X)"])

## Pescoço e cabeça seguem o peito (peso w): sem olhar para o chão no pulo e na queda.
## Tronco quase em pé: gira juntos coluna, cabeça e braços (globais 1..13) para que a
## direção MÉDIA do peito fique vertical, com "incl" rad de inclinação para a frente.
## O movimento do clipe continua; as pernas não mudam.
func _tronco_reto(c: ClipeMixamo, incl: float) -> void:
	var media := Vector3.ZERO
	for q in c.quadros:
		media += _q(c, q, 3) * Vector3.UP
	media = media.normalized()
	var alvo := Vector3(0, cos(incl), sin(incl))
	var giro := Quaternion(media, alvo)
	print("  tronco: inclinação média %.0f° -> %.0f°" % [rad_to_deg(media.angle_to(Vector3.UP)), rad_to_deg(incl)])
	for q in c.quadros:
		for k in range(1, 14):
			_pq(c, q, k, (giro * _q(c, q, k)).normalized())

func _cabeca_reta(c: ClipeMixamo, w: float) -> void:
	for q in c.quadros:
		var peito := _q(c, q, 3)
		for k in [4, 5]:
			_pq(c, q, k, _q(c, q, k).slerp(peito, w).normalized())

func _converter(caminho: String, off: Array[Vector3], laco: bool) -> ClipeMixamo:
	var doc := FBXDocument.new()
	var st := FBXState.new()
	if doc.append_from_file(caminho, st) != OK:
		return null
	var cena := doc.generate_scene(st)
	var sks := cena.find_children("*", "Skeleton3D", true, false)
	var aps := cena.find_children("*", "AnimationPlayer", true, false)
	if sks.is_empty() or aps.is_empty():
		cena.free()
		return null
	var sk := sks[0] as Skeleton3D
	var ap := aps[0] as AnimationPlayer
	var anim: Animation = null
	for n in ap.get_animation_list():
		if n != "RESET":
			anim = ap.get_animation(n)
	# índices dos ossos de origem (o Godot troca "mixamorig:" por "mixamorig_")
	var idx := PackedInt32Array()
	for n: String in NOMES:
		var i := -1
		for b in sk.get_bone_count():
			var bn := sk.get_bone_name(b)
			if bn.ends_with("_" + n) or bn.ends_with(":" + n) or bn == n:
				i = b
				break
		if i < 0:
			print("  osso não achado: ", n)
			cena.free()
			return null
		idx.append(i)
	var nb := sk.get_bone_count()
	var rest_g: Array[Transform3D] = []
	for b in nb:
		rest_g.append(sk.get_bone_global_rest(b))
	var escala := off[0].y / rest_g[idx[0]].origin.y
	# correção de repouso: alinha a direção do osso do Ghost com a do Mixamo
	var corr: Array[Quaternion] = []
	for k in NOMES.size():
		var f: int = FILHO[k]
		if f < 0:
			corr.append(corr[k - 1] if k > 0 else Quaternion.IDENTITY)
			continue
		var d_g: Vector3 = off[f].normalized()
		var d_m := (rest_g[idx[f]].origin - rest_g[idx[k]].origin).normalized()
		corr.append(Quaternion(d_g, d_m))
	# trilhas por osso
	var tr_rot := {}
	var tr_pos := {}
	for t in anim.get_track_count():
		var osso := str(anim.track_get_path(t).get_concatenated_subnames())
		var b := sk.find_bone(osso)
		if b < 0:
			continue
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			tr_rot[b] = t
		elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
			tr_pos[b] = t
	var dur := anim.length
	var n := maxi(2, int(round(dur * FPS)) + (0 if laco else 1))
	var clipe := ClipeMixamo.new()
	clipe.fps = FPS
	clipe.quadros = n
	clipe.laco = laco
	clipe.rot.resize(n * 22 * 4)
	clipe.quadril.resize(n)
	var glob: Array[Transform3D] = []
	glob.resize(nb)
	var quad_bruto := PackedVector3Array()
	quad_bruto.resize(n)
	for q in n:
		var t := minf(float(q) / FPS, dur)
		for b in nb:
			var rest := sk.get_bone_rest(b)
			var r := rest.basis.get_rotation_quaternion()
			var p := rest.origin
			if tr_rot.has(b):
				r = anim.rotation_track_interpolate(tr_rot[b], t)
			if tr_pos.has(b):
				p = anim.position_track_interpolate(tr_pos[b], t)
			var local := Transform3D(Basis(r), p)
			var pai := sk.get_bone_parent(b)
			glob[b] = local if pai < 0 else glob[pai] * local
		for k in NOMES.size():
			var s := idx[k]
			var delta := glob[s].basis.get_rotation_quaternion() * rest_g[s].basis.get_rotation_quaternion().inverse()
			var qt := (delta * corr[k]).normalized()
			var o := (q * 22 + k) * 4
			clipe.rot[o] = qt.x
			clipe.rot[o + 1] = qt.y
			clipe.rot[o + 2] = qt.z
			clipe.rot[o + 3] = qt.w
		quad_bruto[q] = glob[idx[0]].origin * escala
	# Alguns pacotes (mixamo_fonte/pacotes, mx6) gravam a trilha do quadril numa unidade
	# ~14,3x maior que o repouso do esqueleto: o quadril parado ficava a 13,6 m. A razão foi
	# medida no idle do pacote Pro Rifle (13,58 m para 0,95 m) e vale para a família toda.
	if quad_bruto[0].y > off[0].y * 3.0:
		var k := 0.95 / 13.58
		for q in n:
			quad_bruto[q] *= k
		print("  quadril em outra unidade: reescalado x%.4f" % k)
	# tira o deslocamento do clipe (o jogo move o personagem): fica só a oscilação do quadril
	var ini := quad_bruto[0]
	var fim := quad_bruto[n - 1]
	clipe.vel = Vector3(fim.x - ini.x, 0, fim.z - ini.z) / maxf(dur, 0.01)
	var media := Vector3.ZERO
	for q in n:
		var u := float(q) / float(maxi(n - 1, 1))
		var v := quad_bruto[q] - Vector3(lerpf(ini.x, fim.x, u), 0, lerpf(ini.z, fim.z, u))
		clipe.quadril[q] = v
		media += Vector3(v.x, 0, v.z)
	media /= float(n)
	for q in n:
		clipe.quadril[q] -= media
	cena.free()
	return clipe
