# Jogador em 1ª pessoa: o mesmo corpo físico dos inimigos, um remo, um chute e um pulo.
extends "res://scripts/actor.gd"

const SLEEVE := Color(0.36, 0.27, 0.17)
const Kit = preload("res://scripts/kit.gd")
const Map = preload("res://scripts/tower_map.gd")
const Humanoid = preload("res://scripts/humanoid.gd")
const EYE := 1.62
const REST := [Vector3(0.4, -0.46, -0.68), Vector3(-40, -10, -6)]

var cam: Camera3D
var oar: Node3D
var leg: Node3D
var arms: Array = []
var lamp: OmniLight3D
var yaw := 0.0
var pitch := -0.06
var act := ""            # "", "charge", "light", "heavy"
var at := 0.0
var holding := false
var want_tap := false
var side := 1.0
var hit_done := false
var power := 1.0
var kick_t := -1.0
var kick_cd := 0.0
var kick_done := false
var inv_t := 0.0
var push := Vector3.ZERO   # empurrão recebido
var bob := 0.0
var step_t := 0.0
var sway := Vector2.ZERO
var air := 1.0
var dip := 0.0
var swim_push := 0.0
var from_p := Vector3.ZERO
var to_p := Vector3.ZERO

func setup(g) -> void:
	game = g
	radius = 0.36
	height = 1.75
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 68.0
	cam.near = 0.05
	cam.far = 150.0
	add_child(cam)
	cam.current = true
	lamp = OmniLight3D.new()
	lamp.position = Vector3(-0.3, -0.1, -0.2)
	lamp.light_color = Color(1.0, 0.78, 0.55)
	var better: bool = game.perk("lampiao") > 0
	lamp.light_energy = 1.0 if better else 0.55
	lamp.omni_range = 10.0 if better else 5.5
	cam.add_child(lamp)
	_build_oar()
	_build_leg()
	go("move")

# ---------- modelos ----------
func _build_oar() -> void:
	oar = Node3D.new()
	cam.add_child(oar)
	var wood := Kit.mat("wood", 1.6, 0.55)
	var iron := Kit.mat("iron", 3.0, 0.4, 0.75)
	var rope := Kit.mat("canvas", 8.0, 1.0, 0.0, Color(1.1, 0.92, 0.66))
	var b := Kit.Builder.new()
	b.bar(wood, Vector3(0, -0.12, 0), Vector3(0, 0.66, 0), 0.021, 0.019, 10)
	b.bar(wood, Vector3(0, -0.16, 0), Vector3(0, -0.12, 0), 0.031, 0.031, 10)
	b.bar(wood, Vector3(0, 0.66, 0), Vector3(0, 0.76, 0), 0.02, 0.05, 8)
	b.box(wood, Vector3(0, 0.93, 0), Vector3(0.14, 0.36, 0.022))
	b.blob(wood, Vector3(0, 1.11, 0), Vector3(0.07, 0.06, 0.012), 5, 10)
	b.bar(iron, Vector3(0, 0.72, 0), Vector3(0, 0.77, 0), 0.036, 0.046, 10)
	b.box(iron, Vector3(0, 1.0, 0), Vector3(0.146, 0.022, 0.028))
	for i in 9:
		var y := 0.17 + i * 0.012
		b.bar(rope, Vector3(0, y, 0), Vector3(0, y + 0.01, 0), 0.0235, 0.0235, 10)
	var mi: MeshInstance3D = b.node(oar)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# mãos: cada uma é virada para o antebraço sair por baixo da tela
	_hand("mao_r", 0.04, Vector3(0.35, -0.55, 0.75), 1.0, Vector3(0.74, -1.02, -0.18), 0.22)
	_hand("mao_l", 0.33, Vector3(-0.42, -0.76, 0.5), -1.0, Vector3(-0.1, -1.1, -0.55), 0.62)
	_pose(REST, REST, 0.0)

