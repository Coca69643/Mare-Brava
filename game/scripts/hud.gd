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
var banner := ""
var banner_t := 0.0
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

func _mir(p: Vector2) -> Vector2:
	return Vector2(size.x - p.x, p.y) if game.opt("lefty") else p

func buttons() -> Dictionary:
	var w := size.x - margin_r
	var h := size.y
	if game.opt("lefty"):
		w = size.x - margin_l
	return {
		"atk": [_mir(Vector2(w - 132, h - 128)), 74.0],
		"dodge": [_mir(Vector2(w - 296, h - 80)), 50.0],
		"hook": [_mir(Vector2(w - 104, h - 300)), 50.0],
		"pause": [Vector2(size.x - margin_r - 46, 44), 28.0],
	}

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
						"dodge":
							game.player.dodge()
						"hook":
							game.player.hook()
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
	elif ev is InputEventScreenDrag:
		if ev.index == joy_id:
			joy_at = ev.position
			var v: Vector2 = (ev.position - joy_origin) / 86.0
			if v.length() > 1.0:
				joy_origin = ev.position - v.normalized() * 86.0
				v = v.normalized()
			move = v if v.length() > 0.12 else Vector2.ZERO
		elif ev.index == look_id or ev.index == atk_id:
			_look += ev.relative

func _process(delta: float) -> void:
	if visible:
		banner_t = maxf(0.0, banner_t - delta)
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
	if game.level.water_y > 0.45:
		_vignette(Color(0.1, 0.45, 0.6), 0.35)
	if hurt > 0.0:
		_vignette(Color(0.75, 0.04, 0.02), minf(0.85, hurt))
	var x := 26.0 + margin_l
	_bar(Rect2(x, 24, 300, 18), game.hp / game.max_hp, Color(0.68, 0.13, 0.1))
	_text(Vector2(x, 72), "Vida %d" % ceili(game.hp), 22, BONE)
	draw_circle(Vector2(x + 128, 65), 9, Color(0.95, 0.83, 0.68))
	for i in 3:
		draw_line(Vector2(x + 128, 73), Vector2(x + 120 + i * 8, 58), Color(0.55, 0.36, 0.28), 1.5)
	_text(Vector2(x + 144, 72), str(game.run_shells), 22, BONE)

	_text(Vector2(w * 0.5, 40), "%dº andar de 5" % game.floor_n, 28, BONE, true, title_font)
	var tide: float = game.tide_ratio()
	_bar(Rect2(w * 0.5 - 90, 54, 180, 7), tide, Color(0.18, 0.62, 0.72))
	_text(Vector2(w * 0.5 - 140, 64), "Maré", 17, Color(BONE, 0.9), true)
	for e in game.enemies:
		if e.title == "O Faroleiro Afogado" and e.state != "dead":
			_text(Vector2(w * 0.5, 100), e.title, 24, BONE, true, title_font)
			_bar(Rect2(w * 0.5 - 250, 112, 500, 12), e.hp / e.max_hp, Color(0.2, 0.68, 0.5))

	var off: Vector2 = game.offscreen_hint()
	if off != Vector2.ZERO:
		var c := Vector2(w * 0.5, h * 0.5) + off * Vector2(w * 0.3, h * 0.32)
		var t := off.orthogonal() * 10.0
		draw_polygon(PackedVector2Array([c + off * 18.0, c + t, c - t]), PackedColorArray([Color(0.95, 0.3, 0.2, 0.85), Color(0.95, 0.3, 0.2, 0.85), Color(0.95, 0.3, 0.2, 0.85)]))

	var mid := Vector2(w * 0.5, h * 0.5)
	draw_circle(mid, 2.5, Color(BONE, 0.7))

	if banner_t > 0.0:
		_text(Vector2(w * 0.5, h * 0.3), banner, 46, Color(BONE, minf(1.0, banner_t * 2.0)), true, title_font)

	var jc := joy_origin if joy_id >= 0 else _mir(Vector2(170 + margin_l, h - 140))
	var ja := 0.8 if joy_id >= 0 else 0.35
	draw_circle(jc, 86, Color(INK, 0.3 * ja))
	draw_arc(jc, 86, 0, TAU, 48, Color(BONE, 0.6 * ja), 2.5, true)
	var knob := jc + (joy_at - joy_origin).limit_length(86.0) if joy_id >= 0 else jc
	draw_circle(knob, 36, Color(BRASS, 0.75 * ja))

	var b := buttons()
	_button(b["atk"], atk_id >= 0, 0.0)
	_button(b["dodge"], false, p.dodge_cd / 1.15)
	_button(b["hook"], false, p.hook_cd / 8.0)
	var c: Vector2 = b["atk"][0]
	draw_line(c + Vector2(-24, 28), c + Vector2(12, -12), BONE, 7.0, true)
	draw_set_transform(c + Vector2(20, -22), PI * 0.25, Vector2(0.55, 1.0))
	draw_circle(Vector2.ZERO, 19, BONE)
	draw_set_transform(Vector2.ZERO)
	var cr: float = p.charge_ratio()
	if cr > 0.0:
		draw_arc(c, 84, -PI / 2, -PI / 2 + TAU * cr, 48, Color(1.0, 0.55, 0.2) if cr > 0.4 else BONE, 7.0, true)
	c = b["dodge"][0]
	for dx in [-13.0, 7.0]:
		draw_polyline(PackedVector2Array([c + Vector2(dx, -15), c + Vector2(dx + 15, 0), c + Vector2(dx, 15)]), BONE, 5.0, true)
	c = b["hook"][0]
	draw_line(c + Vector2(-17, 17), c + Vector2(16, -16), BONE, 4.5, true)
	draw_polyline(PackedVector2Array([c + Vector2(0, -17), c + Vector2(18, -18), c + Vector2(17, 0)]), BONE, 4.5, true)
	draw_line(c + Vector2(8, -8), c + Vector2(-2, -4), BONE, 3.5, true)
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
