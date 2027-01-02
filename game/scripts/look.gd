# Materiais compartilhados: quase tudo no jogo usa um só (poucas chamadas de desenho).
extends RefCounted

static var _noise: NoiseTexture2D
static var _main: ShaderMaterial
static var _tints := {}

static func noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 54
		n.frequency = 0.035
		n.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.noise = n
	return _noise

static func make(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("grime", noise())
	return m

static func mat() -> ShaderMaterial:
	if _main == null:
		_main = make("res://shaders/look.gdshader")
	return _main

static func tinted(c: Color, grain := 0.12) -> ShaderMaterial:
	var key := "%s|%s" % [c, grain]
	if not _tints.has(key):
		var m := make("res://shaders/look.gdshader")
		m.set_shader_parameter("tint", Vector4(c.r, c.g, c.b, 1.0))
		m.set_shader_parameter("grain", grain)
		_tints[key] = m
	return _tints[key]

# brilho sem luz (flash, sinalizador, olhos)
static func glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func text(parent: Node3D, t: String, pos: Vector3, px: float, col: Color, yaw := 0.0, billboard := false) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font = load("res://assets/fonts/Cardo-Bold.ttf")
	l.font_size = 96
	l.outline_size = 18
	l.outline_modulate = Color(0.08, 0.06, 0.04)
	l.pixel_size = px
	l.modulate = col
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
	parent.add_child(l)
	return l
