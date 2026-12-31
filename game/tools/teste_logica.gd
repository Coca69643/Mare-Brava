# Teste de regressão: um robô sobe a torre inteira, cumpre os objetivos e acende o farol.
# godot --headless --fixed-fps 60 --path game -s tools/teste_logica.gd            (imortal)
# godot --headless --fixed-fps 60 --path game -s tools/teste_logica.gd -- normal  (pode morrer)
extends SceneTree

const Map = preload("res://scripts/tower_map.gd")
const DT := 1.0 / 30.0

var main
var f := 0
var t := 0.0
var god := true
var fails: Array = []
var last_stage := ""
var stage_t := 0.0
var stuck_t := 0.0
var last_pos := Vector3.ZERO
var strafe := 0.0
var n := 0
var verbose := false

func _initialize() -> void:
	god = not OS.get_cmdline_user_args().has("normal")
	verbose = OS.get_cmdline_user_args().has("verbose")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func check(cond: bool, what: String) -> void:
	if not cond:
		fails.append(what)
		print("  FALHOU: ", what)

func _process(_delta: float) -> bool:
	f += 1
	if f == 4:
		main.save.sound = false
		main.save.perks = {}
		main.save.quality = 2
		main.save.pumps = false
		main.start_run()
		main.set_process(false)
		basics()
		main.start_run()
		last_pos = main.player.position
	if f > 4:
		for i in 12:
			if not robot():
				return finish()
	return false

# coisas que precisam valer sempre, testadas direto
func basics() -> void:
	# um inimigo morre e some da lista (foi o travamento do andar 4 na 1.0.3)
	var crab = main.spawn("crab", Map.polar(3.0, 3.0))
	crab.hurt(1000.0, Vector3.FORWARD, true)
	for i in 180:
		main.step_play(DT)
		main.hp = main.max_hp
	check(not main.enemies.has(crab), "inimigo morto não saiu da lista")
	# a grade fechada segura o jogador
	var map = main.tower.map
	var g: float = map.gates[0]["s"]
	var p = main.player
	p.position = map.point_of(g - 0.3)
	p.on_ground = true
	for i in 60:
		var ahead: Vector3 = map.point_of(map.s_of(p.position) + 0.3)
		p.yaw = atan2(-(ahead.x - p.position.x), -(ahead.z - p.position.z))
		main.hud.move = Vector2(0, -1)
		main.enemies.clear()
		p.step(DT)
	check(map.s_of(p.position) < g, "passou pela grade fechada")
	# cair de alto machuca
	main.start_run()
	p = main.player
	p.position = Map.polar(3.2, 2.5, 9.0)
	p.on_ground = false
	p.fall_from = 9.0
	main.hud.move = Vector2.ZERO
	for i in 90:
		main.step_play(DT)
	check(main.hp < main.max_hp and p.position.y < 0.1, "queda de 9 m não machucou (vida %d, y %.1f)" % [main.hp, p.position.y])
	# chute empurra e derruba
	main.start_run()
	p = main.player
	p.position = Vector3(0, 0, 1.6)
	p.yaw = 0.0
	var d = main.spawn("drowned", p.position + Vector3(0, 0, -1.3))
	for i in 45:
		main.enemies = [d]
		d.step(DT)
	var before: Vector3 = d.position
	p.kick()
	for i in 40:
		main.step_play(DT)
	check(d.position.distance_to(before) > 1.0 and d.hp < d.max_hp, "chute não empurrou (andou %.2f)" % d.position.distance_to(before))

func goal_point() -> Vector3:
	var map = main.tower.map
	var p = main.player
	var s: float = map.s_of(p.position)
	var goal_s := 0.0
	var use := ""
	match main.stage:
		"subir_oficina": goal_s = map.marks["oficina"] + 0.5
		"manivela": use = "manivela"
		"grade": use = "grade1"
		"subir_bombas": goal_s = map.marks["bombas"] + 0.5
		"bombear": use = "bomba"
		"galeria": goal_s = map.marks["porta2_fim"] + 0.3
		"subir_relogio": goal_s = map.marks["relogio"] + 0.4
		"corda": use = "relogio"
		"subir_topo": goal_s = map.s_end + 1.0
		"faroleiro":
			for e in main.enemies:
				if e.kind == "keeper" and e.state != "dead":
					return e.position
		"farol": use = "farol"
	if use != "":
		var it: Dictionary = main.tower.interact(use)
		var d := Vector2(p.position.x - it["pos"].x, p.position.z - it["pos"].z).length()
		if d < it["reach"] - 0.25 and absf(p.position.y - it["pos"].y) < 1.0:
			return Vector3.INF
		if use == "farol":
			return it["pos"]
		# caminha pela escada até perto do ângulo do objeto, depois vai direto
		var want: float = map.s_of(it["pos"] + Vector3(0, 0.05, 0))
		if absf(want - s) > 0.35:
			return map.point_of(s + clampf(want - s, -0.35, 0.35))
		return it["pos"]
	if s == 0.0:
		var foot: Vector3 = map.point_of(Map.START + 0.1)
		return foot
	if goal_s > map.s_end and s > map.s_end - 0.35:
		return Map.polar(map.s_end + 0.6, 4.8, map.top_y)
	return map.point_of(minf(s + 0.35, goal_s))

