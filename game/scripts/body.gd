# Corpos: bonecos articulados (feitos aqui) e gente (modelo com esqueleto, CC0 MakeHuman).
extends Node3D

const Kit = preload("res://scripts/kit.gd")
const Look = preload("res://scripts/look.gd")

const SKIN := Color(0.80, 0.62, 0.43)
const ALU := Color(0.68, 0.71, 0.74)
const INK := Color(0.07, 0.06, 0.05)
const BOOT := Color(0.18, 0.11, 0.06)
const SUIT := {"oscar": Color(0.36, 0.37, 0.18), "betty": Color(0.80, 0.30, 0.10), "sam": Color(0.24, 0.35, 0.48), "harold": Color(0.55, 0.20, 0.16)}
const BONE := {"leg_l": "thigh_l", "leg_r": "thigh_r", "shin_l": "calf_l", "shin_r": "calf_r", "arm_l": "upperarm_l",
	"arm_r": "upperarm_r", "fore_l": "lowerarm_l", "fore_r": "lowerarm_r", "spine": "spine_01", "head": "head"}
const REST := {"arm_l": Vector3(0, 0, -0.4), "arm_r": Vector3(0, 0, 0.4), "fore_l": Vector3(-0.2, 0, -0.05), "fore_r": Vector3(-0.2, 0, 0.05)}

var joints := {}          # bonecos: nome -> Node3D
var skel: Skeleton3D      # gente
var cur := {}
var person := false
var hand: Node3D          # onde se prende o que está na mão direita
var head_node: Node3D

