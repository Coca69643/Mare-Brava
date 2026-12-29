# Cena de abertura: o farol no mar em tempestade.
extends Node3D

const Kit = preload("res://scripts/kit.gd")

var cam: Camera3D
var beam: Node3D
var sun: DirectionalLight3D
var sfx
var sky_mat: ShaderMaterial
var t := 0.0
var flash := 0.0
var next_flash := 2.5

func build(p_sfx) -> void:
	sfx = p_sfx
	var rock := Kit.mat("floor", 0.45, 0.4, 0.1, Color(0.75, 0.75, 0.78))
	var white := Kit.mat("wall", 0.6, 0.8, 0.0, Color(1.25, 1.3, 1.35))
	var red := Kit.mat("", 1.0, 0.6, 0.0, Color(0.45, 0.07, 0.05))
	var iron := Kit.mat("iron", 1.0, 0.45, 0.6)
	var b := Kit.Builder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	b.blob(rock, Vector3(0, -0.6, 0), Vector3(6.5, 2.4, 5.5), 14, 22, Color.WHITE, 0.16)
	for i in 26:
		var a := rng.randf() * TAU
		var d := rng.randf_range(4.5, 9.5)
		var s := rng.randf_range(0.5, 1.7)
		b.blob(rock, Vector3(sin(a) * d, rng.randf_range(-0.5, 0.2), cos(a) * d), Vector3(s, s * 0.75, s * 0.9), 7, 10, Color.WHITE, 0.25)
	var rad := func(y: float) -> float: return lerpf(2.3, 1.45, (y - 1.4) / 11.0)
	for i in 5:
		var y0 := 1.4 + i * 2.2
		var y1 := y0 + 2.2
		b.bar(red if i % 2 == 1 else white, Vector3(0, y0, 0), Vector3(0, y1, 0), rad.call(y0), rad.call(y1), 24, Color.WHITE, false)
	b.bar(iron, Vector3(0, 12.3, 0), Vector3(0, 12.65, 0), 2.1, 2.1, 24)
	for i in 20:
		var a := TAU * i / 20
		var p := Vector3(sin(a) * 2.0, 12.65, cos(a) * 2.0)
		b.bar(iron, p, p + Vector3(0, 0.7, 0), 0.035, 0.035, 5)
		var q := Vector3(sin(a + TAU / 20) * 2.0, 13.35, cos(a + TAU / 20) * 2.0)
		b.bar(iron, p + Vector3(0, 0.7, 0), q, 0.04, 0.04, 5, Color.WHITE, false)
	for i in 10:
		var a := TAU * i / 10
		var p := Vector3(sin(a) * 1.2, 12.65, cos(a) * 1.2)
		b.bar(iron, p, p + Vector3(0, 1.6, 0), 0.06, 0.06, 6)
	b.bar(Kit.glow(Color(1.0, 0.82, 0.45), 2.6), Vector3(0, 12.9, 0), Vector3(0, 14.0, 0), 0.75, 0.75, 14)
	b.bar(iron, Vector3(0, 14.25, 0), Vector3(0, 15.4, 0), 1.55, 0.12, 24)
	b.bar(iron, Vector3(0, 15.4, 0), Vector3(0, 16.3, 0), 0.06, 0.02, 6)
	var win := Kit.glow(Color(1.0, 0.66, 0.28), 2.0)
	for y in [3.4, 6.2, 9.0]:
		b.box(win, Vector3(0, y, rad.call(y) - 0.02), Vector3(0.45, 0.7, 0.12))
	b.box(Kit.mat("wood", 0.6, 0.7), Vector3(0, 2.3, 2.3), Vector3(1.0, 1.8, 0.2))
	b.node(self)
	var sea := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(240, 240)
	pm.subdivide_width = 90
	pm.subdivide_depth = 90
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("nm", load("res://assets/tex/water_n.png"))
	m.set_shader_parameter("wave", 0.28)
	m.set_shader_parameter("opacity", 0.97)
	pm.material = m
	sea.mesh = pm
	add_child(sea)
	beam = Node3D.new()
	beam.position = Vector3(0, 13.45, 0)
	add_child(beam)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.vertex_color_use_as_albedo = true
	for s in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 16:
			var a0 := TAU * i / 16
			var a1 := TAU * (i + 1) / 16
			for v in [[Vector3(0, 0, 0), 0.2], [Vector3(s * 34, sin(a0) * 3.0, cos(a0) * 3.0), 0.0], [Vector3(s * 34, sin(a1) * 3.0, cos(a1) * 3.0), 0.0]]:
				st.set_color(Color(1.0, 0.86, 0.55, v[1]))
				st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = bm
		beam.add_child(mi)
	var rain := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.6)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	rm.albedo_color = Color(0.6, 0.72, 0.9, 0.28)
	q.material = rm
	rain.mesh = q
	rain.amount = 500
	rain.lifetime = 1.0
	rain.preprocess = 1.0
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(22, 1, 18)
	rain.position = Vector3(0, 18, 8)
	rain.direction = Vector3(0.18, -1, 0)
	rain.spread = 2.0
	rain.initial_velocity_min = 22.0
	rain.initial_velocity_max = 28.0
	rain.gravity = Vector3.ZERO
	add_child(rain)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -48, 0)
	sun.light_color = Color(0.5, 0.64, 0.95)
	sun.light_energy = 1.2
	add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 13.4, 0)
	lamp.light_color = Color(1.0, 0.75, 0.4)
	lamp.light_energy = 3.0
	lamp.omni_range = 9.0
	add_child(lamp)
	var sky := MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 130.0
	dome.height = 260.0
	dome.radial_segments = 24
	dome.rings = 12
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	dome.material = sm
	sky.mesh = dome
	add_child(sky)
	sky_mat = sm
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 260.0
	add_child(cam)
	cam.current = true
	step(0.0)

func step(delta: float) -> void:
	t += delta
	var a := sin(t * 0.07) * 0.35 + 0.15
	cam.position = Vector3(sin(a) * 31.0, 5.0 + sin(t * 0.21) * 0.6, cos(a) * 31.0)
	var right := Vector3(cos(a), 0, -sin(a))
	cam.look_at(Vector3(0, 8.0, 0) - right * 8.5)
	beam.rotation.y = t * 0.55
	sky_mat.set_shader_parameter("flash", flash * absf(sin(t * 31.0)))
	next_flash -= delta
	if next_flash < 0.0:
		next_flash = randf_range(5.0, 11.0)
		flash = 1.0
		sfx.play("thunder", -5.0, 0.15)
	flash = maxf(0.0, flash - delta * 3.0)
	sun.light_energy = 1.2 + flash * 2.6 * absf(sin(t * 31.0))
