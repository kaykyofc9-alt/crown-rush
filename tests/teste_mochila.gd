extends Node
## Mochila: abrir/fechar, trocar casas, descartar arrastando, não pegar de volta na hora,
## guardar as balas do pente, bloquear tiro. Com janela e "-- <pasta>" também tira fotos.
const ARQS := ["user://crown_perfil.cfg", "user://crown_settings.cfg"]
var m: MatchController
var falhas := 0
var _g := {}
var pasta := ""

func ok(c: bool, t: String) -> void:
	print(("ok    " if c else "FALHA ") + t)
	falhas += 0 if c else 1

func toque(p: Vector2, on: bool, dedo := 3) -> void:
	var e := InputEventScreenTouch.new()
	e.index = dedo
	e.position = p
	e.pressed = on
	get_viewport().push_input(e, true)

func arrasto(de: Vector2, para: Vector2, foto := "") -> void:
	toque(de, true)
	for i in 6:
		var e := InputEventScreenDrag.new()
		e.index = 3
		e.position = de.lerp(para, (i + 1) / 6.0)
		get_viewport().push_input(e, true)
		await get_tree().process_frame
	await fotografar(foto)
	toque(para, false)
	await get_tree().process_frame

func fotografar(n: String) -> void:
	if n == "" or pasta == "":
		return
	await get_tree().create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(pasta + "/" + n + ".jpg", 0.9)

func tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = true
	get_viewport().push_input(e, true)