func _joint(name_: String, parent: Node3D, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.position = pos
	parent.add_child(j)
	joints[name_] = j
	return j

func dummy(kind: String) -> void:
	var suit: Color = SUIT[kind]
	var m := Look.mat()
	var half := kind == "harold"
	var hips := _joint("hips", self, Vector3(0, 0.62 if half else 0.95, 0))
	var spine := _joint("spine", hips, Vector3.ZERO)
	var head := _joint("head", spine, Vector3(0, 0.66, 0))
	head_node = head
	var b := Kit.Builder.new()
	b.bar(m, Vector3(0, -0.06, 0), Vector3(0, 0.24, 0), 0.15, 0.14, 10, suit)
	b.bar(m, Vector3(0, 0.22, 0), Vector3(0, 0.52, 0), 0.15, 0.21, 10, suit)
	b.blob(m, Vector3(0, 0.51, 0), Vector3(0.23, 0.09, 0.16), 6, 10, suit)
	for x in [-0.09, 0.09]:
		b.box(m, Vector3(x, 0.32, 0.185), Vector3(0.045, 0.42, 0.02), Basis.IDENTITY, Color(0.16, 0.13, 0.08))
	b.box(m, Vector3(0, 0.02, 0), Vector3(0.33, 0.07, 0.27), Basis.IDENTITY, Color(0.16, 0.13, 0.08))
	b.box(m, Vector3(0, 0.38, 0.2), Vector3(0.14, 0.1, 0.015), Basis.IDENTITY, Color(0.92, 0.87, 0.72))
	b.bar(m, Vector3(0, 0.55, 0), Vector3(0, 0.62, 0), 0.05, 0.05, 8, ALU)
	b.node(spine)
	var num := {"oscar": "8", "betty": "3", "sam": "1", "harold": "½"}
	Look.text(spine, num[kind], Vector3(0, 0.38, 0.212), 0.0011, Color(0.95, 0.9, 0.8))
	b = Kit.Builder.new()
	b.blob(m, Vector3(0, 0.07, 0), Vector3(0.125, 0.14, 0.125), 10, 14, SKIN)
	for x in [-0.042, 0.042]:
		b.blob(m, Vector3(x, 0.08, 0.118), Vector3(0.017, 0.022, 0.008), 4, 6, INK)
	for i in 5:
		var t := -1.0 + i * 0.5
		b.box(m, Vector3(t * 0.05, 0.015 + t * t * 0.022, 0.12 - t * t * 0.018), Vector3(0.028, 0.012, 0.012), Basis(Vector3.FORWARD, -t * 0.5), INK)
	if kind == "sam":
		b.blob(m, Vector3(0, 0.16, 0), Vector3(0.15, 0.1, 0.16), 6, 12, Color(0.9, 0.88, 0.8))
		b.bar(m, Vector3(0, 0.135, 0), Vector3(0, 0.15, 0), 0.165, 0.165, 14, Color(0.9, 0.88, 0.8))
	elif kind == "betty":
		b.blob(m, Vector3(0, 0.14, -0.01), Vector3(0.137, 0.09, 0.137), 6, 12, Color(0.72, 0.1, 0.08))
		for i in 5:
			b.bar(m, Vector3(0.1 + i * 0.018, 0.17 + (i % 2) * 0.03, -0.06), Vector3(0.118 + i * 0.018, 0.17 + ((i + 1) % 2) * 0.03, -0.06), 0.009, 0.009, 5, ALU)
	else:
		b.blob(m, Vector3(0, 0.13, -0.015), Vector3(0.137, 0.095, 0.14), 6, 12, Color(0.33, 0.2, 0.1))
		for x in [-0.046, 0.046]:
			b.bar(m, Vector3(x, 0.155, 0.1), Vector3(x, 0.158, 0.138), 0.03, 0.03, 10, ALU)
	b.node(head)
	if kind == "oscar":
		Look.text(head, "●", Vector3(0.062, 0.085, 0.118), 0.0009, INK)
	for s in [["l", 1.0], ["r", -1.0]]:
		var x: float = s[1]
		var arm := _joint("arm_" + s[0], spine, Vector3(0.24 * x, 0.48, 0))
		var fore := _joint("fore_" + s[0], arm, Vector3(0, -0.29, 0))
		b = Kit.Builder.new()
		b.blob(m, Vector3.ZERO, Vector3(0.068, 0.068, 0.068), 6, 8, ALU)
		b.bar(m, Vector3(0, -0.03, 0), Vector3(0, -0.26, 0), 0.062, 0.05, 8, suit)
		b.node(arm)
		b = Kit.Builder.new()
		b.blob(m, Vector3.ZERO, Vector3(0.048, 0.048, 0.048), 6, 8, ALU)
		b.bar(m, Vector3(0, -0.03, 0), Vector3(0, -0.25, 0), 0.05, 0.036, 8, SKIN)
		b.bar(m, Vector3(0, -0.07, 0), Vector3(0, -0.13, 0), 0.052, 0.05, 8, Color(0.88, 0.83, 0.68))
		b.blob(m, Vector3(0, -0.31, 0), Vector3(0.04, 0.062, 0.048), 6, 8, SKIN)
		b.node(fore)
		if s[0] == "r":
			hand = _joint("hand", fore, Vector3(0, -0.31, 0))
		if half:
			continue
		var leg := _joint("leg_" + s[0], hips, Vector3(0.105 * x, -0.04, 0))
		var shin := _joint("shin_" + s[0], leg, Vector3(0, -0.43, 0))
		b = Kit.Builder.new()
		b.blob(m, Vector3.ZERO, Vector3(0.09, 0.09, 0.09), 6, 8, ALU)
		b.bar(m, Vector3(0, -0.03, 0), Vector3(0, -0.39, 0), 0.095, 0.068, 8, suit)
		b.node(leg)
		b = Kit.Builder.new()
		b.blob(m, Vector3.ZERO, Vector3(0.062, 0.062, 0.062), 6, 8, ALU)
		b.bar(m, Vector3(0, -0.03, 0), Vector3(0, -0.4, 0), 0.062, 0.045, 8, SKIN)
		b.box(m, Vector3(0, -0.43, 0.05), Vector3(0.13, 0.12, 0.26), Basis.IDENTITY, BOOT)
		b.node(shin)
	if half:     # carrinho de rolimã no lugar das pernas
		b = Kit.Builder.new()
		b.box(m, Vector3(0, -0.22, 0), Vector3(0.5, 0.09, 0.6), Basis.IDENTITY, Color(0.5, 0.33, 0.15))
		b.bar(m, Vector3(0, -0.18, 0), Vector3(0, -0.04, 0), 0.06, 0.12, 8, ALU)
		for x in [-0.28, 0.28]:
			for z in [-0.22, 0.22]:
				b.bar(m, Vector3(x - 0.03, -0.5, z), Vector3(x + 0.03, -0.5, z), 0.11, 0.11, 10, INK)
		b.node(hips)

func human(kind: String, k := 1.0) -> void:
	person = true
	var inst: Node3D = load("res://assets/body/%s.glb" % kind).instantiate()
	inst.scale = Vector3.ONE * k
	add_child(inst)
	skel = inst.find_children("*", "Skeleton3D", true, false)[0]
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, Look.mat())
	var at := BoneAttachment3D.new()
	at.bone_name = "hand_r"
	skel.add_child(at)
	hand = at

