# Só para desenvolvimento: monta cenas e salva prints.  godot --path game -- --shot=all
extends Node

const Map = preload("res://scripts/tower_map.gd")

var game
var which := "all"
var out := "/home/claude/godot/shots/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + name + ".png")
	print("shot ", name, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

func want(n: String) -> bool:
	return which == "all" or which.split(",").has(n)

func sim(seconds: float) -> void:
	for i in int(seconds * 30.0):
		if game.state != "play":
			return
		game.hp = game.max_hp
		game.step_play(1.0 / 30.0)
		game.tower.flash = 0.0
		game.tower.thunder_in = 9.0

func scene(s: float, r: float, look: float, pitch := -0.08, goal := "subir_oficina", water := -0.35) -> void:
	game.start_run()
	game.set_process(false)
	game.stage = goal
	game.tower.water_y = water
	for n in ["oficina", "bombas", "relogio"]:
		if game.tower.map.marks[n + "_fim"] < s:
			game.tower.open_gate(n)
	var y: float = game.tower.map.height(s)
	game.player.position = Map.polar(s, r, y)
	game.player.fall_from = y
	game.player.yaw = atan2(-cos(s), sin(s)) + look
	game.player.pitch = pitch
	for t in game.triggers():
		game.fired[t[1]] = true
	game.fired["primeiro"] = true
	game.hud.banner_t = 0.0
	game.time = 5.0

func shoot(name: String, seconds := 0.6) -> void:
	sim(seconds)
	game.hud.banner_t = 0.0
	game.hud.hurt = 0.0
	await frames(5)
	await snap(name)

func foe(kind: String, ahead: float, side := 0.0):
	var p = game.player
	var f: Vector3 = p.forward()
	var right := Vector3(-f.z, 0, f.x)
	var e = game.spawn(kind, p.position + f * ahead + right * side)
	if e != null:
		e.speed = 0.0
		e.windup = 99.0
		for i in 40:
			e.step(1.0 / 30.0)
	return e

func run() -> void:
	game.save.quality = 3
	game.save.sound = false
	game.save.perks = {}
	game.apply_settings()
	await frames(5)
	var m
	if want("title"):
		game.title_scene.t = 3.0
		await frames(12)
		await snap("title")
	if want("tower"):
		scene(6.0, 4.6, 0.25, 0.12)
		game.player.position = Map.polar(6.0, 4.6, 0)
		await shoot("t1_terreo")
		scene(0.55 + 2.2, 5.5, 0.25, 0.1)
		await shoot("t2_escada")
		scene(0.55 + 2.2, 4.8, 1.3, 0.25)
		await shoot("t3_vao_cima")
		scene(0.55 + 4.6, 4.8, 1.4, -0.75)
		await shoot("t4_vao_baixo", 0.2)
		m = game
		scene(7.3, 5.0, 0.2, -0.05, "manivela")
		await shoot("t5_oficina")
		scene(13.3, 4.2, -0.35, -0.1, "bombear", 6.8)
		await shoot("t6_bombas")
		scene(18.4, 8.3, 0.0, -0.05, "galeria", 3.0)
		await shoot("t7_galeria")
		scene(23.6, 5.0, 0.2, 0.0, "corda", 8.0)
		await shoot("t8_relogio")
		scene(31.0, 5.0, 0.6, 0.0, "farol", 16.0)
		game.player.position = Map.polar(2.0, 4.5, game.tower.map.top_y)
		game.player.yaw = atan2(2.0 - 0.0, 0.0)
		game.player.yaw = atan2(sin(2.0), cos(2.0))
		await shoot("t9_lanterna")
	if want("foes"):
		scene(6.0, 4.6, 0.0, -0.18)
		game.player.position = Vector3(0, 0, 2.2)
		game.player.yaw = 0.0
		foe("drowned", 2.4, -0.6)
		foe("crab", 1.9, 0.9)
		await shoot("f1_terreo", 0.3)
		scene(7.4, 5.0, 0.0, -0.08, "manivela")
		foe("bell", 2.6, 0.0)
		await shoot("f2_sineiro", 0.3)
		scene(31.0, 5.0, 0.0, 0.02, "faroleiro", 14.0)
		game.player.position = Map.polar(0.5, 5.6, game.tower.map.top_y)
		game.player.yaw = atan2(sin(0.5), cos(0.5))
		foe("keeper", 3.6, 0.0)
		await shoot("f3_faroleiro", 0.3)
		scene(3.05, 4.8, 1.57, -0.5, "subir_oficina", 0.7)
		m = game.spawn_s("moray", 3.05)
		for i in 200:
			game.hp = game.max_hp
			game.step_play(1.0 / 30.0)
			if m.state == "peek" and m.st > 0.7:
				break
		game.hud.banner_t = 0.0
		await frames(5)
		await snap("f4_moreia")
		scene(7.4, 5.0, 0.0, -0.08, "manivela")
		var bell = foe("bell", 2.4, 0.0)
		bell.rotation.y += 0.9
		await shoot("f5_sineiro_lado", 0.3)
		scene(6.0, 4.6, 0.0, -0.15)
		game.player.position = Vector3(0, 0, 2.2)
		game.player.yaw = 0.0
		var d = foe("drowned", 1.9, 0.0)
		d.rotation.y += 0.7
		await shoot("f6_afogado_lado", 0.3)
	if want("act"):
		scene(6.0, 4.6, 0.0, -0.1)
		game.player.position = Vector3(0, 0, 2.2)
		game.player.yaw = 0.0
		foe("drowned", 1.6, 0.0)
		game.player.attack_down()
		await shoot("a1_carga", 0.5)
		game.player.attack_up()
		sim(0.14)
		await frames(4)
		await snap("a2_golpe")
		sim(1.0)
		game.player.kick_cd = 0.0
		game.player.kick()
		sim(0.15)
		await frames(4)
		await snap("a3_chute")
		scene(13.6, 4.0, 0.0, -0.2, "bombear", 6.0)
		var it: Dictionary = game.tower.interact("bomba")
		game.player.position = it["pos"]
		game.player.fall_from = it["pos"].y
		game.player.yaw = atan2(-it["pos"].x, -it["pos"].z)
		game.player.pitch = -0.25
		game.fired["bomba1"] = true
		game.hud.use_held = true
		await shoot("a4_bombear", 2.5)
		scene(6.0, 4.6, 0.0, 0.3)
		game.player.position = Map.polar(3.0, 2.0, 0)
		game.tower.water_y = 3.0
		game.player.yaw = atan2(sin(3.0), cos(3.0))
		await shoot("a5_nadando", 2.0)
	if want("menus"):
		game.show_title()
		game.ui.settings(game.ui.title)
		await frames(6)
		await snap("m_ajustes")
		game.save.parts = 90
		game.ui.shop(game.ui.title)
		await frames(6)
		await snap("m_oficina")
		scene(6.0, 4.6, 0.0)
		game._offer(0)
		await frames(6)
		await snap("m_cartas")
		scene(7.0, 5.0, 0.0)
		game._die("drown")
		await frames(6)
		await snap("m_morte")
	get_tree().quit()
