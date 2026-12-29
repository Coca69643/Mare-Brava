# Criaturas: corpos rígidos segmentados, animados por código.
extends RefCounted

const Kit = preload("res://scripts/kit.gd")

static var _overlay: StandardMaterial3D
static var _ring_mat: StandardMaterial3D

class Base extends Node3D:
	var game
	var title := ""
	var hp := 40.0
	var max_hp := 40.0
	var speed := 2.0
	var radius := 0.6
	var dmg := 10.0
	var reach := 1.4
	var windup := 0.55
	var recover := 0.7
	var shells := 1
	var aim_y := 0.5
	var call_sfx := ""
	var state := "spawn"
	var st := 0.0
	var t := 0.0
	var stun_time := 0.45
	var moving := 0.0
	var knock := Vector3.ZERO
	var pull_to := Vector3.ZERO
	var pull_t := 0.0
	var struck := false
	var flash_t := 0.0
	var body: Node3D
	var parts: Array = []

	func setup(g) -> void:
		game = g
		body = Node3D.new()
		add_child(body)
		t = randf() * 10.0
		build()
		parts = body.find_children("*", "GeometryInstance3D", true, false)
		body.position.y = -1.8

	func build() -> void:
		pass

	func animate(_delta: float) -> void:
		pass

	func forward() -> Vector3:
		return Vector3(sin(rotation.y), 0, cos(rotation.y))

	func face(dir: Vector3, k: float) -> void:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), minf(1.0, k))

	func begin(s: String) -> void:
		state = s
		st = 0.0

	func step(delta: float) -> void:
		t += delta
		st += delta
		if flash_t > 0.0:
			flash_t -= delta
			if flash_t <= 0.0:
				for p in parts:
					p.material_overlay = null
		var to: Vector3 = game.player.position - position
		to.y = 0
		var d := to.length()
		var dir := to / maxf(d, 0.001)
		moving = 0.0
		match state:
			"spawn":
				body.position.y = lerpf(-1.8, 0.0, ease(clampf(st / 0.9, 0.0, 1.0), 0.4))
				face(dir, delta * 6.0)
				if st > 0.9:
					begin("chase")
			"chase":
				face(dir, delta * 7.0)
				think(d, dir, delta)
			"windup":
				face(dir, delta * 2.5)
				if st > windup:
					begin("strike")
					struck = false
			"strike":
				if not struck and st > 0.1:
					struck = true
					do_strike()
				lunge(delta)
				if st > 0.3:
					begin("recover")
			"recover":
				if st > recover:
					begin("chase")
			"stun":
				if st > stun_time:
					begin("chase")
			"dead":
				body.position.y -= delta * (0.15 if st < 0.5 else 1.1)
				body.rotation.z = move_toward(body.rotation.z, 1.3, delta * 4.0)
				if st > 1.7:
					game.enemies.erase(self)   # sai da lista antes de ser apagado da memória
					queue_free()
				return
		if pull_t > 0.0:
			pull_t -= delta
			position = position.lerp(pull_to, minf(1.0, delta * 11.0))
		position += knock * delta
		knock = knock.lerp(Vector3.ZERO, minf(1.0, delta * 8.0))
		for e in game.enemies:
			if e != self and e.state != "dead":
				var away: Vector3 = position - e.position
				away.y = 0
				var mn: float = radius + e.radius
				var l := away.length()
				if l < mn and l > 0.001:
					position += away / l * (mn - l) * 0.5
		var me: Vector3 = position - game.player.position
		me.y = 0
		var mn2 := radius + 0.3
		if me.length() < mn2 and me.length() > 0.001:
			position += me.normalized() * (mn2 - me.length())
		position = game.level.collide(position, radius * 0.8)
		animate(delta)

	func think(d: float, dir: Vector3, delta: float) -> void:
		if d <= reach:
			begin("windup")
			if call_sfx != "":
				game.sfx.play(call_sfx, -4.0, 0.12)
		else:
			walk(dir, delta)

	func walk(dir: Vector3, delta: float) -> void:
		moving = 1.0
		position += dir * speed * delta

	func lunge(_delta: float) -> void:
		pass

	func do_strike() -> void:
		var to: Vector3 = game.player.position - position
		to.y = 0
		if to.length() < reach + 0.45 and to.normalized().dot(forward()) > 0.45:
			game.damage_player(dmg, position)

	func hurt(amount: float, dir: Vector3, heavy: bool) -> void:
		if state == "dead" or state == "spawn" and st < 0.45:
			return
		hp -= amount
		flash_t = 0.1
		for p in parts:
			p.material_overlay = _ov()
		knock += dir * (7.0 if heavy else 3.0) * resist()
		if hp <= 0.0:
			begin("dead")
			game.on_enemy_dead(self)
		elif staggers(heavy):
			stun_time = 0.6 if heavy else 0.3
			begin("stun")

	func staggers(heavy: bool) -> bool:
		return heavy or state != "strike"

	func resist() -> float:
		return 1.0

	func _ov() -> Material:
		var C = load("res://scripts/creatures.gd")
		return C.overlay()

	func piece(parent: Node3D, b, pos := Vector3.ZERO) -> MeshInstance3D:
		return b.node(parent, pos)