# aplica a pose com suavização
func pose(target: Dictionary, delta: float, speed := 12.0) -> void:
	var k := minf(1.0, delta * speed)
	for n in BONE:
		var v: Vector3 = (cur.get(n, Vector3.ZERO) as Vector3).lerp(target.get(n, Vector3.ZERO), k)
		cur[n] = v
		if person:
			var i := skel.find_bone(BONE[n])
			if i >= 0:
				skel.set_bone_pose_rotation(i, Quaternion.from_euler((REST.get(n, Vector3.ZERO) as Vector3) + v))
		elif joints.has(n):
			(joints[n] as Node3D).rotation = v

# ---------- poses (x negativo leva braço e perna para a frente) ----------
static func walk(ph: float, k: float) -> Dictionary:
	var s := sin(ph)
	var c := cos(ph)
	return {"leg_l": Vector3(-s * 0.6 * k, 0, 0), "leg_r": Vector3(s * 0.6 * k, 0, 0),
		"shin_l": Vector3(maxf(0.0, c) * 0.95 * k, 0, 0), "shin_r": Vector3(maxf(0.0, -c) * 0.95 * k, 0, 0),
		"arm_l": Vector3(s * 0.45 * k, 0, 0), "arm_r": Vector3(-s * 0.45 * k, 0, 0),
		"fore_l": Vector3(-0.3, 0, 0), "fore_r": Vector3(-0.35, 0, 0),
		"spine": Vector3(0.1 * k, s * 0.1 * k, 0), "head": Vector3(0, sin(ph * 0.3) * 0.1, 0)}

static func raise(t: float) -> Dictionary:     # armando o golpe
	return {"arm_r": Vector3(-2.6 * t, 0, 0), "fore_r": Vector3(-0.9 * t, 0, 0), "spine": Vector3(-0.22 * t, -0.35 * t, 0),
		"arm_l": Vector3(-0.6 * t, 0, 0), "leg_l": Vector3(-0.3 * t, 0, 0), "leg_r": Vector3(0.25 * t, 0, 0)}

static func strike() -> Dictionary:
	return {"arm_r": Vector3(-0.9, 0, 0), "fore_r": Vector3(-0.2, 0, 0), "spine": Vector3(0.5, 0.35, 0),
		"arm_l": Vector3(0.5, 0, 0), "leg_l": Vector3(-0.65, 0, 0), "shin_l": Vector3(0.5, 0, 0), "leg_r": Vector3(0.4, 0, 0)}

static func flail(t: float) -> Dictionary:     # voando
	var s := sin(t * 17.0)
	return {"arm_l": Vector3(-1.9 + s, 0, -0.7), "arm_r": Vector3(-1.9 - s, 0, 0.7), "fore_l": Vector3(-0.6, 0, 0), "fore_r": Vector3(-0.6, 0, 0),
		"leg_l": Vector3(-0.7 - s * 0.6, 0, 0.2), "leg_r": Vector3(0.1 + s * 0.6, 0, -0.2), "shin_l": Vector3(0.9, 0, 0), "shin_r": Vector3(0.5, 0, 0),
		"head": Vector3(s * 0.4, 0, 0)}

static func lying(t: float) -> Dictionary:
	return {"arm_l": Vector3(-0.3, 0, -0.9), "arm_r": Vector3(-0.2, 0, 1.0), "leg_l": Vector3(-0.12, 0, 0.18), "leg_r": Vector3(0.05, 0, -0.14),
		"head": Vector3(0, sin(t * 2.5) * 0.35, 0)}

static func flee(ph: float) -> Dictionary:     # correndo de braços para cima
	var p := walk(ph, 1.2)
	p["arm_l"] = Vector3(-2.8, 0, sin(ph) * 0.3)
	p["arm_r"] = Vector3(-2.8, 0, -sin(ph) * 0.3)
	return p
