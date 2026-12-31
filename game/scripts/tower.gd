# A torre inteira: paredes, escada, patamares, galeria, sala da lanterna, mar, navio e objetos.
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Map = preload("res://scripts/tower_map.gd")
const R := Map.R
const RIN := Map.RIN
const ROUT := Map.ROUT
const MID := Map.MID
const NA := 84                 # colunas da parede
const CELL_Y := 0.6
const BASE_Y := -3.0
const THICK := 0.45
const WARM := Color(1.0, 0.68, 0.36)
const LIGHTS := 5

var game
var map
var sfx
var t := 0.0
var water_y := -0.35
var water: MeshInstance3D
var builders := {}
var lantern_spots: Array[Vector3] = []
var lights: Array[OmniLight3D] = []
var light_t := 0.0
var flash := 0.0
var thunder_in := 4.0
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
var rain_mat: ShaderMaterial
var ship: Node3D
var ship_k := 0.0
var interacts: Array = []
var crates: Array = []
var barrels: Array = []
var debris: Array = []
var gate_nodes: Array = []
var lamp_lit := false
var lens: MeshInstance3D
var beam: Node3D
var weight: Node3D
var weight_target := 3.0
var pump_arm: Node3D
var gears: Array = []
var holes: Array = []          # janelas e rombos da parede

var m_stone: Material
var m_step: Material
var m_plank: Material
var m_iron: Material
var m_rust: Material
var m_brass: Material
var m_rock: Material
var m_dark: Material
var m_grate: StandardMaterial3D
var m_glow: Material

func build(p_game, p_sfx) -> void:
	game = p_game
	sfx = p_sfx
	map = Map.new()
	m_stone = Kit.mat("stone", 1.0, 0.72)
	m_step = Kit.mat("floor", 1.0, 0.42, 0.05)
	m_plank = Kit.mat("plank", 1.0, 0.66)
	m_iron = Kit.mat("iron", 1.0, 0.45, 0.65)
	m_rust = Kit.mat("rust", 1.0, 0.55, 0.35)
	m_brass = Kit.mat("brass", 1.0, 0.32, 0.85)
	m_rock = Kit.mat("rock", 1.0, 0.4, 0.1)
	m_dark = Kit.mat("", 1.0, 1.0, 0.0, Color(0.02, 0.018, 0.016))
	m_glow = Kit.glow(Color(1.0, 0.72, 0.36), 2.4)
	m_grate = StandardMaterial3D.new()
	m_grate.albedo_texture = load("res://assets/tex/grate.png")
	m_grate.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m_grate.alpha_scissor_threshold = 0.5
	m_grate.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_grate.metallic = 0.5
	m_grate.roughness = 0.5
	m_grate.vertex_color_use_as_albedo = true
	_plan_holes()
	_wall()
	_ground_floor()
	_flights()
	_platforms()
	_rails()
	_top_floor()
	_lamp_room()
	_outside_rocks()
	for k in builders:
		var mi: MeshInstance3D = builders[k].node(self)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	builders.clear()
	_lanterns()
	_gates()
	_barriers()
	_weight()
	_props()
	_interactables()
	_water()
	_sky()
	_ship()

# ---------- ajudantes de malha ----------
func _b(y: float):
	var k := clampi(int((y - BASE_Y) / 4.5), 0, 6)
	if not builders.has(k):
		builders[k] = Kit.Builder.new()
	return builders[k]

# quadrilátero virado para o lado "want"; textura em metros
func _face(m: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, ca := Color.WHITE, cb := Color.WHITE, cc := Color.WHITE, cd := Color.WHITE, k := 0.3) -> void:
	var pts := [a, b, c, d]
	var cols := [ca, cb, cc, cd]
	if (c - a).cross(b - a).dot(want) < 0.0:
		pts = [a, d, c, b]
		cols = [ca, cd, cc, cb]
	var uvs := []
	var side := Vector3(want.z, 0, -want.x).normalized()
	for p in pts:
		if absf(want.y) > 0.7:
			uvs.append(Vector2(p.x, p.z) * k)
		else:
			uvs.append(Vector2(p.dot(side), -p.y) * k)
	_b((a.y + c.y) * 0.5).quad(m, pts[0], pts[1], pts[2], pts[3], uvs[0], uvs[1], uvs[2], uvs[3], cols[0], cols[1], cols[2], cols[3])

static func pol(a: float, r: float, y := 0.0) -> Vector3:
	return Vector3(sin(a) * r, y, cos(a) * r)

static func tang(a: float) -> Vector3:
	return Vector3(cos(a), 0, -sin(a))

static func grey(v: float) -> Color:
	return Color(v, v, v)

# ---------- parede ----------
func _plan_holes() -> void:
	# janelas acompanhando a escada
	var s := Map.START + 1.0
	while s < map.s_end - 0.6:
		var g: Dictionary = map.segment(s)
		if not g.is_empty() and g["kind"] != "door" and g["kind"] != "gallery":
			holes.append({"a": fposmod(s, TAU), "y": map.height(s) + 1.8, "ra": 0.085, "ry": 0.65, "rough": 0.0})
		s += 1.35
	# rombos abertos pela tempestade
	for h in [[3.55, 2.3, 0.4, 1.7], [1.5, 8.6, 0.3, 1.5], [5.6, 13.0, 0.3, 1.4], [0.9, 16.9, 0.36, 1.6]]:
		holes.append({"a": h[0], "y": h[1], "ra": h[2], "ry": h[3], "rough": 0.35})

func _is_hole(i: int, j: int) -> bool:
	if j < 0:
		return false
	var a := (i + 0.5) * TAU / NA
	var y := BASE_Y + (j + 0.5) * CELL_Y
	if y > map.top_y:
		return true
	for g in map.segs:
		if g["kind"] == "door" and y > g["y0"] and y < g["y0"] + 2.7 and fposmod(a - g["s0"], TAU) < g["s1"] - g["s0"]:
			return true
	for h in holes:
		var da: float = absf(wrapf(a - h["a"], -PI, PI)) / h["ra"]
		var dy: float = absf(y - h["y"]) / h["ry"]
		if h["rough"] > 0.0:
			var n: float = sin(a * 23.0 + y * 3.1) * sin(y * 5.7 + a * 11.0)
			if da * da + dy * dy < 1.0 + h["rough"] * n * 2.0:
				return true
		elif da < 1.0 and dy < 1.0:
			return true
	return false

func _wall_shade(y: float) -> Color:
	# base encharcada e esverdeada, topo mais claro
	var wet := clampf(1.0 - y / 5.0, 0.0, 1.0)
	return Color(1.0 - 0.45 * wet, 1.0 - 0.3 * wet, 1.0 - 0.38 * wet)

