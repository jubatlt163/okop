extends SceneTree
## Запуск: godot --headless --path . -s tests/test_zombie.gd -- --no-waves --seed=12345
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

func area_center(z: Zombie, zone: String) -> Vector3:
	for a in z.areas:
		if a.get_meta("zone") == zone:
			return (a.get_child(0) as CollisionShape3D).global_position
	return Vector3.ZERO

func aim_at(p: Player, target: Vector3) -> void:
	var o := p.camera.global_position
	var d := target - o
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.rotation.y = p.yaw
	p.head.rotation.x = p.pitch

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var p: Player = main.player
	var w: Weapon = main.weapon
	print("== загрузка трёх типов ==")
	var front := p.global_position + Vector3(0, 0, 4.0)       # стартовая комната, зомби напротив игрока
	for t in ["w", "r", "h"]:
		var z: Zombie = main.waves.spawn_zombie(t, front)
		await frames(5)
		check(z.skeleton != null and z.anim != null, "тип %s: скелет и анимации" % t)
		check(z.anim.has_animation("Death") and z.anim.has_animation("Walk") and z.anim.has_animation("Attack"), "тип %s: клипы Death/Walk/Attack на месте" % t)
		check(z.anim.get_animation("Walk").loop_mode == Animation.LOOP_LINEAR and z.anim.get_animation("Death").loop_mode == Animation.LOOP_NONE, "тип %s: зацикливание Walk, Death один раз" % t)
		var zones := {}
		for a in z.areas:
			zones[a.get_meta("zone")] = true
		check(z.areas.size() >= 17 and zones.size() == 6, "тип %s: %d зон попадания, виды: %s" % [t, z.areas.size(), str(zones.keys())])
		check(absf(z._fall_angle) > 0.0 and absf(z._fall_angle) < 3.2, "тип %s: угол падения клипа Death = %.2f рад" % [t, z._fall_angle])
		# root motion убран
		var a: Animation = z.anim.get_animation("Walk")
		var ok_rm := true
		for ti in a.get_track_count():
			if a.track_get_type(ti) == Animation.TYPE_POSITION_3D and String(a.track_get_path(ti)).ends_with("mixamorig_Hips"):
				var v0: Vector3 = a.track_get_key_value(ti, 0)
				for k in a.track_get_key_count(ti):
					var v: Vector3 = a.track_get_key_value(ti, k)
					if absf(v.x - v0.x) > 0.001 or absf(v.z - v0.z) > 0.001:
						ok_rm = false
		check(ok_rm, "тип %s: бёдра не уезжают (root motion убран)" % t)
		z.queue_free()
		await frames(3)
	print("== стрельба по зонам ==")
	var z1: Zombie = main.waves.spawn_zombie("w", front)
	z1.target = p
	z1.set_physics_process(false)         # зомби стоит на месте для проверки
	await frames(6)
	var hp0 := z1.hp
	aim_at(p, area_center(z1, "head"))
	await frames(2)
	w.set_trigger(true)
	await frames(2)
	w.set_trigger(false)
	check(absf((hp0 - z1.hp) - 34.0 * 2.6) < 0.5, "выстрел в голову: урон %.1f (ожидалось 88.4)" % (hp0 - z1.hp))
	await frames(10)
	hp0 = z1.hp
	aim_at(p, area_center(z1, "body"))
	await frames(6)
	w._cd = 0.0
	w.set_trigger(true)
	await frames(2)
	w.set_trigger(false)
	check(absf((hp0 - z1.hp) - 34.0) < 0.5, "выстрел в корпус: урон %.1f (ожидалось 34)" % (hp0 - z1.hp))
	z1.queue_free()
	var z1b: Zombie = main.waves.spawn_zombie("w", front)
	z1b.set_physics_process(false)
	await frames(6)
	hp0 = z1b.hp
	aim_at(p, area_center(z1b, "armL"))
	await frames(6)
	w._cd = 0.0
	w.set_trigger(true)
	await frames(2)
	w.set_trigger(false)
	check(absf((hp0 - z1b.hp) - 34.0 * 0.8) < 0.5, "выстрел в руку: урон %.1f (ожидалось 27.2)" % (hp0 - z1b.hp))
	z1b.queue_free()
	print("== смерть: падение от выстрела ==")
	var z2: Zombie = main.waves.spawn_zombie("w", p.global_position + Vector3(3.5, 0, 0))
	z2.hp = 5.0
	await frames(4)
	var start_pos := z2.global_position
	var died_flag := []
	z2.died.connect(func(zz, hs): died_flag.append(hs))
	var to_player := (p.global_position - start_pos)
	to_player.y = 0.0
	to_player = to_player.normalized()
	aim_at(p, area_center(z2, "body"))
	await frames(6)
	w._cd = 0.0
	w.set_trigger(true)
	await frames(2)
	w.set_trigger(false)
	check(died_flag.size() == 1, "зомби убит")
	await frames(120)
	var head_i := z2.skeleton.find_bone("mixamorig_Head")
	var hips_i := z2.skeleton.find_bone("mixamorig_Hips")
	var hp_pos: Vector3 = z2.skeleton.global_transform * z2.skeleton.get_bone_global_pose(head_i).origin
	var hips_pos: Vector3 = z2.skeleton.global_transform * z2.skeleton.get_bone_global_pose(hips_i).origin
	var fall := hp_pos - hips_pos
	fall.y = 0.0
	check(fall.length() > 0.3 and hp_pos.y < 0.6, "тело лежит (голова на высоте %.2f м)" % hp_pos.y)
	var dot := fall.normalized().dot(to_player)
	check(dot < -0.85, "падает ОТ игрока (скалярное произведение с направлением на игрока = %.2f)" % dot)
	var slid := Vector2(z2.global_position.x - start_pos.x, z2.global_position.z - start_pos.z).length()
	check(slid > 0.3, "тело проскользило по направлению выстрела на %.2f м" % slid)
	check(z2.state == Zombie.State.DEAD, "состояние: труп")
	print("== погоня по карте и атака ==")
	var far: Vector3 = main.level.random_spawn_pos(p.global_position, 18.0, 30.0)
	check(far != Vector3.INF, "найдена точка появления %s" % str(far.snappedf(0.1)))
	var path: Array[Vector3] = main.level.find_path(far, p.global_position)
	check(path.size() > 3, "путь по карте найден (%d клеток)" % path.size())
	var z3: Zombie = main.waves.spawn_zombie("r", far)
	var d0 := Vector2(far.x - p.global_position.x, far.z - p.global_position.z).length()
	var hp_player := p.health
	var min_d := 999.0
	for i in 900:
		await physics_frame
		min_d = minf(min_d, Vector2(z3.global_position.x - p.global_position.x, z3.global_position.z - p.global_position.z).length())
		if p.health < hp_player:
			break
	check(p.health < hp_player, "бегун дошёл и ударил игрока (здоровье %.0f -> %.0f)" % [hp_player, p.health])
	check(min_d > 0.45, "не залезает в игрока (мин. дистанция %.2f м)" % min_d)
	print("ПРОВАЛОВ: ", fails)
	quit(1 if fails > 0 else 0)
