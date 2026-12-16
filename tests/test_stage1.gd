extends SceneTree
## Запуск: godot --headless --path . -s tests/test_stage1.gd
var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   - ", msg)
	else:
		fails += 1
		print("  FAIL - ", msg)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	print("== карта ==")
	var seeds := [1, 12345, 987654, 20261214]
	for sd in seeds:
		var m := Maze.new(sd)
		var floors := m.floor_cells()
		var reach := m.reachable_count(Vector2i(2, 14))
		check(reach == floors.size(), "seed %d: все %d проходных клеток достижимы из старта (достижимо %d)" % [sd, floors.size(), reach])
		check(not m.solid(13, 2) and not m.solid(2, 14), "seed %d: штаб и старт — проходы" % sd)
		check(m.faces().size() > 100, "seed %d: граней стен %d" % [sd, m.faces().size()])
	# детерминизм
	var a := Maze.new(777)
	var b := Maze.new(777)
	check(a.grid == b.grid, "одинаковый seed даёт одинаковую карту")
	print("== уровень ==")
	var level := Level.new()
	root.add_child(level)
	level.build(12345)
	print("  stats: ", level.stats)
	check(level.stats["walls"] > 100, "стен: %d" % level.stats["walls"])
	check(level.stats["boards"] > 400, "досок: %d" % level.stats["boards"])
	check(level.stats["bags"] > 1000, "мешков: %d" % level.stats["bags"])
	check(level.stats["props"] == 18, "ящиков/бочек: %d" % level.stats["props"])
	var env := level.make_environment()
	check(env != null and env.sky != null, "окружение и небо созданы")
	print("== игрок и коллизии ==")
	var player := Player.new()
	root.add_child(player)
	player.global_position = level.start_pos
	for i in 20:
		await physics_frame
	check(player.is_on_floor(), "игрок стоит на полу (y=%.2f)" % player.global_position.y)
	# идём в стену: 4 секунды вперёд, игрок не должен выйти в клетку стены
	player.set_move(Vector2(0, -1))
	for dir_yaw in [0.0, PI * 0.5, PI, PI * 1.5]:
		player.yaw = dir_yaw
		player.rotation.y = dir_yaw
		for i in 240:
			await physics_frame
		var c := level.maze.cell_of(player.global_position)
		check(not level.maze.solid(c.x, c.y), "направление %.1f: игрок в проходе (клетка %s), не прошёл сквозь стену" % [dir_yaw, str(c)])
	player.set_move(Vector2.ZERO)
	print("== итог ==")
	print("ПРОВАЛОВ: ", fails)
	quit(1 if fails > 0 else 0)
