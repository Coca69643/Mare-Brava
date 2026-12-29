# Materiais e construtor de malhas (tudo unido por material = poucas chamadas de desenho).
extends RefCounted

static var _mats := {}

static func mat(tex: String, uv := 1.0, rough := 0.85, metal := 0.0, tint := Color.WHITE) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s|%s" % [tex, uv, rough, metal, tint]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	if tex != "":
		m.albedo_texture = load("res://assets/tex/%s.png" % tex)
		var n := "res://assets/tex/%s_n.png" % tex
		if ResourceLoader.exists(n):
			m.normal_enabled = true
			m.normal_texture = load(n)
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = Vector3(uv, uv, uv)
	m.vertex_color_use_as_albedo = true
	_mats[key] = m
	return m

static func glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "glow|%s|%s" % [color, energy]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.vertex_color_use_as_albedo = true
	_mats[key] = m
	return m

class Builder:
	var tools := {}

	func _st(m: Material) -> SurfaceTool:
		if not tools.has(m):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[m] = s
		return tools[m]

	func vert(m: Material, p: Vector3, n: Vector3, uv: Vector2, c: Color) -> void:
		var s := _st(m)
		s.set_normal(n)
		s.set_uv(uv)
		s.set_color(c)
		s.add_vertex(p)

	# a, b, c, d em sentido horário visto da frente
	func quad(m: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua := Vector2(0, 1), ub := Vector2(0, 0), uc := Vector2(1, 0), ud := Vector2(1, 1), ca := Color.WHITE, cb := Color.WHITE, cc := Color.WHITE, cd := Color.WHITE) -> void:
		var n := (c - a).cross(b - a).normalized()
		if n == Vector3.ZERO:
			n = (d - a).cross(c - a).normalized()
		for v in [[a, ua, ca], [b, ub, cb], [c, uc, cc], [a, ua, ca], [c, uc, cc], [d, ud, cd]]:
			vert(m, v[0], n, v[1], v[2])

	func box(m: Material, center: Vector3, size: Vector3, basis := Basis.IDENTITY, col := Color.WHITE) -> void:
		var h := size * 0.5
		var low := col.darkened(0.35)
		for f in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.FORWARD, Vector3.UP], [Vector3.BACK, Vector3.UP], [Vector3.UP, Vector3.FORWARD], [Vector3.DOWN, Vector3.BACK]]:
			var n: Vector3 = f[0]
			var up: Vector3 = f[1]
			var right := up.cross(n)
			var pts: Array[Vector3] = []
			var uvs: Array[Vector2] = []
			var cols: Array[Color] = []
			for k in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
				var local: Vector3 = (n + right * k.x + up * k.y) * h
				pts.append(center + basis * local)
				uvs.append(Vector2(local.dot(right), -local.dot(up)))
				cols.append(low if local.y < -h.y * 0.5 and n.y == 0.0 else col)
			quad(m, pts[0], pts[1], pts[2], pts[3], uvs[0], uvs[1], uvs[2], uvs[3], cols[0], cols[1], cols[2], cols[3])

	# cilindro/cone do ponto a ao ponto b
	func bar(m: Material, a: Vector3, b: Vector3, r0: float, r1: float, seg := 8, col := Color.WHITE, caps := true) -> void:
		var axis := b - a
		var len := axis.length()
		if len < 0.001:
			return
		var y := axis / len
		var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		var around := TAU * maxf(r0, r1)
		for i in seg:
			var t0 := TAU * i / seg
			var t1 := TAU * (i + 1) / seg
			var d0 := x * cos(t0) + z * sin(t0)
			var d1 := x * cos(t1) + z * sin(t1)
			var p := [a + d0 * r0, b + d0 * r1, b + d1 * r1, a + d1 * r0]
			var ns := [d0, d0, d1, d1]
			var u0 := around * i / seg
			var u1 := around * (i + 1) / seg
			var uv := [Vector2(u0, len), Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, len)]
			var low := col.darkened(0.25)
			var cs := [low, col, col, low]
			var order := [0, 1, 2, 0, 2, 3]
			if (p[2] - p[0]).cross(p[1] - p[0]).dot(d0 + d1) < 0.0:
				order = [0, 2, 1, 0, 3, 2]
			for k in order:
				vert(m, p[k], ns[k], uv[k], cs[k])
			if caps:
				_tri_facing(m, a, p[3], p[0], -y, col.darkened(0.3))
				_tri_facing(m, b, p[1], p[2], y, col)

	func _tri_facing(m: Material, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
		if (c - a).cross(b - a).dot(n) < 0.0:
			var t := b
			b = c
			c = t
		for p in [a, b, c]:
			vert(m, p, n, Vector2(p.x, p.z), col)

	# elipsoide com irregularidade opcional
	func blob(m: Material, center: Vector3, r: Vector3, rows := 8, cols := 12, col := Color.WHITE, rough := 0.0, basis := Basis.IDENTITY) -> void:
		var point := func(i: int, j: int) -> Array:
			var th := PI * i / rows
			var ph := TAU * (j % cols) / cols
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var k := 1.0 + rough * sin(d.x * 9.0 + d.z * 4.0) * sin(d.y * 7.0 + d.x * 5.0)
			var p := center + basis * (d * r * k)
			var n := (basis * (d / r)).normalized()
			var shade: Color = col.darkened(clampf(-d.y, 0.0, 1.0) * 0.45)
			return [p, n, Vector2(float(j) / cols * TAU * r.x, float(i) / rows * PI * r.y) * 1.3, shade]
		for i in rows:
			for j in cols:
				var a: Array = point.call(i, j)
				var b: Array = point.call(i, j + 1)
				var c: Array = point.call(i + 1, j + 1)
				var d: Array = point.call(i + 1, j)
				var tris := []
				if i > 0:
					tris.append([a, b, c])
				if i < rows - 1:
					tris.append([a, c, d])
				for t in tris:
					var out: Vector3 = t[0][1] + t[1][1] + t[2][1]
					if (t[2][0] - t[0][0]).cross(t[1][0] - t[0][0]).dot(out) < 0.0:
						t = [t[0], t[2], t[1]]
					for v in t:
						vert(m, v[0], v[1], v[2], v[3])

	func mesh() -> ArrayMesh:
		var out := ArrayMesh.new()
		for m in tools:
			var s: SurfaceTool = tools[m]
			s.generate_tangents()
			s.set_material(m)
			s.commit(out)
		return out

	func node(parent: Node3D, pos := Vector3.ZERO) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh()
		mi.position = pos
		parent.add_child(mi)
		return mi