func _hand(file: String, y: float, forearm: Vector3, side_x: float, shoulder: Vector3, bend: float) -> void:
	var inst: Node3D = load("res://assets/body/%s.glb" % file).instantiate()
	var z := Basis.from_euler(REST[1] * (PI / 180.0)).inverse() * forearm.normalized()
	z.y = 0.0
	z = z.normalized()
	# dobra o punho em torno do cabo para o cotovelo ficar mais baixo na tela
	var turn := Basis(z.cross(Vector3.UP).normalized(), -bend)
	inst.transform = Transform3D(turn * Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(0, y, 0))
	oar.add_child(inst)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			mi.set_surface_override_material(i, Humanoid.material(src.resource_name))
	# o braço continua do cotovelo até um ombro fora da tela, acompanhando cada golpe
	var elbow: Vector3 = inst.transform * Vector3(0.027 * side_x, -0.078, 0.355)
	var cloth: Material = Humanoid.material("sleeve")
	var b := Kit.Builder.new()
	b.blob(cloth, elbow, Vector3(0.052, 0.052, 0.052), 6, 9, SLEEVE)
	b.node(oar).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# comprimento 1 no eixo Y, com as dobras do tecido; esticado em _arms()
	var u := Kit.Builder.new()
	var folds := [[0.0, 0.052], [0.1, 0.06], [0.17, 0.052], [0.3, 0.062], [0.4, 0.056], [0.56, 0.067], [0.7, 0.062], [1.0, 0.072]]
	for i in folds.size() - 1:
		u.bar(cloth, Vector3(0, folds[i][0], 0), Vector3(0, folds[i + 1][0], 0), folds[i][1], folds[i + 1][1], 12, SLEEVE, false)
	var upper: MeshInstance3D = u.node(cam)
	upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arms.append([upper, elbow, shoulder])

func _arms() -> void:
	for arm in arms:
		var e: Vector3 = oar.transform * (arm[1] as Vector3)
		var d: Vector3 = (arm[2] as Vector3) - e
		var y := d.normalized()
		var x := y.cross(Vector3.FORWARD).normalized()
		(arm[0] as MeshInstance3D).transform = Transform3D(Basis(x, d, x.cross(y)), e)

func _build_leg() -> void:
	leg = Node3D.new()
	leg.visible = false
	cam.add_child(leg)
	var cloth: Material = Humanoid.material("pants")
	var hide: Material = Humanoid.material("boots")
	var pants := Color(0.33, 0.29, 0.23)
	var boot := Color(0.3, 0.17, 0.08)
	var welt := Color(0.56, 0.4, 0.2)
	var sole := Color(0.07, 0.055, 0.045)
	var iron := Kit.mat("iron", 3.0, 0.4, 0.75)
	var b := Kit.Builder.new()
	# coxa, joelho e canela
	b.bar(cloth, Vector3.ZERO, Vector3(0, 0.06, -0.38), 0.11, 0.08, 12, pants)
	b.blob(cloth, Vector3(0, 0.06, -0.39), Vector3(0.084, 0.084, 0.09), 6, 10, pants)
	b.bar(cloth, Vector3(0, 0.06, -0.39), Vector3(0, 0.01, -0.66), 0.074, 0.064, 12, pants)
	# cano da bota com a borda dobrada e as fivelas
	b.bar(hide, Vector3(0, 0.02, -0.6), Vector3(0, 0.018, -0.66), 0.098, 0.098, 12, welt)
	b.bar(hide, Vector3(0, 0.018, -0.66), Vector3(0, -0.01, -0.9), 0.086, 0.072, 12, boot)
	for i in 2:
		var z := -0.72 - i * 0.09
		b.bar(hide, Vector3(0, 0.012 - i * 0.01, z), Vector3(0, 0.01 - i * 0.01, z - 0.022), 0.092 - i * 0.006, 0.091 - i * 0.006, 12, sole)
		b.box(iron, Vector3(0.0, 0.105 - i * 0.016, z - 0.011), Vector3(0.036, 0.014, 0.03))
	# calcanhar, pé apontando para cima, biqueira e sola
	b.blob(hide, Vector3(0, -0.02, -0.91), Vector3(0.078, 0.082, 0.078), 8, 12, boot)
	b.bar(hide, Vector3(0, -0.02, -0.93), Vector3(0, 0.18, -0.945), 0.072, 0.062, 12, boot)
	b.blob(hide, Vector3(0, 0.18, -0.945), Vector3(0.07, 0.075, 0.066), 8, 12, boot)
	b.box(hide, Vector3(0, 0.075, -0.995), Vector3(0.138, 0.31, 0.014), Basis.IDENTITY, welt)
	b.box(hide, Vector3(0, 0.075, -1.014), Vector3(0.128, 0.3, 0.028), Basis.IDENTITY, sole)
	b.box(hide, Vector3(0, -0.035, -1.036), Vector3(0.118, 0.09, 0.022), Basis.IDENTITY, sole)
	for i in 3:
		b.box(iron, Vector3(0, 0.07 + i * 0.05, -1.03), Vector3(0.09, 0.011, 0.01))
	var mi: MeshInstance3D = b.node(leg)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _q(r: Vector3) -> Quaternion:
	return Quaternion.from_euler(r * (PI / 180.0))

