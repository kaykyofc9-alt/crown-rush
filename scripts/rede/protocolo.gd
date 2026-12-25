class_name Protocolo
extends RefCounted
## O que passa pela rede, byte a byte. Servidor e cliente usam as mesmas funções.
## Canal 0: confiável e em ordem (entrar, itens, abates). Canal 1: rápido, pode perder
## (comandos, posições). Canal 2: rápido, efeitos (tiros).

const VERSAO := 4                 # muda quando o formato muda: versões diferentes não se misturam
const CANAIS := 3
const HZ := 60                    # passos da simulação por segundo (igual nos dois lados)
const MAX_DO_CLIENTE := 512       # bytes: pacote maior que isto vindo de um jogador é lixo

enum Msg {
	# cliente -> servidor
	OLA, PRONTO, ENTRADA, ACAO, MARCA,
	# servidor -> cliente
	RECUSADO, INICIO, ESTADO, PARTICIPANTE, FOTO, INVENTARIO, ITEM_NOVO, ITEM_FORA, BAU,
	TIRO, DANO_FEITO, DANO_LEVADO, MORTE, NAVE, ZONA, MARCA_VISTA, CENARIO, VEICULOS, RODADA, FILA, FIM,
}
enum Acao { TROCAR_CASAS, DESCARTAR_CASA, DESCARTAR_MUNICAO, INTERAGIR, SALTAR, ASSISTIR }

# ---------------------------------------------------------------- comandos do jogador
enum B { CORRER = 1, PULAR = 2, PULO_PRESO = 4, AGACHAR = 8, DEITAR = 16, DESLIZAR = 32, FOGO = 64, FOGO_PULSO = 128,
	MIRAR = 256, RECARREGAR = 512, CURAR = 1024, MERGULHO = 2048, CICLAR = 4096, MERGULHAR = 8192, DRONE = 16384 }
const TAM_ENTRADA := 20
const REDUNDANCIA := 6            # cada pacote repete os últimos comandos: perder um não perde nada

static func botoes(i: ActorInput) -> int:
	return (B.CORRER if i.sprint else 0) | (B.PULAR if i.jump_pressed else 0) | (B.PULO_PRESO if i.jump_held else 0) \
		| (B.AGACHAR if i.crouch_pressed else 0) | (B.DEITAR if i.prone_pressed else 0) | (B.DESLIZAR if i.slide_pressed else 0) \
		| (B.FOGO if i.fire else 0) | (B.FOGO_PULSO if i.fire_pressed else 0) | (B.MIRAR if i.aim else 0) \
		| (B.RECARREGAR if i.reload_pressed else 0) | (B.CURAR if i.heal_pressed else 0) | (B.MERGULHO if i.dive else 0) \
		| (B.CICLAR if i.cycle_weapon else 0) | (B.MERGULHAR if i.mergulhar else 0) | (B.DRONE if i.drone_pressed else 0)

## Arredonda o comando como ele vai chegar ao servidor (os dois simulam o mesmo número).
static func arredondar(a: Actor) -> void:
	var m := a.input.move.limit_length(1.0)
	a.input.move = Vector2(roundf(m.x * 100.0), roundf(m.y * 100.0)) / 100.0

static func escrever_entrada(a: Actor) -> PackedByteArray:
	var i := a.input
	var b := PackedByteArray()
	b.resize(TAM_ENTRADA)
	b.encode_s8(0, int(roundf(i.move.x * 100.0)))
	b.encode_s8(1, int(roundf(i.move.y * 100.0)))
	b.encode_u16(2, botoes(i))
	b.encode_s8(4, i.switch_to)
	b.encode_s8(5, i.escudo)
	b.encode_u16(6, ang(a.yaw))
	b.encode_s16(8, int(clampf(a.pitch, -1.6, 1.6) * 20000.0))
	var d := i.aim_dir.normalized()
	b.encode_u16(10, ang(atan2(d.x, d.z)))
	b.encode_s16(12, int(asin(clampf(d.y, -1.0, 1.0)) * 20000.0))
	var o := (i.aim_origin - a.global_position).clamp(Vector3.ONE * -20.0, Vector3.ONE * 20.0)
	b.encode_s16(14, int(o.x * 1000.0))
	b.encode_s16(16, int(o.y * 1000.0))
	b.encode_s16(18, int(o.z * 1000.0))
	return b

