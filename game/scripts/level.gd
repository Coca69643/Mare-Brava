# Um andar circular do farol.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const R := 8.0
const H := 4.8
const SEG := 32

var obstacles: Array[Vector3] = []   # x, z, raio
var lanterns: Array = []             # [OmniLight3D, fase]
var water: MeshInstance3D
var water_y := -0.15
var door: Node3D
var door_open := false
var exit_light: OmniLight3D
var exit_pos := Vector3(0, 0, -R + 0.5)
var storm_mat: ShaderMaterial
var sfx
var flash := 0.0
var thunder_in := 3.0
var t := 0.0
var rng := RandomNumberGenerator.new()

var m_wall: Material
var m_floor: Material
var m_wood: Material
var m_iron: Material
var m_dark: Material
var m_rope: Material

static func ring(a: float, r: float, y := 0.0) -> Vector3:
	return Vector3(sin(a) * r, y, cos(a) * r)

func build(floor_n: int, p_sfx) -> void:
	sfx = p_sfx
	rng.seed = 100 + floor_n * 7
	m_wall = Kit.mat("wall", 1.0, 0.9)
	m_floor = Kit.mat("floor", 1.0, 0.38, 0.05)
	m_wood = Kit.mat("wood", 0.7, 0.7)
	m_iron = Kit.mat("iron", 1.0, 0.5, 0.65)
	m_dark = Kit.mat("", 1.0, 1.0, 0.0, Color(0.02, 0.018, 0.016))
	m_rope = Kit.mat("canvas", 2.0, 1.0, 0.0, Color(1.1, 0.9, 0.6))
	var shell := Kit.Builder.new()
	_shell(shell)
	_stairs(shell)
	_windows(shell)
	_debris(shell)
	var shell_mesh: MeshInstance3D = shell.node(self)
	shell_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var b := Kit.Builder.new()
	_layout(b, floor_n)
	b.node(self)
	_water()
	_door()
	for a in [PI * 0.34, PI * 1.66, PI * 0.88]:
		_lantern(a)

func _shell(b) -> void:
	var da := TAU / SEG
	var ys := [0.0, 0.45, 1.5, 3.6, H]
	var ao := [0.32, 0.72, 1.0, 0.8, 0.38]
	for i in SEG:
		var a0 := PI + (i - 0.5) * da
		var a1 := a0 + da
		var u0 := i * da * R / 2.6
		var u1 := (i + 1) * da * R / 2.6
		for k in ys.size() - 1:
			var y0: float = ys[k]
			var y1: float = ys[k + 1]
			if i == 0:
				if y1 <= 2.6:
					continue
				y0 = maxf(y0, 2.6)
			var c0 := Color(ao[k], ao[k], ao[k])
			var c1 := Color(ao[k + 1], ao[k + 1], ao[k + 1])
			b.quad(m_wall, ring(a1, R, y0), ring(a1, R, y1), ring(a0, R, y1), ring(a0, R, y0),
				Vector2(u1, -y0 / 2.6), Vector2(u1, -y1 / 2.6), Vector2(u0, -y1 / 2.6), Vector2(u0, -y0 / 2.6), c0, c1, c1, c0)
		var rs := [0.0, 2.6, 5.0, 6.9, R + 0.05]
		var fo := [1.0, 1.0, 0.95, 0.75, 0.35]
		for k in rs.size() - 1:
			var pa := ring(a0, rs[k])
			var pb := ring(a0, rs[k + 1])
			var pc := ring(a1, rs[k + 1])
			var pd := ring(a1, rs[k])
			var c0 := Color(fo[k], fo[k], fo[k])
			var c1 := Color(fo[k + 1], fo[k + 1], fo[k + 1])
			b.quad(m_floor, pa, pd, pc, pb, _xz(pa), _xz(pd), _xz(pc), _xz(pb), c0, c0, c1, c1)
		var ca := Color(0.55, 0.5, 0.45)
		var ea := Color(0.22, 0.2, 0.18)
		var q := [ring(a0, 0, H), ring(a0, R, H), ring(a1, R, H), ring(a1, 0, H)]
		b.quad(m_wood, q[0], q[1], q[2], q[3], _xz(q[0]), _xz(q[1]), _xz(q[2]), _xz(q[3]), ca, ea, ea, ca)
	for x in [-5.0, -1.7, 1.7, 5.0]:
		var half := sqrt(R * R - x * x)
		b.box(m_wood, Vector3(x, H - 0.17, 0), Vector3(0.28, 0.34, half * 2.0), Basis.IDENTITY, Color(0.6, 0.55, 0.5))
	# nicho atrás da porta
	b.box(m_dark, Vector3(0, 1.3, -R - 1.1), Vector3(2.0, 2.7, 0.1))
	b.box(m_wall, Vector3(-0.98, 1.3, -R - 0.55), Vector3(0.14, 2.7, 1.2), Basis.IDENTITY, Color(0.6, 0.6, 0.6))
	b.box(m_wall, Vector3(0.98, 1.3, -R - 0.55), Vector3(0.14, 2.7, 1.2), Basis.IDENTITY, Color(0.6, 0.6, 0.6))
	b.box(m_floor, Vector3(0, -0.06, -R - 0.55), Vector3(1.9, 0.12, 1.2))
	b.box(m_wood, Vector3(0, 2.7, -R + 0.05), Vector3(2.1, 0.22, 0.3))
	b.box(m_wood, Vector3(-0.92, 1.3, -R + 0.05), Vector3(0.18, 2.7, 0.3))
	b.box(m_wood, Vector3(0.92, 1.3, -R + 0.05), Vector3(0.18, 2.7, 0.3))

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) / 3.4