static func overlay() -> StandardMaterial3D:
	if _overlay == null:
		_overlay = StandardMaterial3D.new()
		_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_overlay.albedo_color = Color(1.0, 0.85, 0.7, 0.55)
	return _overlay

class Crab extends Base:
	var legs: MultiMesh
	var arms: Array[Node3D] = []
	var pincers: Array[Node3D] = []

	func build() -> void:
		title = "Caranguejo"
		hp = 44.0; speed = 2.5; radius = 0.62; dmg = 11.0; reach = 1.45
		windup = 0.55; recover = 0.75; aim_y = 0.5; call_sfx = "crab"
		var shell := Kit.mat("shell", 1.0, 0.32, 0.15)
		var belly := Kit.mat("shell", 1.6, 0.5, 0.0, Color(1.35, 1.2, 0.95))
		var eye := Kit.mat("", 1.0, 0.05, 0.3, Color(0.02, 0.02, 0.02))
		var b := Kit.Builder.new()
		b.blob(shell, Vector3(0, 0.5, -0.02), Vector3(0.58, 0.27, 0.45), 10, 18, Color.WHITE, 0.07)
		b.blob(belly, Vector3(0, 0.39, 0.06), Vector3(0.45, 0.18, 0.36), 7, 12)
		for i in 9:
			var a := -1.4 + i * 0.35
			var p := Vector3(sin(a) * 0.55, 0.54, cos(a) * 0.42 - 0.02)
			b.bar(shell, p, p + Vector3(sin(a) * 0.14, 0.05, cos(a) * 0.12), 0.035, 0.003, 5)
		for x in [-0.15, 0.15]:
			b.bar(shell, Vector3(x, 0.62, 0.34), Vector3(x * 1.3, 0.82, 0.44), 0.035, 0.028, 6)
			b.blob(eye, Vector3(x * 1.32, 0.84, 0.445), Vector3(0.05, 0.05, 0.05), 5, 8)
			b.bar(belly, Vector3(x * 0.5, 0.42, 0.4), Vector3(x * 0.8, 0.33, 0.47), 0.04, 0.012, 5)
		b.node(body)
		var lb := Kit.Builder.new()
		lb.bar(shell, Vector3.ZERO, Vector3(0.34, 0.2, 0), 0.075, 0.058, 6)
		lb.bar(shell, Vector3(0.34, 0.2, 0), Vector3(0.6, -0.13, 0), 0.06, 0.038, 6)
		lb.bar(shell, Vector3(0.6, -0.13, 0), Vector3(0.68, -0.44, 0), 0.036, 0.006, 5)
		legs = MultiMesh.new()
		legs.transform_format = MultiMesh.TRANSFORM_3D
		legs.mesh = lb.mesh()
		legs.instance_count = 8
		var mm := MultiMeshInstance3D.new()
		mm.multimesh = legs
		body.add_child(mm)
		for s in [-1.0, 1.0]:
			var arm := Node3D.new()
			arm.position = Vector3(s * 0.4, 0.47, 0.28)
			body.add_child(arm)
			var ab := Kit.Builder.new()
			ab.bar(shell, Vector3.ZERO, Vector3(s * 0.24, 0.05, 0.24), 0.1, 0.085, 8)
			ab.blob(shell, Vector3(s * 0.22, 0.06, 0.47), Vector3(0.15, 0.13, 0.25), 8, 10, Color.WHITE, 0.06)
			ab.bar(belly, Vector3(s * 0.22, 0.01, 0.6), Vector3(s * 0.13, 0.0, 0.93), 0.075, 0.006, 6)
			ab.node(arm)
			var pin := Node3D.new()
			pin.position = Vector3(s * 0.22, 0.11, 0.6)
			arm.add_child(pin)
			var pb := Kit.Builder.new()
			pb.bar(belly, Vector3.ZERO, Vector3(-s * 0.08, -0.03, 0.34), 0.065, 0.005, 6)
			pb.node(pin)
			arms.append(arm)
			pincers.append(pin)

	func animate(delta: float) -> void:
		var i := 0
		for s in [-1.0, 1.0]:
			for k in 4:
				var ph := t * 13.0 + k * 1.7 + (0.0 if s > 0 else PI)
				var lift := maxf(0.0, sin(ph)) * 0.35 * moving
				var yaw: float = (0.0 if s > 0 else PI) - s * (0.6 - k * 0.36 + cos(ph) * 0.18 * moving)
				var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, lift)
				legs.set_instance_transform(i, Transform3D(basis, Vector3(s * 0.4, 0.45, 0.17 - k * 0.15)))
				i += 1
		var raise := sin(t * 2.3) * 0.08
		var open := 0.15
		var push := 0.28
		if state == "windup":
			raise = -0.85 * clampf(st / windup, 0.0, 1.0)
			open = -0.6
			push = 0.15
		elif state == "strike":
			raise = 0.15
			push = 0.55
			open = 0.25
		for n in 2:
			var s := -1.0 if n == 0 else 1.0
			arms[n].rotation.x = lerpf(arms[n].rotation.x, raise, minf(1.0, delta * 16.0))
			arms[n].position.z = lerpf(arms[n].position.z, push, minf(1.0, delta * 18.0))
			arms[n].rotation.y = -s * 0.12
			pincers[n].rotation.x = lerpf(pincers[n].rotation.x, open, minf(1.0, delta * 14.0))

