# Fluxo do jogo: abertura, subida, melhorias, morte e vitória.
extends Node

const Level = preload("res://scripts/level.gd")
const Player = preload("res://scripts/player.gd")
const Creatures = preload("res://scripts/creatures.gd")
const Title = preload("res://scripts/title.gd")
const Hud = preload("res://scripts/hud.gd")
const Ui = preload("res://scripts/ui.gd")
const Sfx = preload("res://scripts/sfx.gd")
const SAVE := "user://marebrava.cfg"

# id: [nome, descrição, máximo]
const UPS := {
	"remo": ["Remo de ipê", "O remo causa 25% mais dano.", 3],
	"folego": ["Fôlego de mergulhador", "Mais 25 de vida máxima e cura 35.", 3],
	"anzol": ["Anzol farpado", "O arpão recarrega bem mais rápido.", 2],
	"botas": ["Botas de borracha", "A água não te deixa lento.", 1],
	"couro": ["Casaco de couro", "Você recebe 18% menos dano.", 2],
	"lampiao": ["Calha aberta", "A maré sobe bem mais devagar.", 2],
	"pe": ["Pé ligeiro", "A esquiva recarrega mais rápido.", 2],
	"mare": ["Maré a favor", "Com água no chão, 35% mais dano.", 2],
	"sede": ["Sede de mar", "Cura 6 a cada criatura vencida.", 2],
	"ressaca": ["Golpe de ressaca", "O golpe pesado acerta em toda a volta.", 1],
	"duplo": ["Duas pontas", "O arpão fere também um segundo inimigo.", 1],
}
const PERKS := {
	"casco": ["Casco grosso", "+10 de vida", [20, 45, 80]],
	"calafeto": ["Calafetagem", "maré 10% mais lenta", [25, 50, 90]],
	"gancho": ["Gancho afiado", "arpão mais forte", [20, 45, 80]],
}
const WAVES := [
	[["crab", "crab"], ["crab", "crab", "crab"], ["eel", "crab", "crab"]],
	[["crab", "crab", "crab"], ["eel", "eel", "crab"], ["crab", "crab", "eel", "eel"]],
	[["diver", "crab"], ["eel", "eel", "crab", "crab"], ["diver", "diver", "crab"]],
	[["eel", "eel", "crab", "crab"], ["diver", "diver", "eel"], ["crab", "crab", "crab", "diver"], ["eel", "eel", "diver"]],
	[["boss"]],
]
const HINTS := ["Segure o remo para um golpe pesado", "O arpão puxa quem está longe"]

class Save:
	var shells := 0
	var perks := {}
	var quality := 0
	var sens := 1.0
	var sound := true
	var vib := true
	var lefty := false
	var fps := false
	var best := 0
	var wins := 0

var save := Save.new()
var state := "title"
var world: Node3D
var level
var player
var title_scene
var hud
var ui
var sfx
var env: Environment
var enemies: Array = []
var floor_n := 1
var wave := 0
var wave_wait := 0.0
var cleared := false
var clear_t := 0.0
var floor_time := 0.0
var warned := false
var hp := 100.0
var max_hp := 100.0
var ups := {}
var run_shells := 0
var kills := 0
var shake_amt := 0.0
var auto_level := 1
var fps_time := 0.0
var fps_frames := 0
var fps_label: Label
var back_to := "title"

func _ready() -> void:
	load_save()
	DisplayServer.screen_set_keep_on(true)
	sfx = Sfx.new()
	add_child(sfx)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.018, 0.038, 0.062)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.4, 0.58)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.075, 0.11)
	env.fog_density = 0.012
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	we.environment = env
	add_child(we)
	world = Node3D.new()
	add_child(world)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)
	ui = Ui.new()
	ui.game = self
	layer.add_child(ui)
	fps_label = Label.new()
	fps_label.position = Vector2(16, 92)
	fps_label.add_theme_font_size_override("font_size", 18)
	layer.add_child(fps_label)
	get_viewport().size_changed.connect(apply_quality)
	apply_settings()
	show_title()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			var s = load("res://tools/shots.gd").new()
			s.game = self
			s.which = a.substr(7)
			add_child(s)