func _wall() -> void:
	var rows := int(ceil((map.top_y - BASE_Y) / CELL_Y))
	var da := TAU / NA
	for i in NA:
		var a0 := i * da
		var a1 := a0 + da
		var mid := a0 + da * 0.5
		var inward := -pol(mid, 1.0)
		for j in rows:
			var y0 := BASE_Y + j * CELL_Y
			var y1 := minf(y0 + CELL_Y, map.top_y)
			if _is_hole(i, j):
				# espessura da parede em volta da abertura
				if not _is_hole(i - 1, j) or (i == 0 and not _is_hole(NA - 1, j)):
					_face(m_stone, pol(a0, R, y0), pol(a0, R + THICK, y0), pol(a0, R + THICK, y1), pol(a0, R, y1), tang(a0), grey(0.55), grey(0.8), grey(0.8), grey(0.55))
				if not _is_hole((i + 1) % NA, j):
					_face(m_stone, pol(a1, R, y0), pol(a1, R + THICK, y0), pol(a1, R + THICK, y1), pol(a1, R, y1), -tang(a1), grey(0.55), grey(0.8), grey(0.8), grey(0.55))
				if j > 0 and not _is_hole(i, j - 1):
					_face(m_stone, pol(a0, R, y0), pol(a1, R, y0), pol(a1, R + THICK, y0), pol(a0, R + THICK, y0), Vector3.UP, grey(0.7), grey(0.7), grey(0.9), grey(0.9))
				if y1 < map.top_y and not _is_hole(i, j + 1):
					_face(m_stone, pol(a0, R, y1), pol(a1, R, y1), pol(a1, R + THICK, y1), pol(a0, R + THICK, y1), Vector3.DOWN, grey(0.4), grey(0.4), grey(0.7), grey(0.7))
				continue
			var c0 := _wall_shade(y0)
			var c1 := _wall_shade(y1)
			_face(m_stone, pol(a0, R, y0), pol(a1, R, y0), pol(a1, R, y1), pol(a0, R, y1), inward, c0, c0, c1, c1)
			_face(m_stone, pol(a0, R + THICK, y0), pol(a1, R + THICK, y0), pol(a1, R + THICK, y1), pol(a0, R + THICK, y1), -inward, grey(0.55), grey(0.55), grey(0.62), grey(0.62))
	# grades de ferro nas janelas
	for h in holes:
		if h["rough"] > 0.0:
			continue
		var a: float = h["a"]
		for k in [-0.45, 0.0, 0.45]:
			var p := pol(a + k * h["ra"], R + 0.2, h["y"])
			_b(h["y"]).bar(m_iron, p + Vector3(0, -h["ry"] - 0.1, 0), p + Vector3(0, h["ry"] + 0.1, 0), 0.022, 0.022, 5, Color.WHITE, false)
		_b(h["y"]).bar(m_iron, pol(a - h["ra"] * 1.1, R + 0.2, h["y"]), pol(a + h["ra"] * 1.1, R + 0.2, h["y"]), 0.022, 0.022, 5, Color.WHITE, false)

