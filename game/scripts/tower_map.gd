# Mapa da torre: onde há chão, parede, vão, porta e grade.
# Um só mundo contínuo. "s" é o ângulo desenrolado ao longo da escada (dá várias voltas).
extends RefCounted

const R := 7.0          # parede, por dentro
const RIN := 4.0        # borda da escada virada para o vão
const ROUT := 9.2       # parapeito da galeria de fora
const MID := 5.5        # meio da escada
const GAL := 8.2        # meio da galeria
const START := 0.55     # onde a escada começa
const STEP := 0.5       # degrau máximo que se sobe andando
const SLAB := 0.3       # espessura dos pisos
const HOLE := 2.7       # abertura da escada no piso do topo (rad)
const RAIL_H := 0.95    # altura do parapeito
const SPEC := [
	["stair", TAU, 4.6, "subida1"],
	["land", PI * 0.5, 4.6, "oficina"],
	["stair", TAU * 0.75, 9.2, "subida2"],
	["land", PI * 0.5, 9.2, "bombas"],
	["stair", TAU * 0.4, 11.6, "subida3"],
	["door", 0.45, 11.6, "porta1"],
	["gallery", PI * 0.75, 11.6, "galeria"],
	["door", 0.45, 11.6, "porta2"],
	["stair", TAU * 0.45, 14.6, "subida4"],
	["land", PI * 0.5, 14.6, "relogio"],
	["stair", TAU * 0.8, 19.2, "ultimo"],
]

var segs: Array = []
var s_end := 0.0
var top_y := 0.0
var gaps: Array = []        # [s0, s1]: trechos desabados
var gates: Array = []       # {s, open}
var barriers: Array = []    # {s, outer}: entulho por dentro e grade por fora nas portas
var obstacles: Array = []   # {pos, r, h, on}
var marks := {}             # nome -> s do começo; nome_fim -> s do fim

func _init() -> void:
	var s := START
	var y := 0.0
	for p in SPEC:
		var seg := {"kind": p[0], "s0": s, "s1": s + float(p[1]), "y0": y, "y1": float(p[2]), "name": p[3]}
		seg["rin"] = 2.3 if p[0] == "land" else RIN
		segs.append(seg)
		marks[p[3]] = s
		marks[p[3] + "_fim"] = seg["s1"]
		s = seg["s1"]
		y = seg["y1"]
	s_end = s
	top_y = y
	gaps = [[marks["subida2"] + 2.3, marks["subida2"] + 2.55], [marks["ultimo"] + 1.5, marks["ultimo"] + 1.76]]
	for n in ["oficina", "bombas", "relogio"]:
		gates.append({"s": marks[n + "_fim"] + 0.05, "open": false, "name": n})
	# sem isto dá para atravessar a porta "reto" e cair no vão, ou parar do lado de fora sem volta
	barriers = [
		{"s": marks["porta1"] + 0.02, "outer": true},
		{"s": marks["porta1_fim"] - 0.02, "outer": false},
		{"s": marks["porta2"] + 0.02, "outer": false},
		{"s": marks["porta2_fim"] - 0.02, "outer": true},
	]

# ---------- consultas ----------
static func theta(p: Vector3) -> float:
	return fposmod(atan2(p.x, p.z), TAU)

static func radial(p: Vector3) -> float:
	return sqrt(p.x * p.x + p.z * p.z)

static func polar(a: float, r: float, y := 0.0) -> Vector3:
	return Vector3(sin(a) * r, y, cos(a) * r)

func segment(s: float) -> Dictionary:
	for seg in segs:
		if s >= seg["s0"] and s < seg["s1"]:
			return seg
	return {}

func height(s: float) -> float:
	if s <= START:
		return 0.0
	if s >= s_end:
		return top_y
	var g := segment(s)
	return lerpf(g["y0"], g["y1"], (s - g["s0"]) / (g["s1"] - g["s0"]))

func in_gap(s: float) -> bool:
	for g in gaps:
		if s > g[0] and s < g[1]:
			return true
	return false

func in_hole(a: float, r: float) -> bool:
	return r >= RIN and fposmod(a - (s_end - HOLE), TAU) < HOLE

# alturas de todos os pisos acima (ou abaixo) deste ponto
func surfaces(x: float, z: float) -> Array[float]:
	var out: Array[float] = []
	var r := sqrt(x * x + z * z)
	var a := fposmod(atan2(x, z), TAU)
	if r <= R + 0.05:
		out.append(0.0)
	for k in 6:
		var s := a + TAU * k
		if s < START:
			continue
		if s >= s_end:
			break
		var g := segment(s)
		if g.is_empty() or in_gap(s):
			continue
		var lo: float = g["rin"]
		var hi := R + 0.05
		if g["kind"] == "door":
			hi = ROUT
		elif g["kind"] == "gallery":
			lo = R + 0.35
			hi = ROUT
		if r >= lo and r <= hi:
			out.append(height(s))
	if r <= R + 0.05 and not in_hole(a, r):
		out.append(top_y)
	return out

