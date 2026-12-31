# Inimigos. Cada um é uma máquina de estados em cima do mesmo corpo físico (actor.gd).
extends RefCounted

const Kit = preload("res://scripts/kit.gd")
const Actor = preload("res://scripts/actor.gd")
const Humanoid = preload("res://scripts/humanoid.gd")
const Map = preload("res://scripts/tower_map.gd")

static var _cache := {}

static func flash_mat() -> StandardMaterial3D:
	if not _cache.has("flash"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(0.5, 0.22, 0.06, 0.3)
		_cache["flash"] = m
	return _cache["flash"]

class Foe extends Actor:
	var kind := ""
	var title := ""
	var hp := 40.0
	var max_hp := 40.0
	var speed := 2.0
	var dmg := 10.0
	var reach := 1.4
	var windup := 0.55
	var recover := 0.7
	var aim_y := 0.5
	var parts_value := 1
	var resist := 1.0          # quanto um empurrão move
	var can_swim := false
	var struck := false
	var flash_t := 0.0
	var visual: Node3D
	var t := 0.0

	func setup(g, pos: Vector3) -> void:
		game = g
		position = pos
		fall_from = pos.y
		t = randf() * 10.0
		visual = Node3D.new()
		add_child(visual)
		build()
		max_hp = hp
		go("rise")

	func build() -> void:
		pass

	func animate(_delta: float) -> void:
		pass

	func overlay(m: Material) -> void:
		for p in visual.find_children("*", "GeometryInstance3D", true, false):
			p.material_overlay = m

	func forward() -> Vector3:
		return Vector3(sin(rotation.y), 0, cos(rotation.y))

	func face(dir: Vector3, k: float) -> void:
		if dir.length_squared() > 0.001:
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, k))

	func to_player() -> Vector3:
		var d: Vector3 = game.player.position - position
		d.y = 0
		return d

	func level_with_player(tol := 1.3) -> bool:
		return absf(game.player.position.y - position.y) < tol

	# para onde andar até chegar no jogador, seguindo a escada
	func nav_target() -> Vector3:
		var map = game.tower.map
		var p = game.player
		if level_with_player(1.0) and to_player().length() < 4.5:
			return p.position
		var mine: float = map.s_of(position)
		var his: float = map.s_of(p.position)
		var top: float = map.s_end
		if mine > top:
			if his > top:
				return p.position
			return map.point_of(top - 0.3)
		if mine == 0.0:
			if his == 0.0:
				return p.position
			var foot: Vector3 = map.point_of(Map.START + 0.05)
			if Vector2(foot.x - position.x, foot.z - position.z).length() > 1.0:
				return foot
			mine = Map.START + 0.05
		if his > top and mine > top - 0.35:
			return Map.polar(top + 0.3, Map.MID, map.top_y)
		var ahead := clampf(mine + signf(his - mine) * 0.32, Map.START, top - 0.01)
		if his < Map.START and mine < Map.START + 0.3:
			return p.position
		return map.point_of(ahead)

	func move_to(target: Vector3, spd: float, delta: float) -> void:
		var d := target - position
		d.y = 0
		var dir := d.normalized()
		vel.x = dir.x * spd
		vel.z = dir.z * spd
		face(dir, delta * 8.0)
		# pula os trechos desabados
		if on_ground and game.tower.map.in_gap(game.tower.map.s_of(position + dir * 0.7)):
			jump(6.4)
			vel.x = dir.x * 4.2
			vel.z = dir.z * 4.2

	func stop(delta: float, k := 10.0) -> void:
		vel.x = move_toward(vel.x, 0.0, delta * k)
		vel.z = move_toward(vel.z, 0.0, delta * k)

	func step(delta: float) -> void:
		t += delta
		if flash_t > 0.0:
			flash_t -= delta
			if flash_t <= 0.0:
				overlay(null)
		think(delta)
		if state == "gone":
			return
		var impact := physics(delta, state == "knock" or (state == "dead" and not on_ground))
		if splashed:
			game.fx_splash(Vector3(position.x, game.tower.water_y, position.z))
		if state != "dead":
			if impact > 9.0:
				hurt((impact - 9.0) * 11.0, Vector3.ZERO, true)
			if (swim and not can_swim) or position.y < -3.5:
				die(Vector3.ZERO)
			_separate()
		animate(delta)

	func _separate() -> void:
		for e in game.enemies:
			if e == self or e.state == "dead" or absf(e.position.y - position.y) > 1.2:
				continue
			var away: Vector3 = position - e.position
			away.y = 0
			var mn: float = radius + e.radius
			var l := away.length()
			if l < mn and l > 0.001:
				var np: Vector3 = game.tower.map.constrain(position, position + away / l * (mn - l) * 0.5, radius, false, height)
				position.x = np.x
				position.z = np.z

	func hurt(amount: float, dir: Vector3, heavy: bool, knock := Vector3.ZERO, _how := "") -> void:
		if state == "dead" or state == "gone":
			return
		hp -= amount * (1.4 if state == "down" else 1.0)
		flash_t = 0.09
		overlay(load("res://scripts/foes.gd").flash_mat())
		if hp <= 0.0:
			die(knock if knock != Vector3.ZERO else dir * 2.5)
		elif knock != Vector3.ZERO and resist > 0.0:
			vel = knock * resist
			if knock.y > 0.5:
				on_ground = false
				fall_from = position.y
			go("knock")
		elif heavy or randf() < 0.3:
			vel.x = dir.x * 2.5 * resist
			vel.z = dir.z * 2.5 * resist
			go("stagger")

	func die(knock: Vector3) -> void:
		if state == "dead":
			return
		hp = 0.0
		vel = knock * 0.7
		if knock.y > 0.5:
			on_ground = false
		go("dead")
		game.on_foe_dead(self)

	# ---------- estados comuns ----------
	func st_rise(_delta: float) -> void:
		vel.x = 0.0
		vel.z = 0.0
		var k := clampf(st / 1.0, 0.0, 1.0)
		visual.position.y = lerpf(-height, 0.0, ease(k, 0.4))
		face(to_player(), 0.1)
		if k >= 1.0:
			go("chase")

	func st_chase(delta: float) -> void:
		var d := to_player()
		if d.length() < reach and level_with_player():
			go("windup")
			return
		if d.length() > 22.0 or absf(game.player.position.y - position.y) > 9.0:
			stop(delta)
			return
		move_to(nav_target(), speed, delta)

	func st_windup(delta: float) -> void:
		stop(delta)
		face(to_player(), delta * 4.0)
		if st > windup:
			go("strike")

	func en_strike() -> void:
		struck = false
		var f := forward()
		vel.x = f.x * 2.6
		vel.z = f.z * 2.6

	func st_strike(delta: float) -> void:
		stop(delta, 14.0)
		if not struck and st > 0.11:
			struck = true
			var d := to_player()
			if d.length() < reach + 0.45 and level_with_player() and (d.length() < 0.6 or d.normalized().dot(forward()) > 0.35):
				game.damage_player(dmg, position)
		if st > 0.35:
			go("recover")

	func st_recover(delta: float) -> void:
		stop(delta)
		if st > recover:
			go("chase")

	func st_stagger(delta: float) -> void:
		stop(delta)
		if st > 0.5:
			go("chase")

	func st_knock(_delta: float) -> void:
		if on_ground and st > 0.15:
			go("down")

	func st_down(delta: float) -> void:
		stop(delta, 14.0)
		if st > 1.0:
			go("getup")

	func st_getup(delta: float) -> void:
		stop(delta)
		if st > 0.55:
			go("chase")

	func en_dead() -> void:
		overlay(null)

	func st_dead(delta: float) -> void:
		if on_ground:
			stop(delta, 12.0)
		if st > 3.0:
			visual.position.y -= delta * 0.5
		if st > 4.6:
			state = "gone"
			game.enemies.erase(self)   # sai da lista antes de ser apagado da memória
			queue_free()