# ---------- pisos ----------
func _ground_floor() -> void:
	var n := 40
	var radii := [0.0, 2.0, 3.6, 5.3, R]
	var shade := [0.95, 0.9, 0.85, 0.75, 0.45]
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		for k in 4:
			_face(m_step, pol(a0, radii[k]), pol(a0, radii[k + 1]), pol(a1, radii[k + 1]), pol(a1, radii[k]), Vector3.UP, grey(shade[k]), grey(shade[k + 1]), grey(shade[k + 1]), grey(shade[k]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 40:
		var a := rng.randf() * TAU
		var r := rng.randf_range(5.9, 6.8)
		if absf(wrapf(a - 0.55, -PI, PI)) < 0.5:
			continue
		var s := rng.randf_range(0.07, 0.24)
		_b(0).blob(m_rock, pol(a, r, s * 0.35), Vector3(s, s * 0.6, s * 0.85), 4, 7, grey(0.8), 0.3)
	# porta trancada pela maré
	var a := 5.55
	var c := pol(a, R - 0.06, 1.25)
	var basis := Basis(Vector3.UP, a)
	_b(0).box(m_plank, c, Vector3(1.7, 2.5, 0.14), basis, grey(0.7))
	for y in [0.45, 1.35, 2.2]:
		_b(0).box(m_rust, pol(a, R - 0.15, y), Vector3(1.75, 0.12, 0.06), basis)
	_b(0).box(m_stone, pol(a, R - 0.12, 2.68), Vector3(2.1, 0.35, 0.35), basis, grey(0.8))
	for side in [-1.0, 1.0]:
		_b(0).box(m_stone, pol(a, R - 0.12, 1.25) + tang(a) * side * 1.0, Vector3(0.3, 2.5, 0.35), basis, grey(0.8))

func _flights() -> void:
	for g in map.segs:
		if g["kind"] != "stair":
			continue
		var n := int(ceil((g["s1"] - g["s0"]) * MID / 0.55))
		var da: float = (g["s1"] - g["s0"]) / n
		for i in n:
			var a0: float = g["s0"] + i * da
			var a1 := a0 + da
			var am := a0 + da * 0.5
			if map.in_gap(am):
				continue
			var y: float = map.height(am)
			var yp: float = map.height(am - da)
			var tint := 0.82 + 0.18 * fposmod(sin(i * 12.9898) * 43758.5, 1.0)
			var lit := grey(tint)
			var dim := grey(tint * 0.55)
			_face(m_step, pol(a0, RIN, y), pol(a0, R, y), pol(a1, R, y), pol(a1, RIN, y), Vector3.UP, lit, dim, dim, lit)
			_face(m_stone, pol(a0, RIN, yp), pol(a0, R, yp), pol(a0, R, y), pol(a0, RIN, y), -tang(a0), grey(0.55), grey(0.4), grey(0.7), grey(0.85))
			# borda saliente do degrau
			_face(m_step, pol(a0, RIN - 0.05, y - 0.06), pol(a1, RIN - 0.05, y - 0.06), pol(a1, RIN - 0.05, y), pol(a0, RIN - 0.05, y), -pol(am, 1.0), grey(0.9), grey(0.9), grey(1.0), grey(1.0))
			var yb := y - 0.42
			_face(m_stone, pol(a0, RIN, yb), pol(a1, RIN, yb), pol(a1, RIN, y - 0.06), pol(a0, RIN, y - 0.06), -pol(am, 1.0), grey(0.6), grey(0.6), grey(0.8), grey(0.8))
			_face(m_stone, pol(a0, RIN, yb), pol(a0, R, yb), pol(a1, R, yb), pol(a1, RIN, yb), Vector3.DOWN, grey(0.45), grey(0.3), grey(0.3), grey(0.45))
			# o primeiro lance é maciço até o chão
			if g["name"] == "subida1" and yb > 0.0 and y < 2.6:
				_face(m_stone, pol(a0, RIN, 0), pol(a1, RIN, 0), pol(a1, RIN, yb), pol(a0, RIN, yb), -pol(am, 1.0), grey(0.45), grey(0.45), grey(0.6), grey(0.6))
	# bordas quebradas dos trechos desabados
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for gap in map.gaps:
		for edge in [[gap[0], 1.0], [gap[1], -1.0]]:
			var a: float = edge[0]
			var y: float = map.height(a - 0.01 * edge[1])
			_face(m_stone, pol(a, RIN, y - 0.42), pol(a, R, y - 0.42), pol(a, R, y), pol(a, RIN, y), tang(a) * edge[1], grey(0.35), grey(0.25), grey(0.6), grey(0.7))
			for i in 7:
				var r := rng.randf_range(RIN + 0.1, R - 0.1)
				var p := pol(a + edge[1] * rng.randf_range(0.0, 0.035), r, y - rng.randf_range(0.02, 0.3))
				_b(y).bar(m_rust, p, p + tang(a) * edge[1] * rng.randf_range(0.2, 0.55) + Vector3(0, rng.randf_range(-0.35, 0.05), 0), 0.02, 0.012, 5)

func _platforms() -> void:
	for g in map.segs:
		var kind: String = g["kind"]
		if kind == "stair":
			continue
		var n := int(ceil((g["s1"] - g["s0"]) * MID / 0.7))
		var da: float = (g["s1"] - g["s0"]) / n
		var y: float = g["y0"]
		for i in n:
			var a0: float = g["s0"] + i * da
			var a1 := a0 + da
			var am := a0 + da * 0.5
			var shade := grey(0.85 + 0.15 * fposmod(sin(i * 7.13) * 43758.5, 1.0))
			if kind == "land":
				var lo: float = g["rin"]
				_face(m_plank, pol(a0, lo, y), pol(a0, R, y), pol(a1, R, y), pol(a1, lo, y), Vector3.UP, shade, shade.darkened(0.45), shade.darkened(0.45), shade, 0.42)
				_face(m_plank, pol(a0, lo, y - 0.22), pol(a0, R, y - 0.22), pol(a1, R, y - 0.22), pol(a1, lo, y - 0.22), Vector3.DOWN, grey(0.45), grey(0.3), grey(0.3), grey(0.45), 0.42)
				_face(m_rust, pol(a0, lo, y - 0.3), pol(a1, lo, y - 0.3), pol(a1, lo, y), pol(a0, lo, y), -pol(am, 1.0))
				if i % 3 == 1:
					_b(y).bar(m_rust, pol(am, lo + 0.25, y - 0.25), pol(am, R - 0.05, y - 2.4), 0.07, 0.07, 6)
					_b(y).bar(m_iron, pol(am, lo, y - 0.3), pol(am, R, y - 0.3), 0.08, 0.08, 6)
			elif kind == "door":
				_face(m_step, pol(a0, RIN, y), pol(a0, ROUT, y), pol(a1, ROUT, y), pol(a1, RIN, y), Vector3.UP, grey(1.0), grey(0.8), grey(0.8), grey(1.0))
				_face(m_stone, pol(a0, RIN, y - 0.4), pol(a0, ROUT, y - 0.4), pol(a1, ROUT, y - 0.4), pol(a1, RIN, y - 0.4), Vector3.DOWN, grey(0.4), grey(0.4), grey(0.4), grey(0.4))
				_face(m_stone, pol(a0, RIN, y - 0.4), pol(a1, RIN, y - 0.4), pol(a1, RIN, y), pol(a0, RIN, y), -pol(am, 1.0), grey(0.7), grey(0.7), grey(0.9), grey(0.9))
				_face(m_stone, pol(a0, ROUT, y - 0.4), pol(a1, ROUT, y - 0.4), pol(a1, ROUT, y), pol(a0, ROUT, y), pol(am, 1.0), grey(0.6), grey(0.6), grey(0.8), grey(0.8))
			else:
				var lo := R + THICK
				_face(m_grate, pol(a0, lo, y), pol(a0, ROUT, y), pol(a1, ROUT, y), pol(a1, lo, y), Vector3.UP, grey(0.9), grey(0.9), grey(0.9), grey(0.9), 0.8)
				_b(y).bar(m_rust, pol(a0, ROUT, y - 0.08), pol(a1, ROUT, y - 0.08), 0.07, 0.07, 6)
				_b(y).bar(m_rust, pol(a0, lo, y - 0.08), pol(a0, ROUT, y - 0.08), 0.05, 0.05, 5)
				if i % 2 == 0:
					_b(y).bar(m_rust, pol(a0, ROUT - 0.1, y - 0.1), pol(a0, lo, y - 1.7), 0.06, 0.06, 6)
				# parapeito de fora
				for k in 2:
					var aa := a0 + da * k * 0.5
					_b(y).bar(m_iron, pol(aa, ROUT - 0.04, y), pol(aa, ROUT - 0.04, y + 1.05), 0.035, 0.03, 6)
				for hh in [0.55, 1.05]:
					_b(y).bar(m_iron, pol(a0, ROUT - 0.04, y + hh), pol(a1, ROUT - 0.04, y + hh), 0.03, 0.03, 5, Color.WHITE, false)
	# restos da escada que desabou por dentro, na altura da galeria
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var g0: float = map.marks["galeria"]
	var y0: float = map.height(g0 + 0.1)
	for i in 14:
		var a := g0 + i * 0.165 + rng.randf() * 0.05
		var reach := rng.randf_range(0.25, 1.3) * (1.0 if i > 1 and i < 12 else 1.8)
		var p := pol(a, R - reach * 0.5, y0 - 0.3 - rng.randf() * 0.25)
		_b(y0).box(m_stone, p, Vector3(rng.randf_range(0.5, 1.0), 0.3, reach), Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, rng.randf_range(-0.2, 0.1)), grey(0.7))
		_b(y0).bar(m_rust, pol(a, R - reach, p.y), pol(a + 0.05, R - reach - 0.5, p.y - 0.4), 0.025, 0.015, 5)

func _rails() -> void:
	var k := int(floor(Map.START / 0.34))
	while k * 0.34 < map.s_end:
		var a0 := maxf(k * 0.34, Map.START)
		var a1 := minf((k + 1) * 0.34, map.s_end - 0.001)
		var am := (a0 + a1) * 0.5
		k += 1
		var g: Dictionary = map.segment(am)
		if g.is_empty() or g["kind"] == "door" or g["kind"] == "gallery" or map.in_gap(am):
			continue
		var r: float = g["rin"] + 0.07
		var y0: float = map.height(a0)
		var y1: float = map.height(a1)
		var p0 := pol(a0, r, y0)
		var p1 := pol(a1, r, y1)
		var b = _b(y0)
		if not map.rail_at(am):
			b.bar(m_rust, p0, p0 + Vector3(0, 0.35, 0) - pol(a0, 0.18), 0.03, 0.02, 5)
			continue
		var up := Vector3(0, Map.RAIL_H, 0)
		b.bar(m_iron, p0, p0 + up, 0.03, 0.028, 6)
		b.bar(m_iron, p1, p1 + up, 0.03, 0.028, 6)
		b.bar(m_brass, p0 + up, p1 + up, 0.038, 0.038, 6, grey(0.6), false)
		b.bar(m_iron, p0 + up * 0.55, p1 + up * 0.55, 0.018, 0.018, 4, Color.WHITE, false)

func _top_floor() -> void:
	var n := 64
	var radii := [0.0, 2.0, RIN, 5.5, R]
	var y: float = map.top_y
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		for k in 4:
			var am := (a0 + a1) * 0.5
			var rm: float = (radii[k] + radii[k + 1]) * 0.5
			if map.in_hole(am, rm):
				continue
			var s: float = 1.0 - 0.1 * k
			_face(m_plank, pol(a0, radii[k], y), pol(a0, radii[k + 1], y), pol(a1, radii[k + 1], y), pol(a1, radii[k], y), Vector3.UP, grey(s), grey(s - 0.1), grey(s - 0.1), grey(s), 0.42)
			_face(m_plank, pol(a0, radii[k], y - 0.25), pol(a0, radii[k + 1], y - 0.25), pol(a1, radii[k + 1], y - 0.25), pol(a1, radii[k], y - 0.25), Vector3.DOWN, grey(0.35), grey(0.3), grey(0.3), grey(0.35), 0.42)
	# guarda-corpo em volta da abertura da escada
	var from: float = map.s_end - Map.HOLE
	var steps := 8
	for i in steps:
		var a0 := from + (Map.HOLE - 0.5) * i / steps
		var a1 := from + (Map.HOLE - 0.5) * (i + 1) / steps
		var p0 := pol(a0, RIN - 0.05, y)
		var p1 := pol(a1, RIN - 0.05, y)
		_face(m_rust, pol(a0, RIN, y - 0.3), pol(a1, RIN, y - 0.3), p1 + pol(a1, 0.05), p0 + pol(a0, 0.05), pol(a0, 1.0))
		_b(y).bar(m_iron, p0, p0 + Vector3(0, 0.95, 0), 0.03, 0.03, 6)
		_b(y).bar(m_brass, p0 + Vector3(0, 0.95, 0), p1 + Vector3(0, 0.95, 0), 0.038, 0.038, 6, grey(0.6), false)

func _lamp_room() -> void:
	var y: float = map.top_y
	var b = _b(y + 2.0)
	var n := 32
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var am := (a0 + a1) * 0.5
		_face(m_stone, pol(a0, R, y), pol(a1, R, y), pol(a1, R, y + 0.8), pol(a0, R, y + 0.8), -pol(am, 1.0), grey(0.8), grey(0.8), grey(1.0), grey(1.0))
		_face(m_stone, pol(a0, R + THICK, y - 0.2), pol(a1, R + THICK, y - 0.2), pol(a1, R + THICK, y + 0.8), pol(a0, R + THICK, y + 0.8), pol(am, 1.0), grey(0.6), grey(0.6), grey(0.6), grey(0.6))
		_face(m_step, pol(a0, R, y + 0.8), pol(a0, R + THICK, y + 0.8), pol(a1, R + THICK, y + 0.8), pol(a1, R, y + 0.8), Vector3.UP)
		# moldura de ferro sem vidro: a tempestade entra
		if i % 2 == 0:
			b.bar(m_rust, pol(a0, R + 0.2, y + 0.8), pol(a0, R + 0.2, y + 3.5), 0.07, 0.07, 6)
		b.bar(m_rust, pol(a0, R + 0.2, y + 3.5), pol(a1, R + 0.2, y + 3.5), 0.1, 0.1, 6, Color.WHITE, false)
		# cúpula
		var eave0 := pol(a0, R + 0.9, y + 3.45)
		var eave1 := pol(a1, R + 0.9, y + 3.45)
		var mid0 := pol(a0, 4.2, y + 5.0)
		var mid1 := pol(a1, 4.2, y + 5.0)
		var tip := Vector3(0, y + 5.9, 0)
		var shade := grey(0.55 if i % 2 == 0 else 0.7)
		_face(m_rust, eave0, eave1, mid1, mid0, Vector3(0, -1, 0), shade, shade, shade, shade)
		_face(m_rust, mid0, mid1, tip, tip, Vector3(0, -1, 0), shade, shade, shade, shade)
		_face(m_iron, eave0 + Vector3(0, 0.06, 0), eave1 + Vector3(0, 0.06, 0), mid1 + Vector3(0, 0.1, 0), mid0 + Vector3(0, 0.1, 0), Vector3.UP, grey(0.5), grey(0.5), grey(0.5), grey(0.5))
		b.bar(m_iron, pol(a0, R + 0.9, y + 3.45), pol(a0, 4.2, y + 5.0), 0.04, 0.04, 4, Color.WHITE, false)
	# pedestal e lente do farol
	b.bar(m_iron, Vector3(0, y, 0), Vector3(0, y + 0.25, 0), 1.2, 1.2, 20)
	b.bar(m_brass, Vector3(0, y + 0.25, 0), Vector3(0, y + 0.95, 0), 0.75, 0.6, 20)
	b.bar(m_brass, Vector3(0, y + 0.95, 0), Vector3(0, y + 1.1, 0), 0.85, 0.85, 24)
	for i in 8:
		var a := TAU * i / 8
		b.bar(m_brass, pol(a, 0.72, y + 1.1), pol(a, 0.72, y + 2.3), 0.035, 0.035, 5)
	for hh in [1.4, 1.7, 2.0]:
		for i in 12:
			b.bar(m_brass, pol(TAU * i / 12, 0.66, y + hh), pol(TAU * (i + 1) / 12, 0.66, y + hh), 0.02, 0.02, 4, Color.WHITE, false)
	b.bar(m_brass, Vector3(0, y + 2.3, 0), Vector3(0, y + 2.65, 0), 0.82, 0.3, 20)
	map.obstacles.append({"pos": Vector3(0, y, 0), "r": 1.25, "h": 2.0, "on": true})
	lens = MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.5
	lm.height = 1.15
	lm.radial_segments = 16
	lm.rings = 8
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.75, 0.8, 0.45)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.05
	gm.metallic = 0.3
	lm.material = gm
	lens.mesh = lm
	lens.position = Vector3(0, y + 1.7, 0)
	add_child(lens)

