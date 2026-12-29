# Menus e telas.
extends Control

const BRASS := Color(0.86, 0.69, 0.38)
const BONE := Color(0.93, 0.9, 0.82)
const DIM := Color(0.93, 0.9, 0.82, 0.72)

var game
var title_font: Font
var root: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_font = load("res://assets/fonts/Cardo-Bold.ttf")
	var th := Theme.new()
	th.default_font = load("res://assets/fonts/CrimsonText-SemiBold.ttf")
	th.default_font_size = 26
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.45, 0.32, 0.13, 0.95) if s == "pressed" else Color(0.035, 0.06, 0.085, 0.84)
		box.border_color = BRASS if s != "disabled" else Color(BRASS, 0.3)
		box.set_border_width_all(2)
		box.border_width_left = 8
		box.set_corner_radius_all(3)
		box.content_margin_left = 26
		box.content_margin_right = 26
		box.content_margin_top = 10
		box.content_margin_bottom = 10
		if s == "focus":
			box.draw_center = false
			box.set_border_width_all(0)
		th.set_stylebox(s, "Button", box)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		th.set_color(c, "Button", BONE)
	th.set_color("font_color", "Label", BONE)
	theme = th

func clear() -> void:
	if root:
		root.queue_free()
		root = null

func _screen(dim := 0.0) -> Control:
	clear()
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	if dim > 0.0:
		var r := ColorRect.new()
		r.color = Color(0.01, 0.025, 0.04, dim)
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(r)
	return root

func _column(parent: Control, center: bool, sep := 14) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 72)
	m.add_theme_constant_override("margin_top", 22)
	m.add_theme_constant_override("margin_bottom", 22)
	parent.add_child(m)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if center else Control.SIZE_SHRINK_BEGIN
	m.add_child(v)
	return v

func _label(parent: Node, text: String, fs := 26, col := BONE, big := false, center := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.03, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	if big:
		l.add_theme_font_override("font", title_font)
	if center:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, action: Callable, width := 380) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 62)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		game.sfx.play("click")
		action.call_deferred())
	parent.add_child(b)
	return b

func title() -> void:
	var v := _column(_screen(), false)
	_label(v, "Maré Brava", 104, BONE, true, false)
	_label(v, "A água sobe por dentro do farol. Suba antes dela.", 26, DIM, false, false)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	v.add_child(gap)
	_button(v, "Subir o farol", game.start_run)
	_button(v, "Loja do faroleiro", shop)
	_button(v, "Ajustes", settings.bind(title))
	var info := "Versão 1.0.3"
	if game.save.wins > 0:
		info += "   Farol aceso %d vez(es)" % game.save.wins
	elif game.save.best > 0:
		info += "   Melhor subida: %dº andar" % game.save.best
	_label(v, info, 18, DIM, false, false)

