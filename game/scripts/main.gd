# Fluxo do jogo: abertura, a subida da torre (objetivos, maré, encontros), morte e vitória.
extends Node

const Tower = preload("res://scripts/tower.gd")
const Map = preload("res://scripts/tower_map.gd")
const Player = preload("res://scripts/player.gd")
const Foes = preload("res://scripts/foes.gd")
const Title = preload("res://scripts/title.gd")
const Hud = preload("res://scripts/hud.gd")
const Ui = preload("res://scripts/ui.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Kit = preload("res://scripts/kit.gd")
const SAVE := "user://marebrava.cfg"
const VERSION := "1.1.0 (teste)"
const RISE := 0.032          # metros por segundo que a água sobe
const CALM := 25.0           # segundos de folga no começo

const GOALS := {
	"subir_oficina": "Suba até a oficina",
	"manivela": "Pegue a manivela na bancada",
	"grade": "Gire a manivela na roda da grade",
	"subir_bombas": "Suba até a casa das bombas",
	"bombear": "Bombeie a água para fora",
	"galeria": "Atravesse a galeria, por fora da torre",
	"subir_relogio": "Suba até o relógio",
	"corda": "Dê corda no relógio da lente",
	"subir_topo": "Suba até a lanterna",
	"faroleiro": "Derrube o Faroleiro",
	"farol": "Acenda o farol",
}
# melhorias de uma subida: id: [nome, texto, máximo]
const UPS := {
	"remo": ["Remo de ipê", "O remo causa 25% mais dano.", 3],
	"folego": ["Sangue de pescador", "Mais 25 de vida máxima e recupera 35.", 3],
	"pulmao": ["Mergulho sem pressa", "Seu fôlego debaixo d'água dura o dobro.", 1],
	"botas": ["Botas de borracha", "A água não te deixa lento.", 1],
	"couro": ["Casaco encerado", "Você recebe 18% menos dano.", 2],
	"bota": ["Canela de ferro", "O chute volta mais rápido.", 2],
	"mare": ["Maré a favor", "Molhado, você bate 35% mais forte.", 1],
	"sede": ["Sede de mar", "Recupera 5 de vida a cada criatura vencida.", 2],
	"ressaca": ["Golpe de ressaca", "O golpe pesado acerta em toda a volta.", 1],
}
# oficina (fica para sempre): id: [nome, texto, preços]
const SHOP := {
	"remo": ["Remo reforçado", "o remo bate 20% mais forte", [15, 35, 70]],
	"casaco": ["Casaco de oleado", "+20 de vida máxima", [12, 30, 60]],
	"botina": ["Botina ferrada", "o chute empurra mais longe", [20, 45]],
	"lampiao": ["Lampião de carbureto", "ilumina bem mais longe", [18]],
	"valvula": ["Válvula consertada", "a água sobe 14% mais devagar", [25, 60]],
	"guincho": ["Guincho de carga", "começar a subida já nas bombas", [80]],
}
const PAGES := [
	["Diário do faroleiro, 3 de junho", "A manivela da grade fica na oficina. Não deixo mais na porta: o que volta da água aprendeu a girar."],
	["Diário do faroleiro, 19 de julho", "As bombas ainda obedecem a quem tem braço. O barulho chama o Tonho, que agora anda com o sino nas costas."],
	["Diário do faroleiro, última página", "Três voltas de corda e a lente gira. Se a luz ficar apagada, o próximo navio vai para as pedras. Eu já não consigo subir."],
]

class Save:
	var parts := 0
	var perks := {}
	var quality := 0
	var sens := 1.0
	var sound := true
	var vib := true
	var lefty := false
	var fps := false
	var best := 0
	var wins := 0
	var pumps := false     # já chegou a esvaziar as bombas (libera o guincho)

const KEYS := ["parts", "perks", "quality", "sens", "sound", "vib", "lefty", "fps", "best", "wins", "pumps"]

var save := Save.new()
var state := "title"
var world: Node3D
var tower
var player
var title_scene
var hud
var ui
var sfx
var env: Environment
var enemies: Array = []
var stage := ""
var time := 0.0
var max_s := 0.0
var fired := {}
var hp := 100.0
var max_hp := 100.0
var ups := {}
var run_parts := 0
var kills := 0
var wound := 0              # voltas de corda dadas
var drain := 0.0            # quanto de água as bombas ainda vão tirar
var surge := -10.0          # até onde uma onda está empurrando a água
var using := false          # está segurando o botão de ação em algo
var current: Dictionary = {}
var fires: Array = []
var warned := false
var beat := 0.0
var horn_t := 20.0
var end_t := 0.0
var shake_amt := 0.0
var auto_level := 1
var fps_time := 0.0
var fps_frames := 0
var fps_label: Label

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
	env.fog_density = 0.01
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
	fps_label.position = Vector2(16, 100)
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
	for k in KEYS:
		save.set(k, c.get_value("s", k, save.get(k)))
	if not c.has_section_key("s", "parts"):
		save.parts = c.get_value("s", "shells", 0)   # conchas da v1.0.3 viram peças

func write_save() -> void:
	var c := ConfigFile.new()
	for k in KEYS:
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
	fires.clear()
	current = {}
	using = false
	for c in world.get_children():
		c.visible = false
		c.queue_free()
	tower = null
	player = null
	title_scene = null

func show_title() -> void:
	_clear_world()
	state = "title"
	hud.visible = false
	hud.reset()
	_fog(false)
	title_scene = Title.new()
	world.add_child(title_scene)
	title_scene.build(sfx)
	sfx.loop("loop_storm", -8.0)
	sfx.loop("loop_fight", -60.0)
	ui.title()

static func yaw_along(a: float) -> float:
	return atan2(-cos(a), sin(a))

func start_run(from_pumps := false) -> void:
	_clear_world()
	tower = Tower.new()
	world.add_child(tower)
	tower.build(self, sfx)
	player = Player.new()
	world.add_child(player)
	player.setup(self)
	ups = {}
	max_hp = 100.0 + 20.0 * perk("casaco")
	hp = max_hp
	run_parts = 0
	kills = 0
	time = 0.0
	wound = 0
	drain = 0.0
	surge = -10.0
	warned = false
	horn_t = 20.0
	fired = {}
	shake_amt = 0.0
	if from_pumps:
		max_s = tower.map.marks["bombas"] - 0.3
		tower.open_gate("oficina")
		tower.water_y = 3.0
		player.position = tower.map.point_of(max_s)
		player.yaw = yaw_along(max_s)
		stage = "subir_bombas"
		for t in triggers():
			if t[0] <= max_s:
				fired[t[1]] = true
		time = CALM - 8.0
	else:
		max_s = 0.0
		player.position = Map.polar(6.0, 4.7)
		player.yaw = yaw_along(6.0)
		stage = "subir_oficina"
	player.fall_from = player.position.y
	hud.reset()
	hud.visible = true
	ui.clear()
	state = "play"
	apply_quality()
	sfx.loop("loop_storm", -14.0)
	sfx.loop("loop_fight", -11.0)
	hud.say("Um navio vem vindo. Acenda o farol.", 3.6)
	sfx.play("horn", -8.0)

# ---------- encontros ----------
# [até onde o jogador precisa subir, nome, [[inimigo, s, faixa], ...], dica]
func triggers() -> Array:
	var m: Dictionary = tower.map.marks
	var s1: float = m["subida1"]
	var of: float = m["oficina"]
	var s2: float = m["subida2"]
	var gl: float = m["galeria"]
	var s4: float = m["subida4"]
	var ul: float = m["ultimo"]
	return [
		[s1 + 0.7, "a", [["crab", s1 + 2.4, 5.5]], "O chute empurra, derruba e joga no vão"],
		[s1 + 2.6, "b", [["drowned", s1 + 4.2, 5.4]], ""],
		[s1 + 3.9, "c", [["crab", s1 + 5.3, 5.0], ["crab", s1 + 5.8, 6.0]], "Chute um caranguejo escada abaixo"],
		[of + 0.1, "d", [["drowned", of + 1.15, 3.4], ["moray", of, 0.0]], ""],
		[s2 + 0.3, "e", [["crab", s2 + 1.7, 5.6]], "Pule o trecho desabado"],
		[s2 + 1.9, "f", [["drowned", s2 + 3.5, 5.4], ["crab", s2 + 4.2, 5.8]], ""],
		[s2 + 3.4, "g", [["drowned", s2 + 4.5, 5.2]], ""],
		[m["porta1"], "h", [["crab", gl + 0.9, Map.GAL], ["crab", gl + 1.5, Map.GAL]], "Vento forte. Cuidado lá fora."],
		[gl + 0.4, "i", [["drowned", gl + 1.9, Map.GAL]], ""],
		[s4 + 0.2, "j", [["crab", s4 + 1.6, 5.6], ["drowned", s4 + 2.3, 5.2], ["moray", s4, 0.0]], ""],
		[ul + 0.4, "k", [["drowned", ul + 2.3, 5.4], ["crab", ul + 2.7, 5.8]], "Pule o trecho desabado"],
		[ul + 2.4, "l", [["drowned", ul + 4.0, 5.4], ["crab", ul + 4.4, 5.0], ["crab", ul + 4.6, 6.0]], ""],
	]

func spawn(kind: String, pos: Vector3):
	var alive := 0
	for e in enemies:
		if e.state != "dead":
			alive += 1
			if kind == "moray" and e.kind == "moray":
				return null
	if kind != "moray" and kind != "keeper" and (alive >= 7 or pos.y < tower.water_y - 0.4):
		return null
	var e = Foes.make(kind)
	world.add_child(e)
	e.setup(self, pos)
	e.rotation.y = atan2(player.position.x - pos.x, player.position.z - pos.z)
	enemies.append(e)
	return e

func spawn_s(kind: String, s: float, lane := Map.MID):
	if kind == "moray":
		return spawn(kind, Map.polar(s, 1.6, tower.water_y - 1.6))
	var p: Vector3 = tower.map.point_of(s, lane)
	if p.distance_to(player.position) < 2.6:
		p = tower.map.point_of(s + 0.55, lane)
	return spawn(kind, p)

func bell_call(e) -> void:
	var s: float = tower.map.s_of(e.position)
	spawn_s("crab", s - 0.7)
	spawn_s("crab", s + 0.5)
	hud.say("O sino chamou o que estava na água", 2.4)

func keeper_calls(phase: int) -> void:
	var a := fposmod(tower.map.s_end, TAU)
	var y: float = tower.map.top_y
	hud.say("A torre inteira treme" if phase == 3 else "Ele chama os afogados", 2.4)
	spawn("crab", Map.polar(a + 1.2, 4.6, y))
	spawn("crab" if phase == 2 else "drowned", Map.polar(a + 3.6, 3.4, y))

# ---------- objetivos ----------
func set_stage(next: String) -> void:
	stage = next
	hud.goal_t = 3.0
	# ondas arrombam a parede nos momentos decisivos: as bombas e o relógio passam a valer a pena
	if next == "bombear":
		_wave(tower.map.marks["bombas"], 2.2)
	elif next == "corda":
		_wave(tower.map.marks["relogio"], 4.0)
	elif next == "faroleiro":
		_wave(tower.map.marks["ultimo_fim"], 2.4)

func _wave(s: float, below: float) -> void:
	surge = tower.map.height(minf(s, tower.map.s_end - 0.01)) - below
	if surge > tower.water_y + 0.5:
		sfx.play("thunder", -2.0, 0.1)
		sfx.play("splash", 2.0, 0.1)
		shake(0.7)
		vibrate(160)

func can_reach(p: Vector3) -> bool:
	var s: float = tower.map.s_of(p)
	for g in tower.map.gates:
		if not g["open"] and s > g["s"]:
			return false
	return true

func _progress() -> void:
	var map = tower.map
	if player.state != "move" or not (player.on_ground or player.swim):
		return
	var s: float = map.s_of(player.position)
	if s > max_s:
		max_s = s
		save.best = maxi(save.best, int(player.position.y))
	for t in triggers():
		if not fired.has(t[1]) and max_s >= t[0]:
			fired[t[1]] = true
			for e in t[2]:
				spawn_s(e[0], e[1], e[2])
			if t[3] != "":
				hud.say(t[3], 3.0)
	if not fired.has("primeiro") and time > 7.0 and max_s < map.marks["subida1"] + 0.6:
		fired["primeiro"] = true
		spawn("crab", Map.polar(2.9, 3.0))
		spawn("crab", Map.polar(3.6, 2.4))
		hud.say("Segure o botão do remo para um golpe forte", 3.2)
	match stage:
		"subir_oficina":
			if s >= map.marks["oficina"] + 0.05:
				set_stage("manivela")
		"subir_bombas":
			if s >= map.marks["bombas"] + 0.15:
				set_stage("bombear")
				hud.say("Uma onda arrombou a parede! Use a bomba.", 3.4)
		"galeria":
			if s >= map.marks["porta2_fim"]:
				set_stage("subir_relogio")
		"subir_relogio":
			if s >= map.marks["relogio"] + 0.05:
				set_stage("corda")
		"subir_topo":
			if s > map.s_end:
				set_stage("faroleiro")
				var a := fposmod(map.s_end, TAU)
				spawn("keeper", Map.polar(a + 2.3, 3.2, map.top_y))
				hud.say("O Faroleiro", 3.0)

func _use_ok(id: String) -> bool:
	return {"manivela": "manivela", "grade1": "grade", "bomba": "bombear", "relogio": "corda", "farol": "farol"}[id] == stage

func _interaction(delta: float) -> void:
	current = {}
	using = false
	for it in tower.interacts:
		if not _use_ok(it["id"]):
			continue
		var d := Vector2(player.position.x - it["pos"].x, player.position.z - it["pos"].z).length()
		if d < it["reach"] and absf(player.position.y - it["pos"].y) < 1.3:
			current = it
			break
	if current.is_empty() or not hud.use_held or player.state != "move":
		return
	if current["hold"] <= 0.0:
		hud.use_held = false
		_complete(current)
		return
	using = true
	current["progress"] = minf(1.0, current["progress"] + delta / current["hold"])
	beat -= delta
	match current["id"]:
		"bomba":
			tower.pump_arm.rotation.z = sin(time * 6.5) * 0.35
			if beat <= 0.0:
				beat = 0.85
				sfx.play("pump", 0.0, 0.05)
				vibrate(15)
			var p: float = current["progress"]
			if not fired.has("bomba1"):
				fired["bomba1"] = true
				var bo: float = tower.map.marks["bombas"]
				spawn_s("bell", bo + 1.3, 3.4)
				spawn_s("crab", bo - 0.9)
			elif p > 0.4 and not fired.has("bomba2"):
				fired["bomba2"] = true
				spawn_s("drowned", tower.map.marks["bombas"] - 1.2)
			elif p > 0.72 and not fired.has("bomba3"):
				fired["bomba3"] = true
				spawn_s("crab", tower.map.marks["bombas"] - 0.8, 5.0)
				spawn_s("crab", tower.map.marks["bombas"] - 1.1, 6.2)
		"grade1":
			current["node"].rotation.z += delta * 4.0
			if beat <= 0.0:
				beat = 0.4
				sfx.play("ratchet", -4.0, 0.1)
		"relogio":
			for i in tower.gears.size():
				tower.gears[i][0].rotation.z += delta * 2.4 * tower.gears[i][1] * (1.0 if i % 2 == 0 else -1.0)
			if beat <= 0.0:
				beat = 0.45
				sfx.play("ratchet", -2.0, 0.1)
		"farol":
			if beat <= 0.0:
				beat = 0.5
				sfx.play("ratchet", -6.0, 0.2)
	if current["progress"] >= 1.0:
		_complete(current)

func _complete(it: Dictionary) -> void:
	var map = tower.map
	hud.use_held = false
	using = false
	match it["id"]:
		"manivela":
			it["node"].visible = false
			sfx.play("shell")
			set_stage("grade")
			hud.say("Você está com a manivela", 2.4)
			# alguém sobe atrás, e alguém espera do outro lado das barras
			var s: float = map.s_of(player.position)
			spawn_s("crab", s - 1.5)
			spawn_s("crab", s - 1.9, 6.2)
			spawn_s("drowned", map.marks["subida2"] + 0.55)
		"grade1":
			tower.open_gate("oficina")
			set_stage("subir_bombas")
			_offer(0)
		"bomba":
			drain = minf(6.0, tower.water_y + 0.35)
			surge = -10.0
			tower.open_gate("bombas")
			set_stage("galeria")
			save.pumps = true
			write_save()
			sfx.play("door")
			hud.say("A água está descendo", 2.6)
			_offer(1)
		"relogio":
			wound += 1
			it["progress"] = 0.0
			if wound < 3:
				hud.say("Corda %d de 3" % wound, 2.2)
				sfx.play("bell", -8.0)
				var re: float = map.marks["relogio"]
				if wound == 1:
					spawn_s("drowned", re - 1.0)
					spawn_s("crab", re - 1.5)
				else:
					spawn_s("moray", re, 0.0)
					spawn_s("crab", re - 0.9, 5.0)
					spawn_s("crab", re - 1.2, 6.2)
			else:
				tower.open_gate("relogio")
				tower.weight_target = 14.0
				set_stage("subir_topo")
				sfx.play("bell")
				hud.say("O relógio voltou a andar", 2.6)
				_offer(2)
		"farol":
			_start_ending()

func _offer(page: int) -> void:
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
	ui.cards(opts, PAGES[page][0], PAGES[page][1])

func pick(id: String) -> void:
	if state != "cards":
		return
	ups[id] = up(id) + 1
	if id == "folego":
		max_hp += 25.0
		hp = minf(max_hp, hp + 35.0)
	hp = minf(max_hp, hp + 20.0)   # um respiro enquanto lê
	ui.clear()
	hud.visible = true
	state = "play"

# ---------- dano ----------
func damage_player(amount: float, _from: Vector3, knock := Vector3.ZERO, cause := "") -> void:
	if state != "play" or (cause == "" and player.inv_t > 0.0):
		return
	amount *= 1.0 - 0.18 * up("couro")
	hp -= amount
	if cause == "":
		player.inv_t = 0.55
	if knock != Vector3.ZERO:
		player.push = knock
	if using and current.get("id", "") == "relogio":
		current["progress"] = maxf(0.0, current["progress"] - 0.25)
	hud.hurt = 0.85
	shake(0.5)
	vibrate(80)
	sfx.play("hurt", -2.0, 0.1)
	if hp <= 0.0:
		_die(cause)

func _wear(amount: float, cause: String) -> void:
	hp -= amount
	hud.hurt = maxf(hud.hurt, 0.4)
	if hp <= 0.0:
		_die(cause)

func drown(delta: float) -> void:
	if state == "play":
		_wear(14.0 * delta, "drown")

func on_foe_dead(e) -> void:
	kills += 1
	run_parts += e.parts_value
	sfx.play("shell", -12.0, 0.1)
	if up("sede") > 0:
		hp = minf(max_hp, hp + 5.0 * up("sede"))
	if e.kind == "keeper":
		shake(0.9)
		sfx.play("groan", 3.0)
		for o in enemies:
			if o != e and o.state != "dead":
				o.die(Vector3.ZERO)
		set_stage("farol")
		hud.say("O Faroleiro descansou. Acenda o farol.", 4.0)

func loot(pos: Vector3) -> void:
	var n := 1 + randi() % 3
	run_parts += n
	sfx.play("shell", -8.0, 0.2)
	if randf() < 0.35 and hp < max_hp:
		hp = minf(max_hp, hp + 18.0)
		hud.toast("+%d peças e bolacha de marinheiro: +18 de vida" % n)
	else:
		hud.toast("+%d peças" % n)
	fx_hit(pos + Vector3(0, 0.5, 0))

# ---------- efeitos ----------
func _burst(at: Vector3, color: Color, energy: float, amount: int, radius: float, speed: float, life: float) -> void:
	var p := CPUParticles3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 4
	m.rings = 2
	m.material = Kit.glow(color, energy)
	p.mesh = m
	p.one_shot = true
	p.amount = amount if quality_level() == 0 else amount * 2
	p.lifetime = life
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9, 0)
	world.add_child(p)
	p.position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