func _outside_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 26:
		var a := rng.randf() * TAU
		var d := rng.randf_range(R + 1.0, R + 9.0)
		var s := rng.randf_range(0.8, 2.6) * (1.5 - (d - R) / 12.0)
		_b(-1).blob(m_rock, pol(a, d, rng.randf_range(-2.2, -0.4)), Vector3(s, s * 0.9, s), 6, 9, grey(0.8), 0.25)

# ---------- luzes ----------
func _lanterns() -> void:
	var spots: Array = []
	var s := Map.START + 0.25
	while s < map.s_end:
		var g: Dictionary = map.segment(s)
		if not g.is_empty() and g["kind"] != "gallery" and g["kind"] != "door":
			spots.append(pol(s, R - 0.28, map.height(s) + 2.35))
		s += 1.55
	spots.append(pol(5.0, R - 0.28, 2.3))
	spots.append(pol(2.2, R - 0.28, 2.3))
	for n in ["porta1", "porta2"]:
		var a: float = map.marks[n] + 0.22
		spots.append(pol(a, R + THICK + 0.25, map.height(a) + 2.3))
	for a in [0.8, 2.9, 5.0]:
		spots.append(pol(a, R - 0.28, map.top_y + 2.2))
	var b := Kit.Builder.new()
	for p in spots:
		# não pendura lanterna no vazio de uma abertura
		var a := fposmod(atan2(p.x, p.z), TAU)
		if Vector2(p.x, p.z).length() < R and _is_hole(int(a / TAU * NA), int((p.y - BASE_Y) / CELL_Y)) and p.y < map.top_y:
			continue
		lantern_spots.append(p)
		var out := Vector3(p.x, 0, p.z).normalized() * (1.0 if Vector2(p.x, p.z).length() < R else -1.0)
		b.bar(m_iron, p + out * 0.28 + Vector3(0, 0.28, 0), p + Vector3(0, 0.28, 0), 0.015, 0.015, 4)
		b.bar(m_iron, p + Vector3(0, 0.28, 0), p + Vector3(0, 0.14, 0), 0.012, 0.012, 4)
		b.bar(m_iron, p + Vector3(0, 0.1, 0), p + Vector3(0, 0.17, 0), 0.11, 0.03, 8)
		b.bar(m_glow, p + Vector3(0, -0.09, 0), p + Vector3(0, 0.1, 0), 0.07, 0.07, 8)
		b.bar(m_iron, p + Vector3(0, -0.13, 0), p + Vector3(0, -0.09, 0), 0.09, 0.09, 8)
		for i in 4:
			var q := Vector3(sin(i * PI / 2) * 0.085, 0, cos(i * PI / 2) * 0.085)
			b.bar(m_iron, p + q + Vector3(0, -0.1, 0), p + q + Vector3(0, 0.11, 0), 0.008, 0.008, 3, Color.WHITE, false)
	b.node(self).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = WARM
		l.light_energy = 1.6
		l.omni_range = 7.5
		l.omni_attenuation = 1.3
		add_child(l)
		lights.append(l)

