# Máquina de estados + física de tudo que anda: empurrão, voo, quique, trombada, queda e levantar.
extends Node3D

const Body = preload("res://scripts/body.gd")
const G := 18.0
const LAUNCH := 6.5      # empurrão (m/s) a partir do qual o corpo sai voando

var game
var body: Node3D
var pivot: Node3D
var vel := Vector3.ZERO
var want := Vector3.ZERO      # velocidade que a IA ou o controle quer
var yaw := 0.0
var radius := 0.4
var mass := 70.0
var hp := 100.0
var max_hp := 100.0
var team := 0                 # 0 = bonecos, 1 = gente
var state := ""
var st := 0.0
var tilt := 0.0               # 0 de pé, 1.5 deitado
var ph := 0.0
var bounced := false
var gone := false

func setup_body(b: Node3D, center := 0.95) -> void:
	body = b
	pivot = Node3D.new()
	pivot.position.y = center
	add_child(pivot)
	pivot.add_child(b)
	b.position.y = -center
	pivot.set_meta("h", center)

# ---------- máquina de estados: en_<estado> ao entrar, st_<estado> a cada quadro ----------
func go(next: String) -> void:
	if state != "" and has_method("ex_" + state):
		call("ex_" + state)
	state = next
	st = 0.0
	if has_method("en_" + next):
		call("en_" + next)

func home() -> String:
	return "parado"

func down() -> bool:
	return state in ["voo", "caido", "levantar", "desmontado"]

func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func turn_to(p: Vector3, delta: float, speed := 9.0) -> void:
	var d := p - position
	if Vector2(d.x, d.z).length() > 0.05:
		yaw = lerp_angle(yaw, atan2(d.x, d.z), minf(1.0, delta * speed))

func hit(dmg: float, push: Vector3, _from = null) -> void:
	if gone or state in ["levantar", "fora", "desmontado"]:
		return
	hp -= dmg
	var kick := push * (70.0 / mass)
	if _from != null:
		turn_to(_from.position, 1.0, 100.0)
	if kick.length() >= LAUNCH or hp <= 0.0 or state == "voo":
		vel = kick
		vel.y = maxf(kick.length() * 0.42, 3.5)
		bounced = false
		go("voo")
	else:
		vel += kick
		if state != "caido":
			go("abalado")

func update(delta: float) -> void:
	st += delta
	if has_method("st_" + state):
		call("st_" + state, delta)
	physics(delta)
	animate(delta)

# ---------- estados comuns ----------
func st_abalado(_d: float) -> void:
	want = Vector3.ZERO
	if st > 0.32:
		go(home())

func st_voo(_d: float) -> void:
	want = Vector3.ZERO
	if st > 0.3 and position.y <= 0.01 and Vector2(vel.x, vel.z).length() < 1.2:
		go("caido")

func st_caido(_d: float) -> void:
	want = Vector3.ZERO
	if st > 1.1:
		go("fora" if hp <= 0.0 else "levantar")

func st_levantar(_d: float) -> void:
	want = Vector3.ZERO
	if st > 0.55:
		go(home())

# ---------- física ----------
func physics(delta: float) -> void:
	var flying := state == "voo"
	var grounded := position.y <= 0.001
	if not flying:
		var a := 32.0 if grounded else 4.0
		vel.x = move_toward(vel.x, want.x, a * delta)
		vel.z = move_toward(vel.z, want.z, a * delta)
	elif grounded:
		vel.x = move_toward(vel.x, 0.0, 12.0 * delta)
		vel.z = move_toward(vel.z, 0.0, 12.0 * delta)
	if position.y > 0.0 or vel.y > 0.0:
		vel.y -= G * delta
	position += vel * delta
	if position.y <= 0.0:
		position.y = 0.0
		if flying and vel.y < -6.0 and not bounced:
			bounced = true
			game.impact(self, absf(vel.y))
			vel.y = -vel.y * 0.35
		elif vel.y < 0.0:
			vel.y = 0.0
	if gone:
		return
	var n: Vector3 = game.world.push_out(self)
	if n != Vector3.ZERO:
		var into := -vel.dot(n)
		if into > 0.0:
			vel += n * into * (1.5 if flying else 1.0)
			if into > 4.5:
				wall_hit(into)

func wall_hit(speed: float) -> void:
	if state == "voo":
		hp -= speed * 2.0
		game.impact(self, speed)

func animate(delta: float) -> void:
	rotation.y = yaw
	var flat := Vector2(vel.x, vel.z).length()
	ph += delta * (3.0 + flat * 1.9)
	var target := 0.0
	var p := {}
	match state:
		"voo":
			target = 1.45
			p = Body.flail(st)
		"caido", "desmontado":
			target = 1.52
			p = Body.lying(st)
		"levantar":
			p = Body.raise(0.25)
		"abalado":
			target = 0.28
			p = Body.flail(st * 0.4)
		_:
			p = pose_now(flat)
	tilt = move_toward(tilt, target, delta * (5.0 if target > tilt else 3.2))
	if pivot:
		var h: float = pivot.get_meta("h")
		pivot.rotation.x = -tilt
		pivot.rotation.z = sin(st * 9.0) * 0.5 if state == "voo" and position.y > 0.2 else 0.0
		pivot.position.y = lerpf(h, 0.24, clampf(tilt / 1.5, 0.0, 1.0))
		body.pose(p, delta, 16.0)

func pose_now(flat: float) -> Dictionary:
	return Body.walk(ph, clampf(flat / 3.0, 0.0, 1.0))
