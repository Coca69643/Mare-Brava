# Jogador em 1ª pessoa: andar, remo, esquiva e arpão.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const EYE := 1.65

var game
var cam: Camera3D
var oar: Node3D
var rope: MeshInstance3D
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
var dodge_t := 0.0
var dodge_cd := 0.0
var inv_t := 0.0
var dodge_dir := Vector3.ZERO
var hook_cd := 0.0
var rope_t := 0.0
var rope_end := Vector3.ZERO
var bob := 0.0
var step_t := 0.0
var sway := Vector2.ZERO

const REST := [Vector3(0.45, -0.62, -0.6), Vector3(-40, -10, -6)]

func setup(g) -> void:
	game = g
	cam = Camera3D.new()
	cam.position.y = EYE
	cam.fov = 66.0
	cam.near = 0.05
	cam.far = 90.0
	add_child(cam)
	cam.current = true
	lamp = OmniLight3D.new()
	lamp.position = Vector3(-0.3, -0.1, -0.2)
	lamp.light_color = Color(1.0, 0.78, 0.55)
	lamp.light_energy = 0.55
	lamp.omni_range = 5.5
	cam.add_child(lamp)
	_build_oar()
	rope = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 1.0
	cm.radial_segments = 5
	cm.material = Kit.mat("canvas", 1.0, 1.0, 0.0, Color(1.3, 1.1, 0.8))
	rope.mesh = cm
	rope.top_level = true
	rope.visible = false
	add_child(rope)

func _build_oar() -> void:
	oar = Node3D.new()
	cam.add_child(oar)
	var wood := Kit.mat("wood", 1.6, 0.55)
	var iron := Kit.mat("iron", 3.0, 0.4, 0.75)
	var glove := Kit.mat("canvas", 6.0, 0.8, 0.0, Color(0.55, 0.36, 0.26))
	var sleeve := Kit.mat("canvas", 4.0, 0.95, 0.0, Color(0.34, 0.46, 0.62))
	var b := Kit.Builder.new()
	b.bar(wood, Vector3(0, -0.12, 0), Vector3(0, 0.66, 0), 0.021, 0.019, 10)
	b.bar(wood, Vector3(0, -0.16, 0), Vector3(0, -0.12, 0), 0.031, 0.031, 10)
	b.bar(wood, Vector3(0, 0.66, 0), Vector3(0, 0.76, 0), 0.02, 0.05, 8)
	b.box(wood, Vector3(0, 0.93, 0), Vector3(0.14, 0.36, 0.022))
	b.blob(wood, Vector3(0, 1.11, 0), Vector3(0.07, 0.06, 0.012), 5, 10)
	b.bar(iron, Vector3(0, 0.72, 0), Vector3(0, 0.77, 0), 0.036, 0.046, 10)
	b.box(iron, Vector3(0, 1.0, 0), Vector3(0.146, 0.022, 0.028))
	for h in [[0.02, 1.0], [0.3, -1.0]]:
		var y: float = h[0]
		var s: float = h[1]
		b.blob(glove, Vector3(0.012 * s, y, 0.012), Vector3(0.043, 0.055, 0.047), 7, 10)
		for k in 4:
			var fy := y - 0.034 + k * 0.023
			b.bar(glove, Vector3(0.036 * s, fy, 0.022), Vector3(-0.026 * s, fy, -0.018), 0.013, 0.012, 6)
		var wrist := Vector3(0.05, y - 0.05, 0.055)
		b.bar(glove, Vector3(0.015 * s, y - 0.02, 0.02), wrist, 0.036, 0.034, 8)
		b.bar(sleeve, wrist, wrist + Vector3(0.14 + 0.05 * s, -0.36, 0.22), 0.046, 0.07, 10)
	var mi: MeshInstance3D = b.node(oar)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pose(REST, REST, 0.0)

static func _q(r: Vector3) -> Quaternion:
	return Quaternion.from_euler(r * (PI / 180.0))

