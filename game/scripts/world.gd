# O campo de testes no deserto: chão, céu, serras, o balão e os lugares onde há ensaio.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Look = preload("res://scripts/look.gd")

const SITES := {
	"trilho": {"name": "Trilho do Trenó", "at": Vector3(-46, 0, -36), "tier": 1, "next": ["canhao", "paraquedas"]},
	"alvo": {"name": "Zona de Queda", "at": Vector3(0, 0, -58), "tier": 1, "next": ["canhao", "paraquedas"]},
	"acampamento": {"name": "Acampamento dos Curiosos", "at": Vector3(46, 0, -36), "tier": 1, "next": ["canhao", "paraquedas"]},
	"canhao": {"name": "Canhão de Galinhas", "at": Vector3(-34, 0, -118), "tier": 2, "next": ["hangar", "radar"]},
	"paraquedas": {"name": "Cemitério de Paraquedas", "at": Vector3(34, 0, -118), "tier": 2, "next": ["hangar", "radar"]},
	"hangar": {"name": "Hangar dos Balões", "at": Vector3(-30, 0, -184), "tier": 3, "next": ["celeiro"]},
	"radar": {"name": "Estação de Radar", "at": Vector3(30, 0, -184), "tier": 3, "next": ["celeiro"]},
	"celeiro": {"name": "Celeiro do Buck", "at": Vector3(0, 0, -254), "tier": 4, "next": []},
}
const RED := Color(0.66, 0.14, 0.09)
const CREAM := Color(0.93, 0.87, 0.69)
const OLIVE := Color(0.38, 0.38, 0.2)
const WOOD := Color(0.48, 0.32, 0.17)
const STEEL := Color(0.25, 0.23, 0.22)
const ORANGE := Color(0.82, 0.36, 0.08)
const ALU := Color(0.66, 0.69, 0.72)

var obstacles: Array[Vector3] = []   # x, z, raio
var flares := {}
var rng := RandomNumberGenerator.new()
var b
var m: Material

func build() -> void:
	rng.seed = 1954
	m = Look.mat()
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = Look.make("res://shaders/sky.gdshader")
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	pm.subdivide_width = 40
	pm.subdivide_depth = 40
	var ground := MeshInstance3D.new()
	ground.mesh = pm
	ground.material_override = Look.make("res://shaders/ground.gdshader")
	ground.position = Vector3(0, 0, -120)
	add_child(ground)
	_ridge(620, 50, 110, Color(0.52, 0.45, 0.53))
	_ridge(470, 18, 55, Color(0.57, 0.36, 0.26))
	_balloon(Vector3(-70, 75, -330), 20.0)
	for id in SITES:
		b = Kit.Builder.new()
		var at: Vector3 = SITES[id]["at"]
		call("_site_" + id, at)
		_clutter(at)
		b.node(self)
		_sign(at + Vector3(9.5, 0, 9), SITES[id]["name"])
	b = Kit.Builder.new()
	for i in 90:    # pedras e arbustos secos pelo caminho
		var p := Vector3(rng.randf_range(-90, 90), 0, rng.randf_range(-300, 30))
		if i % 3 == 0:
			var r := rng.randf_range(0.3, 1.1)
			b.blob(m, p + Vector3(0, r * 0.3, 0), Vector3(r, r * 0.6, r * 0.8), 4, 7, Color(0.55, 0.36, 0.24), 0.25)
		else:
			for k in 5:
				var a := rng.randf() * TAU
				b.bar(m, p, p + Vector3(cos(a) * 0.35, rng.randf_range(0.25, 0.6), sin(a) * 0.35), 0.03, 0.006, 3, Color(0.42, 0.36, 0.2), false)
	b.node(self)