# ---------- salvar e ajustes ----------
func load_save() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return
	for k in ["shells", "perks", "quality", "sens", "sound", "vib", "lefty", "fps", "best", "wins"]:
		save.set(k, c.get_value("s", k, save.get(k)))

func write_save() -> void:
	var c := ConfigFile.new()
	for k in ["shells", "perks", "quality", "sens", "sound", "vib", "lefty", "fps", "best", "wins"]:
		c.set_value("s", k, save.get(k))
	c.save(SAVE)

func opt(k: String):
	return save.get(k)

func up(id: String) -> int:
	return ups.get(id, 0)

func perk(id: String) -> int:
	return save.perks.get(id, 0)

func apply_settings() -> void:
	sfx.enabled = save.sound
	fps_label.visible = save.fps
	apply_quality()
	write_save()

func quality_level() -> int:
	return auto_level if save.quality == 0 else save.quality - 1

# Renderiza o 3D numa altura fixa por nível, qualquer que seja a tela.
func apply_quality() -> void:
	var q := quality_level()
	var vp := get_viewport()
	var h := float(maxi(1, DisplayServer.window_get_size().y))
	var target: float = [540.0, 720.0, 1080.0][q]
	vp.scaling_3d_scale = clampf(target / h, 0.4, 1.0)
	vp.msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	env.glow_enabled = q == 2
	if level:
		level.set_shadows(q)

func vibrate(ms: int) -> void:
	if save.vib and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)

func shake(a: float) -> void:
	shake_amt = minf(1.0, shake_amt + a)

func shake_now() -> float:
	return shake_amt * shake_amt

# ---------- telas ----------
func _clear_world() -> void:
	enemies.clear()
	for c in world.get_children():
		c.visible = false
		c.queue_free()
	level = null
	player = null
	title_scene = null

func show_title() -> void:
	_clear_world()
	state = "title"
	back_to = "title"
	hud.visible = false
	hud.reset()
	title_scene = Title.new()
	world.add_child(title_scene)
	title_scene.build(sfx)
	sfx.loop("loop_storm", -8.0)
	sfx.loop("loop_fight", -60.0)
	ui.title()

func start_run() -> void:
	floor_n = 1
	ups = {}
	max_hp = 100.0 + 10.0 * perk("casco")
	hp = max_hp
	run_shells = 0
	kills = 0
	load_floor(1)

func load_floor(n: int) -> void:
	_clear_world()
	floor_n = n
	level = Level.new()
	world.add_child(level)
	level.build(n, sfx)
	player = Player.new()
	world.add_child(player)
	player.setup(self)
	player.position = Vector3(0, 0, 5.6)
	hud.reset()
	hud.visible = true
	ui.clear()
	state = "play"
	back_to = "play"
	wave = 0
	wave_wait = 1.4
	cleared = false
	clear_t = 0.0
	floor_time = 0.0
	warned = false
	save.best = maxi(save.best, n)
	apply_quality()
	sfx.loop("loop_storm", -14.0)
	sfx.loop("loop_fight", -11.0)
	if n == 1:
		hud.say("Limpe o andar para abrir a porta", 3.2)
	elif n == 5:
		hud.say("O Faroleiro espera", 3.0)
	else:
		hud.say("%dº andar" % n, 2.0)