func update_lights(eye: Vector3) -> void:
	var order: Array = []
	for p in lantern_spots:
		# distância pesa mais na altura, para iluminar o andar em que se está
		var d := Vector2(p.x - eye.x, p.z - eye.z).length() + absf(p.y - eye.y - 0.6) * 1.8
		order.append([d, p])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for i in lights.size():
		if i < order.size():
			lights[i].position = order[i][1] - Vector3(order[i][1].x, 0, order[i][1].z).normalized() * (0.25 if Vector2(order[i][1].x, order[i][1].z).length() < R else -0.25)

# ---------- grades, peso do relógio e objetos ----------
func _gates() -> void:
	for g in map.gates:
		var a: float = g["s"]
		var y: float = map.height(a)
		var node := Node3D.new()
		add_child(node)
		var b := Kit.Builder.new()
		var r := RIN + 0.1
		while r < R - 0.05:
			b.bar(m_rust, pol(a, r, y + 0.05), pol(a, r, y + 2.55), 0.038, 0.038, 6)
			b.bar(m_iron, pol(a, r, y + 2.55), pol(a, r, y + 2.75), 0.038, 0.002, 6)
			r += 0.27
		for hh in [0.25, 1.35, 2.4]:
			b.bar(m_iron, pol(a, RIN, y + hh), pol(a, R, y + hh), 0.05, 0.05, 6)
		b.node(node)
		var f := Kit.Builder.new()
		f.bar(m_iron, pol(a, RIN - 0.02, y), pol(a, RIN - 0.02, y + 3.0), 0.09, 0.09, 8)
		f.bar(m_iron, pol(a, RIN - 0.02, y + 3.0), pol(a, R, y + 3.0), 0.09, 0.09, 8)
		f.node(self)
		gate_nodes.append(node)

# nas portas da galeria: a escada desabada por dentro, um parapeito por fora
func _barriers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var b := Kit.Builder.new()
	for w in map.barriers:
		var a: float = w["s"]
		var y: float = map.height(a)
		if w["outer"]:
			var p0 := pol(a, R + THICK, y)
			var p1 := pol(a, ROUT, y)
			for i in 6:
				var p := p0.lerp(p1, i / 5.0)
				b.bar(m_rust, p, p + Vector3(0, 1.1, 0), 0.04, 0.035, 6)
			for hh in [0.55, 1.1]:
				b.bar(m_iron, p0 + Vector3(0, hh, 0), p1 + Vector3(0, hh, 0), 0.045, 0.045, 6)
		else:
			for i in 26:
				var r := rng.randf_range(RIN + 0.15, R - 0.15)
				var h := rng.randf_range(0.0, 1.5) * (0.4 + 0.6 * (r - RIN) / (R - RIN))
				var k := rng.randf_range(0.22, 0.5)
				b.blob(m_stone, pol(a, r, y + h), Vector3(k, k * 0.75, k * 0.6), 5, 7, grey(rng.randf_range(0.55, 0.9)), 0.3, Basis(Vector3.UP, a))
			for i in 3:
				var r := RIN + 0.5 + i * 0.95
				b.bar(m_plank, pol(a, r, y + 0.1), pol(a, r + rng.randf_range(-0.6, 0.6), y + rng.randf_range(1.7, 2.4)), 0.09, 0.06, 6)
	b.node(self).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func open_gate(name: String) -> void:
	for i in map.gates.size():
		if map.gates[i]["name"] == name and not map.gates[i]["open"]:
			map.gates[i]["open"] = true
			sfx.play("door")

func _weight() -> void:
	# o peso do relógio pendurado no meio do vão: dá para ver os andares acima e abaixo
	var x := Vector3(1.7, 0, -0.6)
	weight = Node3D.new()
	weight.position = x + Vector3(0, weight_target, 0)
	add_child(weight)
	var b := Kit.Builder.new()
	b.bar(m_rust, Vector3(0, -0.8, 0), Vector3(0, 0.7, 0), 0.55, 0.55, 18)
	b.bar(m_iron, Vector3(0, 0.7, 0), Vector3(0, 0.95, 0), 0.4, 0.15, 18)
	for yy in [-0.55, 0.0, 0.5]:
		b.bar(m_iron, Vector3(0, yy - 0.04, 0), Vector3(0, yy + 0.04, 0), 0.59, 0.59, 18)
	b.node(weight)
	var c := Kit.Builder.new()
	var h := 0.9
	var i := 0
	while h < map.top_y + 1.0:
		var side := Vector3(0.055, 0, 0) if i % 2 == 0 else Vector3(0, 0, 0.055)
		for s in [-1.0, 1.0]:
			c.bar(m_iron, Vector3(0, h, 0) + side * s, Vector3(0, h + 0.2, 0) + side * s, 0.018, 0.018, 4)
		c.bar(m_iron, Vector3(0, h, 0) - side, Vector3(0, h, 0) + side, 0.018, 0.018, 4)
		c.bar(m_iron, Vector3(0, h + 0.2, 0) - side, Vector3(0, h + 0.2, 0) + side, 0.018, 0.018, 4)
		h += 0.17
		i += 1
	c.node(weight)

func _crate(pos: Vector3, size := 0.75) -> void:
	var node := Node3D.new()
	node.position = pos
	node.rotation.y = randf() * TAU
	add_child(node)
	var b := Kit.Builder.new()
	var h := size * 0.5
	b.box(m_plank, Vector3(0, h, 0), Vector3(size, size, size), Basis.IDENTITY, grey(0.95))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.box(m_plank, Vector3(sx * h, h, sz * h), Vector3(0.09, size + 0.02, 0.09), Basis.IDENTITY, grey(0.6))
	for yy in [0.05, size - 0.05]:
		b.box(m_rust, Vector3(0, yy, 0), Vector3(size + 0.03, 0.06, size + 0.03))
	b.node(node)
	var ob := {"pos": pos, "r": size * 0.55, "h": 1.0, "on": true}
	map.obstacles.append(ob)
	crates.append({"node": node, "pos": pos, "ob": ob, "alive": true})

