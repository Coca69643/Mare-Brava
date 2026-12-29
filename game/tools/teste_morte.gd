# Teste de regressão: um bicho morre e o jogo segue rodando depois que ele é apagado.
# godot --headless --fixed-fps 60 --path game -s tools/teste_morte.gd
extends SceneTree

var main
var f := 0

func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _process(_delta: float) -> bool:
	f += 1
	if f == 5:
		main.start_run()
		main.wave = 99
		main.hp = 100000.0
		main.spawn_enemy("crab", Vector3(0, 0, -3))
		main.spawn_enemy("crab", Vector3(3, 0, -3))
	if f == 90:
		main.enemies[0].hurt(1000.0, Vector3.FORWARD, true)
	if f == 300:
		var ok: bool = main.enemies.size() == 1
		print("TESTE-MORTE ", "ok" if ok else "FALHOU: inimigos na lista = %d" % main.enemies.size())
		quit(0 if ok else 1)
	return false