## Põe um comando recebido no personagem. Tudo é limitado aqui: nada do cliente vale sozinho.
static func ler_entrada(b: PackedByteArray, p: int, a: Actor) -> void:
	var i := a.input
	i.move = (Vector2(b.decode_s8(p), b.decode_s8(p + 1)) / 100.0).limit_length(1.0)
	var k := b.decode_u16(p + 2)
	i.sprint = k & B.CORRER
	i.jump_pressed = k & B.PULAR
	i.jump_held = k & B.PULO_PRESO
	i.crouch_pressed = k & B.AGACHAR
	i.prone_pressed = k & B.DEITAR
	i.slide_pressed = k & B.DESLIZAR
	i.fire = k & B.FOGO
	i.fire_pressed = k & B.FOGO_PULSO
	i.aim = k & B.MIRAR
	i.reload_pressed = k & B.RECARREGAR
	i.heal_pressed = k & B.CURAR
	i.dive = k & B.MERGULHO
	i.cycle_weapon = k & B.CICLAR
	i.mergulhar = k & B.MERGULHAR
	i.drone_pressed = k & B.DRONE
	i.switch_to = clampi(b.decode_s8(p + 4), -2, Inventory.ENERGETICO)
	i.escudo = clampi(b.decode_s8(p + 5), -1, 3)
	a.yaw = de_ang(b.decode_u16(p + 6))
	a.pitch = clampf(b.decode_s16(p + 8) / 20000.0, -1.55, 1.55)
	var y := de_ang(b.decode_u16(p + 10))
	var s := clampf(b.decode_s16(p + 12) / 20000.0, -1.57, 1.57)
	i.aim_dir = Vector3(sin(y) * cos(s), sin(s), cos(y) * cos(s))
	# a câmera nunca fica longe do próprio corpo: sem isso dava para atirar "de outro lugar"
	var o := Vector3(b.decode_s16(p + 14), b.decode_s16(p + 16), b.decode_s16(p + 18)) / 1000.0
	var olhos := a.eye_position()
	i.aim_origin = olhos + (a.global_position + o - olhos).limit_length(7.0)

# ---------------------------------------------------------------- participantes na foto
const TAM_ATOR := 20
enum P { MIRANDO = 1, CORRENDO = 2, CHAO = 4, DESLIZANDO = 8, NADANDO = 16, SUBMERSO = 32, RECARREGANDO = 64, USANDO = 128,
	ROLANDO = 256, PULANDO_OBST = 512, NO_DRONE = 1024, COROA = 2048, GOLPE = 4096 }