func _stairs(b) -> void:
	for i in 14:
		var a := PI * 1.13 + i * 0.085
		var y := 2.3 + i * 0.17
		var basis := Basis(Vector3.UP, a)
		b.box(m_wood, ring(a, R - 0.45, y), Vector3(0.62, 0.09, 0.95), basis, Color(0.8, 0.75, 0.7))
		b.bar(m_iron, ring(a, R - 0.9, y), ring(a, R - 0.9, y + 0.75), 0.025, 0.025, 5)
		b.bar(m_iron, ring(a, R - 0.9, y + 0.75), ring(a + 0.085, R - 0.9, y + 0.92), 0.03, 0.03, 5, Color.WHITE, false)

func _windows(b) -> void:
	storm_mat = ShaderMaterial.new()
	storm_mat.shader = load("res://shaders/storm.gdshader")
	for a in [PI * 0.5, PI * 1.5, PI * 0.77, PI * 1.23]:
		var basis := Basis(Vector3.UP, a + PI)
		var c := ring(a, R - 0.09, 2.35)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.95, 1.35)
		qm.material = storm_mat
		q.mesh = qm
		q.transform = Transform3D(basis, c)
		add_child(q)
		for x in [-0.53, 0.0, 0.53]:
			b.box(m_iron, c + basis * Vector3(x, 0, 0.04), Vector3(0.1 if x != 0.0 else 0.04, 1.45, 0.07), basis)
		for y in [-0.71, 0.1, 0.71]:
			b.box(m_iron, c + basis * Vector3(0, y, 0.04), Vector3(1.16, 0.1 if y != 0.1 else 0.04, 0.07), basis)
		b.box(m_floor, c + basis * Vector3(0, -0.85, 0.12), Vector3(1.4, 0.16, 0.34), basis)
		b.box(m_floor, c + basis * Vector3(0, 0.86, 0.08), Vector3(1.4, 0.18, 0.26), basis)

func crate(b, p: Vector3, s: float, ang := 0.0, solid := true) -> void:
	var basis := Basis(Vector3.UP, ang)
	b.box(m_wood, p + Vector3(0, s * 0.5, 0), Vector3(s, s, s), basis)
	for x in [-0.5, 0.5]:
		for z in [-0.5, 0.5]:
			b.box(m_wood, p + basis * Vector3(x * s, s * 0.5, z * s), Vector3(0.09, s + 0.04, 0.09), basis, Color(0.55, 0.45, 0.4))
		b.box(m_wood, p + basis * Vector3(x * s, s * 0.92, 0), Vector3(0.07, 0.1, s), basis, Color(0.55, 0.45, 0.4))
		b.box(m_wood, p + basis * Vector3(0, s * 0.92, x * s), Vector3(s, 0.1, 0.07), basis, Color(0.55, 0.45, 0.4))
	if solid:
		obstacles.append(Vector3(p.x, p.z, s * 0.62))