class Eel extends Base:
	const N := 14
	var seg: MultiMesh
	var head: Node3D
	var jaw: Node3D
	var head_y := 0.75

	func build() -> void:
		title = "Moreia"
		body.scale = Vector3.ONE * 1.3
		hp = 30.0; speed = 3.0; radius = 0.42; dmg = 14.0; reach = 2.1
		windup = 0.55; recover = 1.0; aim_y = 0.6; call_sfx = "eel"; shells = 2
		var skin := Kit.mat("canvas", 2.5, 0.18, 0.25, Color(0.5, 0.72, 0.36))
		var tooth := Kit.mat("", 1.0, 0.3, 0.0, Color(0.85, 0.82, 0.68))
		var sb := Kit.Builder.new()
		sb.blob(skin, Vector3.ZERO, Vector3(0.14, 0.17, 0.17), 7, 10)
		sb.bar(skin, Vector3(0, 0.12, 0.08), Vector3(0, 0.27, -0.08), 0.02, 0.002, 4)
		seg = MultiMesh.new()
		seg.transform_format = MultiMesh.TRANSFORM_3D
		seg.mesh = sb.mesh()
		seg.instance_count = N
		var mm := MultiMeshInstance3D.new()
		mm.multimesh = seg
		body.add_child(mm)
		head = Node3D.new()
		body.add_child(head)
		var hb := Kit.Builder.new()
		hb.blob(skin, Vector3(0, 0.05, 0.1), Vector3(0.17, 0.12, 0.3), 8, 12)
		for x in [-0.1, 0.1]:
			hb.blob(Kit.glow(Color(0.95, 0.85, 0.2), 2.5), Vector3(x, 0.12, 0.25), Vector3(0.032, 0.032, 0.032), 5, 8)
			for k in 3:
				var z := 0.22 + k * 0.07
				hb.bar(tooth, Vector3(x * (0.85 - k * 0.15), 0.0, z), Vector3(x * (0.8 - k * 0.15), -0.09, z + 0.01), 0.016, 0.001, 4)
		hb.node(head)
		jaw = Node3D.new()
		jaw.position = Vector3(0, -0.05, -0.02)
		head.add_child(jaw)
		var jb := Kit.Builder.new()
		jb.blob(skin, Vector3(0, -0.03, 0.18), Vector3(0.12, 0.05, 0.23), 6, 10, Color(1.4, 1.2, 1.0))
		for x in [-0.07, 0.07]:
			for k in 3:
				var z := 0.2 + k * 0.07
				jb.bar(tooth, Vector3(x * (1.0 - k * 0.15), 0.0, z), Vector3(x * (1.0 - k * 0.15), 0.08, z + 0.01), 0.014, 0.001, 4)
		jb.node(jaw)

	func walk(dir: Vector3, delta: float) -> void:
		moving = 1.0
		var wet: float = 1.3 if game.level.water_y > 0.2 else 1.0
		var side := Vector3(dir.z, 0, -dir.x) * sin(t * 4.0) * 0.45
		position += (dir + side) * speed * wet * delta

	func lunge(delta: float) -> void:
		if st < 0.18:
			position += forward() * 6.5 * delta

	func animate(delta: float) -> void:
		var target := 0.8 + sin(t * 3.0) * 0.09
		var open := 0.2 + sin(t * 2.0) * 0.1
		if state == "windup":
			target = 1.55
			open = 0.8
		elif state == "strike":
			target = 1.0
			open = 0.05
		head_y = lerpf(head_y, target, minf(1.0, delta * 9.0))
		head.position = Vector3(sin(t * 6.0) * 0.04, head_y, 0.36)
		jaw.rotation.x = lerpf(jaw.rotation.x, open, minf(1.0, delta * 16.0))
		for i in N:
			var k := minf(1.0, i / 4.0)
			var x := sin(t * (8.0 if moving > 0.0 else 4.0) - i * 0.6) * 0.34 * k
			var y := maxf(0.14, head_y * (1.0 - i / 6.0))
			var s := 1.0 - i * 0.052
			seg.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, 1.0)), Vector3(x, y, 0.22 - i * 0.165)))