func _pose(a: Array, b: Array, k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	oar.position = pa.lerp(pb, k) + Vector3(sway.x, sway.y, 0)
	oar.quaternion = _q(a[1]).slerp(_q(b[1]), k)
	_arms()

func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

# ---------- botões ----------
func attack_down() -> void:
	holding = true
	want_tap = false

func attack_up() -> void:
	holding = false
	if act == "charge":
		_release()
	else:
		want_tap = true   # toque rápido ou durante outro golpe: fica na fila

func press_jump() -> void:
	if state != "move":
		return
	if swim:
		var ledge = find_ledge()
		if ledge != null:
			start_mantle(ledge)
		else:
			vel.y = 2.6
	elif on_ground:
		jump(5.4 if game.tower.water_y - position.y > 0.25 else 6.4)
		game.sfx.play("dodge", -10.0, 0.1)

func kick() -> void:
	if kick_cd > 0.0 or state != "move":
		return
	kick_cd = 1.1 / (1.0 + 0.35 * game.up("bota"))
	kick_t = 0.0
	kick_done = false
	game.sfx.play("swing", -7.0, 0.25)

# ---------- golpes ----------
func targets(reach: float, min_dot: float) -> Array:
	var out: Array = []
	var f := forward()
	for e in game.enemies:
		if e.state == "dead" or e.state == "gone":
			continue
		var to: Vector3 = e.position - position
		var dy := to.y
		to.y = 0
		var d: float = to.length() - e.radius
		if d < reach and dy > -1.7 and dy < 1.9 and (d < 0.35 or to.normalized().dot(f) > min_dot):
			out.append(e)
	return out

func _in_front(p: Vector3, reach: float, min_dot: float) -> bool:
	var to := p - position
	if absf(to.y) > 1.3:
		return false
	to.y = 0
	return to.length() < reach and (to.length() < 0.6 or to.normalized().dot(forward()) > min_dot)

func _break_props(reach: float, min_dot: float, kicking: bool) -> bool:
	var any := false
	for c in game.tower.crates:
		if c["alive"] and _in_front(c["pos"], reach, min_dot):
			game.tower.break_crate(c, forward())
			game.loot(c["pos"])
			any = true
	for bar in game.tower.barrels:
		if bar["alive"] and not bar["rolling"] and _in_front(bar["node"].position, reach, min_dot):
			if kicking:
				game.tower.kick_barrel(bar, forward())
			else:
				game.tower.break_barrel(bar, forward() * 2.0)
				game.loot(position + forward())
			any = true
	return any

func _assist() -> void:
	var best = null
	var bd := 3.4
	for e in targets(3.4, 0.55):
		var d: float = Vector2(e.position.x - position.x, e.position.z - position.z).length() - e.radius
		if d < bd:
			bd = d
			best = e
	if best != null:
		var to: Vector3 = best.position - position
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), 0.65)

func _release() -> void:
	var heavy := at > 0.34
	power = clampf((at - 0.34) / 0.5, 0.0, 1.0)
	act = "heavy" if heavy else "light"
	at = 0.0
	hit_done = false
	if not heavy:
		side = -side
	game.sfx.play("heavy" if heavy else "swing", -3.0, 0.1)

func _swing_hit(heavy: bool) -> void:
	var reach := 2.7 if heavy else 2.35
	var min_dot := 0.35 if heavy else 0.5
	if heavy and game.up("ressaca") > 0:
		min_dot = -1.1
	var dmg := (34.0 + 20.0 * power) if heavy else 16.0
	dmg *= (1.0 + 0.25 * game.up("remo")) * (1.0 + 0.2 * game.perk("remo"))
	if wet:
		dmg *= 1.0 + 0.35 * game.up("mare")
	var any := false
	for e in targets(reach, min_dot):
		var to: Vector3 = e.position - position
		to.y = 0
		e.hurt(dmg, to.normalized(), heavy)
		game.fx_hit(e.position + Vector3(0, e.aim_y, 0) - to.normalized() * e.radius * 0.7)
		any = true
	if _break_props(reach - 0.5, 0.6, false):
		any = true
	if any:
		game.sfx.play("hit", 0.0 if heavy else -3.0, 0.15)
		game.shake(0.35 if heavy else 0.14)
		game.vibrate(45 if heavy else 18)