func spawn_enemy(kind: String, at = null):
	var e
	match kind:
		"crab":
			e = Creatures.Crab.new()
		"eel":
			e = Creatures.Eel.new()
		"diver":
			e = Creatures.Diver.new()
		_:
			e = Creatures.Boss.new()
	world.add_child(e)
	var pos := Vector3.ZERO
	if at != null:
		pos = at
	elif kind == "boss":
		pos = Vector3(0, 0, -3.5)
	else:
		for i in 30:
			var a := randf() * TAU
			pos = Vector3(sin(a), 0, cos(a)) * randf_range(2.5, 6.6)
			pos = level.collide(pos, 0.9)
			var ahead: Vector3 = (pos - player.position).normalized()
			if pos.distance_to(player.position) > 5.0 and (i > 20 or ahead.dot(player.forward()) > 0.3):
				break
	e.position = pos
	e.setup(self)
	e.max_hp = e.hp
	e.rotation.y = atan2(player.position.x - pos.x, player.position.z - pos.z)
	enemies.append(e)
	sfx.play("splash", -8.0, 0.2)
	return e

func summon_crabs() -> void:
	hud.say("A maré traz reforços", 2.0)
	spawn_enemy("crab", level.collide(Vector3(-4.5, 0, -2), 0.8))
	spawn_enemy("crab", level.collide(Vector3(4.5, 0, -2), 0.8))

func fx_hit(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = 0.022
	m.height = 0.044
	m.radial_segments = 4
	m.rings = 2
	m.material = preload("res://scripts/kit.gd").glow(Color(1.0, 0.72, 0.4), 1.5)
	p.mesh = m
	p.one_shot = true
	p.amount = 10 if quality_level() == 0 else 18
	p.lifetime = 0.4
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -9, 0)
	world.add_child(p)
	p.position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

func damage_player(amount: float, _from: Vector3) -> void:
	if state != "play" or player.inv_t > 0.0:
		return
	hp -= amount * (1.0 - 0.18 * up("couro"))
	player.inv_t = 0.45
	hud.hurt = 0.8
	shake(0.55)
	vibrate(90)
	sfx.play("hurt", -2.0, 0.1)
	if hp <= 0.0:
		_die()

func on_enemy_dead(e) -> void:
	kills += 1
	run_shells += e.shells
	sfx.play("shell", -10.0, 0.1)
	if up("sede") > 0:
		hp = minf(max_hp, hp + 6.0 * up("sede"))
	if e.title == "O Faroleiro Afogado":
		for o in enemies:
			if o != e and o.state != "dead":
				o.begin("dead")
		shake(0.9)

func _bank() -> void:
	save.shells += run_shells
	write_save()

func _die() -> void:
	hp = 0.0
	state = "dead"
	hud.visible = false
	hud.reset()
	_bank()
	sfx.loop("loop_fight", -60.0)
	ui.end(false, floor_n, kills, run_shells)

func _win() -> void:
	state = "win"
	save.wins += 1
	hud.visible = false
	hud.reset()
	run_shells += 30
	_bank()
	sfx.loop("loop_fight", -60.0)
	ui.end(true, floor_n, kills, run_shells)

func offer_cards() -> void:
	state = "cards"
	hud.visible = false
	hud.reset()
	var pool := []
	for id in UPS:
		if up(id) < UPS[id][2]:
			pool.append(id)
	pool.shuffle()
	var opts := []
	for id in pool.slice(0, 3):
		opts.append([id, UPS[id][0], UPS[id][1], up(id)])
	ui.cards(opts)

func pick(id: String) -> void:
	if state != "cards":
		return
	ups[id] = up(id) + 1
	if id == "folego":
		max_hp += 25.0
		hp = minf(max_hp, hp + 35.0)
	load_floor(floor_n + 1)

func buy(id: String) -> void:
	var lv := perk(id)
	var costs: Array = PERKS[id][2]
	if lv < costs.size() and save.shells >= costs[lv]:
		save.shells -= costs[lv]
		save.perks[id] = lv + 1
		write_save()
		sfx.play("shell")
	ui.shop()

func back_from_shop() -> void:
	if state == "title":
		ui.title()
	else:
		ui.end(state == "win", floor_n, kills, run_shells)

func pause() -> void:
	if state != "play":
		return
	state = "pause"
	hud.reset()
	ui.pause_menu()

func resume() -> void:
	ui.clear()
	state = "play"