static func escrever_ator(b: PackedByteArray, p: int, id: int, a: Actor) -> void:
	b.encode_u8(p, id)
	var k := (P.MIRANDO if a.aiming else 0) | (P.CORRENDO if a.is_sprinting() else 0) | (P.CHAO if a.is_on_floor() else 0) \
		| (P.DESLIZANDO if a.is_sliding() else 0) | (P.NADANDO if a.agua.nadando else 0) | (P.SUBMERSO if a.agua.cabeca_submersa() else 0) \
		| (P.RECARREGANDO if a.reload_progress() > 0.0 else 0) | (P.USANDO if a.using_item() != "" else 0) | (P.ROLANDO if a.rolando() else 0) \
		| (P.PULANDO_OBST if a.is_vaulting() else 0) | (P.NO_DRONE if a.drone != null and a.drone.ativo() else 0)
	b.encode_u16(p + 1, k)
	b.encode_u8(p + 3, a.state | (a.stance << 3) | ((a.escudo.tipo if a.escudo != null else 0) << 5))
	por_pos(b, p + 4, a.global_position)
	b.encode_u16(p + 12, ang(a.yaw))
	b.encode_s8(p + 14, int(clampf(a.pitch, -1.5, 1.5) * 80.0))
	var v := a.velocity if a._desloc == Vector3.ZERO or a.humano else a._desloc
	b.encode_s8(p + 15, clampi(roundi(v.x * 2.0), -127, 127))
	b.encode_s8(p + 16, clampi(roundi(v.y * 2.0), -127, 127))
	b.encode_s8(p + 17, clampi(roundi(v.z * 2.0), -127, 127))
	b.encode_u8(p + 18, na_mao(a))
	b.encode_u8(p + 19, clampi(ceili(a.health / a.max_health * 255.0), 0, 255))

## 0 = picareta, 1..n = arma da lista da partida, 100 + casa = item na mão.
static func na_mao(a: Actor) -> int:
	var w := a.inventory.held()
	if w == null:
		return 100 + maxi(["", "medkit", "shield", "granada"].find(a.inventory.held_item()), 0)
	return a.arena.weapons.find(w.data) + 1

# ---------------------------------------------------------------- veículos
const TAM_VEICULO := 16
static func escrever_veiculo(b: PackedByteArray, p: int, n: int, v: Veiculo, quem: int) -> void:
	b.encode_u8(p, n)
	por_pos(b, p + 1, v.global_position)
	b.encode_u16(p + 9, ang(v.rotation.y))
	b.encode_s16(p + 11, int(clampf(v.velocidade, -90.0, 90.0) * 300.0))
	b.encode_s8(p + 13, int(clampf(v.ester, -1.0, 1.0) * 127.0))
	b.encode_u8(p + 14, quem)
	b.encode_u8(p + 15, clampi(ceili(v.vida / float(Veiculo.CONFIG.vida) * 60.0), 0, 60) | (64 if v._no_chao else 0) | (128 if v.agua.apagado else 0))

# ---------------------------------------------------------------- números
static func ang(r: float) -> int:
	return int(roundf(fposmod(r, TAU) / TAU * 65536.0)) & 0xFFFF

static func de_ang(v: int) -> float:
	return v / 65536.0 * TAU

## Posição em 8 bytes: 1 cm no chão (24 bits) e 2 cm na altura.
static func por_pos(b: PackedByteArray, p: int, v: Vector3) -> void:
	var x := clampi(roundi((v.x + 5000.0) * 100.0), 0, 0xFFFFFF)
	var z := clampi(roundi((v.z + 5000.0) * 100.0), 0, 0xFFFFFF)
	b.encode_u16(p, x & 0xFFFF)
	b.encode_u8(p + 2, x >> 16)
	b.encode_u16(p + 3, z & 0xFFFF)
	b.encode_u8(p + 5, z >> 16)
	b.encode_u16(p + 6, clampi(roundi((v.y + 100.0) * 50.0), 0, 0xFFFF))

static func ler_pos(b: PackedByteArray, p: int) -> Vector3:
	return Vector3((b.decode_u16(p) | (b.decode_u8(p + 2) << 16)) / 100.0 - 5000.0, b.decode_u16(p + 6) / 50.0 - 100.0,
		(b.decode_u16(p + 3) | (b.decode_u8(p + 5) << 16)) / 100.0 - 5000.0)

## Mensagens raras vão como dicionário (sem objetos: bytes_to_var não executa nada).
static func dic(m: Msg, d: Dictionary) -> PackedByteArray:
	var b := PackedByteArray([m])
	b.append_array(var_to_bytes(d))
	return b

static func ler_dic(b: PackedByteArray) -> Dictionary:
	var v: Variant = bytes_to_var(b.slice(1))
	return v if v is Dictionary else {}
