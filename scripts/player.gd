class_name Player
extends CharacterBody3D
## Игрок от первого лица: движение, обзор (сенсор/мышь), фонарь. Стрельба и оружие — на следующем этапе.

signal flashlight_changed(on: bool)
signal health_changed(hp: float, max_hp: float)
signal damaged(from_pos: Vector3)
signal medkits_changed(n: int)
signal died

const WALK_SPEED := 3.2
const SPRINT_SPEED := 5.2
const EYE_HEIGHT := 1.62
const RADIUS := 0.34
const GRAVITY := 20.0
const TOUCH_LOOK_SENS := 0.0042
const MOUSE_LOOK_SENS := 0.0025

var move_input := Vector2.ZERO      # x: вправо, y: назад (-1 = вперёд)
var sprinting := false
var yaw := 0.0
var pitch := 0.0
var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var flash_on := true
var shadows_on := true
var _bob_t := 0.0
var _touch_move_active := false
var kick_pitch := 0.0
var health := 100.0
var max_health := 100.0
var medkits := 2
var shake := 0.0
var look_accum := Vector2.ZERO

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1 | 4
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = 1.7
	cs.shape = cap
	cs.position = Vector3(0, 0.85, 0)
	add_child(cs)
	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, EYE_HEIGHT, 0)
	add_child(head)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 140.0
	camera.current = true
	head.add_child(camera)
	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	flashlight.light_color = Color("fff1d6")
	flashlight.light_energy = 9.0
	flashlight.spot_range = 34.0
	flashlight.spot_angle = 30.0
	flashlight.spot_angle_attenuation = 0.8
	flashlight.shadow_enabled = shadows_on
	camera.add_child(flashlight)
	floor_snap_length = 0.3

func set_move(v: Vector2) -> void:
	move_input = v
	_touch_move_active = v.length() > 0.01

func add_look(d: Vector2, sens: float = TOUCH_LOOK_SENS) -> void:
	yaw -= d.x * sens
	pitch = clampf(pitch - d.y * sens, -1.45, 1.45)
	rotation.y = yaw
	head.rotation.x = pitch + kick_pitch
	look_accum += d

## Отдача оружия: камера подпрыгивает вверх и возвращается, лёгкий увод в сторону остаётся.
func kick(up: float, side: float) -> void:
	kick_pitch = minf(kick_pitch + up, 0.12)
	yaw -= side
	rotation.y = yaw

func consume_look() -> Vector2:
	var v := look_accum
	look_accum = Vector2.ZERO
	return v

func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO) -> void:
	if health <= 0.0:
		return
	health = maxf(0.0, health - amount)
	shake = minf(shake + 0.05, 0.12)
	health_changed.emit(health, max_health)
	damaged.emit(from_pos)
	if health <= 0.0:
		died.emit()

func use_medkit() -> bool:
	if medkits <= 0 or health >= max_health or health <= 0.0:
		return false
	medkits -= 1
	health = minf(max_health, health + 40.0)
	health_changed.emit(health, max_health)
	medkits_changed.emit(medkits)
	return true

func toggle_flashlight() -> void:
	flash_on = not flash_on
	flashlight.visible = flash_on
	flashlight_changed.emit(flash_on)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(event.relative, MOUSE_LOOK_SENS)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F:
			toggle_flashlight()
		elif event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and not OS.has_feature("mobile"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
	var mv := move_input
	var run := sprinting
	if not _touch_move_active:        # клавиатура (для проверки на компьютере)
		mv = Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		run = Input.is_key_pressed(KEY_SHIFT)
	if mv.length() > 1.0:
		mv = mv.normalized()
	var speed := SPRINT_SPEED if run else WALK_SPEED
	var dir := transform.basis * Vector3(mv.x, 0, mv.y)
	var target := dir * speed * (mv.length() if mv.length() < 1.0 else 1.0)
	velocity.x = lerpf(velocity.x, target.x, clampf(delta * 12.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target.z, clampf(delta * 12.0, 0.0, 1.0))
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -0.5
	move_and_slide()
	kick_pitch = lerpf(kick_pitch, 0.0, clampf(delta * 6.0, 0.0, 1.0))
	head.rotation.x = pitch + kick_pitch
	shake = lerpf(shake, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	camera.h_offset = randf_range(-shake, shake)
	camera.v_offset = randf_range(-shake, shake)
	var moving := Vector2(velocity.x, velocity.z).length()
	_bob_t += delta * moving * (2.6 if run else 2.2)
	var bob := sin(_bob_t * 2.0) * 0.03 * clampf(moving / WALK_SPEED, 0.0, 1.5)
	head.position.y = EYE_HEIGHT + bob