func _barrel(s: float, r: float) -> void:
	var y: float = map.height(s)
	var node := Node3D.new()
	node.position = pol(s, r, y)
	add_child(node)
	var spin := Node3D.new()
	spin.position.y = 0.55
	node.add_child(spin)
	var b := Kit.Builder.new()
	b.bar(m_plank, Vector3(0, -0.55, 0), Vector3(0, 0, 0), 0.34, 0.43, 12)
	b.bar(m_plank, Vector3(0, 0, 0), Vector3(0, 0.55, 0), 0.43, 0.34, 12)
	for h in [[-0.42, 0.385], [-0.16, 0.43], [0.16, 0.43], [0.42, 0.385]]:
		b.bar(m_rust, Vector3(0, h[0] - 0.035, 0), Vector3(0, h[0] + 0.035, 0), h[1], h[1], 12, Color.WHITE, false)
	b.node(spin)
	var ob := {"pos": node.position, "r": 0.45, "h": 1.0, "on": true}
	map.obstacles.append(ob)
	barrels.append({"node": node, "spin": spin, "s": s, "r": r, "v": 0.0, "rolling": false, "alive": true, "ob": ob, "hit": [], "time": 0.0})

func _props() -> void:
	seed(77)
	for p in [[2.55, 5.9], [2.75, 5.5], [4.4, 6.0], [4.9, 2.4]]:
		_crate(pol(p[0], p[1], 0.0))
	var of: float = map.marks["oficina"]
	for p in [[0.25, 6.35], [0.42, 6.35], [1.2, 3.1]]:
		_crate(pol(of + p[0], p[1], map.height(of + 0.1)))
	var bo: float = map.marks["bombas"]
	for p in [[0.2, 6.3], [1.35, 3.0]]:
		_crate(pol(bo + p[0], p[1], map.height(bo + 0.1)))
	var re: float = map.marks["relogio"]
	for p in [[0.2, 6.3], [1.3, 6.3]]:
		_crate(pol(re + p[0], p[1], map.height(re + 0.1)))
	_crate(pol(4.1, 4.6, map.top_y))
	_barrel(map.marks["oficina"] + 0.55, 3.0)
	_barrel(map.marks["bombas"] + 0.4, 3.2)
	_barrel(map.marks["subida4"] + 1.6, 6.4)
	_barrel(map.marks["ultimo"] + 3.0, 6.4)
	randomize()

func _add_interact(id: String, pos: Vector3, label: String, hold: float, reach := 1.7) -> Dictionary:
	var it := {"id": id, "pos": pos, "label": label, "hold": hold, "reach": reach, "progress": 0.0, "active": false, "node": null}
	interacts.append(it)
	return it

func interact(id: String) -> Dictionary:
	for it in interacts:
		if it["id"] == id:
			return it
	return {}

func _wheel(parent: Node3D, pos: Vector3, a: float, r := 0.32) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	node.rotation.y = a
	parent.add_child(node)
	var spin := Node3D.new()
	node.add_child(spin)
	var b := Kit.Builder.new()
	for i in 12:
		var t0 := TAU * i / 12
		var t1 := TAU * (i + 1) / 12
		b.bar(m_rust, Vector3(cos(t0), sin(t0), 0) * r, Vector3(cos(t1), sin(t1), 0) * r, 0.035, 0.035, 6, Color.WHITE, false)
	for i in 4:
		var t0 := PI * i / 2
		b.bar(m_iron, Vector3.ZERO, Vector3(cos(t0), sin(t0), 0) * r, 0.022, 0.022, 5)
	b.bar(m_brass, Vector3(0, 0, -0.06), Vector3(0, 0, 0.06), 0.07, 0.07, 10)
	b.node(spin)
	return spin

func _interactables() -> void:
	# bancada com a manivela
	var a: float = map.marks["oficina"] + 0.95
	var y: float = map.height(a)
	var basis := Basis(Vector3.UP, a)
	var b := Kit.Builder.new()
	b.box(m_plank, pol(a, R - 0.45, y + 0.86), Vector3(1.5, 0.1, 0.7), basis, grey(0.9))
	for s in [-0.65, 0.65]:
		b.box(m_plank, pol(a, R - 0.45, y + 0.43) + tang(a) * s, Vector3(0.1, 0.86, 0.6), basis, grey(0.6))
	b.node(self)
	map.obstacles.append({"pos": pol(a, R - 0.45, y), "r": 0.65, "h": 1.0, "on": true})
	var crank := Node3D.new()
	crank.position = pol(a, R - 0.55, y + 0.97)
	crank.rotation.y = a
	add_child(crank)
	var c := Kit.Builder.new()
	var gold := Kit.glow(Color(0.95, 0.7, 0.25), 0.7)
	c.bar(gold, Vector3(-0.25, 0, 0), Vector3(0.2, 0, 0), 0.03, 0.03, 8)
	c.bar(gold, Vector3(0.2, 0, 0), Vector3(0.2, 0.22, 0), 0.03, 0.03, 8)
	c.bar(gold, Vector3(0.2, 0.22, 0), Vector3(0.34, 0.22, 0), 0.045, 0.045, 8)
	c.node(crank)
	var it := _add_interact("manivela", pol(a, R - 1.0, y), "Pegar a manivela", 0.0, 1.9)
	it["node"] = crank
	# roda da primeira grade
	a = map.marks["oficina_fim"] - 0.2
	y = map.height(a)
	var w := Kit.Builder.new()
	w.bar(m_iron, pol(a, R - 0.35, y), pol(a, R - 0.35, y + 1.1), 0.09, 0.07, 8)
	w.node(self)
	it = _add_interact("grade1", pol(a, R - 0.8, y), "Girar a manivela", 1.6, 1.8)
	it["node"] = _wheel(self, pol(a, R - 0.55, y + 1.15), a + PI, 0.3)
	# bomba d'água
	a = map.marks["bombas"] + 0.95
	y = map.height(a)
	basis = Basis(Vector3.UP, a)
	var p := Kit.Builder.new()
	p.bar(m_rust, pol(a, R - 0.7, y), pol(a, R - 0.7, y + 1.0), 0.36, 0.32, 16)
	p.bar(m_brass, pol(a, R - 0.7, y + 1.0), pol(a, R - 0.7, y + 1.15), 0.38, 0.2, 16)
	p.bar(m_iron, pol(a, R - 0.55, y + 0.3), pol(a, R - 0.05, y + 0.3), 0.1, 0.1, 8)
	p.bar(m_iron, pol(a, R - 0.12, y - 2.5), pol(a, R - 0.12, y + 2.0), 0.11, 0.11, 8)
	p.bar(m_iron, pol(a, R - 0.7, y + 1.1), pol(a, R - 0.7, y + 1.5), 0.05, 0.05, 6)
	p.node(self)
	map.obstacles.append({"pos": pol(a, R - 0.7, y), "r": 0.55, "h": 1.5, "on": true})
	pump_arm = Node3D.new()
	pump_arm.position = pol(a, R - 0.7, y + 1.5)
	pump_arm.rotation.y = a
	add_child(pump_arm)
	var h := Kit.Builder.new()
	h.bar(m_rust, Vector3(-0.3, 0, 0), Vector3(1.0, 0, 0), 0.05, 0.045, 8)
	h.bar(m_plank, Vector3(1.0, 0, -0.22), Vector3(1.0, 0, 0.22), 0.045, 0.045, 8)
	h.node(pump_arm)
	_add_interact("bomba", pol(a, R - 1.55, y), "Bombear", 9.0, 2.0)
	# maquinário do relógio
	a = map.marks["relogio"] + 0.9
	y = map.height(a)
	var g := Kit.Builder.new()
	g.box(m_rust, pol(a, R - 0.35, y + 0.5), Vector3(1.8, 1.0, 0.45), Basis(Vector3.UP, a), grey(0.8))
	g.bar(m_iron, pol(a, R - 0.3, y + 1.0), pol(a, R - 0.3, y + 2.2), 0.08, 0.08, 8)
	g.node(self)
	map.obstacles.append({"pos": pol(a, R - 0.35, y), "r": 0.75, "h": 1.3, "on": true})
	for gd in [[-0.45, 1.45, 0.42], [0.22, 1.8, 0.3], [0.62, 1.2, 0.25]]:
		var node := Node3D.new()
		node.position = pol(a, R - 0.62, y + gd[1]) + tang(a) * gd[0]
		node.rotation.y = a
		add_child(node)
		var spin := Node3D.new()
		node.add_child(spin)
		var gb := Kit.Builder.new()
		var rr: float = gd[2]
		gb.bar(m_brass, Vector3(0, 0, -0.035), Vector3(0, 0, 0.035), rr, rr, 20)
		var teeth := int(rr * 40)
		for i in teeth:
			var an := TAU * i / teeth
			gb.box(m_brass, Vector3(cos(an), sin(an), 0) * (rr + 0.03), Vector3(0.075, 0.05, 0.06), Basis(Vector3.BACK, an))
		gb.bar(m_iron, Vector3(0, 0, -0.07), Vector3(0, 0, 0.07), 0.06, 0.06, 8)
		gb.node(spin)
		gears.append([spin, 0.42 / rr])
	_add_interact("relogio", pol(a, R - 1.35, y), "Dar corda", 2.6, 2.0)
	# lâmpada do farol
	_add_interact("farol", Vector3(0, map.top_y, 0), "Acender o farol", 3.0, 2.3)