# ---------- caranguejo que mora num capacete de escafandro ----------
class Crab extends Foe:
	var legs: Array = []
	var claws: Array = []
	var shell: Node3D
	var ph := 0.0
	var roll_v := 0.0
	var hit: Array = []

	func build() -> void:
		kind = "crab"
		hp = 34.0
		speed = 2.7
		dmg = 8.0
		reach = 1.15
		windup = 0.45
		recover = 0.8
		radius = 0.46
		height = 0.85
		aim_y = 0.45
		parts_value = 1
		shell = Node3D.new()
		shell.position.y = 0.46
		visual.add_child(shell)
		var cache: Dictionary = load("res://scripts/foes.gd")._cache
		if not cache.has("crab"):
			cache["crab"] = _meshes()
		var m: Dictionary = cache["crab"]
		_mi(shell, m["helmet"], Vector3.ZERO)
		for side in [-1.0, 1.0]:
			for i in 3:
				var leg := Node3D.new()
				leg.position = Vector3(side * 0.24, -0.14, 0.16 - i * 0.19)
				leg.rotation.y = side * (i - 1) * -0.45
				shell.add_child(leg)
				var mi := _mi(leg, m["leg"], Vector3.ZERO)
				mi.scale.x = side
				legs.append(leg)
			var claw := Node3D.new()
			claw.position = Vector3(side * 0.22, -0.12, 0.28)
			shell.add_child(claw)
			var c := _mi(claw, m["claw"], Vector3.ZERO)
			c.scale = Vector3(side, 1, 1) * (1.25 if side > 0 else 0.9)
			claws.append(claw)

	func _mi(parent: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		return mi

	func _meshes() -> Dictionary:
		var brass := Kit.mat("brass", 2.0, 0.3, 0.85, Color(1.15, 1.05, 0.9))
		var shellm := Kit.mat("shell", 2.0, 0.45)
		var dark := Kit.mat("", 1.0, 0.2, 0.3, Color(0.015, 0.03, 0.035))
		var eye := Kit.glow(Color(1.0, 0.55, 0.15), 2.0)
		var h := Kit.Builder.new()
		h.blob(brass, Vector3(0, 0.02, -0.04), Vector3(0.34, 0.33, 0.36), 10, 16)
		h.bar(brass, Vector3(0, -0.2, -0.04), Vector3(0, -0.29, -0.04), 0.36, 0.4, 18)
		for i in 12:
			var a := TAU * i / 12
			h.blob(brass, Vector3(sin(a) * 0.39, -0.245, cos(a) * 0.39 - 0.04), Vector3(0.028, 0.028, 0.028), 4, 6)
		# vigia da frente e dos lados
		for v in [[Vector3(0, 0.03, 0.31), Vector3(0, 0, 1), 0.15], [Vector3(0.31, 0.06, -0.02), Vector3(1, 0, 0), 0.09], [Vector3(-0.31, 0.06, -0.02), Vector3(-1, 0, 0), 0.09]]:
			var c: Vector3 = v[0]
			var n: Vector3 = v[1]
			var r: float = v[2]
			h.bar(brass, c - n * 0.06, c + n * 0.03, r + 0.035, r + 0.02, 14)
			h.bar(dark, c, c + n * 0.035, r, r, 14)
		h.bar(brass, Vector3(0, 0.33, -0.05), Vector3(0, 0.42, -0.05), 0.07, 0.05, 10)
		h.bar(brass, Vector3(-0.15, 0.3, -0.2), Vector3(-0.2, 0.34, -0.38), 0.035, 0.035, 8)
		# olhos em hastes saindo pela vigia quebrada
		for side in [-1.0, 1.0]:
			h.bar(shellm, Vector3(side * 0.06, -0.03, 0.3), Vector3(side * 0.1, 0.1, 0.45), 0.022, 0.018, 6)
			h.blob(eye, Vector3(side * 0.1, 0.12, 0.46), Vector3(0.035, 0.035, 0.035), 5, 8)
			h.bar(shellm, Vector3(side * 0.05, -0.15, 0.3), Vector3(side * 0.18, -0.2, 0.62), 0.008, 0.003, 4)
		var leg := Kit.Builder.new()
		leg.bar(shellm, Vector3.ZERO, Vector3(0.26, 0.1, 0), 0.055, 0.045, 7)
		leg.bar(shellm, Vector3(0.26, 0.1, 0), Vector3(0.43, -0.31, 0.02), 0.042, 0.008, 7)
		var claw := Kit.Builder.new()
		claw.bar(shellm, Vector3.ZERO, Vector3(0.12, 0.02, 0.18), 0.055, 0.065, 8)
		claw.blob(shellm, Vector3(0.13, 0.04, 0.29), Vector3(0.1, 0.08, 0.14), 7, 10, Color.WHITE, 0.08)
		claw.bar(shellm, Vector3(0.09, 0.06, 0.38), Vector3(0.11, 0.05, 0.53), 0.035, 0.004, 6)
		claw.bar(shellm, Vector3(0.18, -0.01, 0.37), Vector3(0.13, 0.01, 0.51), 0.028, 0.004, 6)
		return {"helmet": h.mesh(), "leg": leg.mesh(), "claw": claw.mesh()}

	func hurt(amount: float, dir: Vector3, heavy: bool, knock := Vector3.ZERO, how := "") -> void:
		if how == "kick" and state != "dead":
			hp -= amount
			if hp > 0.0:
				var s: float = game.tower.map.s_of(position)
				roll_v = 8.0 * (1.0 if dir.dot(Vector3(cos(s), 0, -sin(s))) >= 0.0 else -1.0)
				vel = dir * 6.0 + Vector3(0, 2.8, 0)
				on_ground = false
				go("roll")
				return
		super(amount, dir, heavy, knock, how)

	func en_roll() -> void:
		hit = []
		game.sfx.play("shell", -2.0, 0.2)

	# encolhido no capacete, rola escada abaixo derrubando quem estiver no caminho
	func st_roll(delta: float) -> void:
		var map = game.tower.map
		var r := Map.radial(position)
		var s: float = map.s_of(position)
		if on_ground and s > Map.START and s < map.s_end:
			var slope: float = (map.height(s + 0.08) - map.height(s - 0.08)) / (0.16 * r)
			roll_v += -9.0 * slope * delta * 3.0 - signf(roll_v) * 1.6 * delta
			var tg := Vector3(cos(s), 0, -sin(s))
			var out := Vector3(position.x, 0, position.z) / maxf(r, 0.1)
			var want := tg * roll_v + out * (Map.MID - r) * 0.5
			vel.x = lerpf(vel.x, want.x, minf(1.0, delta * 4.0))
			vel.z = lerpf(vel.z, want.z, minf(1.0, delta * 4.0))
		elif on_ground:
			stop(delta, 5.0)
		var speed_now := Vector2(vel.x, vel.z).length()
		for e in game.enemies:
			if e != self and e.state != "dead" and not hit.has(e) and speed_now > 2.5 and e.position.distance_to(position) < e.radius + 0.55:
				hit.append(e)
				e.hurt(34.0, Vector3(vel.x, 0, vel.z).normalized(), true, Vector3(vel.x * 0.6, 3.6, vel.z * 0.6))
				game.sfx.play("hit", 0.0, 0.2)
		if st > 2.6 or (speed_now < 1.0 and st > 0.9 and on_ground):
			go("getup")

	func animate(delta: float) -> void:
		var v := Vector2(vel.x, vel.z).length()
		ph += delta * (4.0 + v * 5.0)
		var rolling := state == "roll"
		if rolling:
			shell.rotation.x += delta * v * 2.6
		else:
			shell.rotation.x = lerp_angle(shell.rotation.x, 0.0, minf(1.0, delta * 8.0))
		for i in legs.size():
			var leg: Node3D = legs[i]
			leg.scale = leg.scale.lerp(Vector3.ONE * (0.25 if rolling else 1.0), minf(1.0, delta * 10.0))
			leg.rotation.z = sin(ph + i * 2.1) * (0.22 if v > 0.3 else 0.04) * (1.0 if i < 3 else -1.0)
		var lift := 0.0
		if state == "windup":
			lift = -1.1
		elif state == "strike":
			lift = 0.35
		for i in claws.size():
			var c: Node3D = claws[i]
			c.rotation.x = lerpf(c.rotation.x, lift + sin(t * 3.0 + i * 2.0) * 0.1, minf(1.0, delta * 14.0))
			c.scale = c.scale.lerp(Vector3.ONE * (0.3 if rolling else 1.0), minf(1.0, delta * 10.0))
		var tilt := 0.0
		if state == "dead":
			tilt = PI * 0.75
		elif state == "down":
			tilt = PI * 0.9
		elif state == "stagger":
			tilt = -0.4
		visual.rotation.z = lerp_angle(visual.rotation.z, tilt, minf(1.0, delta * 8.0))
		shell.position.y = 0.46 + (absf(sin(ph)) * 0.035 if v > 0.3 and not rolling else 0.0)

# ---------- bonecos com esqueleto ----------
class Man extends Foe:
	var body
	var ph := 0.0
	var lean := 0.0

	func animate(delta: float) -> void:
		var v := Vector2(vel.x, vel.z).length()
		ph += delta * v * 3.3
		var pose: Dictionary = body.walk(ph, clampf(v / maxf(speed, 0.1), 0.0, 1.0), t)
		var rate := 12.0
		var tilt := 0.0
		var lift := 0.0
		match state:
			"windup", "strike", "recover":
				pose.merge(attack_pose(), true)
				rate = 18.0 if state == "strike" else 8.0
			"stagger":
				pose.merge({"spine_01": Vector3(-0.3, 0, 0), "spine_03": Vector3(-0.3, 0.2, 0), "head": Vector3(-0.4, 0, 0.2), "upperarm_l": Vector3(0.4, 0, 0.5), "upperarm_r": Vector3(0.4, 0, -0.5)}, true)
			"knock", "down":
				tilt = -1.45
				lift = 0.16
				pose = {"upperarm_l": Vector3(-1.6, 0, 0.3), "upperarm_r": Vector3(-1.2, 0, -0.5), "thigh_l": Vector3(-0.5, 0, 0.1), "calf_l": Vector3(0.9, 0, 0), "thigh_r": Vector3(-0.15, 0, -0.1), "head": Vector3(0.4, 0.3, 0)}
				rate = 9.0
			"getup":
				tilt = -0.3
				pose = {"spine_01": Vector3(0.6, 0, 0), "thigh_l": Vector3(-1.2, 0, 0), "calf_l": Vector3(1.6, 0, 0), "upperarm_l": Vector3(-0.6, 0, 0)}
				rate = 7.0
			"dead":
				tilt = -1.52
				lift = 0.14
				pose = {"upperarm_l": Vector3(-0.3, 0, 0.6), "upperarm_r": Vector3(-0.1, 0, -0.9), "thigh_l": Vector3(-0.1, 0, 0.2), "thigh_r": Vector3(0, 0, -0.15), "head": Vector3(0.2, 0.7, 0), "lowerarm_r": Vector3(-0.5, 0, 0)}
				rate = 6.0
		style(pose)
		body.pose(pose, delta, rate)
		lean = lerpf(lean, tilt, minf(1.0, delta * 7.0))
		body.rotation.x = lean
		body.position.y = lerpf(body.position.y, lift, minf(1.0, delta * 7.0))

	func style(_p: Dictionary) -> void:
		pass

	func attack_pose() -> Dictionary:
		if state == "windup":
			return {"upperarm_r": Vector3(-2.7, 0, -0.1), "lowerarm_r": Vector3(-0.8, 0, 0), "spine_01": Vector3(-0.15, -0.3, 0), "spine_03": Vector3(-0.2, -0.3, 0), "upperarm_l": Vector3(-0.6, 0, 0), "head": Vector3(0.1, 0.3, 0)}
		if state == "strike":
			return {"upperarm_r": Vector3(-0.55, 0, 0.25), "lowerarm_r": Vector3(-0.15, 0, 0), "spine_01": Vector3(0.45, 0.25, 0), "spine_03": Vector3(0.3, 0.3, 0), "upperarm_l": Vector3(0.5, 0, 0)}
		return {"upperarm_r": Vector3(-0.3, 0, 0.1), "spine_01": Vector3(0.3, 0, 0)}

class Drowned extends Man:
	var limp := 0.0

	# curvado, cabeça caída para um lado, mancando e arrastando o croque
	func style(p: Dictionary) -> void:
		if state in ["rise", "chase", "recover"]:
			limp = ph
			p["spine_01"] = Vector3(0.36 + sin(limp) * 0.07, 0, 0.07)
			p["spine_03"] = Vector3(0.26, sin(limp) * 0.1, 0.06)
			p["head"] = Vector3(-0.22, sin(t * 0.7) * 0.15, 0.46 + sin(t * 2.6) * 0.05)
			p["upperarm_l"] = Vector3(-0.55 + sin(limp) * 0.14, 0, -0.1)
			p["lowerarm_l"] = Vector3(-0.5, 0, 0)
			p["upperarm_r"] = Vector3(0.18, 0, 0.22)
			p["lowerarm_r"] = Vector3(-0.15, 0, 0)

	func build() -> void:
		kind = "drowned"
		hp = 62.0
		speed = 1.9 + randf() * 0.35
		dmg = 14.0
		reach = 1.75
		windup = 0.62
		recover = 0.9
		radius = 0.42
		height = 1.75
		aim_y = 1.15
		parts_value = 2
		body = Humanoid.new()
		visual.add_child(body)
		body.setup("afogado", 1.0)
		# croque (vara com gancho) na mão direita
		var at: Node3D = body.attach("hand_r")
		var b := Kit.Builder.new()
		var wood := Kit.mat("wood", 1.0, 0.7)
		var iron := Kit.mat("rust", 2.0, 0.5, 0.5)
		b.bar(wood, Vector3(0, -0.04, -0.35), Vector3(0, -0.04, 0.95), 0.022, 0.022, 7)
		b.bar(iron, Vector3(0, -0.04, 0.95), Vector3(0, -0.04, 1.12), 0.03, 0.008, 7)
		b.bar(iron, Vector3(0, -0.04, 0.97), Vector3(0, -0.2, 1.05), 0.018, 0.018, 6)
		b.bar(iron, Vector3(0, -0.2, 1.05), Vector3(0, -0.21, 0.9), 0.018, 0.004, 6)
		b.node(at).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# o sineiro carrega o sino do farol nas costas e chama os outros
class Bell extends Man:
	var cool := 4.0
	var rung := 0

	func build() -> void:
		kind = "bell"
		title = "O Sineiro"
		hp = 150.0
		speed = 1.25
		dmg = 20.0
		reach = 1.8
		windup = 0.85
		recover = 1.1
		radius = 0.55
		height = 1.9
		aim_y = 1.25
		resist = 0.45
		parts_value = 8
		body = Humanoid.new()
		visual.add_child(body)
		body.setup("sineiro", 1.1)
		var at: Node3D = body.attach("spine_03")
		var brass := Kit.mat("brass", 1.5, 0.3, 0.85, Color(1.1, 0.95, 0.7))
		var wood := Kit.mat("wood", 1.0, 0.7)
		var rope := Kit.mat("canvas", 6.0, 1.0, 0.0, Color(0.9, 0.75, 0.5))
		var b := Kit.Builder.new()
		# c = centro do sino; "up" desfaz a inclinação das costas, para o sino ficar a prumo
		var c := Vector3(0, 0.66, -0.56)
		var up := Basis(Vector3.RIGHT, -0.5)
		var at_c := func(x: float, y: float, z := 0.0) -> Vector3: return c + up * Vector3(x, y, z)
		b.blob(brass, at_c.call(0.0, 0.2), Vector3(0.26, 0.21, 0.26), 8, 16, Color.WHITE, 0.0, up)
		b.bar(brass, at_c.call(0.0, -0.2), at_c.call(0.0, 0.22), 0.31, 0.255, 18)
		b.bar(brass, at_c.call(0.0, -0.3), at_c.call(0.0, -0.2), 0.45, 0.31, 18)
		b.bar(brass, at_c.call(0.0, -0.35), at_c.call(0.0, -0.3), 0.44, 0.46, 18)
		b.bar(brass, at_c.call(0.0, 0.36), at_c.call(0.0, 0.46), 0.07, 0.05, 8)
		b.bar(wood, at_c.call(-0.66, 0.48), at_c.call(0.66, 0.48), 0.062, 0.062, 8)
		for side in [-1.0, 1.0]:
			b.bar(wood, at_c.call(side * 0.56, 0.54), Vector3(side * 0.24, 0.05, -0.1), 0.04, 0.04, 6)
			b.bar(rope, at_c.call(side * 0.56, 0.48), Vector3(side * 0.17, 0.12, 0.13), 0.022, 0.022, 5)
			b.bar(rope, Vector3(side * 0.17, 0.12, 0.13), Vector3(-side * 0.1, -0.24, 0.14), 0.022, 0.022, 5)
		b.node(at).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	func st_chase(delta: float) -> void:
		cool -= delta
		if cool <= 0.0 and to_player().length() < 14.0 and level_with_player(3.0):
			go("ring")
			return
		super(delta)

	# anda dobrado com o peso do sino
	func style(p: Dictionary) -> void:
		if state in ["rise", "chase", "recover"]:
			p["spine_01"] = Vector3(0.34, 0, 0)
			p["spine_03"] = Vector3(0.22, 0, 0)
			p["head"] = Vector3(-0.5, 0, 0)
			p["upperarm_l"] = Vector3(-0.3, 0, -0.1)
			p["upperarm_r"] = Vector3(-0.3, 0, 0.1)

	func en_ring() -> void:
		rung = 0

	func st_ring(delta: float) -> void:
		stop(delta)
		face(to_player(), delta * 3.0)
		if rung < 3 and st > 0.35 + rung * 0.45:
			rung += 1
			game.sfx.play("bell", 0.0, 0.03)
			game.shake(0.18)
		if st > 1.8:
			cool = 11.0
			game.bell_call(self)
			go("chase")

	func animate(delta: float) -> void:
		super(delta)
		if state == "ring":
			var w := sin(st * 14.0)
			body.pose({"upperarm_l": Vector3(-2.4, 0, 0.3), "upperarm_r": Vector3(-2.4, 0, -0.3), "spine_01": Vector3(0.35 + w * 0.25, 0, 0), "spine_03": Vector3(0.2 + w * 0.2, w * 0.2, 0), "head": Vector3(-0.5, 0, 0)}, delta, 9.0)

# ---------- o velho faroleiro que o mar devolveu ----------
class Keeper extends Man:
	var weight: Node3D
	var links: Array = []
	var ball := Vector3.ZERO
	var ring: MeshInstance3D
	var ring_r := -1.0
	var ring_hit := false
	var swing_a := 0.0
	var phase := 1
	var pain := 0.0
	var throw_cool := 6.0
	var last := ""
	var hit_done := false

	func build() -> void:
		kind = "keeper"
		title = "O Faroleiro"
		hp = 720.0
		speed = 1.6
		dmg = 22.0
		reach = 3.3
		radius = 0.62
		height = 2.3
		aim_y = 1.6
		resist = 0.0
		parts_value = 40
		body = Humanoid.new()
		visual.add_child(body)
		body.setup("faroleiro", 1.3)
		var iron := Kit.mat("iron", 2.0, 0.4, 0.75)
		var rust := Kit.mat("rust", 2.0, 0.5, 0.5)
		weight = Node3D.new()
		weight.top_level = true
		add_child(weight)
		var b := Kit.Builder.new()
		b.bar(rust, Vector3(0, -0.22, 0), Vector3(0, 0.18, 0), 0.24, 0.24, 14)
		b.bar(iron, Vector3(0, 0.18, 0), Vector3(0, 0.3, 0), 0.16, 0.06, 14)
		b.bar(iron, Vector3(0, -0.02, 0), Vector3(0, 0.04, 0), 0.27, 0.27, 14)
		b.node(weight)
		var link := Kit.Builder.new()
		link.bar(iron, Vector3(-0.045, -0.07, 0), Vector3(-0.045, 0.07, 0), 0.016, 0.016, 4)
		link.bar(iron, Vector3(0.045, -0.07, 0), Vector3(0.045, 0.07, 0), 0.016, 0.016, 4)
		link.bar(iron, Vector3(-0.045, 0.07, 0), Vector3(0.045, 0.07, 0), 0.016, 0.016, 4)
		link.bar(iron, Vector3(-0.045, -0.07, 0), Vector3(0.045, -0.07, 0), 0.016, 0.016, 4)
		var lm := link.mesh()
		for i in 14:
			var mi := MeshInstance3D.new()
			mi.mesh = lm
			mi.top_level = true
			add_child(mi)
			links.append(mi)
		ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.9
		tm.outer_radius = 1.0
		tm.rings = 48
		tm.ring_segments = 4
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = Color(0.65, 0.85, 0.95, 0.7)
		rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.material = rm
		ring.mesh = tm
		ring.top_level = true
		ring.visible = false
		add_child(ring)
		ball = position

	func st_rise(delta: float) -> void:
		super(delta)
		if state == "chase":
			game.sfx.play("groan", 2.0)
			go("roar")

	func st_chase(delta: float) -> void:
		throw_cool -= delta
		var d := to_player().length()
		if d < 3.3 and level_with_player(1.8):
			var pick := "slam" if (last == "sweep" or (last != "slam" and randf() < 0.4)) else "sweep"
			last = pick
			go(pick + "_windup")
			return
		if throw_cool <= 0.0 and d > 3.8:
			go("throw")
			return
		var goal: Vector3 = game.player.position
		var a := Vector2(position.x, position.z)
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, a, Vector2(goal.x, goal.z))
		if near.length() < 1.9 and a.distance_to(Vector2(goal.x, goal.z)) > 2.5:
			var turn := signf(wrapf(Map.theta(goal) - Map.theta(position), -PI, PI))
			goal = Map.polar(Map.theta(position) + turn * 0.7, 3.0, position.y)
		move_to(goal, speed * (1.0 + 0.2 * (phase - 1)), delta)

	func _tempo() -> float:
		return 1.0 - 0.14 * (phase - 1)

	func st_sweep_windup(delta: float) -> void:
		stop(delta)
		face(to_player(), delta * 3.0)
		if st > 0.95 * _tempo():
			go("sweep")

	func en_sweep() -> void:
		hit_done = false
		swing_a = rotation.y + PI * 0.7
		game.sfx.play("heavy", 2.0, 0.1)

	# a corrente gira em volta dele: pule por cima
	func st_sweep(delta: float) -> void:
		stop(delta)
		var dur := 0.62 * _tempo()
		var a0 := swing_a - (st - delta) / dur * TAU
		var a1 := swing_a - st / dur * TAU
		var d := to_player()
		var pa := atan2(d.x, d.z)
		if not hit_done and d.length() < 3.6 and d.length() > 0.5 and fposmod(a0 - pa, TAU) <= fposmod(a0 - a1, TAU) + 0.1 and game.player.position.y - position.y < 0.75 and level_with_player(2.0):
			hit_done = true
			game.damage_player(dmg, position, d.normalized() * 8.0)
		if st > dur:
			go("recover")
			recover = 0.9 * _tempo()

	func st_slam_windup(delta: float) -> void:
		stop(delta)
		face(to_player(), delta * 4.0)
		if st > 1.05 * _tempo():
			go("slam")

	func en_slam() -> void:
		hit_done = false

	# a pancada levanta uma onda que corre pelo chão: pule quando chegar
	func st_slam(delta: float) -> void:
		stop(delta)
		if not hit_done and st > 0.14:
			hit_done = true
			ring_r = 0.3
			ring_hit = false
			game.sfx.play("thunder", -2.0, 0.2)
			game.shake(0.8)
			game.vibrate(120)
			game.tower.splinter(position + forward() * 2.0, forward(), 6)
		if st > 0.55:
			go("recover")
			recover = 1.25 * _tempo()

	func en_throw() -> void:
		hit_done = false

	func st_throw(delta: float) -> void:
		stop(delta)
		face(to_player(), delta * 6.0)
		if not hit_done and st > 0.7:
			hit_done = true
			game.throw_fire(position + Vector3(0, 2.4, 0) + forward() * 0.6, game.player.position)
		if st > 1.15:
			throw_cool = 7.0 - phase
			go("chase")

	func en_roar() -> void:
		game.sfx.play("boss", 2.0)
		game.shake(0.5)

	func st_roar(delta: float) -> void:
		stop(delta)
		face(to_player(), delta * 3.0)
		if st > 1.3:
			go("chase")

	func st_stagger(delta: float) -> void:
		stop(delta)
		if st > 1.7:
			pain = 0.0
			go("chase")

	func hurt(amount: float, _dir: Vector3, heavy: bool, _knock := Vector3.ZERO, how := "") -> void:
		if state == "dead" or state == "gone" or state == "rise" or state == "roar":
			return
		if how == "kick":
			amount *= 0.6
		hp -= amount * (1.5 if state == "stagger" else 1.0)
		flash_t = 0.09
		overlay(load("res://scripts/foes.gd").flash_mat())
		if hp <= 0.0:
			die(Vector3.ZERO)
			return
		var want := 1 if hp > max_hp * 0.66 else (2 if hp > max_hp * 0.33 else 3)
		if want > phase:
			phase = want
			ring_r = -1.0
			game.keeper_calls(phase)
			go("roar")
			return
		if state != "stagger":
			pain += amount * (1.6 if heavy else 1.0)
			if pain > 130.0 and state in ["chase", "recover", "sweep_windup", "slam_windup"]:
				game.sfx.play("groan", 0.0, 0.1)
				go("stagger")

	func step(delta: float) -> void:
		super(delta)
		if state == "gone":
			return
		# fica na sala da lanterna
		var map = game.tower.map
		var r := Map.radial(position)
		if map.in_hole(Map.theta(position), r) and position.y > map.top_y - 0.5:
			position *= Vector3((Map.RIN - 0.2) / r, 1, (Map.RIN - 0.2) / r)
		_weight(delta)
		if ring_r >= 0.0:
			ring_r += delta * 8.5
			ring.visible = true
			ring.global_position = Vector3(position.x, map.top_y + 0.08, position.z)
			ring.scale = Vector3(ring_r, 1.0, ring_r)
			var d := to_player().length()
			if not ring_hit and absf(d - ring_r) < 0.45:
				ring_hit = true
				if game.player.position.y - map.top_y < 0.35:
					game.damage_player(16.0, position, to_player().normalized() * 5.0)
			if ring_r > 9.0:
				ring_r = -1.0
				ring.visible = false

	func _weight(delta: float) -> void:
		var hand := position + Vector3(0, 1.45, 0) + forward() * 0.35 + Vector3(-forward().z, 0, forward().x) * 0.55
		var want := hand + Vector3(0, -1.2, 0) + forward() * 0.2
		var rate := 7.0
		match state:
			"sweep_windup":
				var a := rotation.y + PI * 0.7
				want = position + Vector3(sin(a) * 2.2, 1.1, cos(a) * 2.2)
			"sweep":
				var a := swing_a - st / (0.62 * _tempo()) * TAU
				want = position + Vector3(sin(a) * 3.1, 0.75, cos(a) * 3.1)
				rate = 40.0
			"slam_windup":
				want = position + Vector3(0, 3.7, 0) - forward() * 0.6
			"slam":
				want = position + forward() * 2.1 + Vector3(0, 0.25, 0)
				rate = 30.0
			"dead":
				want = position + forward() * 1.6 + Vector3(0, 0.25, 0)
		ball = ball.lerp(want, minf(1.0, delta * rate))
		weight.global_position = ball
		for i in links.size():
			var k := (i + 0.5) / links.size()
			var p: Vector3 = hand.lerp(ball + Vector3(0, 0.28, 0), k)
			p.y -= sin(k * PI) * (0.25 if state != "sweep" else 0.05)
			var link: MeshInstance3D = links[i]
			var dir := (ball - hand).normalized()
			var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
			link.global_transform = Transform3D(Basis(side, dir, side.cross(dir)).rotated(dir, PI * 0.5 * (i % 2)), p)

	func attack_pose() -> Dictionary:
		return {"upperarm_r": Vector3(-0.5, 0, 0), "spine_01": Vector3(0.3, 0, 0)}

	func animate(delta: float) -> void:
		super(delta)
		match state:
			"sweep_windup":
				body.pose({"spine_01": Vector3(0.1, -0.7, 0), "spine_03": Vector3(0, -0.6, 0), "upperarm_r": Vector3(0.6, 0, -0.9), "upperarm_l": Vector3(-0.8, 0, 0), "head": Vector3(0, 0.6, 0)}, delta, 6.0)
			"sweep":
				body.pose({"spine_01": Vector3(0.2, 0.6, 0), "spine_03": Vector3(0.1, 0.6, 0), "upperarm_r": Vector3(-1.4, 0, -0.4), "upperarm_l": Vector3(0.3, 0, 0.6)}, delta, 22.0)
			"slam_windup":
				body.pose({"upperarm_r": Vector3(-2.9, 0, 0), "upperarm_l": Vector3(-2.9, 0, 0), "spine_01": Vector3(-0.3, 0, 0), "spine_03": Vector3(-0.3, 0, 0), "head": Vector3(-0.2, 0, 0)}, delta, 6.0)
			"slam":
				body.pose({"upperarm_r": Vector3(-0.7, 0, 0), "upperarm_l": Vector3(-0.7, 0, 0), "spine_01": Vector3(0.7, 0, 0), "spine_03": Vector3(0.4, 0, 0), "calf_l": Vector3(0.6, 0, 0), "thigh_l": Vector3(-0.6, 0, 0)}, delta, 24.0)
			"throw":
				var a := -2.6 if st < 0.7 else -0.6
				body.pose({"upperarm_l": Vector3(a, 0, 0), "spine_03": Vector3(-0.2 if st < 0.7 else 0.3, 0, 0)}, delta, 12.0)
			"roar":
				body.pose({"upperarm_r": Vector3(-0.3, 0, -1.3), "upperarm_l": Vector3(-0.3, 0, 1.3), "spine_03": Vector3(-0.4, sin(st * 25.0) * 0.1, 0), "head": Vector3(-0.6, 0, 0)}, delta, 9.0)
			"stagger":
				body.pose({"spine_01": Vector3(0.8, 0, 0), "spine_03": Vector3(0.4, 0, 0), "head": Vector3(0.5, 0, sin(st * 5.0) * 0.3), "thigh_l": Vector3(-1.3, 0, 0), "calf_l": Vector3(1.7, 0, 0), "upperarm_r": Vector3(-0.2, 0, 0)}, delta, 9.0)

	func die(knock: Vector3) -> void:
		ring_r = -1.0
		ring.visible = false
		super(knock)

	func st_dead(delta: float) -> void:
		stop(delta)

