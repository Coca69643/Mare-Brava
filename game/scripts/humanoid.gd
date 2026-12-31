# Boneco com esqueleto (corpo base CC0 do MakeHuman), animado por código.
extends Node3D

const Kit = preload("res://scripts/kit.gd")

static var _mats := {}

var skel: Skeleton3D
var meshes: Array = []
var ids := {}
var cur := {}
var base := {
	"upperarm_l": Vector3(0, 0, -0.4), "upperarm_r": Vector3(0, 0, 0.4),
	"lowerarm_l": Vector3(-0.2, 0, -0.05), "lowerarm_r": Vector3(-0.2, 0, 0.05),
}

static func material(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	var rough := 0.8
	match name:
		"skin":
			rough = 0.5
		"coat", "shirt", "pants", "rope", "sleeve":
			m.normal_enabled = true
			m.normal_texture = load("res://assets/tex/canvas_n.png")
			m.normal_scale = 0.8
			rough = 0.55 if name == "coat" else 0.85
			if name == "sleeve":
				# visto de muito perto: trama fina e discreta
				m.normal_scale = 0.35
				m.uv1_scale = Vector3(7, 7, 7)
		"boots":
			rough = 0.3
		"brass":
			m.metallic = 0.85
			rough = 0.3
			m.albedo_texture = load("res://assets/tex/brass.png")
			m.uv1_scale = Vector3(2, 2, 2)
			m.albedo_color = Color(1.4, 1.3, 1.1)
		"iron":
			m.metallic = 0.6
			rough = 0.4
		"eye":
			m.emission_enabled = true
			m.emission = Color(0.6, 0.95, 0.8)
			m.emission_energy_multiplier = 1.6
	m.roughness = rough
	if name in ["shirt", "coat", "weed"]:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# contorno de luz para o inimigo não sumir no escuro
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	_mats[name] = m
	return m

func setup(kind: String, scale_k := 1.0) -> void:
	var inst: Node3D = load("res://assets/body/%s.glb" % kind).instantiate()
	inst.scale = Vector3.ONE * scale_k
	add_child(inst)
	skel = inst.find_children("*", "Skeleton3D", true, false)[0]
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		meshes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			mi.set_surface_override_material(i, material(src.resource_name))
	for i in skel.get_bone_count():
		ids[skel.get_bone_name(i)] = i

func attach(bone: String) -> Node3D:
	var at := BoneAttachment3D.new()
	at.bone_name = bone
	skel.add_child(at)
	return at

func flash(m: Material) -> void:
	for mi in meshes:
		mi.material_overlay = m

# aplica uma pose (ângulos por osso) com suavização
func pose(target: Dictionary, delta: float, speed := 12.0) -> void:
	var k := minf(1.0, delta * speed)
	for bone in target:
		if not cur.has(bone):
			cur[bone] = Vector3.ZERO
	for bone in base:
		if not cur.has(bone):
			cur[bone] = Vector3.ZERO
	for bone in cur:
		cur[bone] = cur[bone].lerp(target.get(bone, Vector3.ZERO), k)
		if ids.has(bone):
			var e: Vector3 = base.get(bone, Vector3.ZERO) + cur[bone]
			skel.set_bone_pose_rotation(ids[bone], Quaternion.from_euler(e))

# ---------- poses ----------
# x negativo leva braço e perna para a frente; no tronco, x positivo inclina para a frente
static func walk(ph: float, k: float, t: float) -> Dictionary:
	var s := sin(ph)
	var c := cos(ph)
	var idle := sin(t * 1.7) * 0.03
	return {
		"thigh_l": Vector3(-s * 0.55 * k, 0, 0), "thigh_r": Vector3(s * 0.55 * k, 0, 0),
		"calf_l": Vector3(maxf(0.0, c) * 0.9 * k, 0, 0), "calf_r": Vector3(maxf(0.0, -c) * 0.9 * k, 0, 0),
		"spine_01": Vector3(0.14 + idle, s * 0.06 * k, 0), "spine_03": Vector3(0.12, -s * 0.1 * k, c * 0.05 * k),
		"head": Vector3(-0.1 + idle, sin(t * 0.9) * 0.12, sin(t * 0.6) * 0.1),
		"upperarm_l": Vector3(s * 0.35 * k - 0.12, 0, 0), "upperarm_r": Vector3(-s * 0.35 * k - 0.12, 0, 0),
		"lowerarm_l": Vector3(-0.25, 0, 0), "lowerarm_r": Vector3(-0.35, 0, 0),
	}