func _kick_hit() -> void:
	var strength: float = 1.0 + 0.25 * game.perk("botina")
	var f := forward()
	var any := false
	for e in targets(1.8, 0.45):
		var to: Vector3 = e.position - position
		to.y = 0
		var dir := (to.normalized() + f).normalized()
		e.hurt(9.0 * strength, dir, true, dir * 7.0 * strength + Vector3(0, 3.2, 0), "kick")
		game.fx_hit(e.position + Vector3(0, minf(e.aim_y, 0.9), 0) - dir * e.radius)
		any = true
	if _break_props(1.7, 0.4, true):
		any = true
	if any:
		game.sfx.play("kick", 0.0, 0.1)
		game.shake(0.3)
		game.vibrate(35)

# ---------- movimento ----------
func step(delta: float) -> void:
	var look: Vector2 = game.hud.take_look()
	var k: float = 0.0042 * game.opt("sens")
	yaw = wrapf(yaw - look.x * k, -PI, PI)
	pitch = clampf(pitch - look.y * k, -1.15, 1.0)
	sway = sway.lerp(Vector2(clampf(-look.x * 0.0006, -0.04, 0.04), clampf(look.y * 0.0006, -0.04, 0.04)), minf(1.0, delta * 10.0))
	inv_t = maxf(0.0, inv_t - delta)
	kick_cd = maxf(0.0, kick_cd - delta)
	think(delta)
	_attack(delta)
	_camera(delta)

func st_move(delta: float) -> void:
	var m: Vector2 = game.hud.move
	var dir := Basis(Vector3.UP, yaw) * Vector3(m.x, 0, m.y)
	var depth: float = game.tower.water_y - position.y
	var sp := 4.4
	if swim:
		sp = 2.4
	elif depth > 0.25 and game.up("botas") == 0:
		sp = 3.0
	if act == "charge":
		sp *= 0.7
	if game.using:
		sp *= 0.4
	var accel := 40.0 if on_ground or swim else 9.0
	vel.x = move_toward(vel.x, dir.x * sp, delta * accel)
	vel.z = move_toward(vel.z, dir.z * sp, delta * accel)
	_separate()
	var impact := physics(delta)
	if push.length_squared() > 0.01:
		var np: Vector3 = game.tower.map.constrain(position, position + push * delta, radius, false, height)
		position.x = np.x
		position.z = np.z
		push = push.move_toward(Vector3.ZERO, delta * 28.0)
	if impact > 11.5:
		game.damage_player((impact - 11.5) * 9.0, position, Vector3.ZERO, "fall")
	if impact > 5.0:
		dip = minf(0.3, impact * 0.018)
		game.sfx.play("step", -3.0, 0.1)
	if splashed:
		game.fx_splash(Vector3(position.x, game.tower.water_y, position.z))
		game.shake(0.3)
	# nadando e empurrando para a frente: agarra a beirada e sobe
	swim_push = swim_push + delta if swim and m.y < -0.6 else 0.0
	if swim_push > 0.3:
		var ledge = find_ledge()
		if ledge != null:
			start_mantle(ledge)
	_breathe(delta)

func _separate() -> void:
	for e in game.enemies:
		if e.state == "dead" or e.kind == "moray" or absf(e.position.y - position.y) > 1.2:
			continue
		var away: Vector3 = position - e.position
		away.y = 0
		var mn: float = e.radius + 0.25
		var l := away.length()
		if l < mn and l > 0.001:
			var np: Vector3 = game.tower.map.constrain(position, position + away / l * (mn - l) * 0.6, radius, false, height)
			position.x = np.x
			position.z = np.z

func _breathe(delta: float) -> void:
	if game.tower.water_y > position.y + EYE - 0.04:
		air = maxf(0.0, air - delta / (12.0 * (1.0 + game.up("pulmao"))))
		if air <= 0.0:
			game.drown(delta)
	else:
		air = minf(1.0, air + delta * 0.7)

func underwater() -> bool:
	return game.tower.water_y > cam.global_position.y - 0.02

# procura um piso logo à frente, um pouco acima de quem está na água
func find_ledge():
	var map = game.tower.map
	var f := forward()
	var water: float = game.tower.water_y
	for d in [0.55, 0.9, 1.25]:
		var p: Vector3 = position + f * d
		var r := Map.radial(p)
		if r > Map.R - radius:
			p.x *= (Map.R - radius) / r
			p.z *= (Map.R - radius) / r
		var best := -100.0
		for y in map.surfaces(p.x, p.z):
			if y > position.y + 0.35 and y < maxf(water, position.y) + 1.15 and y > best:
				best = y
		if best > -99.0:
			var t := Vector3(p.x, best, p.z)
			if not map.blocked(t, height) and game.can_reach(t):
				return t
	return null

func start_mantle(target: Vector3) -> void:
	from_p = position
	to_p = target
	game.sfx.play("splash" if wet else "step", -8.0, 0.2)
	go("mantle")

