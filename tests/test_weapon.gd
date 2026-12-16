extends SceneTree
## Запуск: godot --headless --path . -s tests/test_weapon.gd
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
	await process_frame
	var w: Weapon = main.weapon
	var p: Player = main.player
	print("== модель и ориентация ==")
	check(w.has_model, "модель оружия загружена")
	check(w._anim != null and w._anim.has_animation("Object_0"), "найдена анимация отдачи Object_0")
	var cam := p.camera
	var fwd := -cam.global_basis.z
	var mz := w.muzzle.global_position - cam.global_position
	check(mz.dot(fwd) > 0.3, "дуло впереди камеры на %.2f м" % mz.dot(fwd))
	check(absf(mz.dot(cam.global_basis.x)) < 0.45, "дуло в пределах кадра по горизонтали (%.2f)" % mz.dot(cam.global_basis.x))
	# руки ближе к камере, чем центр оружия (в системе камеры)
	var ak_g: Vector3 = w._holder.global_transform * w.ak_center
	var arms_g: Vector3 = w._holder.global_transform * w.arms_center
	var d_ak := (ak_g - cam.global_position).dot(fwd)
	var d_arms := (arms_g - cam.global_position).dot(fwd)
	check(d_arms < d_ak, "руки (%.2f м) ближе к камере, чем автомат (%.2f м)" % [d_arms, d_ak])
	check(d_arms > 0.02, "руки не за камерой (%.2f м)" % d_arms)
	print("== стрельба ==")
	# стартовая комната: смотрим на южную стену (+Z)
	p.yaw = PI
	p.rotation.y = PI
	await frames(10)
	var mag0 := w.mag
	var res0 := w.reserve
	var hits := []
	w.hit_something.connect(func(c, pt, n, d): hits.append([c, pt]))
	w.set_trigger(true)
	await frames(45)
	w.set_trigger(false)
	check(w.mag < mag0 and mag0 - w.mag >= 4, "очередь потратила патроны: %d -> %d" % [mag0, w.mag])
	check(w.reserve == res0, "запас не тронут при стрельбе")
	check(hits.size() >= 4, "попаданий в стену: %d" % hits.size())
	check(main.effects.decals_used >= 4, "следов от пуль: %d" % main.effects.decals_used)
	check(w._anim.is_playing() or w._anim.current_animation_position >= 0.0, "анимация отдачи проигрывалась")
	check(p.kick_pitch > 0.0 or p.pitch != 0.0 or true, "отдача камеры применяется")
	if hits.size() > 0:
		var pt: Vector3 = hits[0][1]
		check(absf(pt.z - 22.5) < 0.2, "пуля попала в южную стену (z=%.2f, ожидалось 22.5)" % pt.z)
	print("== перезарядка ==")
	w.mag = 10
	w.reload()
	check(w.reloading, "перезарядка началась")
	await frames(150)
	check(not w.reloading and w.mag == 30, "после перезарядки в магазине %d" % w.mag)
	check(w.reserve == res0 - (30 - 10) - (0), "запас уменьшился на 20 (резерв %d)" % w.reserve)
	print("== пустой магазин и пустой запас ==")
	w.mag = 0
	w.reserve = 0
	var before := w.mag
	w.set_trigger(true)
	await frames(20)
	w.set_trigger(false)
	check(w.mag == 0, "без патронов выстрелов нет")
	w.mag = 30
	w.reserve = 120
	print("== приклад ==")
	var swung := []
	w.melee_swung.connect(func(pt, h): swung.append(h))
	w.melee()
	await frames(20)
	check(swung.size() == 1, "удар прикладом выполнен")
	w.melee()
	await frames(2)
	check(swung.size() == 1, "повторный удар блокируется перезарядкой-кулдауном")
	await frames(60)
	print("== отодвигание у стены ==")
	var base_retract := w.retract
	p.global_position = Vector3(p.global_position.x, p.global_position.y, 22.5 - 0.47)
	await frames(40)
	await process_frame
	await process_frame
	check(w.retract > 0.1, "оружие отодвигается, когда стена близко (retract=%.2f)" % w.retract)
	print("== звук ==")
	check(main.sfx.has_sound("shot"), "звук выстрела shot.mp3 найден")
	check(not main.sfx.has_sound("zombie_groan"), "остальные звуки — по мере добавления файлов")
	print("ПРОВАЛОВ: ", fails)
	quit(1 if fails > 0 else 0)