# ---------- água, céu e navio ----------
func _water() -> void:
	water = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	pm.subdivide_width = 120
	pm.subdivide_depth = 120
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("nm", load("res://assets/tex/water_n.png"))
	m.set_shader_parameter("wave", 0.22)
	m.set_shader_parameter("opacity", 0.86)
	m.set_shader_parameter("tower_r", R)
	pm.material = m
	water.mesh = pm
	water.position.y = water_y
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

func _sky() -> void:
	var sky := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 120.0
	dome.height = 240.0
	dome.radial_segments = 24
	dome.rings = 12
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	dome.material = sky_mat
	sky.mesh = dome
	sky.position.y = 8
	add_child(sky)
	var rain := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = ROUT + 2.0
	cm.bottom_radius = ROUT + 2.0
	cm.height = 44.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 32
	rain_mat = ShaderMaterial.new()
	rain_mat.shader = load("res://shaders/rain.gdshader")
	cm.material = rain_mat
	rain.mesh = cm
	rain.position.y = 18
	add_child(rain)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 55, 0)
	sun.light_color = Color(0.45, 0.6, 0.95)
	sun.light_energy = 0.35
	add_child(sun)

func _ship() -> void:
	ship = Node3D.new()
	add_child(ship)
	var b := Kit.Builder.new()
	var hull := Kit.mat("plank", 1.0, 0.7, 0.0, Color(0.55, 0.45, 0.4))
	var sail := Kit.mat("canvas", 1.0, 1.0, 0.0, Color(1.2, 1.2, 1.15))
	b.blob(hull, Vector3(0, 0.6, 0), Vector3(6.0, 1.7, 1.9), 8, 16)
	b.box(hull, Vector3(-4.6, 2.3, 0), Vector3(2.2, 1.6, 2.4))
	b.box(hull, Vector3(0, 1.9, 0), Vector3(9.0, 0.3, 2.8))
	b.bar(hull, Vector3(5.2, 1.8, 0), Vector3(8.0, 3.0, 0), 0.16, 0.08, 6)
	for x in [-1.8, 2.4]:
		b.bar(hull, Vector3(x, 1.8, 0), Vector3(x, 10.0, 0), 0.2, 0.1, 8)
		for h in [5.2, 8.4]:
			b.bar(hull, Vector3(x, h, -2.4), Vector3(x, h, 2.4), 0.09, 0.09, 6)
			for side in [1.0, -1.0]:
				b.quad(sail, Vector3(x + 0.12 * side, h - 2.4, -2.0 * side), Vector3(x + 0.1 * side, h - 0.1, -2.2 * side), Vector3(x + 0.1 * side, h - 0.1, 2.2 * side), Vector3(x + 0.7 * side, h - 1.9, 1.6 * side))
	var glow := Kit.glow(Color(1.0, 0.75, 0.35), 3.5)
	for p in [Vector3(-5.6, 3.6, 0), Vector3(-1.8, 10.3, 0), Vector3(2.4, 10.3, 0), Vector3(5.6, 2.6, 0), Vector3(0, 2.4, 1.6), Vector3(0, 2.4, -1.6)]:
		b.blob(glow, p, Vector3(0.22, 0.28, 0.22), 4, 6)
	b.node(ship).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---------- destroços e ações ----------
func throw_piece(pos: Vector3, vel: Vector3, size: Vector3, m: Material) -> void:
	if debris.size() > 36:
		debris[0]["node"].queue_free()
		debris.pop_front()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	debris.append({"node": mi, "vel": vel, "spin": Vector3(randf_range(-7, 7), randf_range(-7, 7), randf_range(-7, 7)), "life": randf_range(5.0, 9.0), "wet": false})

func splinter(pos: Vector3, dir: Vector3, n := 8) -> void:
	for i in n:
		var v := dir * randf_range(1.0, 4.0) + Vector3(randf_range(-2, 2), randf_range(1.0, 4.5), randf_range(-2, 2))
		throw_piece(pos + Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.5), randf_range(-0.2, 0.2)), v, Vector3(0.07, 0.04, randf_range(0.25, 0.6)), m_plank)

func break_crate(c: Dictionary, dir: Vector3) -> void:
	c["alive"] = false
	c["ob"]["on"] = false
	c["node"].queue_free()
	splinter(c["pos"], dir, 9)
	sfx.play("crack", -3.0, 0.15)

