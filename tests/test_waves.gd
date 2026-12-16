extends SceneTree
## Запуск: godot --headless --path . -s tests/test_waves.gd -- --seed=12345
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond: print("  ok   - ", msg)
	else:
		fails += 1
		print("  FAIL - ", msg)
func _init() -> void:
	call_deferred("_run")
func frames(n: int) -> void:
	for i in n:
		await physics_frame
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var W: Waves = main.waves
	var p: Player = main.player
	print("== волны ==")
	await frames(60 * 8)
	check(W.wave == 1, "началась волна 1")
	check(W.alive.size() > 0, "появились зомби: %d живых, осталось заспавнить %d" % [W.alive.size(), W.to_spawn])
	var far_ok := true
	for z in W.alive:
		if Vector2(z.global_position.x - p.global_position.x, z.global_position.z - p.global_position.z).length() < 5.0 and z._state_t < 0.1:
			far_ok = false
	check(far_ok, "зомби появляются не вплотную к игроку")
	check(main.hud.wave_label.text.begins_with("ВОЛНА 1"), "HUD показывает волну: '%s'" % main.hud.wave_label.text)
	# убиваем всех, ждём следующей волны
	var guard := 0
	while (W.to_spawn > 0 or not W.alive.is_empty()) and guard < 40:
		for z in W.alive.duplicate():
			z.take_hit("body", 9999.0, Vector3(1, 0, 0), z.global_position + Vector3(0, 1, 0))
		await frames(90)
		guard += 1
	check(W.to_spawn == 0 and W.alive.is_empty(), "волна 1 зачищена, убито %d" % W.kills)
	await frames(60 * 8)
	check(W.wave == 2, "после паузы началась волна 2 (волна %d)" % W.wave)
	W.stop()
	for z in W.alive.duplicate():
		z.queue_free()
	print("== аптечка и здоровье ==")
	p.health = 40.0
	var m0 := p.medkits
	check(p.use_medkit() and p.health == 80.0 and p.medkits == m0 - 1, "аптечка: здоровье 40 -> %.0f, осталось %d" % [p.health, p.medkits])
	p.health = 100.0
	check(not p.use_medkit(), "при полном здоровье аптечка не тратится")
	print("== конец игры ==")
	p.take_damage(500.0, Vector3.ZERO)
	await frames(5)
	check(main.game_over and main.hud.over_label.visible, "смерть игрока -> экран конца игры")
	print("ПРОВАЛОВ: ", fails)
	quit(1 if fails > 0 else 0)