class Diver extends Base:
	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []

	func build() -> void:
		title = "Afogado"
		hp = 100.0; speed = 1.45; radius = 0.55; dmg = 22.0; reach = 1.85
		windup = 0.85; recover = 1.1; aim_y = 1.35; call_sfx = "diver"; shells = 3
		build_suit()

	func build_suit() -> void:
		var suit := Kit.mat("canvas", 1.4, 0.85)
		var brass := Kit.mat("brass", 1.5, 0.28, 0.85)
		var iron := Kit.mat("iron", 2.0, 0.5, 0.7)
		var glass := Kit.glow(Color(0.12, 0.55, 0.42), 1.3)
		var b := Kit.Builder.new()
		b.blob(suit, Vector3(0, 1.26, 0), Vector3(0.36, 0.4, 0.27), 9, 14, Color.WHITE, 0.05)
		b.blob(suit, Vector3(0, 0.96, 0), Vector3(0.29, 0.2, 0.22), 6, 12)
		b.bar(brass, Vector3(0, 1.48, 0), Vector3(0, 1.64, 0), 0.33, 0.2, 14)
		b.blob(brass, Vector3(0, 1.84, 0), Vector3(0.25, 0.26, 0.25), 10, 16)
		b.bar(brass, Vector3(0, 1.84, 0.18), Vector3(0, 1.84, 0.27), 0.14, 0.13, 14)
		b.blob(glass, Vector3(0, 1.84, 0.272), Vector3(0.1, 0.1, 0.02), 5, 12)
		b.bar(iron, Vector3(-0.012, 1.73, 0.29), Vector3(-0.012, 1.95, 0.29), 0.01, 0.01, 4)
		b.bar(iron, Vector3(-0.11, 1.84, 0.29), Vector3(0.11, 1.84, 0.29), 0.01, 0.01, 4)
		for s in [-1.0, 1.0]:
			b.bar(brass, Vector3(s * 0.2, 1.86, 0), Vector3(s * 0.28, 1.86, 0), 0.08, 0.07, 10)
		for i in 10:
			var a := TAU * i / 10
			b.blob(brass, Vector3(sin(a) * 0.28, 1.53, cos(a) * 0.28), Vector3(0.025, 0.025, 0.025), 4, 6)
		for x in [-0.22, -0.07, 0.08, 0.23]:
			b.box(iron, Vector3(x, 0.99, 0.2), Vector3(0.11, 0.14, 0.08))
		b.bar(iron, Vector3(0, 0.98, -0.34), Vector3(0, 1.5, -0.34), 0.14, 0.14, 10)
		b.bar(suit, Vector3(0, 1.5, -0.34), Vector3(0, 1.88, -0.24), 0.03, 0.03, 6)
		b.node(body)
		for s in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.position = Vector3(s * 0.16, 0.92, 0)
			body.add_child(leg)
			var lb := Kit.Builder.new()
			lb.bar(suit, Vector3.ZERO, Vector3(s * 0.03, -0.45, 0.02), 0.15, 0.11, 10)
			lb.bar(suit, Vector3(s * 0.03, -0.45, 0.02), Vector3(s * 0.04, -0.82, 0), 0.115, 0.095, 10)
			lb.box(iron, Vector3(s * 0.04, -0.85, 0.06), Vector3(0.21, 0.15, 0.34))
			lb.node(leg)
			legs.append(leg)
			var arm := Node3D.new()
			arm.position = Vector3(s * 0.4, 1.43, 0)
			body.add_child(arm)
			var ab := Kit.Builder.new()
			ab.blob(suit, Vector3.ZERO, Vector3(0.14, 0.14, 0.14), 6, 10)
			ab.bar(suit, Vector3.ZERO, Vector3(s * 0.08, -0.34, 0), 0.12, 0.09, 10)
			ab.bar(suit, Vector3(s * 0.08, -0.34, 0), Vector3(s * 0.09, -0.64, 0.08), 0.095, 0.075, 10)
			ab.bar(brass, Vector3(s * 0.09, -0.6, 0.07), Vector3(s * 0.09, -0.66, 0.09), 0.1, 0.1, 10)
			ab.blob(iron, Vector3(s * 0.09, -0.74, 0.1), Vector3(0.085, 0.11, 0.085), 6, 8)
			ab.node(arm)
			arms.append(arm)

	func staggers(heavy: bool) -> bool:
		return heavy

	func resist() -> float:
		return 0.45

	func animate(delta: float) -> void:
		var walk_s := sin(t * 4.6) * moving
		var arm_x := [walk_s * 0.3 - 0.15, -walk_s * 0.3 - 0.15]
		var lean := 0.04
		if state == "windup":
			arm_x = [-2.7, -2.7]
			lean = -0.18
		elif state == "strike":
			arm_x = [-0.75, -0.75]
			lean = 0.35
		var k := minf(1.0, delta * (18.0 if state == "strike" else 7.0))
		for n in 2:
			arms[n].rotation.x = lerp_angle(arms[n].rotation.x, arm_x[n], k)
			legs[n].rotation.x = (walk_s if n == 0 else -walk_s) * 0.5
		body.rotation.x = lerpf(body.rotation.x, lean, k)
		if state != "spawn":
			body.position.y = absf(walk_s) * 0.04