# piso mais alto que os pés alcançam
func ground_at(p: Vector3, up := STEP) -> float:
	var best := -100.0
	for y in surfaces(p.x, p.z):
		if y <= p.y + up and y > best:
			best = y
	return best

func ceiling_at(p: Vector3) -> float:
	var best := 1000.0
	for y in surfaces(p.x, p.z):
		if y > p.y + STEP and y - SLAB < best:
			best = y - SLAB
	return best

# a lateral de um lance de escada é parede
func blocked(p: Vector3, tall: float) -> bool:
	for y in surfaces(p.x, p.z):
		if y > p.y + STEP and y - SLAB < p.y + tall:
			return true
	return false

func door_at(p: Vector3) -> bool:
	var a := theta(p)
	for k in 6:
		var g := segment(a + TAU * k)
		if not g.is_empty() and g["kind"] == "door" and absf(g["y0"] - p.y) < 2.2:
			return true
	return false

# parapeito interno: falha em vários pontos (dá para chutar inimigos por ali)
func rail_at(s: float) -> bool:
	var g := segment(s)
	if g.is_empty() or g["kind"] == "door" or g["kind"] == "gallery" or in_gap(s):
		return false
	var chunk := floorf(s / 0.34)
	return fposmod(sin(chunk * 127.1) * 43758.5453, 1.0) < 0.66

# posição desenrolada de um ponto: 0 é o térreo; s_end+ é o topo
func s_of(p: Vector3) -> float:
	var r := radial(p)
	var a := theta(p)
	if p.y < 0.45 and r < RIN:
		return 0.0
	if p.y > top_y - 0.45 and r <= R and not in_hole(a, r):
		return s_end + 0.1
	var best := START
	var bd := 1e9
	for k in 6:
		var s := a + TAU * k
		if s < START - 0.35 or s > s_end + 0.35:
			continue
		var d := absf(height(clampf(s, START, s_end - 0.001)) - p.y)
		if d < bd:
			bd = d
			best = s
	return best

func point_of(s: float, lane := MID) -> Vector3:
	var r := lane
	var g := segment(s)
	if not g.is_empty():
		if g["kind"] == "door":
			var f: float = (s - g["s0"]) / (g["s1"] - g["s0"])
			r = lerpf(MID, GAL, f) if g["name"] == "porta1" else lerpf(GAL, MID, f)
		elif g["kind"] == "gallery":
			r = GAL
	return polar(s, r, height(s))

# ---------- movimento ----------
func constrain(old: Vector3, p: Vector3, rad: float, ignore_rail := false, tall := 1.75) -> Vector3:
	var ro := radial(old)
	var rn := radial(p)
	var a := theta(p)
	if door_at(p):
		rn = minf(rn, ROUT - rad)
	elif ro <= R + 0.2:
		rn = minf(rn, R - rad)
	else:
		rn = clampf(rn, R + 0.45 + rad, ROUT - rad)
	if not ignore_rail and rn < ro:
		var s := s_of(p)
		if rail_at(s) and absf(p.y - height(s)) < 0.6:
			var lim: float = segment(s)["rin"] + rad
			if rn < lim and ro >= lim - 0.08:
				rn = lim
	var out := polar(a, rn, p.y)
	var high := radial(old) <= R + 0.2
	for g in gates:
		if g["open"] or not high or absf(old.y - height(g["s"])) > 2.4:
			continue
		var s0 := s_of(old)
		var s1 := s_of(out)
		var near: float = rad / maxf(rn, 1.0)
		if absf(s1 - s0) < 1.0 and ((s0 - g["s"]) * (s1 - g["s"]) <= 0.0 or (absf(s1 - g["s"]) < near and absf(s1 - g["s"]) < absf(s0 - g["s"]))):
			return Vector3(old.x, p.y, old.z)
	for w in barriers:
		if w["outer"] != (radial(old) > R + 0.2) or absf(old.y - height(w["s"])) > 2.4:
			continue
		var d0 := wrapf(theta(old) - w["s"], -PI, PI)
		var d1 := wrapf(theta(out) - w["s"], -PI, PI)
		var near: float = rad / maxf(radial(out), 1.0)
		if absf(d0) < 1.0 and absf(d1) < 1.0 and (d0 * d1 <= 0.0 or (absf(d1) < near and absf(d1) < absf(d0))):
			out = polar(theta(old), radial(out), out.y)
	if blocked(out, tall):
		# desliza: tenta só andar em volta, depois só para dentro ou para fora
		var turn := polar(theta(out), radial(old), p.y)
		var push := polar(theta(old), radial(out), p.y)
		if not blocked(turn, tall):
			out = turn
		elif not blocked(push, tall):
			out = push
		else:
			out = Vector3(old.x, p.y, old.z)
	for o in obstacles:
		if o["on"] and absf(out.y - o["pos"].y) < o["h"]:
			var d := Vector2(out.x - o["pos"].x, out.z - o["pos"].z)
			var mn: float = o["r"] + rad
			var l := d.length()
			if l < mn and l > 0.001:
				out.x += d.x / l * (mn - l)
				out.z += d.y / l * (mn - l)
	return out