func pick_card() -> void:
	for id in ["remo", "couro", "folego", "sede", "bota", "botas", "mare"]:
		if main.up(id) < main.UPS[id][2]:
			main.pick(id)
			return

func steer(to: Vector3) -> void:
	var p = main.player
	var d: Vector3 = to - p.position
	p.yaw = atan2(-d.x, -d.z)

func robot() -> bool:
	if main.state == "cards":
		pick_card()
		return true
	if main.state == "ending":
		main._step_ending(DT)
		t += DT
		return t < 1200.0
	if main.state != "play":
		return false
	var p = main.player
	var map = main.tower.map
	n += 1
	if main.stage != last_stage:
		print("  [%6.1fs] %-14s y=%5.1f água=%5.1f vida=%d abates=%d" % [t, main.stage, p.position.y, main.tower.water_y, main.hp, main.kills])
		last_stage = main.stage
		stage_t = 0.0
	stage_t += DT
	if stage_t > 200.0:
		check(false, "preso no objetivo '%s' em %s (s=%.2f, inimigos=%d)" % [main.stage, p.position, map.s_of(p.position), main.enemies.size()])
		return false
	var goal := goal_point()
	main.hud.move = Vector2.ZERO
	main.hud.use_held = false
	p.holding = false
	var foe = null
	var bd := 2.6
	for e in main.enemies:
		if e.state != "dead" and e.state != "lurk" and absf(e.position.y - p.position.y) < 1.4:
			var d: float = Vector2(e.position.x - p.position.x, e.position.z - p.position.z).length() - e.radius
			if d < bd:
				bd = d
				foe = e
	if foe != null:
		steer(foe.position)
		p.pitch = -0.15
		p.holding = n % 36 < 20
		if not p.holding and p.act == "charge":
			p.attack_up()
		if p.kick_cd <= 0.0 and bd < 1.2:
			p.kick()
		if bd > 1.8:
			main.hud.move = Vector2(0, -1)
		if foe.state in ["sweep", "slam"] or (foe.kind == "keeper" and foe.ring_r > 0.0 and foe.ring_r > p.position.distance_to(foe.position) - 1.6):
			p.press_jump()
	elif goal == Vector3.INF:
		main.hud.use_held = true
	else:
		steer(goal)
		main.hud.move = Vector2(0, -1)
		# salta os trechos desabados
		var fwd: Vector3 = p.forward()
		if p.on_ground and map.in_gap(map.s_of(p.position + fwd * 0.5)):
			p.press_jump()
		if p.swim:
			p.press_jump()
		# destrava
		if p.position.distance_to(last_pos) < 0.02:
			stuck_t += DT
		else:
			stuck_t = 0.0
		if stuck_t > 1.0:
			strafe = 0.6
			stuck_t = 0.0
		if strafe > 0.0:
			strafe -= DT
			main.hud.move = Vector2(1.0 if (n / 90) % 2 == 0 else -1.0, -0.4)
			p.press_jump()
	last_pos = p.position
	if god:
		main.hp = main.max_hp
		p.air = 1.0
	main.step_play(DT)
	t += DT
	if verbose and n % 150 == 0:
		print("    t=%.1f s=%.2f r=%.2f y=%.2f alvo_s=%.2f alvo_r=%.2f ar=%s nado=%s strafe=%.1f" % [t, map.s_of(p.position), Map.radial(p.position), p.position.y, map.s_of(goal) if goal != Vector3.INF else -1.0, Map.radial(goal) if goal != Vector3.INF else -1.0, not p.on_ground, p.swim, strafe])
	check_sane()
	return t < 1200.0

func check_sane() -> void:
	var p = main.player
	if not p.position.is_finite() or p.position.y < -3.0 or p.position.y > 26.0 or Vector2(p.position.x, p.position.z).length() > 10.0:
		if fails.size() < 5:
			check(false, "jogador saiu do mapa: %s" % p.position)

func finish() -> bool:
	print("  fim: estado=", main.state, " objetivo=", main.stage, " tempo=", int(t), "s abates=", main.kills, " peças=", main.run_parts, " água=", snappedf(main.tower.water_y, 0.1))
	if god:
		check(main.state == "win", "o robô imortal não chegou ao fim (estado %s, objetivo %s)" % [main.state, main.stage])
	print("TESTE-LOGICA ", "ok" if fails.is_empty() else "FALHOU: %d problema(s)" % fails.size())
	quit(0 if fails.is_empty() else 1)
	return true
