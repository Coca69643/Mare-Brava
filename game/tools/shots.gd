# Só para desenvolvimento: monta cenas e salva prints.  godot --path game -- --shot=all
extends Node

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

func sim(seconds: float) -> void:
	var t := 0.0
	while t < seconds and game.state == "play":
		game.step_play(1.0 / 30.0)
		t += 1.0 / 30.0

func want(n: String) -> bool:
	return which == "all" or which.split(",").has(n)

func floor_scene(n: int, kinds: Array) -> void:
	game.start_run()
	game.load_floor(n)
	game.set_process(false)
	game.wave = 99
	game.cleared = false
	var i := 0
	for k in kinds:
		var at := Vector3([-1.5, 1.6, 0.1, -3.0][i % 4], 0, [1.4, 1.2, -0.6, 0.0][i % 4])
		if k == "boss":
			at = Vector3(0, 0, 0.2)
		game.spawn_enemy(k, at)
		i += 1
	for e in game.enemies:
		e.body.position.y = 0.0
		e.begin("chase")
		e.speed = 0.0
		e.windup = 99.0
	game.hud.banner_t = 0.0
	for j in 10:
		game.step_play(1.0 / 30.0)
		game.level.flash = 0.0
	await frames(4)

func run() -> void:
	game.save.quality = 3
	game.save.sound = false
	game.apply_settings()
	await frames(5)
	if want("title"):
		game.title_scene.t = 3.0
		await frames(12)
		await snap("title")
	if want("floor"):
		await floor_scene(1, ["crab", "crab"])
		await snap("floor1")
		await floor_scene(2, ["eel", "crab"])
		game.player.yaw = 0.2
		sim(0.4)
		await frames(3)
		await snap("floor2")
		await floor_scene(3, ["diver", "crab"])
		await snap("floor3")
		await floor_scene(5, ["boss"])
		game.player.pitch = 0.08
		sim(0.2)
		await frames(3)
		await snap("boss")
	if want("swing"):
		await floor_scene(1, ["crab"])
		game.player.attack_down()
		sim(0.6)
		await frames(2)
		await snap("charge")
		game.player.attack_up()
		sim(0.14)
		await frames(2)
		await snap("slam")
	if want("door"):
		await floor_scene(4, [])
		game.player.position = Vector3(0, 0, -3.5)
		game.wave = 99
		sim(1.6)
		await get_tree().create_timer(1.5).timeout
		await snap("door")
	if want("perf"):
		for q in [1, 2, 3]:
			game.save.quality = q
			await floor_scene(4, ["crab", "eel", "diver", "crab"])
			for j in 3:
				game.step_play(1.0 / 30.0)
				await get_tree().process_frame
			game.step_play(1.0 / 30.0)
			await snap("perf%d" % q)
		game.save.quality = 3
	if want("auto"):
		await autoplay(true)
		await autoplay(false)
	if want("cards"):
		game.start_run()
		game.offer_cards()
		await frames(6)
		await snap("cards")
	if want("menus"):
		game.show_title()
		game.ui.settings(game.ui.title)
		await frames(6)
		await snap("settings")
		game.ui.shop()
		await frames(6)
		await snap("shop")
		game.ui.end(false, 3, 12, 27)
		await frames(6)
		await snap("dead")
	get_tree().quit()

# Robô que joga a subida inteira. god=true não morre (para achar erros em todos os andares).
func autoplay(god: bool) -> void:
	game.set_process(false)
	game.start_run()
	var dt := 1.0 / 30.0
	var t := 0.0
	var floor_t := 0.0
	var n := 0
	var last_floor := 1
	var hp_in: float = game.hp
	while t < 900.0:
		if game.state == "cards":
			print("  andar ", last_floor, " limpo em ", snappedf(floor_t, 0.1), "s, vida ", ceili(game.hp), "/", game.max_hp)
			var opts: Array = game.ups.keys()
			game.pick(["remo", "folego", "anzol", "couro", "sede"][(last_floor - 1) % 5])
			last_floor = game.floor_n
			floor_t = 0.0
			await get_tree().process_frame
			continue
		if game.state != "play":
			break
		var p = game.player
		var best = null
		var bd := 1e9
		for e in game.enemies:
			if e.state != "dead":
				var d: float = e.position.distance_to(p.position) - e.radius
				if d < bd:
					bd = d
					best = e
		game.hud.move = Vector2.ZERO
		p.holding = false
		if best != null:
			var to: Vector3 = best.position - p.position
			p.yaw = lerp_angle(p.yaw, atan2(-to.x, -to.z), 0.3)
			if bd > 1.8:
				game.hud.move = Vector2(0, -1)
				if p.hook_cd <= 0.0 and bd < 9.0:
					p.hook()
			if best.state == "windup" and best.st > best.windup * 0.6 and bd < 2.5:
				p.dodge()
			if bd < 2.1:
				p.holding = n % 40 < 24
				if not p.holding and p.act == "charge":
					p.attack_up()
		elif game.cleared and game.level.door_open:
			p.position = p.position.move_toward(game.level.exit_pos, 4.0 * dt)
		if god:
			game.hp = game.max_hp
		game.step_play(dt)
		t += dt
		floor_t += dt
		n += 1
		if n % 15 == 0:
			await get_tree().process_frame
	var left := []
	for e in game.enemies:
		if e.state != "dead":
			left.append("%s %d" % [e.title, ceili(e.hp)])
	print("robô (", "imortal" if god else "normal", "): estado=", game.state, " andar=", game.floor_n, " tempo=", snappedf(t, 1.0), "s abates=", game.kills, " conchas=", game.run_shells, " vida=", ceili(game.hp), " vivos=", left)