func _pose(a: Array, b: Array, k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	oar.position = pa.lerp(pb, k) + Vector3(sway.x, sway.y, 0)
	oar.quaternion = _q(a[1]).slerp(_q(b[1]), k)

func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func attack_down() -> void:
	holding = true
	want_tap = false

func attack_up() -> void:
	holding = false
	if act == "charge":
		_release()
	else:
		want_tap = true   # toque rápido ou durante outro golpe: fica na fila

func _release() -> void:
	var heavy := at > 0.34
	power = clampf((at - 0.34) / 0.5, 0.0, 1.0)
	act = "heavy" if heavy else "light"
	at = 0.0
	hit_done = false
	if not heavy:
		side = -side
	game.sfx.play("heavy" if heavy else "swing", -3.0, 0.1)

func _assist() -> void:
	var best = null
	var bd := 3.6
	for e in game.enemies:
		if e.state == "dead":
			continue
		var to: Vector3 = e.position - position
		to.y = 0
		var d: float = to.length() - e.radius
		if d < bd and to.normalized().dot(forward()) > 0.55:
			bd = d
			best = e
	if best != null:
		var to2: Vector3 = best.position - position
		yaw = lerp_angle(yaw, atan2(-to2.x, -to2.z), 0.65)

func _swing_hit(heavy: bool) -> void:
	var reach := 2.75 if heavy else 2.4
	var min_dot := 0.35 if heavy else 0.5
	if heavy and game.up("ressaca") > 0:
		min_dot = -1.1
	var dmg := (32.0 + 20.0 * power) if heavy else 15.0
	dmg *= 1.0 + 0.25 * game.up("remo")
	if game.level.water_y > 0.15:
		dmg *= 1.0 + 0.35 * game.up("mare")
	var any := false
	for e in game.enemies:
		if e.state == "dead":
			continue
		var to: Vector3 = e.position - position
		to.y = 0
		var d: float = to.length() - e.radius
		if d < reach and (d < 0.35 or to.normalized().dot(forward()) > min_dot):
			e.hurt(dmg, to.normalized(), heavy)
			game.fx_hit(e.position + Vector3(0, e.aim_y, 0) - to.normalized() * e.radius * 0.7)
			any = true
	if any:
		game.sfx.play("hit", 0.0 if heavy else -3.0, 0.15)
		game.shake(0.35 if heavy else 0.14)
		game.vibrate(45 if heavy else 18)

func dodge() -> void:
	if dodge_cd > 0.0:
		return
	var m: Vector2 = game.hud.move
	var dir := Basis(Vector3.UP, yaw) * Vector3(m.x, 0, m.y)
	if dir.length() < 0.2:
		dir = -forward()
	dodge_dir = dir.normalized()
	dodge_t = 0.19
	inv_t = 0.36
	dodge_cd = 1.15 * (1.0 - 0.35 * game.up("pe") / (1.0 + 0.2 * game.up("pe")))
	game.sfx.play("dodge", -4.0, 0.1)

func hook() -> void:
	if hook_cd > 0.0:
		return
	hook_cd = 8.0 * (1.0 - 0.27 * game.up("anzol"))
	game.sfx.play("harpoon")
	var best = null
	var bang := 0.3
	for e in game.enemies:
		if e.state == "dead":
			continue
		var to: Vector3 = e.position - position
		to.y = 0
		var d := to.length()
		if d > 13.0:
			continue
		var ang: float = maxf(0.0, forward().angle_to(to) - atan(e.radius / maxf(d, 0.5)))
		if ang < bang:
			bang = ang
			best = e
	rope_t = 0.34
	if best == null:
		rope_end = cam.global_position - cam.global_transform.basis.z * 10.0
		return
	rope_end = best.position + Vector3(0, best.aim_y, 0)
	var dmg: float = 20.0 + 6.0 * game.perk("gancho")
	var to3: Vector3 = best.position - position
	to3.y = 0
	best.hurt(dmg, to3.normalized(), true)
	if best.resist() > 0.3:
		best.pull_to = position + forward() * (best.radius + 1.0)
		best.pull_t = 0.35
		best.knock = Vector3.ZERO
	if best.state != "dead" and best.resist() > 0.3:
		best.stun_time = 0.9
		best.begin("stun")
	if game.up("duplo") > 0:
		for e in game.enemies:
			if e != best and e.state != "dead" and e.position.distance_to(best.position) < 4.0:
				e.hurt(dmg, forward(), true)
				break
	game.fx_hit(rope_end)

func step(delta: float) -> void:
	var look: Vector2 = game.hud.take_look()
	var k: float = 0.0042 * game.opt("sens")
	yaw = wrapf(yaw - look.x * k, -PI, PI)
	pitch = clampf(pitch - look.y * k, -1.0, 0.75)
	sway = sway.lerp(Vector2(clampf(-look.x * 0.0006, -0.04, 0.04), clampf(look.y * 0.0006, -0.04, 0.04)), minf(1.0, delta * 10.0))

	var m: Vector2 = game.hud.move
	var dir := Basis(Vector3.UP, yaw) * Vector3(m.x, 0, m.y)
	var wading: bool = game.level.water_y > 0.2
	var sp := 4.4
	if wading and game.up("botas") == 0:
		sp = 2.9
	if act == "charge":
		sp *= 0.7
	var vel := dir * sp
	if dodge_t > 0.0:
		dodge_t -= delta
		vel = dodge_dir * 12.0
	dodge_cd = maxf(0.0, dodge_cd - delta)
	inv_t = maxf(0.0, inv_t - delta)
	hook_cd = maxf(0.0, hook_cd - delta)
	position += vel * delta
	for e in game.enemies:
		if e.state != "dead":
			var away: Vector3 = position - e.position
			away.y = 0
			var mn: float = e.radius + 0.25
			if away.length() < mn and away.length() > 0.001:
				position += away.normalized() * (mn - away.length()) * 0.6
	position = game.level.collide(position, 0.42)

	var moving := dir.length()
	if moving > 0.1:
		bob += delta * 9.0 * moving
		step_t -= delta * moving
		if step_t <= 0.0 and wading:
			step_t = 0.5
			game.sfx.play("splash", -16.0, 0.3)
	cam.position.y = EYE + sin(bob) * 0.035 - (0.06 if wading else 0.0)
	var sh: float = game.shake_now()
	cam.rotation = Vector3(pitch + randf_range(-sh, sh) * 0.04, yaw + randf_range(-sh, sh) * 0.04, -m.x * 0.015)
	cam.fov = lerpf(cam.fov, 74.0 if dodge_t > 0.0 else 66.0, minf(1.0, delta * 12.0))

	at += delta
	if act == "" and (holding or want_tap):
		act = "charge"
		at = 0.0
		_assist()
		if not holding:
			want_tap = false
			_release()
	var idle := [REST[0] + Vector3(cos(bob * 0.5) * 0.012, absf(sin(bob * 0.5)) * 0.018, 0), REST[1]]
	var up := [Vector3(0.46, -0.4, -0.78), Vector3(8, -12, -30)]
	match act:
		"charge":
			_pose(idle, up, ease(clampf(at / 0.5, 0.0, 1.0), 0.45))
			if at > 0.34 and at - delta <= 0.34:
				game.vibrate(12)
		"light":
			var s := [Vector3(0.42 * side, -0.3, -0.58), Vector3(-25, 0, -62 * side)]
			var f := [Vector3(-0.34 * side, -0.42, -0.66), Vector3(-72, 0, 78 * side)]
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
			var f2 := [Vector3(0.1, -0.44, -0.74), Vector3(-108, 0, 10)]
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

	if rope_t > 0.0:
		rope_t -= delta
		var from: Vector3 = cam.global_transform * Vector3(-0.22, -0.2, -0.45)
		var d := rope_end - from
		var y := d.normalized()
		var x := y.cross(Vector3.UP).normalized()
		rope.global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), from + d * 0.5)
		rope.visible = rope_t > 0.0

func charge_ratio() -> float:
	return clampf(at / 0.84, 0.0, 1.0) if act == "charge" else 0.0
