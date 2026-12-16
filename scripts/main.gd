extends Node3D
## Точка входа: собирает уровень, игрока, оружие, зомби (волны), эффекты, звук, окружение, сенсорное управление и HUD.

var level: Level
var player: Player
var weapon: Weapon
var effects: Effects
var sfx: Sfx
var hud: Hud
var touch: TouchControls
var waves: Waves
var game_over := false

func _ready() -> void:
	var seed_value := int(Time.get_unix_time_from_system()) & 0x7FFFFFFF
	var auto_start := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.substr(7))
		elif a == "--no-waves":
			auto_start = false
	level = Level.new()
	level.name = "Level"
	add_child(level)
	level.build(seed_value)
	var we := WorldEnvironment.new()
	we.environment = level.make_environment()
	add_child(we)
	effects = Effects.new()
	effects.name = "Effects"
	add_child(effects)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.global_position = level.start_pos
	player.add_look(Vector2(-90, 0))     # стартовый поворот в сторону окопа
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = Hud.new()
	ui.add_child(hud)
	touch = TouchControls.new()
	ui.add_child(touch)
	weapon = Weapon.new()
	weapon.name = "Weapon"
	weapon.player = player
	weapon.effects = effects
	weapon.sfx = sfx
	weapon.ammo_changed.connect(hud.set_ammo)
	weapon.hit_something.connect(_on_weapon_hit)
	player.camera.add_child(weapon)
	player.health_changed.connect(hud.set_health)
	player.damaged.connect(func(_p: Vector3): hud.damage_flash())
	player.medkits_changed.connect(hud.set_medkits)
	player.died.connect(_on_player_died)
	touch.move_changed.connect(player.set_move)
	touch.look_delta.connect(func(d: Vector2): player.add_look(d))
	touch.button_pressed.connect(_on_button)
	touch.button_released.connect(_on_button_released)
	waves = Waves.new()
	waves.name = "Waves"
	waves.level = level
	waves.player = player
	waves.effects = effects
	waves.sfx = sfx
	waves.wave_changed.connect(hud.set_wave)
	add_child(waves)
	if auto_start:
		waves.start()

func _on_weapon_hit(collider: Object, point: Vector3, normal: Vector3, dmg: float) -> void:
	if dmg <= 0.0 or not (collider is Node and (collider as Node).has_meta("zombie")):
		return
	var z: Zombie = (collider as Node).get_meta("zombie")
	var zone: String = (collider as Node).get_meta("zone")
	var dir := (point - player.camera.global_position).normalized()
	z.take_hit(zone, dmg, dir, point)

func _on_player_died() -> void:
	game_over = true
	waves.stop()
	weapon.set_trigger(false)
	hud.show_game_over(waves.wave, waves.kills)

func _on_button(id: String) -> void:
	if game_over:
		get_tree().reload_current_scene()
		return
	match id:
		"fire", "fire_l":
			weapon.set_trigger(true)
		"reload":
			weapon.reload()
		"melee":
			weapon.melee()
		"medkit":
			player.use_medkit()
		"flash":
			player.toggle_flashlight()

func _on_button_released(id: String) -> void:
	if id == "fire" or id == "fire_l":
		weapon.set_trigger(false)

func _unhandled_input(event: InputEvent) -> void:
	if game_over and ((event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed)):
		get_tree().reload_current_scene()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		player.use_medkit()
