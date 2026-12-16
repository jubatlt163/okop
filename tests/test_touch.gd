extends SceneTree
## Запуск: godot --headless --path . -s tests/test_touch.gd
var fails := 0
func check(cond: bool, msg: String) -> void:
	if cond: print("  ok   - ", msg)
	else:
		fails += 1
		print("  FAIL - ", msg)

func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)

func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1920, 1080)      # в headless окно по умолчанию 64x64
	await process_frame
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	var player: Player = main.player
	var touch: TouchControls = main.touch
	var sz := touch.size
	print("  размер экрана: ", sz)
	check(sz.x > 100, "сенсорный слой растянут на экран")
	var start := player.global_position
	# 1) левый стик: тянем вверх — идём вперёд
	_touch(0, Vector2(sz.x * 0.10, sz.y * 0.80), true)
	await process_frame
	_drag(0, Vector2(sz.x * 0.10, sz.y * 0.70), Vector2(0, -100))
	await process_frame
	check(player.move_input.y < -0.5, "стик вверх -> движение вперёд (%s)" % str(player.move_input))
	for i in 90:
		await physics_frame
	var moved := player.global_position.distance_to(start)
	check(moved > 1.0, "игрок прошёл %.2f м" % moved)
	_touch(0, Vector2(sz.x * 0.10, sz.y * 0.70), false)
	await process_frame
	await process_frame
	check(player.move_input.length() < 0.01, "стик отпущен -> остановка")
	# 2) правая зона: обзор
	var yaw0 := player.yaw
	var looks := []
	touch.look_delta.connect(func(d: Vector2): looks.append(d))
	_touch(1, Vector2(sz.x * 0.60, sz.y * 0.50), true)
	await process_frame
	_drag(1, Vector2(sz.x * 0.65, sz.y * 0.50), Vector2(100, 0))
	await process_frame
	_touch(1, Vector2(sz.x * 0.65, sz.y * 0.50), false)
	await process_frame
	print("  сигналов обзора: ", looks.size(), " ", looks)
	check(absf(player.yaw - yaw0) > 0.2 and absf(player.yaw - yaw0) < 1.0, "свайп вправо повернул игрока (yaw %.2f -> %.2f)" % [yaw0, player.yaw])
	# 3) кнопка фонаря
	var was := player.flash_on
	var fp: Vector2 = sz * touch.buttons["flash"]["pos"]
	_touch(2, fp, true)
	await process_frame
	_touch(2, fp, false)
	await process_frame
	check(player.flash_on != was, "кнопка ФОНАРЬ переключает фонарь")
	# 4) кнопка ОГОНЬ не двигает и не ломает
	var fire: Vector2 = sz * touch.buttons["fire"]["pos"]
	_touch(3, fire, true)
	await process_frame
	check(touch._held.has("fire"), "кнопка ОГОНЬ удерживается")
	_touch(3, fire, false)
	await process_frame
	check(not touch._held.has("fire"), "кнопка ОГОНЬ отпущена")
	print("ПРОВАЛОВ: ", fails)
	quit(1 if fails > 0 else 0)
