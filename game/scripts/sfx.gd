extends Node

var streams := {}
var pool: Array[AudioStreamPlayer] = []
var loops := {}
var enabled := true
var next := 0

func _ready() -> void:
	for n in ["swing", "heavy", "hit", "eel", "boss", "splash", "hurt", "dodge", "shell", "door", "click", "thunder", "loop_storm", "loop_fight", "kick", "bell", "step", "ratchet", "pump", "crack", "groan", "horn"]:
		streams[n] = load("res://assets/snd/%s.wav" % n)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		pool.append(p)
	for n in ["loop_storm", "loop_fight"]:
		var s: AudioStreamWAV = streams[n]
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate) - 1
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -60.0
		add_child(p)
		loops[n] = [p, -60.0]

func play(n: String, db := 0.0, vary := 0.0) -> void:
	if not enabled or not streams.has(n):
		return
	var p := pool[next]
	next = (next + 1) % pool.size()
	p.stream = streams[n]
	p.volume_db = db
	p.pitch_scale = 1.0 + randf_range(-vary, vary)
	p.play()

func loop(n: String, db: float) -> void:
	loops[n][1] = db

func _process(delta: float) -> void:
	for n in loops:
		var p: AudioStreamPlayer = loops[n][0]
		var target: float = loops[n][1] if enabled else -60.0
		p.volume_db = move_toward(p.volume_db, target, delta * 45.0)
		if target > -59.0 and not p.playing:
			p.play()
		elif p.volume_db <= -59.0 and p.playing:
			p.stop()