func barrel(b, p: Vector3) -> void:
	b.bar(m_wood, p, p + Vector3(0, 0.55, 0), 0.34, 0.43, 14)
	b.bar(m_wood, p + Vector3(0, 0.55, 0), p + Vector3(0, 1.1, 0), 0.43, 0.34, 14)
	for y in [0.12, 0.42, 0.72, 0.98]:
		var r := 0.45 - absf(y - 0.55) * 0.17
		b.bar(m_iron, p + Vector3(0, y, 0), p + Vector3(0, y + 0.06, 0), r, r, 14, Color.WHITE, false)
	obstacles.append(Vector3(p.x, p.z, 0.45))

func pillar(b, p: Vector3) -> void:
	b.bar(m_wall, p, p + Vector3(0, H, 0), 0.42, 0.42, 12, Color(0.85, 0.85, 0.85), false)
	b.bar(m_floor, p, p + Vector3(0, 0.35, 0), 0.55, 0.52, 12)
	b.bar(m_floor, p + Vector3(0, H - 0.6, 0), p + Vector3(0, H - 0.3, 0), 0.5, 0.58, 12)
	obstacles.append(Vector3(p.x, p.z, 0.55))

func table(b, p: Vector3) -> void:
	b.box(m_wood, p + Vector3(0, 0.82, 0), Vector3(1.4, 0.09, 0.85))
	for x in [-0.6, 0.6]:
		for z in [-0.33, 0.33]:
			b.box(m_wood, p + Vector3(x, 0.4, z), Vector3(0.09, 0.8, 0.09))
	b.box(m_rope, p + Vector3(-0.2, 0.9, 0.05), Vector3(0.4, 0.07, 0.3), Basis(Vector3.UP, 0.4))
	b.bar(Kit.glow(Color(0.85, 0.8, 0.65), 0.2), p + Vector3(0.35, 0.86, 0), p + Vector3(0.35, 1.08, 0), 0.04, 0.035, 7)
	b.blob(Kit.glow(Color(1.0, 0.65, 0.2), 4.0), p + Vector3(0.35, 1.13, 0), Vector3(0.025, 0.055, 0.025), 5, 6)
	obstacles.append(Vector3(p.x - 0.35, p.z, 0.5))
	obstacles.append(Vector3(p.x + 0.35, p.z, 0.5))

func anchor(b, p: Vector3, ang: float) -> void:
	var basis := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, -0.28)
	var f := func(v: Vector3) -> Vector3: return p + basis * v
	b.bar(m_iron, f.call(Vector3(0, 0.15, 0)), f.call(Vector3(0, 1.75, 0)), 0.09, 0.07, 8)
	b.bar(m_iron, f.call(Vector3(-0.45, 1.5, 0)), f.call(Vector3(0.45, 1.5, 0)), 0.05, 0.05, 6)
	var prev: Vector3 = f.call(Vector3(-0.75, 0.62, 0))
	for i in range(1, 9):
		var a := -1.2 + i * 0.3
		var q: Vector3 = f.call(Vector3(sin(a) * 0.8, 0.82 - cos(a) * 0.68, 0))
		b.bar(m_iron, prev, q, 0.085, 0.085, 7)
		prev = q
	obstacles.append(Vector3(p.x, p.z, 0.65))

func chain(b, top: Vector3, length: float) -> void:
	var n := int(length / 0.12)
	for i in n:
		var p := top + Vector3(0, -i * 0.12, 0)
		var side := Vector3(0.045, 0, 0) if i % 2 == 0 else Vector3(0, 0, 0.045)
		b.bar(m_iron, p + side, p + side + Vector3(0, -0.14, 0), 0.016, 0.016, 4, Color.WHITE, false)
		b.bar(m_iron, p - side, p - side + Vector3(0, -0.14, 0), 0.016, 0.016, 4, Color.WHITE, false)