func cards(options: Array) -> void:
	var v := _column(_screen(0.62), true, 16)
	_label(v, "Uma página do diário do faroleiro", 38, BONE, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var paper: Texture2D = load("res://assets/tex/paper.png")
	var tilt := [-2.2, 0.6, 2.0]
	for i in options.size():
		var o: Array = options[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(290, 390)
		b.focus_mode = Control.FOCUS_NONE
		var box := StyleBoxTexture.new()
		box.texture = paper
		var down: StyleBoxTexture = box.duplicate()
		down.modulate_color = Color(0.8, 0.72, 0.58)
		for s in ["normal", "hover", "focus"]:
			b.add_theme_stylebox_override(s, box)
		b.add_theme_stylebox_override("pressed", down)
		b.pivot_offset = Vector2(145, 195)
		b.rotation_degrees = tilt[i]
		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 26
		inner.offset_right = -26
		inner.offset_top = 40
		inner.offset_bottom = -30
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_theme_constant_override("separation", 18)
		b.add_child(inner)
		var ink := Color(0.17, 0.1, 0.05)
		for part in [[o[1], 30, true], ["", 0, false], [o[2], 24, false]]:
			if part[1] == 0:
				var line := ColorRect.new()
				line.color = Color(ink, 0.5)
				line.custom_minimum_size = Vector2(90, 2)
				line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				line.mouse_filter = Control.MOUSE_FILTER_IGNORE
				inner.add_child(line)
				continue
			var l := _label(inner, part[0], part[1], ink, part[2])
			l.add_theme_constant_override("outline_size", 0)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if o[3] > 0:
			var again := _label(inner, "Você já tem %d" % o[3], 19, Color(0.45, 0.2, 0.1))
			again.add_theme_constant_override("outline_size", 0)
		b.pressed.connect(func():
			game.sfx.play("click")
			game.pick.call_deferred(o[0]))
		row.add_child(b)

func end(win: bool, floor_n: int, kills: int, shells: int) -> void:
	var v := _column(_screen(0.66), true)
	_label(v, "O farol está aceso" if win else "A maré te levou", 68, BONE, true)
	_label(v, "Você venceu o Faroleiro Afogado." if win else "Você caiu no %dº andar." % floor_n, 28, DIM)
	_label(v, "Criaturas vencidas: %d     Conchas ganhas: %d" % [kills, shells], 26)
	_button(v, "Subir de novo", game.start_run).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button(v, "Loja do faroleiro", shop).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button(v, "Voltar ao início", game.show_title).size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func pause_menu() -> void:
	var v := _column(_screen(0.6), true)
	_label(v, "Pausa", 56, BONE, true)
	_button(v, "Continuar", game.resume)
	_button(v, "Ajustes", settings.bind(pause_menu))
	_button(v, "Desistir da subida", game.show_title)

func settings(back: Callable) -> void:
	var v := _column(_screen(0.72), true, 10)
	_label(v, "Ajustes", 46, BONE, true)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	v.add_child(grid)
	var quality := ["Automático", "Baixo", "Médio", "Alto"]
	var sens := [0.6, 0.8, 1.0, 1.3, 1.7]
	var rows := [
		["quality", func(): return "Gráficos: " + quality[game.save.quality]],
		["sens", func(): return "Sensibilidade: " + str(game.save.sens)],
		["sound", func(): return "Som: " + ("ligado" if game.save.sound else "desligado")],
		["vib", func(): return "Vibração: " + ("ligada" if game.save.vib else "desligada")],
		["lefty", func(): return "Canhoto: " + ("sim" if game.save.lefty else "não")],
		["fps", func(): return "Mostrar FPS: " + ("sim" if game.save.fps else "não")],
	]
	for r in rows:
		var key: String = r[0]
		var text: Callable = r[1]
		var b := _button(grid, text.call(), func(): pass, 390)
		b.pressed.connect(func():
			match key:
				"quality":
					game.save.quality = (game.save.quality + 1) % 4
				"sens":
					game.save.sens = sens[(sens.find(game.save.sens) + 1) % sens.size()]
				_:
					game.save[key] = not game.save[key]
			b.text = text.call()
			game.apply_settings())
	_button(v, "Voltar", back).size_flags_horizontal = Control.SIZE_SHRINK_CENTER

func shop() -> void:
	var v := _column(_screen(0.72), true, 12)
	_label(v, "Loja do faroleiro", 46, BONE, true)
	_label(v, "Você tem %d conchas. O que comprar fica para sempre." % game.save.shells, 24, DIM)
	for id in game.PERKS:
		var p: Array = game.PERKS[id]
		var lv: int = game.perk(id)
		var costs: Array = p[2]
		var price := "máximo" if lv >= costs.size() else "%d conchas" % costs[lv]
		var b := _button(v, "%s (nível %d): %s. %s" % [p[0], lv, p[1], price], func(): game.buy(id), 720)
		b.disabled = lv >= costs.size() or game.save.shells < costs[mini(lv, costs.size() - 1)]
	_button(v, "Voltar", game.back_from_shop).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
