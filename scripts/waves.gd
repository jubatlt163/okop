class_name Waves
extends Node
## Волны зомби: растущее число, появление за пределами видимости, пауза между волнами.

signal wave_changed(wave: int, remaining: int)
signal zombie_died(z: Zombie, headshot: bool)

var level: Level
var player: Player
var effects: Effects
var sfx: Sfx
var wave := 0
var kills := 0
var headshots := 0
var alive: Array[Zombie] = []
var to_spawn := 0
var active := false
var _spawn_t := 0.0
var _break_t := 0.0

func start() -> void:
	active = true
	_break_t = 2.0

func stop() -> void:
	active = false

func _max_alive() -> int:
	return mini(8 + wave, 16)

func _start_wave() -> void:
	wave += 1
	to_spawn = 5 + 3 * wave
	_spawn_t = 0.5
	_notify()

func _roll_type() -> String:
	var r := randf()
	var heavy_p := minf(0.03 * (wave - 1), 0.2)
	var run_p := minf(0.1 + 0.03 * wave, 0.4)
	if r < heavy_p:
		return "h"
	if r < heavy_p + run_p:
		return "r"
	return "w"

func spawn_zombie(t: String, pos: Vector3) -> Zombie:
	var z := Zombie.new()
	z.setup(t, level, player, effects, sfx)
	z.died.connect(_on_died)
	get_parent().add_child(z)
	z.global_position = pos
	alive.append(z)
	return z

func _on_died(z: Zombie, headshot: bool) -> void:
	alive.erase(z)
	kills += 1
	if headshot:
		headshots += 1
	_notify()
	zombie_died.emit(z, headshot)

func _notify() -> void:
	wave_changed.emit(wave, to_spawn + alive.size())

func _physics_process(dt: float) -> void:
	if not active:
		return
	if to_spawn <= 0 and alive.is_empty():
		_break_t -= dt
		if _break_t <= 0.0:
			_break_t = 6.0
			_start_wave()
		return
	if to_spawn > 0 and alive.size() < _max_alive():
		_spawn_t -= dt
		if _spawn_t <= 0.0:
			_spawn_t = 1.4
			var pos := level.random_spawn_pos(player.global_position, 14.0, 30.0)
			if pos != Vector3.INF:
				spawn_zombie(_roll_type(), pos)
				to_spawn -= 1
				_notify()