func _layout(b, n: int) -> void:
	match n:
		1:
			crate(b, Vector3(-3.6, 0, 0.6), 0.95, 0.3)
			crate(b, Vector3(-4.4, 0, 1.6), 0.7, -0.4)
			crate(b, Vector3(-3.6, 0.95, 0.6), 0.55, 0.9, false)
			barrel(b, Vector3(4.0, 0, -2.2))
			barrel(b, Vector3(4.8, 0, -1.4))
			table(b, Vector3(3.4, 0, 2.6))
		2:
			for x in [-2.8, 2.8]:
				for z in [-2.4, 2.0]:
					pillar(b, Vector3(x, 0, z))
			barrel(b, Vector3(-6.2, 0, 0))
			barrel(b, Vector3(-6.0, 0, -0.95))
			crate(b, Vector3(6.0, 0, 0.5), 1.0, 0.2)
		3:
			table(b, Vector3(0, 0, -1.0))
			for p in [Vector3(-3.4, 0, -3.0), Vector3(-2.6, 0, -3.6), Vector3(-3.6, 0, -2.0), Vector3(3.6, 0, 1.2), Vector3(4.3, 0, 0.6)]:
				barrel(b, p)
			crate(b, Vector3(4.8, 0, 3.2), 0.9, 0.5)
			chain(b, Vector3(-1.5, H - 0.2, 2.5), 2.2)
		4:
			var a := Vector3(-5.4, 0.28, -0.6)
			var c := Vector3(-1.6, 0.28, -2.6)
			b.bar(m_wood, a, c, 0.28, 0.28, 8)
			for i in 6:
				var q := a.lerp(c, i / 5.0)
				obstacles.append(Vector3(q.x, q.z, 0.38))
			anchor(b, Vector3(3.2, 0, -3.0), -0.5)
			crate(b, Vector3(3.4, 0, 2.4), 0.95, -0.2)
			crate(b, Vector3(4.3, 0, 2.9), 0.65, 0.6)
			barrel(b, Vector3(-4.6, 0, 3.2))
		_:
			anchor(b, Vector3(-5.4, 0, -3.4), 0.7)
			anchor(b, Vector3(5.4, 0, -3.4), -0.7)
			crate(b, Vector3(-5.8, 0, 2.6), 1.0, 0.3)
			barrel(b, Vector3(5.8, 0, 2.6))
			barrel(b, Vector3(6.3, 0, 1.6))
			for p in [Vector3(-3.0, H - 0.2, -1.0), Vector3(3.2, H - 0.2, -2.0), Vector3(1.8, H - 0.2, 3.0), Vector3(-2.2, H - 0.2, 3.4)]:
				chain(b, p, rng.randf_range(1.0, 1.8))

func _debris(b) -> void:
	for i in 26:
		var a := rng.randf() * TAU
		var p := ring(a, rng.randf_range(4.5, 7.6))
		if p.distance_to(exit_pos) < 1.8:
			continue
		if i % 3 == 0:
			b.box(m_wood, p + Vector3(0, 0.03, 0), Vector3(rng.randf_range(0.5, 1.1), 0.05, 0.14), Basis(Vector3.UP, rng.randf() * TAU))
		else:
			var s := rng.randf_range(0.04, 0.13)
			b.blob(m_floor, p + Vector3(0, s * 0.3, 0), Vector3(s, s * 0.6, s * 0.85), 4, 6, Color(0.8, 0.8, 0.8), 0.25)
	for c in [Vector3(-6.4, 0.05, 3.4), Vector3(5.2, 0.05, -5.0)]:
		for k in 5:
			var rr := 0.45 - k * 0.055
			for i in 12:
				b.bar(m_rope, c + ring(TAU * i / 12, rr, k * 0.05), c + ring(TAU * (i + 1) / 12, rr, k * 0.05), 0.035, 0.035, 5, Color.WHITE, false)

