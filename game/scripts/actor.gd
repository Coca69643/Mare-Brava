# Base de tudo que anda na torre: máquina de estados, gravidade, quedas, água e paredes.
extends Node3D

const G := 17.0

var game
var vel := Vector3.ZERO
var on_ground := true
var radius := 0.4
var height := 1.75
var state := ""
var st := 0.0
var swim := false
var wet := false
var splashed := false     # acabou de cair na água
var fall_from := 0.0

# ---------- máquina de estados: en_<estado> ao entrar, st_<estado> a cada quadro ----------
func go(next: String) -> void:
	if state != "" and has_method("ex_" + state):
		call("ex_" + state)
	state = next
	st = 0.0
	if has_method("en_" + next):
		call("en_" + next)

func think(delta: float) -> void:
	st += delta
	if has_method("st_" + state):
		call("st_" + state, delta)

func jump(v: float) -> void:
	vel.y = v
	on_ground = false
	fall_from = position.y

# Move o corpo um quadro. Devolve a velocidade do impacto ao pousar (0 se não pousou).
func physics(delta: float, ignore_rail := false) -> float:
	var map = game.tower.map
	var water: float = game.tower.water_y
	var want := position + Vector3(vel.x, 0, vel.z) * delta
	var np: Vector3 = map.constrain(position, want, radius, ignore_rail, height)
	position.x = np.x
	position.z = np.z
	var depth := water - position.y
	var impact := 0.0
	splashed = false
	swim = depth > height * 0.76
	if swim:
		on_ground = false
		if not wet or vel.y < -5.0:
			splashed = vel.y < -3.0
			vel.y *= 0.3
		var target := water - height * 0.72
		vel.y = lerpf(vel.y, clampf((target - position.y) * 4.0, -2.0, 2.4), minf(1.0, delta * 5.0))
		position.y += vel.y * delta
		var cs: float = map.ceiling_at(position)
		if position.y + height > cs:
			position.y = cs - height
		var floor_y: float = map.ground_at(position, 0.05)
		if position.y < floor_y:
			position.y = floor_y
		fall_from = position.y
	elif on_ground:
		var gy: float = map.ground_at(position)
		if gy >= position.y - 0.45:
			position.y = gy
			fall_from = gy
		else:
			on_ground = false
			vel.y = 0.0
	if not on_ground and not swim:
		vel.y = maxf(vel.y - G * delta, -28.0)
		var ny := position.y + vel.y * delta
		var under: float = map.ground_at(position, 0.05)
		if vel.y <= 0.0 and ny <= under:
			impact = -vel.y
			position.y = under
			vel.y = 0.0
			on_ground = true
		else:
			position.y = ny
			fall_from = maxf(fall_from, ny)
			if vel.y > 0.0:
				var c: float = map.ceiling_at(position)
				if position.y + height > c:
					position.y = maxf(position.y - vel.y * delta, c - height)
					vel.y = 0.0
	if not wet and depth > 0.3 and impact > 4.0:
		splashed = true
		impact *= clampf(1.0 - depth, 0.0, 1.0)     # a água amortece a queda
	wet = depth > 0.12
	if position.y < -4.0:
		position.y = -4.0
	return impact