class Boss extends Diver:
	const SCALE := 1.55
	var mode := "slam"
	var marker: MeshInstance3D
	var target := Vector3.ZERO
	var summons := 0

	func build() -> void:
		title = "O Faroleiro Afogado"
		hp = 640.0; speed = 1.55; radius = 0.95; dmg = 26.0; reach = 3.1
		windup = 1.15; recover = 1.2; aim_y = 2.0; call_sfx = "boss"; shells = 25
		build_suit()
		body.scale = Vector3.ONE * SCALE
		var iron := Kit.mat("iron", 2.0, 0.5, 0.7)
		var b := Kit.Builder.new()
		var o := Vector3(0.09, -0.74, 0.1)
		b.bar(iron, o + Vector3(0, 0.12, 0), o + Vector3(0, -0.72, 0.12), 0.05, 0.045, 8)
		var prev := o + Vector3(-0.38, -0.46, 0.09)
		for i in range(1, 9):
			var a := -1.2 + i * 0.3
			var q := o + Vector3(sin(a) * 0.4, -0.36 - cos(a) * 0.36, 0.12)
			b.bar(iron, prev, q, 0.05, 0.05, 6)
			prev = q
		b.node(arms[1])
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 1.9, 0.6)
		lamp.light_color = Color(0.3, 1.0, 0.75)
		lamp.light_energy = 0.45
		lamp.omni_range = 4.0
		body.add_child(lamp)

	func setup(g) -> void:
		super(g)
		marker = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.9
		tm.outer_radius = 1.0
		tm.rings = 32
		tm.ring_segments = 4
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.18, 0.08)
		tm.material = m
		marker.mesh = tm
		marker.visible = false
		game.world.add_child(marker)

	func think(d: float, dir: Vector3, delta: float) -> void:
		if d <= reach:
			mode = "sweep" if d < 2.3 and randf() < 0.65 else "slam"
			begin("windup")
			game.sfx.play("boss", -3.0, 0.08)
			target = position + dir * minf(d, 2.4)
		else:
			walk(dir, delta)

	func staggers(_heavy: bool) -> bool:
		return false

	func resist() -> float:
		return 0.1

	func do_strike() -> void:
		var p: Vector3 = game.player.position
		game.shake(0.5)
		game.sfx.play("hit", 2.0, 0.05)
		if mode == "slam":
			if Vector2(p.x - target.x, p.z - target.z).length() < 2.3:
				game.damage_player(dmg, position)
		else:
			var to := p - position
			to.y = 0
			if to.length() < 3.5 and to.normalized().dot(forward()) > 0.1:
				game.damage_player(dmg * 0.75, position)

	func step(delta: float) -> void:
		super(delta)
		if state == "dead":
			marker.visible = false
			return
		var frac := hp / max_hp
		if summons == 0 and frac < 0.66 or summons == 1 and frac < 0.33:
			summons += 1
			game.summon_crabs()
		if frac < 0.5:
			speed = 2.1
			windup = 0.95
			recover = 0.85
		marker.visible = state == "windup"
		if marker.visible:
			var r := 2.3 if mode == "slam" else 3.4
			var at: Vector3 = target if mode == "slam" else position
			marker.position = Vector3(at.x, maxf(0.05, game.level.water_y + 0.06), at.z)
			var k := 0.6 + 0.4 * clampf(st / windup, 0.0, 1.0)
			marker.scale = Vector3(r * k, 1.0, r * k)

	func animate(delta: float) -> void:
		super(delta)
		if mode == "sweep":
			if state == "windup":
				body.rotation.y = lerpf(body.rotation.y, -1.0, minf(1.0, delta * 5.0))
				arms[1].rotation.x = lerp_angle(arms[1].rotation.x, -1.4, minf(1.0, delta * 9.0))
				arms[1].rotation.z = 0.7
			elif state == "strike":
				body.rotation.y = lerpf(body.rotation.y, 1.0, minf(1.0, delta * 16.0))
				arms[1].rotation.x = -1.5
		else:
			arms[1].rotation.z = 0.0
		if state != "windup" and state != "strike":
			body.rotation.y = lerpf(body.rotation.y, 0.0, minf(1.0, delta * 6.0))
			arms[1].rotation.z = 0.0