func _ridge(r: float, low: float, high: float, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := (low + high) * 0.5
	var prev := Vector3.ZERO
	for i in 121:
		var a := TAU * (i % 120) / 120.0
		h = clampf(h + rng.randf_range(-1, 1) * (high - low) * 0.22, low, high)
		var top := Vector3(sin(a) * r, h, -120 - cos(a) * r)
		if i > 0:
			for v in [Vector3(prev.x, 0, prev.z), prev, top, Vector3(prev.x, 0, prev.z), top, Vector3(top.x, 0, top.z)]:
				st.add_vertex(v)
		prev = top
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := Look.glow(col)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	add_child(mi)

func _balloon(at: Vector3, r: float) -> void:
	b = Kit.Builder.new()
	var film := Color(0.94, 0.93, 0.89)
	b.blob(m, at, Vector3(r, r * 1.02, r), 12, 20, film)
	b.bar(m, at + Vector3(0, -r * 1.35, 0), at + Vector3(0, -r * 0.5, 0), 0.6, r * 0.86, 20, film, false)
	for x in [-2.0, 2.0]:
		b.bar(m, at + Vector3(0, -r * 1.34, 0), at + Vector3(x, -r * 1.9, 0), 0.12, 0.12, 4, STEEL)
	b.box(m, at + Vector3(0, -r * 2.0, 0), Vector3(5, 4, 4), Basis.IDENTITY, ORANGE)
	b.node(self)

func _sign(at: Vector3, label: String) -> void:
	b = Kit.Builder.new()
	for x in [-1.3, 1.3]:
		b.box(m, at + Vector3(x, 0.8, 0), Vector3(0.12, 1.6, 0.12), Basis.IDENTITY, WOOD)
	b.box(m, at + Vector3(0, 1.7, 0), Vector3(3.2, 0.8, 0.08), Basis.IDENTITY, CREAM)
	b.node(self)
	var l := Look.text(self, label, at + Vector3(0, 1.7, 0.06), 0.0035, Color(0.12, 0.08, 0.05))
	l.outline_size = 0
	obstacles.append(Vector3(at.x, at.z, 0.5))

func _solid(at: Vector3, r: float) -> void:
	obstacles.append(Vector3(at.x, at.z, r))

func _drum(at: Vector3, col: Color) -> void:
	b.bar(m, at, at + Vector3(0, 1.0, 0), 0.4, 0.4, 10, col)
	for y in [0.3, 0.7]:
		b.bar(m, at + Vector3(0, y, 0), at + Vector3(0, y + 0.06, 0), 0.43, 0.43, 10, col.darkened(0.3), false)
	_solid(at, 0.45)

func _crate(at: Vector3, s: float) -> void:
	b.box(m, at + Vector3(0, s * 0.5, 0), Vector3(s, s, s), Basis(Vector3.UP, rng.randf() * 1.5), WOOD)
	_solid(at, s * 0.62)

func _hay(at: Vector3) -> void:
	b.box(m, at + Vector3(0, 0.45, 0), Vector3(1.5, 0.9, 0.9), Basis(Vector3.UP, rng.randf() * TAU), Color(0.85, 0.66, 0.24))
	_solid(at, 0.75)

func _clutter(at: Vector3) -> void:
	for i in 6:
		var a := TAU * i / 6.0 + rng.randf() * 0.6
		var p := at + Vector3(sin(a), 0, cos(a)) * rng.randf_range(12.5, 15.0)
		if i % 3 == 0:
			_crate(p, rng.randf_range(0.8, 1.3))
		elif i % 3 == 1:
			_drum(p, ORANGE if i % 2 == 0 else OLIVE)
			_drum(p + Vector3(0.9, 0, 0.3), OLIVE)
		else:
			_hay(p)

func _site_trilho(at: Vector3) -> void:
	for x in [-9.0, -7.4]:
		b.bar(m, at + Vector3(x, 0.14, 40), at + Vector3(x, 0.14, -120), 0.09, 0.09, 4, STEEL)
	for i in 100:
		b.box(m, at + Vector3(-8.2, 0.05, 38 - i * 1.6), Vector3(2.4, 0.1, 0.35), Basis.IDENTITY, WOOD)
	var s := at + Vector3(-8.2, 0.9, -4)
	b.box(m, s, Vector3(2.0, 0.9, 4.2), Basis.IDENTITY, RED)
	b.bar(m, s + Vector3(0, 0, -2.1), s + Vector3(0, 0, -4.0), 0.55, 0.05, 10, Color(0.1, 0.09, 0.08))
	b.box(m, s + Vector3(0, 0.9, 0.4), Vector3(0.8, 1.0, 0.8), Basis.IDENTITY, ALU)
	for x in [-0.5, 0.0, 0.5]:
		b.bar(m, s + Vector3(x, 0, 2.1), s + Vector3(x, 0, 2.7), 0.16, 0.24, 8, STEEL)
	for z in [-5.5, -4.0, -2.5]:
		_solid(at + Vector3(-8.2, 0, z), 1.3)

func _site_alvo(at: Vector3) -> void:
	var i := 0
	for r in [11.0, 8.2, 5.4, 2.6]:
		b.bar(m, at + Vector3(0, -0.2, 0), at + Vector3(0, 0.01 + i * 0.006, 0), r, r, 40, CREAM if i % 2 == 0 else RED)
		i += 1
	for x in [-10.0, 10.0]:     # câmeras de cinema em tripés
		var c := at + Vector3(x, 0, -6)
		for d in [Vector3(0.4, 0, 0.3), Vector3(-0.4, 0, 0.3), Vector3(0, 0, -0.45)]:
			b.bar(m, c + d, c + Vector3(0, 1.3, 0), 0.04, 0.03, 5, WOOD)
		b.box(m, c + Vector3(0, 1.45, 0), Vector3(0.4, 0.34, 0.55), Basis.IDENTITY, Color(0.1, 0.09, 0.08))
		for z in [-0.18, 0.18]:
			b.bar(m, c + Vector3(-0.07, 1.8, z), c + Vector3(0.07, 1.8, z), 0.18, 0.18, 12, Color(0.1, 0.09, 0.08))
		_solid(c, 0.5)

func _site_acampamento(at: Vector3) -> void:
	for d in [Vector3(-9, 0, -7), Vector3(8, 0, -9), Vector3(-10, 0, 6)]:
		var c: Vector3 = at + d
		b.bar(m, c, c + Vector3(0, 2.3, 0), 2.4, 0.08, 4, [OLIVE, CREAM, RED][rng.randi() % 3])
		_solid(c, 1.9)
	var t := at + Vector3(7, 0, 4)   # luneta apontada para o céu
	for d in [Vector3(0.5, 0, 0.4), Vector3(-0.5, 0, 0.4), Vector3(0, 0, -0.6)]:
		b.bar(m, t + d, t + Vector3(0, 1.3, 0), 0.04, 0.04, 5, STEEL)
	b.bar(m, t + Vector3(0, 1.2, 0.4), t + Vector3(0, 2.1, -0.7), 0.1, 0.19, 10, Color(0.72, 0.55, 0.2))
	_solid(t, 0.6)

func _site_canhao(at: Vector3) -> void:
	var c := at + Vector3(0, 0, -11)
	b.box(m, c + Vector3(0, 0.7, 0), Vector3(3.0, 1.4, 2.0), Basis.IDENTITY, OLIVE)
	b.bar(m, c + Vector3(0, 1.8, -1.0), c + Vector3(0, 2.1, 5.0), 0.55, 0.45, 14, STEEL)
	b.bar(m, c + Vector3(0, 2.1, 5.0), c + Vector3(0, 2.12, 5.4), 0.62, 0.62, 14, RED)
	_solid(c, 1.9)
	_solid(c + Vector3(0, 0, 3), 0.8)
	for i in 14:    # caixotes de galinheiro
		var p := c + Vector3(-5.5 + (i % 4) * 0.9, 0.3 + (i / 4) * 0.55, 0.0)
		b.box(m, p, Vector3(0.8, 0.5, 0.8), Basis.IDENTITY, WOOD.lightened(0.15))
	_solid(c + Vector3(-4.2, 0, 0), 1.9)

func _site_paraquedas(at: Vector3) -> void:
	for i in 7:
		var a := TAU * i / 7.0
		var c := at + Vector3(sin(a) * 10.0, 0, cos(a) * 10.0)
		var col: Color = [ORANGE, CREAM, OLIVE][i % 3]
		b.blob(m, c, Vector3(2.4, 0.5, 1.7), 5, 10, col, 0.35, Basis(Vector3.UP, a))
		b.bar(m, c, c + Vector3(-sin(a) * 2.5, 0.05, -cos(a) * 2.5), 0.02, 0.02, 3, STEEL, false)
	var tw := at + Vector3(-11, 0, -8)
	b.bar(m, tw, tw + Vector3(0, 7, 0), 0.18, 0.1, 6, STEEL)
	b.bar(m, tw + Vector3(0, 6.4, 0), tw + Vector3(2.4, 6.1, 0), 0.45, 0.15, 10, ORANGE)
	_solid(tw, 0.4)

func _site_hangar(at: Vector3) -> void:
	var c := at + Vector3(0, 0, -15)
	for i in 13:    # telhado em arco
		var a0 := PI * i / 13.0
		var a1 := PI * (i + 1) / 13.0
		var p0 := Vector3(-cos(a0) * 9.0, sin(a0) * 7.0, 0)
		var p1 := Vector3(-cos(a1) * 9.0, sin(a1) * 7.0, 0)
		var mid := (p0 + p1) * 0.5
		b.box(m, c + mid, Vector3((p1 - p0).length() + 0.1, 0.18, 7.0), Basis(Vector3.BACK, atan2(p1.y - p0.y, p1.x - p0.x)), ALU.darkened(0.1 * (i % 2)))
	b.box(m, c + Vector3(0, 3.0, -3.4), Vector3(15, 6, 0.2), Basis.IDENTITY, Color(0.16, 0.14, 0.13))
	for i in 9:
		_solid(c + Vector3(-9.0, 0, -3.0 + i * 0.8), 0.5)
		_solid(c + Vector3(9.0, 0, -3.0 + i * 0.8), 0.5)
	for i in 16:
		_solid(c + Vector3(-7.5 + i, 0, -3.4), 0.6)
	for x in [-6.0, -5.0, -4.0]:
		var p := c + Vector3(x, 0, 0)
		b.bar(m, p, p + Vector3(0, 1.6, 0), 0.24, 0.24, 8, Color(0.2, 0.42, 0.3))
		_solid(p, 0.35)

func _site_radar(at: Vector3) -> void:
	var c := at + Vector3(0, 0, -12)
	b.box(m, c + Vector3(0, 1.5, 0), Vector3(6, 3, 3.6), Basis.IDENTITY, CREAM)
	for x in [-1.8, 0.0, 1.8]:
		b.box(m, c + Vector3(x, 1.8, 1.85), Vector3(1.1, 0.7, 0.1), Basis.IDENTITY, Color(0.1, 0.14, 0.18))
	b.bar(m, c + Vector3(0, 3, 0), c + Vector3(0, 5.2, 0), 0.35, 0.25, 8, STEEL)
	b.bar(m, c + Vector3(0, 5.6, -0.2), c + Vector3(0, 5.9, 0.6), 0.4, 3.0, 20, ALU)
	b.bar(m, c + Vector3(0, 5.75, 0.2), c + Vector3(0, 6.3, 1.9), 0.05, 0.05, 4, RED)
	for x in [-2.2, 0.0, 2.2]:
		_solid(c + Vector3(x, 0, 0), 1.7)

func _site_celeiro(at: Vector3) -> void:
	var c := at + Vector3(0, 0, -17)
	var red := Color(0.55, 0.14, 0.09)
	for x in [-7.5, 7.5]:
		b.box(m, c + Vector3(x, 2.6, 0), Vector3(0.3, 5.2, 8), Basis.IDENTITY, red)
	b.box(m, c + Vector3(0, 2.6, -4), Vector3(15, 5.2, 0.3), Basis.IDENTITY, red.darkened(0.25))
	for x in [-5.5, 5.5]:
		b.box(m, c + Vector3(x, 2.6, 4), Vector3(4.2, 5.2, 0.3), Basis.IDENTITY, red)
	b.box(m, c + Vector3(0, 4.9, 4), Vector3(6.8, 0.6, 0.35), Basis.IDENTITY, CREAM)
	for s in [-1.0, 1.0]:
		b.box(m, c + Vector3(3.9 * s, 6.5, 0), Vector3(8.4, 0.25, 8.8), Basis(Vector3.BACK, -0.34 * s), Color(0.28, 0.2, 0.16))
	for i in 15:
		_solid(c + Vector3(-7.0 + i, 0, -4), 0.6)
	for i in 9:
		_solid(c + Vector3(-7.5, 0, -4.0 + i), 0.5)
		_solid(c + Vector3(7.5, 0, -4.0 + i), 0.5)
	for x in [-7.0, -6.0, -5.0, -4.0, 4.0, 5.0, 6.0, 7.0]:
		_solid(c + Vector3(x, 0, 4), 0.6)
	for x in [-11.0, 11.0]:     # pilhas de feno: onde o trator pode atolar
		for z in [0.0, 12.0]:
			_hay(at + Vector3(x, 0, z - 4))
			_hay(at + Vector3(x, 0, z - 2.6))
	var s := at + Vector3(-8, 0, 12)
	for x in [-2.6, 2.6]:
		b.box(m, s + Vector3(x, 1.6, 0), Vector3(0.2, 3.2, 0.2), Basis.IDENTITY, WOOD)
	b.box(m, s + Vector3(0, 3.0, 0), Vector3(6.2, 2.0, 0.12), Basis.IDENTITY, CREAM)
	Look.text(self, "SEE THE MARTIAN\n25¢", s + Vector3(0, 3.0, 0.09), 0.0062, Color(0.75, 0.12, 0.08))
	for x in [-2.6, 2.6]:
		_solid(s + Vector3(x, 0, 0), 0.3)

# empurra o corpo para fora dos obstáculos; devolve a normal da batida
func push_out(a) -> Vector3:
	var normal := Vector3.ZERO
	var p: Vector3 = a.position
	if p.y < 2.5:
		for o in obstacles:
			var dx: float = p.x - o.x
			var dz: float = p.z - o.y
			var min_d: float = o.z + a.radius
			var d2 := dx * dx + dz * dz
			if d2 < min_d * min_d and d2 > 0.0001:
				var d := sqrt(d2)
				var n := Vector3(dx / d, 0, dz / d)
				p += n * (min_d - d)
				normal = n
	p.x = clampf(p.x, -95.0, 95.0)
	p.z = clampf(p.z, -295.0, 40.0)
	a.position = p
	return normal

# sinalizador colorido marcando um destino
func flare(id: String, on: bool) -> void:
	if flares.has(id):
		flares[id].queue_free()
		flares.erase(id)
	if not on:
		return
	var n := Node3D.new()
	n.position = SITES[id]["at"]
	add_child(n)
	var mat := Look.glow(Color(1.0, 0.35, 0.1, 0.45))
	for i in 9:
		var s := SphereMesh.new()
		s.radius = 0.5 + i * 0.28
		s.height = s.radius * 2.0
		s.radial_segments = 8
		s.rings = 4
		var mi := MeshInstance3D.new()
		mi.mesh = s
		mi.material_override = mat
		mi.position = Vector3(sin(i * 1.7) * 0.5, 1.5 + i * 1.5, cos(i * 2.3) * 0.5)
		n.add_child(mi)
	Look.text(n, SITES[id]["name"], Vector3(0, 17, 0), 0.03, Color(1.0, 0.92, 0.7), 0.0, true)
	flares[id] = n
