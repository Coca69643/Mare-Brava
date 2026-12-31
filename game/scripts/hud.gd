# HUD e controles de toque (só paisagem).
extends Control

const BRASS := Color(0.86, 0.69, 0.38)
const INK := Color(0.03, 0.05, 0.07)
const BONE := Color(0.93, 0.9, 0.82)

var game
var move := Vector2.ZERO
var _look := Vector2.ZERO
var joy_id := -1
var joy_origin := Vector2.ZERO
var joy_at := Vector2.ZERO
var look_id := -1
var atk_id := -1
var use_id := -1
var use_held := false
var banner := ""
var banner_t := 0.0
var toast_text := ""
var toast_t := 0.0
var goal_t := 0.0
var hurt := 0.0
var title_font: Font
var body_font: Font
var margin_l := 0.0
var margin_r := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_font = load("res://assets/fonts/Cardo-Bold.ttf")
	body_font = load("res://assets/fonts/CrimsonText-SemiBold.ttf")
	get_viewport().size_changed.connect(_safe)
	_safe()

func _safe() -> void:
	margin_l = 0.0
	margin_r = 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var win := DisplayServer.window_get_size()
		if win.x > 0:
			var k := get_viewport_rect().size.x / float(win.x)
			margin_l = clampf(safe.position.x * k, 0.0, 120.0)
			margin_r = clampf((win.x - safe.end.x) * k, 0.0, 120.0)

func reset() -> void:
	move = Vector2.ZERO
	_look = Vector2.ZERO
	joy_id = -1
	look_id = -1
	atk_id = -1
	use_id = -1
	use_held = false
	if game.player:
		game.player.holding = false
		game.player.want_tap = false

func take_look() -> Vector2:
	var l := _look
	_look = Vector2.ZERO
	return l

func say(text: String, time := 2.4) -> void:
	banner = text
	banner_t = time

func toast(text: String) -> void:
	toast_text = text
	toast_t = 2.2

func _mir(p: Vector2) -> Vector2:
	return Vector2(size.x - p.x, p.y) if game.opt("lefty") else p

func buttons() -> Dictionary:
	var w := size.x - (margin_l if game.opt("lefty") else margin_r)
	var h := size.y
	var b := {
		"atk": [_mir(Vector2(w - 128, h - 122)), 72.0],
		"kick": [_mir(Vector2(w - 286, h - 76)), 54.0],
		"jump": [_mir(Vector2(w - 90, h - 288)), 50.0],
		"pause": [Vector2(size.x - margin_r - 44, 42), 28.0],
	}
	if game.player and not game.current.is_empty():
		b["use"] = [_mir(Vector2(w - 262, h - 236)), 58.0]
	return b

func _input(ev: InputEvent) -> void:
	if game == null or game.state != "play":
		return
	if ev is InputEventScreenTouch:
		if ev.pressed:
			var b := buttons()
			for name in b:
				if ev.position.distance_to(b[name][0]) < b[name][1] * 1.18:
					match name:
						"atk":
							atk_id = ev.index
							game.player.attack_down()
						"kick":
							game.player.kick()
						"jump":
							game.player.press_jump()
						"use":
							use_id = ev.index
							use_held = true
						"pause":
							game.pause()
					return
			var left_side: bool = ev.position.x < size.x * 0.46
			if game.opt("lefty"):
				left_side = ev.position.x > size.x * 0.54
			if left_side and joy_id < 0:
				joy_id = ev.index
				joy_origin = ev.position
				joy_at = ev.position
			elif look_id < 0:
				look_id = ev.index
		else:
			if ev.index == joy_id:
				joy_id = -1
				move = Vector2.ZERO
			if ev.index == look_id:
				look_id = -1
			if ev.index == atk_id:
				atk_id = -1
				game.player.attack_up()
			if ev.index == use_id:
				use_id = -1
				use_held = false
	elif ev is InputEventScreenDrag:
		if ev.index == joy_id:
			joy_at = ev.position
			var v: Vector2 = (ev.position - joy_origin) / 86.0
			if v.length() > 1.0:
				joy_origin = ev.position - v.normalized() * 86.0
				v = v.normalized()
			move = v if v.length() > 0.12 else Vector2.ZERO
		elif ev.index == look_id or ev.index == atk_id or ev.index == use_id:
			_look += ev.relative