func fx_hit(at: Vector3) -> void:
	_burst(at, Color(1.0, 0.72, 0.4), 1.5, 8, 0.022, 4.0, 0.4)

func fx_splash(at: Vector3) -> void:
	_burst(at, Color(0.55, 0.75, 0.82), 0.35, 16, 0.04, 4.5, 0.7)
	sfx.play("splash", -7.0, 0.2)

# o Faroleiro arremessa lampiões; onde caem fica fogo por alguns segundos
func throw_fire(from: Vector3, to: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.14
	m.height = 0.34
	m.radial_segments = 8
	m.rings = 4
	m.material = Kit.glow(Color(1.0, 0.55, 0.15), 3.0)
	mi.mesh = m
	mi.position = from
	world.add_child(mi)
	var flight := 0.95
	var v := (to - from) / flight
	v.y = (to.y - from.y) / flight + 0.5 * 17.0 * flight
	fires.append({"node": mi, "vel": v, "floor": tower.map.top_y, "landed": false, "t": 0.0, "fx": null})
	sfx.play("swing", -4.0, 0.2)

func _fires(delta: float) -> void:
	for f in fires.duplicate():
		var node: MeshInstance3D = f["node"]
		if not f["landed"]:
			node.position += f["vel"] * delta
			f["vel"].y -= 17.0 * delta
			if f["vel"].y < 0.0 and node.position.y <= f["floor"] + 0.15:
				f["landed"] = true
				node.position.y = f["floor"] + 0.05
				node.scale = Vector3(1, 0.3, 1)
				var p := CPUParticles3D.new()
				var m := SphereMesh.new()
				m.radius = 0.07
				m.height = 0.2
				m.radial_segments = 5
				m.rings = 3
				m.material = Kit.glow(Color(1.0, 0.45, 0.1), 2.5)
				p.mesh = m
				p.amount = 28
				p.lifetime = 0.6
				p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
				p.emission_box_extents = Vector3(0.8, 0.05, 0.8)
				p.direction = Vector3.UP
				p.spread = 8.0
				p.initial_velocity_min = 0.5
				p.initial_velocity_max = 1.4
				p.gravity = Vector3(0, 1.5, 0)
				p.scale_amount_min = 0.5
				p.position = node.position
				world.add_child(p)
				f["fx"] = p
				sfx.play("crack", -4.0, 0.1)
			continue
		f["t"] += delta
		var d := Vector2(player.position.x - node.position.x, player.position.z - node.position.z).length()
		if d < 1.2 and player.position.y - f["floor"] < 0.5 and absf(player.position.y - f["floor"]) < 1.0:
			_wear(13.0 * delta * (1.0 - 0.18 * up("couro")), "fire")
			if state != "play":
				return
		if f["t"] > 4.5:
			node.queue_free()
			f["fx"].queue_free()
			fires.erase(f)

# ---------- fim ----------
func _bank() -> void:
	save.parts += run_parts
	write_save()

func _stats() -> Dictionary:
	return {"kills": kills, "parts": run_parts, "height": int(maxf(0.0, player.position.y)), "goal": GOALS.get(stage, ""), "time": int(time)}

func _die(cause: String) -> void:
	if state != "play":
		return
	hp = 0.0
	state = "dead"
	var stats := _stats()
	hud.visible = false
	hud.reset()
	_bank()
	sfx.loop("loop_fight", -60.0)
	ui.end(false, cause, stats)

func _start_ending() -> void:
	state = "ending"
	end_t = 0.0
	using = false
	current = {}
	hud.reset()
	hud.say("", 0.0)
	tower.light_up()
	player.oar.visible = false
	player.leg.visible = false
	sfx.play("bell")
	sfx.loop("loop_fight", -60.0)
	shake(0.4)

func _step_ending(delta: float) -> void:
	end_t += delta
	time += delta
	for e in enemies.duplicate():
		if is_instance_valid(e) and e.state == "dead":
			e.step(delta)
	tower.step(delta, player.cam.global_position)
	# leva o olhar até a janela de onde se vê o navio
	var spot := Map.polar(3.55, 5.6, tower.map.top_y)
	player.position = player.position.lerp(spot, minf(1.0, delta * 1.3))
	var d: Vector3 = tower.ship.position + Vector3(0, 4, 0) - player.cam.global_position
	player.yaw = lerp_angle(player.yaw, atan2(-d.x, -d.z), minf(1.0, delta * 1.5))
	player.pitch = lerpf(player.pitch, atan2(d.y, Vector2(d.x, d.z).length()) * 0.7, minf(1.0, delta * 1.5))
	player.cam.rotation = Vector3(player.pitch, player.yaw, 0)
	if end_t > 3.0 and not fired.has("fim1"):
		fired["fim1"] = true
		sfx.play("horn", 2.0)
	if end_t > 5.0 and not fired.has("fim2"):
		fired["fim2"] = true
		hud.say("O navio desviou das pedras", 5.0)
	if end_t > 10.0:
		_win()

func _win() -> void:
	state = "win"
	save.wins += 1
	save.best = maxi(save.best, int(tower.map.top_y))
	run_parts += 40
	var stats := _stats()
	hud.visible = false
	hud.reset()
	_bank()
	ui.end(true, "", stats)

func buy(id: String) -> void:
	var lv := perk(id)
	var costs: Array = SHOP[id][2]
	if lv < costs.size() and save.parts >= costs[lv]:
		save.parts -= costs[lv]
		save.perks[id] = lv + 1
		write_save()
		sfx.play("shell")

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
		if state != "cards" and ui.back.is_valid():
			ui.back.call()
		elif state == "play":
			pause()
		elif state == "title":
			get_tree().quit()

# ---------- laço principal ----------
func _fog(under: bool) -> void:
	env.fog_density = 0.2 if under else 0.01
	env.fog_light_color = Color(0.02, 0.1, 0.11) if under else Color(0.045, 0.075, 0.11)

# direção na tela do inimigo mais próximo que está fora de vista
func offscreen_hint() -> Vector2:
	var best := Vector3.ZERO
	var bd := 9.0
	var f: Vector3 = player.forward()
	for e in enemies:
		if e.state == "dead" or e.state == "lurk" or absf(e.position.y - player.position.y) > 2.5:
			continue
		var to: Vector3 = e.position - player.position
		to.y = 0
		if to.length() < bd and absf(f.signed_angle_to(to, Vector3.UP)) > 0.85:
			bd = to.length()
			best = to
	if best == Vector3.ZERO:
		return Vector2.ZERO
	var ang: float = f.signed_angle_to(best, Vector3.UP)
	return Vector2(-sin(ang), -cos(ang))

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	if save.fps:
		fps_label.text = "%d fps  %d desenhos" % [Engine.get_frames_per_second(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	if title_scene:
		title_scene.step(delta)
	match state:
		"play":
			step_play(delta)
			_auto_quality(delta)
		"ending":
			_step_ending(delta)

func step_play(delta: float) -> void:
	time += delta
	shake_amt = maxf(0.0, shake_amt - delta * 2.2)
	player.step(delta)
	if state != "play":
		return
	for e in enemies.duplicate():
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			enemies.erase(e)
		else:
			e.step(delta)
		if state != "play":
			return
	_interaction(delta)
	if state != "play":
		return
	_progress()
	_fires(delta)
	if state != "play":
		return
	_water(delta)
	tower.step(delta, player.cam.global_position)
	_fog(player.underwater())

func _water(delta: float) -> void:
	var w: float = tower.water_y
	var rate := RISE * (1.0 - 0.14 * perk("valvula"))
	if time < CALM:
		rate = 0.0
	if drain > 0.0 or tower.map.gates[1]["open"]:
		rate *= 1.15
	# se você dispara na frente, a maré corre atrás
	rate *= 1.0 + clampf((player.position.y - w - 6.0) / 4.0, 0.0, 1.5)
	if using and current.get("id", "") == "bomba":
		rate = -0.14
	w = minf(w + rate * delta, tower.map.top_y - 1.4)
	if surge > w and drain <= 0.0 and not (using and current.get("id", "") == "bomba"):
		w = minf(surge, w + 0.5 * delta)
	if drain > 0.0:
		var d := minf(drain, delta * 0.9)
		w -= d
		drain -= d
	tower.water_y = maxf(w, -0.35)
	var gap: float = player.position.y - tower.water_y
	if gap < 0.6 and time > CALM and not warned:
		warned = true
		hud.say("A água chegou em você. Suba!", 2.4)
	elif gap > 3.0:
		warned = false
	# o navio se aproxima das pedras e apita
	tower.ship_k = minf(1.0, time / 540.0)
	horn_t -= delta
	if horn_t <= 0.0:
		horn_t = lerpf(55.0, 25.0, tower.ship_k)
		sfx.play("horn", lerpf(-18.0, -6.0, tower.ship_k))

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
	elif fps > 58.0 and auto_level < 2 and time < 9.0:
		auto_level += 1
		apply_quality()