func kick_barrel(bar: Dictionary, dir: Vector3) -> void:
	var tg := tang(bar["s"])
	var d := 1.0 if dir.dot(tg) >= 0.0 else -1.0
	bar["rolling"] = true
	bar["v"] = 7.5 * d
	bar["ob"]["on"] = false
	bar["hit"] = []
	bar["time"] = 0.0
	sfx.play("kick")

func break_barrel(bar: Dictionary, vel: Vector3) -> void:
	bar["alive"] = false
	bar["ob"]["on"] = false
	var p: Vector3 = bar["node"].position + Vector3(0, 0.5, 0)
	bar["node"].queue_free()
	for i in 9:
		throw_piece(p, vel * 0.6 + Vector3(randf_range(-2, 2), randf_range(0.5, 3.5), randf_range(-2, 2)), Vector3(0.12, 0.04, randf_range(0.4, 0.8)), m_plank)
	sfx.play("crack", 0.0, 0.1)

func _step_barrels(delta: float) -> void:
	for bar in barrels:
		if not bar["alive"] or not bar["rolling"]:
			continue
		bar["time"] += delta
		var s: float = bar["s"]
		var r: float = bar["r"]
		var slope: float = (map.height(s + 0.08) - map.height(s - 0.08)) / (0.16 * r)
		var v: float = bar["v"]
		v += -9.0 * slope * delta * 3.0 - signf(v) * 0.7 * delta
		v = clampf(v, -9.5, 9.5)
		var ns := s + v / r * delta
		var node: Node3D = bar["node"]
		var vel := tang(s) * v
		var g: Dictionary = map.segment(ns)
		var closed := false
		for gate in map.gates:
			if not gate["open"] and (s - gate["s"]) * (ns - gate["s"]) <= 0.0:
				closed = true
		if closed or g.is_empty() or map.in_gap(ns) or (g["kind"] != "land" and r < RIN) or g["kind"] == "gallery":
			break_barrel(bar, vel)
			continue
		bar["s"] = ns
		bar["v"] = v
		node.position = pol(ns, r, map.height(ns))
		node.rotation.y = ns
		# deita o barril com o eixo apontando para o centro e o faz rolar
		bar["spin"].rotation = Vector3(bar["spin"].rotation.x + v / 0.43 * delta, 0, PI * 0.5)
		for e in game.enemies:
			if e.state != "dead" and not bar["hit"].has(e) and e.position.distance_to(node.position) < e.radius + 0.6 and absf(v) > 2.0:
				bar["hit"].append(e)
				e.hurt(45.0, vel.normalized(), true, vel.normalized() * 5.0 + Vector3(0, 4.0, 0))
				sfx.play("hit", 2.0, 0.1)
		if (absf(v) < 0.6 and bar["time"] > 0.8) or bar["time"] > 6.0:
			break_barrel(bar, vel)

func _step_debris(delta: float) -> void:
	var i := debris.size() - 1
	while i >= 0:
		var d: Dictionary = debris[i]
		var node: MeshInstance3D = d["node"]
		d["life"] -= delta
		if d["life"] <= 0.0:
			node.queue_free()
			debris.remove_at(i)
			i -= 1
			continue
		var p := node.position
		var v: Vector3 = d["vel"]
		if p.y < water_y:
			if not d["wet"]:
				d["wet"] = true
				v *= 0.25
			v.y = lerpf(v.y, (water_y - p.y) * 3.0, minf(1.0, delta * 4.0))
			v.x *= 1.0 - delta * 1.5
			v.z *= 1.0 - delta * 1.5
			d["spin"] *= 1.0 - delta * 2.0
		else:
			v.y -= 14.0 * delta
		var np := p + v * delta
		var floor_y: float = map.ground_at(p, 0.02)
		if v.y < 0.0 and np.y <= floor_y + 0.04 and p.y >= floor_y - 0.1:
			np.y = floor_y + 0.04
			v = Vector3(v.x * 0.6, -v.y * 0.3, v.z * 0.6)
			d["spin"] *= 0.5
			if absf(v.y) < 0.8:
				v.y = 0.0
				d["spin"] = Vector3.ZERO
				node.rotation.x = 0.0
				node.rotation.z = 0.0
		var rr := Vector2(np.x, np.z).length()
		if Vector2(p.x, p.z).length() < R and rr > R - 0.2 and p.y < map.top_y + 0.8:
			np.x = p.x
			np.z = p.z
			v.x *= -0.3
			v.z *= -0.3
		node.position = np
		node.rotation += d["spin"] * delta
		d["vel"] = v
		i -= 1

func light_up() -> void:
	lamp_lit = true
	var gm := Kit.glow(Color(1.0, 0.85, 0.5), 3.5)
	lens.material_override = gm
	beam = Node3D.new()
	beam.position = lens.position
	add_child(beam)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.vertex_color_use_as_albedo = true
	bm.disable_fog = true
	for s in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 16:
			var a0 := TAU * i / 16
			var a1 := TAU * (i + 1) / 16
			for v in [[Vector3.ZERO, 0.3], [Vector3(s * 50, sin(a0) * 4.0, cos(a0) * 4.0), 0.0], [Vector3(s * 50, sin(a1) * 4.0, cos(a1) * 4.0), 0.0]]:
				st.set_color(Color(1.0, 0.86, 0.55, v[1]))
				st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = bm
		beam.add_child(mi)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.82, 0.5)
	l.light_energy = 3.5
	l.omni_range = 16.0
	beam.add_child(l)

func step(delta: float, eye: Vector3) -> void:
	t += delta
	water.position.y = water_y
	light_t -= delta
	if light_t <= 0.0:
		light_t = 0.3
		update_lights(eye)
	for i in lights.size():
		lights[i].light_energy = 1.6 + sin(t * 9.0 + i * 2.1) * 0.08 + sin(t * 23.0 + i) * 0.05
	thunder_in -= delta
	if thunder_in <= 0.0:
		thunder_in = randf_range(7.0, 16.0)
		flash = 1.0
		sfx.play("thunder", -7.0, 0.2)
	flash = maxf(0.0, flash - delta * 2.6)
	var f := flash * absf(sin(t * 31.0))
	sun.light_energy = 0.35 + f * 1.8
	sky_mat.set_shader_parameter("flash", f)
	rain_mat.set_shader_parameter("flash", f)
	var a := 3.55
	var d := lerpf(75.0, 24.0, ship_k)
	if lamp_lit:
		# o navio vê a luz e desvia
		a += minf(1.0, beam.get_meta("t", 0.0) / 8.0) * 0.9
		beam.set_meta("t", beam.get_meta("t", 0.0) + delta)
		beam.rotation.y += delta * 0.8
	ship.position = pol(a, d, water_y - 0.2 + sin(t * 0.9) * 0.45)
	ship.rotation = Vector3(sin(t * 0.7) * 0.07, a + PI * 0.12, sin(t * 0.9) * 0.05)
	for i in gate_nodes.size():
		if map.gates[i]["open"]:
			gate_nodes[i].position.y = move_toward(gate_nodes[i].position.y, 2.7, delta * 2.2)
	weight.position.y = move_toward(weight.position.y, weight_target, delta * 0.9)
	_step_barrels(delta)
	_step_debris(delta)