func _process(delta: float) -> void:
	if visible:
		banner_t = maxf(0.0, banner_t - delta)
		toast_t = maxf(0.0, toast_t - delta)
		goal_t = maxf(0.0, goal_t - delta)
		hurt = maxf(0.0, hurt - delta * 1.8)
		queue_redraw()

func _text(pos: Vector2, text: String, fs: int, col: Color, center := false, font: Font = null) -> void:
	var f := font if font else body_font
	var p := pos
	if center:
		p.x -= f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5
	draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(INK, 0.8 * col.a))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

func _bar(r: Rect2, frac: float, col: Color) -> void:
	draw_rect(r.grow(3), Color(INK, 0.75))
	draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)
	draw_rect(r.grow(3), Color(BRASS, 0.8), false, 2.0)

func _vignette(col: Color, a: float) -> void:
	var w := size.x
	var h := size.y
	var c := Color(col, a)
	var z := Color(col, 0.0)
	var e := 150.0
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - e, e), Vector2(e, e)]), PackedColorArray([c, c, z, z]))
	draw_polygon(PackedVector2Array([Vector2(0, h), Vector2(e, h - e), Vector2(w - e, h - e), Vector2(w, h)]), PackedColorArray([c, z, z, c]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(e, e), Vector2(e, h - e), Vector2(0, h)]), PackedColorArray([c, z, z, c]))
	draw_polygon(PackedVector2Array([Vector2(w, 0), Vector2(w, h), Vector2(w - e, h - e), Vector2(w - e, e)]), PackedColorArray([c, c, z, z]))

func _draw() -> void:
	if game == null or game.player == null:
		return
	var w := size.x
	var h := size.y
	var p = game.player
	if game.state == "ending":
		_banner(w, h)
		return
	if p.underwater():
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.2, 0.22, 0.3))
		_vignette(Color(0.0, 0.08, 0.1), 0.8)
	if hurt > 0.0:
		_vignette(Color(0.75, 0.04, 0.02), minf(0.85, hurt))

	# vida, fôlego e peças
	var x := 26.0 + margin_l
	_bar(Rect2(x, 24, 270, 18), game.hp / game.max_hp, Color(0.68, 0.13, 0.1))
	_text(Vector2(x, 72), "Vida %d" % ceili(game.hp), 22, BONE)
	_gear(Vector2(x + 128, 65), 9.0, BRASS)
	_text(Vector2(x + 144, 72), str(game.run_parts), 22, BONE)
	if p.air < 1.0:
		_bar(Rect2(x, 84, 180, 9), p.air, Color(0.35, 0.75, 0.95))
		_text(Vector2(x + 190, 94), "Fôlego", 17, BONE)

	# objetivo e chefe
	var goal: String = game.GOALS.get(game.stage, "")
	if game.stage == "corda":
		goal += " (%d de 3)" % game.wound
	var gs := 28 if goal_t <= 0.0 else 28 + int(6.0 * minf(1.0, goal_t))
	_text(Vector2(w * 0.5, 42), goal, gs, BONE if goal_t <= 0.0 else Color(1.0, 0.85, 0.5), true, title_font)
	for e in game.enemies:
		if e.title != "" and e.kind != "moray" and e.state != "dead":
			_text(Vector2(w * 0.5, 80), e.title, 22, BONE, true, title_font)
			_bar(Rect2(w * 0.5 - 220, 90, 440, 10), e.hp / e.max_hp, Color(0.2, 0.68, 0.5))
			break
	_tower_meter(Vector2(w - margin_r - 26, 92), 140.0)
	_marker()

	var off: Vector2 = game.offscreen_hint()
	if off != Vector2.ZERO:
		var c := Vector2(w * 0.5, h * 0.5) + off * Vector2(w * 0.3, h * 0.32)
		var t := off.orthogonal() * 10.0
		var red := Color(0.95, 0.3, 0.2, 0.85)
		draw_polygon(PackedVector2Array([c + off * 18.0, c + t, c - t]), PackedColorArray([red, red, red]))

	draw_circle(Vector2(w * 0.5, h * 0.5), 2.5, Color(BONE, 0.7))
	_banner(w, h)
	if toast_t > 0.0:
		_text(Vector2(w * 0.5, h * 0.68), toast_text, 24, Color(BONE, minf(1.0, toast_t * 2.0)), true)

	# analógico
	var jc := joy_origin if joy_id >= 0 else _mir(Vector2(170 + margin_l, h - 140))
	var ja := 0.8 if joy_id >= 0 else 0.35
	draw_circle(jc, 86, Color(INK, 0.3 * ja))
	draw_arc(jc, 86, 0, TAU, 48, Color(BONE, 0.6 * ja), 2.5, true)
	var knob := jc + (joy_at - joy_origin).limit_length(86.0) if joy_id >= 0 else jc
	draw_circle(knob, 36, Color(BRASS, 0.75 * ja))

	_buttons(p)