func st_mantle(_delta: float) -> void:
	var k := clampf(st / 0.6, 0.0, 1.0)
	var rise := ease(minf(1.0, k * 1.5), 0.5)
	var fwd := clampf((k - 0.35) / 0.65, 0.0, 1.0)
	position = Vector3(lerpf(from_p.x, to_p.x, fwd), lerpf(from_p.y, to_p.y, rise), lerpf(from_p.z, to_p.z, fwd))
	dip = sin(k * PI) * 0.18
	if k >= 1.0:
		on_ground = true
		swim = false
		vel = Vector3.ZERO
		fall_from = position.y
		go("move")

# ---------- remo, chute e câmera ----------
func _attack(delta: float) -> void:
	at += delta
	if act == "" and state == "move" and (holding or want_tap):
		act = "charge"
		at = 0.0
		_assist()
		if not holding:
			want_tap = false
			_release()
	var idle := [REST[0] + Vector3(cos(bob * 0.5) * 0.012, absf(sin(bob * 0.5)) * 0.018, 0), REST[1]]
	if state == "mantle":
		idle[0] += Vector3(0.1, -0.35, 0.1)
	elif swim:
		idle[0] += Vector3(0.05, -0.12, 0)
	var up := [Vector3(0.46, -0.34, -0.8), Vector3(8, -12, -30)]
	match act:
		"charge":
			_pose(idle, up, ease(clampf(at / 0.5, 0.0, 1.0), 0.45))
			if at > 0.34 and at - delta <= 0.34:
				game.vibrate(12)
		"light":
			var s := [Vector3(0.42 * side, -0.28, -0.6), Vector3(-25, 0, -62 * side)]
			var f := [Vector3(-0.34 * side, -0.38, -0.68), Vector3(-72, 0, 78 * side)]
			if at < 0.07:
				_pose(idle, s, at / 0.07)
			elif at < 0.2:
				_pose(s, f, (at - 0.07) / 0.13)
			else:
				_pose(f, idle, ease((at - 0.2) / 0.17, 0.6))
			if at > 0.12 and not hit_done:
				hit_done = true
				_swing_hit(false)
			if at > 0.37:
				act = ""
		"heavy":
			var f2 := [Vector3(0.1, -0.4, -0.76), Vector3(-108, 0, 10)]
			if at < 0.13:
				_pose(up, f2, ease(at / 0.13, 2.0))
			elif at > 0.3:
				_pose(f2, idle, (at - 0.3) / 0.28)
			if at > 0.11 and not hit_done:
				hit_done = true
				_swing_hit(true)
			if at > 0.58:
				act = ""
		_:
			_pose(idle, idle, 0.0)

	if kick_t >= 0.0:
		kick_t += delta
		leg.visible = true
		var out := clampf(kick_t / 0.13, 0.0, 1.0) if kick_t < 0.24 else clampf(1.0 - (kick_t - 0.24) / 0.2, 0.0, 1.0)
		out = ease(out, 0.5)
		# a perna acompanha o chão, mesmo olhando para cima ou para baixo;
		# vem de lado, para se ver a bota e não só a sola
		leg.rotation = Vector3(lerpf(-1.25, 0.1, out) - pitch * 0.6, 0.3, -0.22)
		leg.position = Vector3(0.28, lerpf(-0.78, -0.52, out), lerpf(0.15, -0.04, out))
		if kick_t > 0.11 and not kick_done:
			kick_done = true
			_kick_hit()
		if kick_t > 0.44:
			kick_t = -1.0
			leg.visible = false

func _camera(delta: float) -> void:
	var m: Vector2 = game.hud.move
	var speed_now := Vector2(vel.x, vel.z).length()
	if on_ground and speed_now > 0.5:
		bob += delta * speed_now * 2.1
		step_t -= delta * speed_now
		if step_t <= 0.0:
			step_t = 2.1
			game.sfx.play("splash" if wet else "step", -17.0 if wet else -13.0, 0.2)
	dip = move_toward(dip, 0.0, delta * 0.9)
	var sh: float = game.shake_now()
	var float_bob := sin(game.time * 2.2) * 0.05 if swim else 0.0
	cam.position.y = EYE + sin(bob) * 0.03 - dip + float_bob
	cam.rotation = Vector3(pitch - dip * 0.2 + randf_range(-sh, sh) * 0.04, yaw + randf_range(-sh, sh) * 0.04, -m.x * 0.012)

func charge_ratio() -> float:
	return clampf(at / 0.84, 0.0, 1.0) if act == "charge" else 0.0