func _water() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(R * 2.0, R * 2.0 + 0.2)
	pm.subdivide_width = 20
	pm.subdivide_depth = 20
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("nm", load("res://assets/tex/water_n.png"))
	m.render_priority = 1
	pm.material = m
	water = MeshInstance3D.new()
	water.mesh = pm
	water.position.y = -0.15
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func _door() -> void:
	door = Node3D.new()
	door.position = Vector3(-0.83, 0, -R + 0.02)
	add_child(door)
	var b := Kit.Builder.new()
	for i in 5:
		b.box(m_wood, Vector3(0.17 + i * 0.33, 1.3, 0), Vector3(0.32, 2.58, 0.1))
	for y in [0.45, 1.35, 2.25]:
		b.box(m_iron, Vector3(0.83, y, 0.07), Vector3(1.62, 0.13, 0.05))
		for i in 6:
			b.blob(m_iron, Vector3(0.13 + i * 0.28, y, 0.1), Vector3(0.035, 0.035, 0.03), 4, 6)
	b.bar(m_iron, Vector3(1.3, 1.1, 0.1), Vector3(1.3, 1.1, 0.2), 0.04, 0.04, 6)
	b.bar(m_iron, Vector3(1.3, 1.1, 0.2), Vector3(1.3, 0.88, 0.2), 0.022, 0.022, 6)
	b.node(door)
	exit_light = OmniLight3D.new()
	exit_light.position = Vector3(0, 1.9, -R - 0.5)
	exit_light.light_color = Color(1.0, 0.72, 0.4)
	exit_light.light_energy = 0.0
	exit_light.omni_range = 6.0
	add_child(exit_light)

func open_door() -> void:
	if door_open:
		return
	door_open = true
	sfx.play("door")
	var tw := create_tween().set_parallel()
	tw.tween_property(door, "rotation:y", 1.75, 1.3).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(exit_light, "light_energy", 4.0, 1.3)

func _lantern(a: float) -> void:
	var c := ring(a, R - 0.75, 3.0)
	var b := Kit.Builder.new()
	b.bar(m_iron, ring(a, R, 3.55), ring(a, R - 0.75, 3.55), 0.035, 0.035, 6)
	b.bar(m_iron, ring(a, R, 3.0), ring(a, R - 0.5, 3.53), 0.022, 0.022, 5)
	b.bar(m_iron, c + Vector3(0, 0.55, 0), c + Vector3(0, 0.22, 0), 0.012, 0.012, 5)
	b.bar(m_iron, c + Vector3(0, 0.16, 0), c + Vector3(0, 0.27, 0), 0.17, 0.05, 8)
	b.bar(m_iron, c + Vector3(0, -0.22, 0), c + Vector3(0, -0.17, 0), 0.14, 0.14, 8)
	for i in 4:
		var o := ring(PI / 4 + i * PI / 2, 0.13)
		b.bar(m_iron, c + o + Vector3(0, -0.17, 0), c + o + Vector3(0, 0.16, 0), 0.012, 0.012, 4)
	b.blob(Kit.glow(Color(1.0, 0.66, 0.26), 3.0), c, Vector3(0.085, 0.14, 0.085), 6, 8)
	var mi: MeshInstance3D = b.node(self)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.position = ring(a, R - 1.0, 2.9)
	l.light_color = Color(1.0, 0.68, 0.36)
	l.light_energy = 2.6
	l.omni_range = 11.0
	l.omni_attenuation = 1.1
	l.shadow_bias = 0.06
	add_child(l)
	lanterns.append([l, rng.randf() * 9.0])

func set_shadows(n: int) -> void:
	for i in lanterns.size():
		lanterns[i][0].shadow_enabled = i < n

func collide(p: Vector3, r: float) -> Vector3:
	for o in obstacles:
		var dx := p.x - o.x
		var dz := p.z - o.y
		var d2 := dx * dx + dz * dz
		var mn := o.z + r
		if d2 < mn * mn:
			var d := sqrt(d2)
			if d < 0.001:
				dx = 1.0
				dz = 0.0
				d = 1.0
			p.x = o.x + dx / d * mn
			p.z = o.y + dz / d * mn
	var flat := Vector2(p.x, p.z)
	var mx := R - r - 0.08
	if flat.length() > mx:
		flat = flat.normalized() * mx
		p.x = flat.x
		p.z = flat.y
	return p

func step(delta: float) -> void:
	t += delta
	for l in lanterns:
		var f: float = l[1]
		l[0].light_energy = 2.6 * (0.9 + 0.07 * sin(t * 11.0 + f) + 0.05 * sin(t * 27.0 + f * 3.0))
	thunder_in -= delta
	if thunder_in < 0.0:
		thunder_in = rng.randf_range(7.0, 16.0)
		flash = 1.0
		sfx.play("thunder", -6.0, 0.15)
	flash = maxf(0.0, flash - delta * 3.5)
	storm_mat.set_shader_parameter("flash", flash * (0.6 + 0.4 * sin(t * 40.0)))