func _banner(w: float, h: float) -> void:
	if banner_t > 0.0 and banner != "":
		var fs := 44
		var tw := title_font.get_string_size(banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if tw > w * 0.86:
			fs = int(fs * w * 0.86 / tw)
		_text(Vector2(w * 0.5, h * 0.29), banner, fs, Color(BONE, minf(1.0, banner_t * 2.0)), true, title_font)

func _gear(c: Vector2, r: float, col: Color) -> void:
	for i in 8:
		var d := Vector2.from_angle(TAU * i / 8)
		draw_line(c + d * r * 0.6, c + d * r * 1.35, col, 3.5)
	draw_arc(c, r * 0.7, 0, TAU, 16, col, 4.0, true)

# a torre de lado: onde você está, até onde a água chegou e os andares com objetivo
func _tower_meter(at: Vector2, tall: float) -> void:
	var top: float = game.tower.map.top_y
	var y := func(v: float) -> float: return at.y + tall * (1.0 - clampf(v / top, 0.0, 1.0))
	draw_rect(Rect2(at.x - 9, at.y - 5, 18, tall + 10), Color(INK, 0.8))
	draw_rect(Rect2(at.x - 9, at.y - 5, 18, tall + 10), Color(BRASS, 0.55), false, 1.5)
	var wy: float = y.call(game.tower.water_y)
	draw_rect(Rect2(at.x - 6, wy, 12, at.y + tall - wy), Color(0.2, 0.66, 0.8, 0.95))
	for v in [4.6, 9.2, 14.6, top]:
		draw_line(Vector2(at.x - 11, y.call(v)), Vector2(at.x + 11, y.call(v)), Color(BRASS, 0.75), 2.0)
	var py: float = y.call(game.player.position.y)
	draw_polygon(PackedVector2Array([Vector2(at.x - 8, py), Vector2(at.x - 22, py - 8), Vector2(at.x - 22, py + 8)]), PackedColorArray([BONE, BONE, BONE]))

# losango sobre o objeto do objetivo, quando está à vista no mesmo andar
func _marker() -> void:
	if not game.current.is_empty():
		return
	var cam: Camera3D = game.player.cam
	for it in game.tower.interacts:
		if not game._use_ok(it["id"]):
			continue
		var at: Vector3 = it["pos"] + Vector3(0, 1.5, 0)
		if absf(game.player.position.y - it["pos"].y) > 1.6 or cam.global_position.distance_to(at) > 12.0 or cam.is_position_behind(at):
			continue
		var s := cam.unproject_position(at)
		# unproject devolve pixels da janela lógica do 3D, que é a mesma do HUD
		var k := 6.0 + sin(game.time * 5.0) * 1.5
		draw_polygon(PackedVector2Array([s + Vector2(0, -k * 1.6), s + Vector2(k, 0), s + Vector2(0, k * 1.6), s + Vector2(-k, 0)]), PackedColorArray([BRASS, BRASS, BRASS, BRASS]))

func _buttons(p) -> void:
	var b := buttons()
	_button(b["atk"], atk_id >= 0, 0.0)
	_button(b["kick"], p.kick_t >= 0.0, p.kick_cd / 1.1)
	_button(b["jump"], false, 0.0)
	# remo
	var c: Vector2 = b["atk"][0]
	draw_line(c + Vector2(-24, 28), c + Vector2(12, -12), BONE, 7.0, true)
	draw_set_transform(c + Vector2(20, -22), PI * 0.25, Vector2(0.55, 1.0))
	draw_circle(Vector2.ZERO, 19, BONE)
	draw_set_transform(Vector2.ZERO)
	var cr: float = p.charge_ratio()
	if cr > 0.0:
		draw_arc(c, 82, -PI / 2, -PI / 2 + TAU * cr, 48, Color(1.0, 0.55, 0.2) if cr > 0.4 else BONE, 7.0, true)
	# bota
	c = b["kick"][0]
	var boot := PackedVector2Array([Vector2(-14, -24), Vector2(4, -24), Vector2(4, 2), Vector2(24, 8), Vector2(24, 18), Vector2(-14, 18)])
	for i in boot.size():
		boot[i] += c
	draw_colored_polygon(boot, BONE)
	draw_line(c + Vector2(-14, 23), c + Vector2(24, 23), BONE, 4.0, true)
	# pulo
	c = b["jump"][0]
	for dy in [-12.0, 8.0]:
		draw_polyline(PackedVector2Array([c + Vector2(-17, dy + 10), c + Vector2(0, dy - 8), c + Vector2(17, dy + 10)]), BONE, 5.5, true)
	if b.has("use"):
		var it: Dictionary = game.current
		_button(b["use"], use_held, 0.0)
		c = b["use"][0]
		# mão aberta
		draw_circle(c + Vector2(0, 9), 15, BONE)
		for i in 4:
			draw_line(c + Vector2(-11 + i * 7.3, 8), c + Vector2(-12 + i * 8.0, -20 + absf(i - 1.5) * 4.0), BONE, 6.0, true)
		draw_line(c + Vector2(-10, 14), c + Vector2(-24, 0), BONE, 6.5, true)
		if it["progress"] > 0.0:
			draw_arc(c, 68, -PI / 2, -PI / 2 + TAU * it["progress"], 48, Color(1.0, 0.75, 0.3), 9.0, true)
		var label: String = it["label"]
		if it["hold"] > 0.0:
			label = "Segure: " + label.to_lower()
		_text(c + Vector2(0, -80), label, 24, BONE, true)
	c = b["pause"][0]
	_button(b["pause"], false, 0.0)
	draw_rect(Rect2(c + Vector2(-9, -10), Vector2(6, 20)), BONE)
	draw_rect(Rect2(c + Vector2(3, -10), Vector2(6, 20)), BONE)

func _button(b: Array, down: bool, cool: float) -> void:
	var c: Vector2 = b[0]
	var r: float = b[1]
	draw_circle(c, r, Color(0.45, 0.3, 0.12, 0.75) if down else Color(INK, 0.5))
	draw_arc(c, r, 0, TAU, 48, Color(BRASS, 0.95 if cool <= 0.0 else 0.35), 3.0, true)
	draw_arc(c, r - 6, 0, TAU, 48, Color(BRASS, 0.3), 1.0, true)
	if cool > 0.0:
		draw_arc(c, r, -PI / 2, -PI / 2 + TAU * (1.0 - clampf(cool, 0.0, 1.0)), 48, BRASS, 4.0, true)