func _notification(what: int) -> void:
	if ui == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if state == "play" and OS.has_feature("mobile"):
			pause()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		match state:
			"play":
				pause()
			"pause":
				resume()
			"title":
				get_tree().quit()
			"dead", "win":
				show_title()

# ---------- laço principal ----------
func tide_ratio() -> float:
	if level == null:
		return 0.0
	return clampf((level.water_y + 0.15) / 0.85, 0.0, 1.0)

# direção na tela do inimigo mais próximo que está fora de vista
func offscreen_hint() -> Vector2:
	var best = null
	var bd := 1e9
	for e in enemies:
		if e.state == "dead":
			continue
		var to: Vector3 = e.position - player.position
		if absf(player.forward().signed_angle_to(Vector3(to.x, 0, to.z), Vector3.UP)) < 0.8:
			return Vector2.ZERO
		if to.length() < bd:
			bd = to.length()
			best = to
	if best == null:
		if cleared and level.door_open:
			best = level.exit_pos - player.position
			if absf(player.forward().signed_angle_to(Vector3(best.x, 0, best.z), Vector3.UP)) < 0.7:
				return Vector2.ZERO
		else:
			return Vector2.ZERO
	var ang: float = player.forward().signed_angle_to(Vector3(best.x, 0, best.z), Vector3.UP)
	return Vector2(-sin(ang), -cos(ang))

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if save.fps:
		fps_label.text = "%d fps  %d desenhos" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	if title_scene:
		title_scene.step(delta)
	if state == "play":
		step_play(delta)
		_auto_quality(delta)

func step_play(delta: float) -> void:
	shake_amt = maxf(0.0, shake_amt - delta * 2.2)
	level.step(delta)
	player.step(delta)
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			enemies.erase(e)
		else:
			e.step(delta)
	if state != "play":
		return
	var alive := 0
	for e in enemies:
		if e.state != "dead":
			alive += 1
	var waves: Array = WAVES[floor_n - 1]
	if wave < waves.size() and alive <= (1 if wave > 0 else 0):
		wave_wait -= delta
		if wave_wait <= 0.0:
			for k in waves[wave]:
				spawn_enemy(k)
			if floor_n == 1 and wave > 0:
				hud.say(HINTS[wave - 1], 3.2)
			wave += 1
			wave_wait = 1.0
	elif wave >= waves.size() and alive == 0 and not cleared:
		cleared = true
		if floor_n < 5:
			level.open_door()
			hp = minf(max_hp, hp + 20.0)
			hud.say("A porta abriu", 2.4)
		else:
			hud.say("O farol é seu", 3.0)
			sfx.play("door")
	# maré
	if not cleared:
		floor_time += delta
		var total := (150.0 if floor_n == 5 else 85.0) * (1.0 + 0.4 * up("lampiao")) * (1.0 + 0.1 * perk("calafeto"))
		level.water_y = lerpf(-0.15, 0.7, clampf(floor_time / total, 0.0, 1.0))
	else:
		level.water_y = move_toward(level.water_y, -0.15, delta * 0.35)
		clear_t += delta
		if floor_n == 5 and clear_t > 3.0:
			_win()
			return
		if level.door_open and player.position.distance_to(level.exit_pos) < 1.35:
			offer_cards()
			return
	level.water.position.y = level.water_y
	if level.water_y > 0.55:
		if not warned:
			warned = true
			hud.say("A maré está alta!", 2.2)
		hp -= 2.5 * delta
		if hp <= 0.0:
			_die()

# Modo automático: baixa ou sobe o nível conforme os quadros por segundo.
func _auto_quality(delta: float) -> void:
	if save.quality != 0:
		return
	fps_time += delta
	fps_frames += 1
	if fps_time < 4.0:
		return
	var fps := fps_frames / fps_time
	fps_time = 0.0
	fps_frames = 0
	if fps < 42.0 and auto_level > 0:
		auto_level -= 1
		apply_quality()
	elif fps > 58.0 and auto_level < 2 and floor_time < 9.0:
		auto_level += 1
		apply_quality()