func _ready() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		pasta = OS.get_cmdline_user_args()[0]
	for f in ARQS:
		_g[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	var antes: bool = Settings.force_touch
	Settings.force_touch = true
	m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(1.0).timeout
	m.set("aquecendo", false)
	m.espera_restante = 99999.0
	var p := m.player
	if m.sala == null:       # com --sem-espera: partida de verdade, sai do balão pelo caminho normal
		m.eject(p)
		var xz: Vector2 = preload("res://scripts/yamato/yamato_layout.gd").poi_position("kyoto") + Vector2(-420, 60)
		p.global_position = Vector3(xz.x, m.island.height_at(xz.x, xz.y) + 0.3, xz.y)
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
	p.state = Actor.State.GROUND
	p.visible = true
	p.collision_layer = Actor.LAYER_ACTORS
	m.rig.follow_actor(p)
	for b in m.brains:
		b.actor.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.6).timeout
	for i in m.pickups_near(p.global_position, 8.0):
		i.taken = true
	var inv := p.inventory
	var W := func(id: String) -> WeaponInstance: return WeaponInstance.new(load("res://resources/weapons/%s.tres" % id), true)
	inv.slots[0] = W.call("faisca_ar")
	inv.slots[1] = W.call("agulha")
	inv.slots[2] = null
	inv.slots[0].mag = 7
	inv.ammo = {1: 40, 2: 90, 3: 0, 4: 12}
	inv.medkits = 1
	inv.bandages = 4
	inv.shield_potions = 3
	inv.granadas = 2
	inv.granada_slot = 2
	inv.current = 0
	p._on_weapon_changed()
	var mo := m.mochila
	var tc := m.touch
	await get_tree().process_frame
	# botão na tela
	toque(tc._btn_center(tc._buttons["mochila"]), true)
	toque(tc._btn_center(tc._buttons["mochila"]), false)
	await get_tree().create_timer(0.4).timeout
	ok(mo.aberta, "botão da tela abre")
	await fotografar("mochila_aberta")
	# joystick segue valendo, tiro não
	toque(tc._joy_base(), true, 5)
	var e := InputEventScreenDrag.new()
	e.index = 5
	e.position = tc._joy_base() + Vector2(0, -60)
	get_viewport().push_input(e, true)
	await get_tree().process_frame
	ok(tc.move_vector().y > 0.3, "joystick funciona com a mochila aberta")
	toque(tc._joy_base(), false, 5)
	ok(not p.input.fire, "não atira com a mochila aberta")
	# trocar 1 <-> 2
	var fz: WeaponInstance = inv.slots[0]
	await arrasto(mo.rect_casa(0).get_center(), mo.rect_casa(1).get_center(), "mochila_trocando")
	ok(inv.slots[1] == fz and inv.slots[0].data.id == "agulha", "arrastar troca as armas de casa")
	ok(inv.current == 1 and inv.held() == fz, "a arma da mão continua na mão")
	await get_tree().create_timer(0.4).timeout
	# arma <-> granada
	await arrasto(mo.rect_casa(0).get_center(), mo.rect_casa(2).get_center())
	ok(inv.slots[2] != null and inv.slots[2].data.id == "agulha" and inv.granada_slot == 0 and inv.slots[0] == null, "troca arma com granada")
	# kit não vai para casa de arma
	await arrasto(mo.rect_casa(3).get_center(), mo.rect_casa(1).get_center())
	ok(inv.medkits == 1 and inv.slots[1] == fz and inv.conteudo(3) == "kit", "kit não troca com arma")
	# solto num vão do painel: nada acontece
	await arrasto(mo.rect_casa(1).get_center(), mo._rect_detalhe().get_center())
	ok(inv.slots[1] == fz, "soltar dentro do painel não descarta")
	# descartar a arma da mão
	var fora := mo._area_descarte().get_center()
	var antes_n: int = m.pickups_near(p.global_position, 4.0).size()
	await arrasto(mo.rect_casa(1).get_center(), fora, "mochila_descartando")
	ok(inv.slots[1] == null and inv.current == 2, "arrastar para fora descarta e passa para a outra arma")
	await get_tree().create_timer(1.6).timeout
	var chao: Array = m.pickups_near(p.global_position, 4.0)
	var arma: LootPickup = null
	for q in chao:
		if q.kind == LootPickup.Kind.WEAPON:
			arma = q
	ok(arma != null and chao.size() == antes_n + 1, "a arma está no chão")
	ok(inv.slots[1] == null, "não pega de volta sozinho")
	ok(arma != null and arma.pente == 7, "guarda as 7 balas do pente")
	ok(arma != null and absf(arma.global_position.y - p.global_position.y) < 0.8, "caiu no chão (%.2f m)" % (arma.global_position.y - p.global_position.y if arma else 99.0))
	# munição, granada, kit, escudo
	await arrasto(mo.rect_mun(1).get_center(), fora)
	ok(int(inv.ammo[2]) == 0, "descarta munição")
	await arrasto(mo.rect_casa(0).get_center(), fora)
	ok(inv.granadas == 0 and inv.granada_slot == Inventory.SEM_CASA, "descarta granadas")
	await arrasto(mo.rect_casa(3).get_center(), fora)
	ok(inv.medkits + inv.bandages == 0, "descarta curas")
	toque(mo.rect_casa(4).get_center(), true)
	toque(mo.rect_casa(4).get_center(), false)
	toque(mo.rect_botao(1).get_center(), true)
	toque(mo.rect_botao(1).get_center(), false)
	ok(inv.shield_potions == 0, "botão DESCARTAR")
	await arrasto(mo.rect_casa(2).get_center(), fora)
	ok(inv.current == -1 and inv.slots[2] == null, "sem armas: fica com a picareta")
	await get_tree().create_timer(1.6).timeout
	ok(inv.heal_count() == 0 and int(inv.ammo[2]) == 0 and inv.granadas == 0, "nada voltou sozinho")
	p.yaw = 0.0
	await fotografar("mochila_vazia")
	toque(mo.rect_fechar().get_center(), true)
	toque(mo.rect_fechar().get_center(), false)
	await get_tree().create_timer(0.4).timeout
	ok(not mo.aberta and not mo.visible, "X fecha")
	ok(not mo.is_processing(), "fechada não gasta nada")
	await fotografar("mochila_chao")
	# afasta e volta: pega de novo, com as mesmas balas
	var base := p.global_position
	p.global_position = base + Vector3(0, 0.5, 0) + p.global_basis.z * 9.0
	await get_tree().create_timer(0.7).timeout
	if arma and is_instance_valid(arma):
		p.global_position = arma.global_position + Vector3(0, 0.4, 0)
	await get_tree().create_timer(0.8).timeout
	var achou := false
	for w in inv.slots:
		achou = achou or (w != null and w.data.id == "faisca_ar" and w.mag == 7)
	ok(achou, "afastou e voltou: pega com as mesmas 7 balas")
	tecla(KEY_TAB)
	ok(mo.aberta, "Tab abre")
	tecla(KEY_TAB)
	ok(not mo.aberta, "Tab fecha")
	mo.abrir()
	p.alive = false
	await get_tree().process_frame
	await get_tree().process_frame
	ok(not mo.aberta, "fecha se a pessoa for eliminada")
	Settings.force_touch = antes
	for f in ARQS:
		if _g[f] != null:
			var a := FileAccess.open(f, FileAccess.WRITE)
			a.store_buffer(_g[f])
			a.close()
	print("MOCHILA_FIM falhas=%d" % falhas)
	get_tree().quit()