# ---------- a moreia que mora na água do vão ----------
class Moray extends Foe:
	var segs: Array = []
	var head: Node3D
	var jaw: Node3D
	var angle := 0.0
	var cool := 2.0
	var root := Vector3.ZERO
	var target := Vector3.ZERO
	var tip := Vector3.ZERO

	func build() -> void:
		kind = "moray"
		title = "Moreia"
		hp = 46.0
		dmg = 16.0
		radius = 0.45
		height = 0.5
		aim_y = 0.0
		resist = 0.0
		can_swim = true
		parts_value = 4
		var skin := Kit.mat("shell", 1.5, 0.3, 0.0, Color(0.35, 0.62, 0.38))
		var belly := Kit.mat("", 1.0, 0.4, 0.0, Color(0.62, 0.6, 0.32))
		var tooth := Kit.mat("", 1.0, 0.3, 0.0, Color(0.85, 0.82, 0.7))
		var eye := Kit.glow(Color(0.95, 0.9, 0.2), 2.5)
		var seg := Kit.Builder.new()
		seg.blob(skin, Vector3.ZERO, Vector3(0.24, 0.24, 0.36), 7, 10)
		seg.box(skin, Vector3(0, 0.27, 0), Vector3(0.03, 0.14, 0.34))
		var sm := seg.mesh()
		for i in 18:
			var mi := MeshInstance3D.new()
			mi.mesh = sm
			mi.top_level = true
			add_child(mi)
			segs.append(mi)
		head = Node3D.new()
		head.top_level = true
		add_child(head)
		var h := Kit.Builder.new()
		h.blob(skin, Vector3(0, 0.07, 0.05), Vector3(0.24, 0.2, 0.36), 8, 12)
		for side in [-1.0, 1.0]:
			h.blob(eye, Vector3(side * 0.17, 0.16, 0.2), Vector3(0.05, 0.05, 0.05), 5, 8)
			for i in 4:
				h.bar(tooth, Vector3(side * (0.13 - i * 0.018), -0.02, 0.14 + i * 0.075), Vector3(side * (0.125 - i * 0.018), -0.11, 0.16 + i * 0.075), 0.018, 0.001, 5)
		h.node(head)
		jaw = Node3D.new()
		head.add_child(jaw)
		var j := Kit.Builder.new()
		j.blob(belly, Vector3(0, -0.1, 0.1), Vector3(0.18, 0.07, 0.3), 6, 10)
		for side in [-1.0, 1.0]:
			for i in 3:
				j.bar(tooth, Vector3(side * (0.11 - i * 0.02), -0.06, 0.2 + i * 0.07), Vector3(side * (0.11 - i * 0.02), 0.03, 0.22 + i * 0.07), 0.016, 0.001, 5)
		j.node(jaw)

	func setup(g, pos: Vector3) -> void:
		super(g, pos)
		angle = Map.theta(pos)
		go("lurk")
		_place(position)

	func _base() -> Vector3:
		return Map.polar(angle, 1.6, game.tower.water_y - 1.6)

	func step(delta: float) -> void:
		t += delta
		if flash_t > 0.0:
			flash_t -= delta
			if flash_t <= 0.0:
				overlay(null)
		think(delta)
		if state != "gone":
			_body()

	func _place(p: Vector3) -> void:
		position = p
		tip = p

	func st_lurk(delta: float) -> void:
		cool -= delta
		var p = game.player
		angle = lerp_angle(angle, Map.theta(p.position), minf(1.0, delta * 1.5))
		_place(_base())
		var near_edge: bool = Map.radial(p.position) < game.tower.map.RIN + 1.7
		var h: float = p.position.y - game.tower.water_y
		if cool <= 0.0 and near_edge and game.tower.water_y > 0.25 and h > -0.5 and h < 6.5 and game.tower.map.s_of(p.position) <= game.tower.map.s_end:
			angle = Map.theta(p.position)
			go("peek")
			game.sfx.play("eel", 2.0, 0.1)
			game.fx_splash(Map.polar(angle, 3.0, game.tower.water_y))

	func st_peek(delta: float) -> void:
		var up := Map.polar(angle, 2.6, game.tower.water_y + 0.7)
		up.y = maxf(up.y, game.player.position.y - 1.0)
		_place(tip.lerp(up, minf(1.0, delta * 4.0)))
		if st > 0.85:
			target = game.player.position + Vector3(0, 1.0, 0)
			go("lunge")

	func st_lunge(delta: float) -> void:
		struck = struck and st > delta
		_place(tip.lerp(target, minf(1.0, delta * 9.0)))
		if not struck and st > 0.3:
			struck = true
			if tip.distance_to(game.player.position + Vector3(0, 1.0, 0)) < 1.15:
				game.damage_player(dmg, position)
		if st > 0.6:
			go("back")

	func st_back(delta: float) -> void:
		_place(tip.lerp(_base(), minf(1.0, delta * 3.0)))
		if st > 1.0:
			cool = randf_range(2.5, 4.5)
			go("lurk")

	func _body() -> void:
		var b := _base()
		var mid := (b + tip) * 0.5 + Vector3(0, maxf(0.6, (tip.y - b.y) * 0.45), 0)
		mid = mid.lerp(Vector3(b.x, tip.y, b.z), 0.35)
		var prev := b
		for i in segs.size():
			var k := float(i + 1) / segs.size()
			var p := b.lerp(mid, k).lerp(mid.lerp(tip, k), k)
			p += Vector3(cos(angle), 0, -sin(angle)) * sin(k * 9.0 - t * 5.0) * 0.14 * (1.0 - k * 0.5)
			var seg: MeshInstance3D = segs[i]
			var dir := (p - prev).normalized()
			if dir.length() > 0.5:
				seg.global_transform = Transform3D(Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT), p)
				seg.scale = Vector3.ONE * (0.55 + 0.5 * sin(k * PI * 0.75))
			prev = p
		var look: Vector3 = (game.player.position + Vector3(0, 1.2, 0)) - tip
		if look.length() > 0.2:
			head.global_transform = Transform3D(Basis.looking_at(-look.normalized(), Vector3.UP), tip)
		var open := 0.75 if state == "lunge" and st < 0.32 else (0.35 if state == "peek" else 0.1)
		jaw.rotation.x = lerpf(jaw.rotation.x, open, 0.3)

	func hurt(amount: float, _dir: Vector3, _heavy: bool, _knock := Vector3.ZERO, _how := "") -> void:
		if state == "dead" or state == "gone" or state == "lurk":
			return
		hp -= amount
		flash_t = 0.09
		overlay(load("res://scripts/foes.gd").flash_mat())
		if hp <= 0.0:
			die(Vector3.ZERO)
		else:
			go("back")

	func die(_knock: Vector3) -> void:
		if state == "dead":
			return
		go("dead")
		game.on_foe_dead(self)

	func st_dead(delta: float) -> void:
		_place(tip + Vector3(0, -delta * 4.0, 0))
		if st > 2.0:
			state = "gone"
			game.enemies.erase(self)
			queue_free()

static func make(kind: String) -> Foe:
	match kind:
		"crab":
			return Crab.new()
		"drowned":
			return Drowned.new()
		"bell":
			return Bell.new()
		"keeper":
			return Keeper.new()
		"moray":
			return Moray.new()
	return Crab.new()
