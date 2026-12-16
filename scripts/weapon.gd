class_name Weapon
extends Node3D
## Оружие от первого лица: модель с руками (из GLB), стрельба (hitscan), отдача, перезарядка, приклад, эффекты, звук.
## Модель ориентируется автоматически: дуло — на той стороне, где ствол дальше от рук.
## Параметры можно менять в инспекторе (@export).

signal ammo_changed(mag: int, reserve: int, reloading: bool)
signal shot_fired
signal hit_something(collider: Object, point: Vector3, normal: Vector3, damage: float)
signal melee_swung(point: Vector3, hit: bool)

@export var model_path := "res://assets/models/weapon_model.glb"
@export var model_scale := 0.0185                          # единицы GLB -> метры
@export var view_offset := Vector3(0.17, -0.20, -0.62)     # положение центра АК относительно камеры
@export var mag_size := 30
@export var reserve_start := 120
@export var fire_interval := 0.1
@export var damage := 34.0
@export var reload_time := 2.1
@export var max_range := 120.0
@export var melee_cooldown := 0.8
@export var melee_range := 2.0

var player: Player
var effects: Effects
var sfx: Sfx
var mag := 30
var reserve := 120
var reloading := false
var has_model := false
var muzzle: Marker3D
var retract := 0.0
var ak_center := Vector3.ZERO
var arms_center := Vector3.ZERO

var _pivot: Node3D
var _holder: Node3D
var _model: Node
var _anim: AnimationPlayer
var _trigger := 0
var _cd := 0.0
var _reload_t := 0.0
var _melee_t := 0.0
var _melee_pending := 0.0
var _bloom := 0.0
var _sway := Vector2.ZERO
var _bob_t := 0.0
var _kick := 0.0
var _retract_target := 0.0
var _flash_light: OmniLight3D
var _flash_quad: MeshInstance3D
var _flash_t := 0.0

func _ready() -> void:
	mag = mag_size
	reserve = reserve_start
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_pivot.position = view_offset
	add_child(_pivot)
	_holder = Node3D.new()
	_holder.name = "Holder"
	_pivot.add_child(_holder)
	_setup_model()
	_setup_flash()
	ammo_changed.emit(mag, reserve, false)

# ---------- модель ----------
func _setup_model() -> void:
	var ps: PackedScene = null
	if ResourceLoader.exists(model_path):
		ps = load(model_path) as PackedScene
	if ps == null:
		_build_placeholder()
		return
	_model = ps.instantiate()
	_holder.add_child(_model)
	var ak_bb := AABB()
	var arms_bb := AABB()
	var have_ak := false
	var have_arms := false
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var t: Transform3D = _holder.global_transform.affine_inverse() * mi.global_transform
		var bb: AABB = t * mi.get_aabb()
		var nm := String(mi.name).to_lower()
		if nm.contains("arm") or nm.contains("glove") or nm.contains("hand"):
			arms_bb = bb if not have_arms else arms_bb.merge(bb)
			have_arms = true
		else:
			ak_bb = bb if not have_ak else ak_bb.merge(bb)
			have_ak = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not have_ak:
		ak_bb = arms_bb
	ak_center = ak_bb.get_center()
	arms_center = arms_bb.get_center() if have_arms else ak_center - Vector3(0, 0, 1)
	# дуло — там, где центр оружия дальше от рук (вдоль оси Z модели)
	var muzzle_plus := ak_center.z >= arms_center.z
	var yaw := PI if muzzle_plus else 0.0
	var b := Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * model_scale)
	_holder.transform = Transform3D(b, -(b * ak_center))
	muzzle = Marker3D.new()
	muzzle.name = "Muzzle"
	var mz := ak_bb.end.z if muzzle_plus else ak_bb.position.z
	muzzle.position = Vector3(ak_center.x, ak_bb.position.y + ak_bb.size.y * 0.8, mz)
	_model.add_child(muzzle)
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	has_model = true

func _build_placeholder() -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.1, 0.7)
	mi.mesh = bm
	_holder.add_child(mi)
	muzzle = Marker3D.new()
	muzzle.position = Vector3(0, 0.03, -0.35)
	_holder.add_child(muzzle)

func _setup_flash() -> void:
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.75, 0.4)
	_flash_light.omni_range = 7.0
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	add_child(_flash_light)
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 0.95, 0.7, 1), Color(1, 0.55, 0.15, 0.0)])
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.no_depth_test = true
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	q.material = mat
	_flash_quad = MeshInstance3D.new()
	_flash_quad.mesh = q
	_flash_quad.visible = false
	_flash_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash_quad)

# ---------- управление ----------
func set_trigger(on: bool) -> void:
	_trigger = maxi(0, _trigger + (1 if on else -1))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or not event.pressed:
			set_trigger(event.pressed)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			reload()
		elif event.keycode == KEY_V:
			melee()

func reload() -> void:
	if reloading or mag >= mag_size or reserve <= 0:
		return
	reloading = true
	_reload_t = reload_time
	if sfx:
		sfx.play("reload")
	ammo_changed.emit(mag, reserve, true)

func _finish_reload() -> void:
	var take := mini(mag_size - mag, reserve)
	mag += take
	reserve -= take
	reloading = false
	ammo_changed.emit(mag, reserve, false)

func melee() -> void:
	if _melee_t > 0.0 or reloading:
		return
	_melee_t = melee_cooldown
	_melee_pending = 0.18
	if sfx:
		sfx.play("melee")

# ---------- логика (физический кадр) ----------
func _physics_process(dt: float) -> void:
	_cd = maxf(0.0, _cd - dt)
	_melee_t = maxf(0.0, _melee_t - dt)
	_bloom = maxf(0.0, _bloom - dt * 0.05)
	if _melee_pending > 0.0:
		_melee_pending -= dt
		if _melee_pending <= 0.0:
			_do_melee()
	if reloading:
		_reload_t -= dt
		if _reload_t <= 0.0:
			_finish_reload()
	elif _trigger > 0 and _cd <= 0.0 and _melee_t < melee_cooldown - 0.3:
		_try_fire()
	_update_retract_target()

func _camera() -> Camera3D:
	var cam := get_viewport().get_camera_3d()
	if cam == null and player:
		cam = player.camera
	return cam

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 3)
	q.collide_with_areas = true
	if player:
		q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func _update_retract_target() -> void:
	var cam := _camera()
	if cam == null:
		return
	var o := cam.global_position
	var r := _ray(o, o - cam.global_basis.z * 1.1)
	_retract_target = 0.0
	if not r.is_empty():
		_retract_target = clampf(1.1 - o.distance_to(r["position"]), 0.0, 0.6)

func _try_fire() -> void:
	if mag <= 0:
		if reserve > 0:
			reload()
		else:
			_cd = 0.3
			if sfx:
				sfx.play("empty")
		return
	mag -= 1
	_cd = fire_interval
	var cam := _camera()
	if cam == null:
		return
	var origin := cam.global_position
	var moving := 0.0
	if player:
		moving = clampf(Vector2(player.velocity.x, player.velocity.z).length() / 3.2, 0.0, 1.5) * 0.008
	var spread := 0.004 + _bloom + moving
	var fwd := -cam.global_basis.z
	var dir := (fwd + cam.global_basis.x * randf_range(-spread, spread) + cam.global_basis.y * randf_range(-spread, spread)).normalized()
	var end := origin + dir * max_range
	var r := _ray(origin, end)
	var normal := Vector3.UP
	var hit := not r.is_empty()
	if hit:
		end = r["position"]
		normal = r["normal"]
	var mpos := muzzle.global_position if muzzle else origin
	if effects:
		effects.tracer(mpos, end)
	if hit:
		var col: Object = r["collider"]
		if col is Node and (col as Node).has_meta("zombie"):
			hit_something.emit(col, end, normal, damage)
		else:
			if effects:
				effects.impact(end, normal)
			hit_something.emit(col, end, normal, 0.0)
	_bloom = minf(_bloom + 0.0025, 0.03)
	_kick = minf(_kick + 0.035, 0.07)
	_flash_t = 0.05
	if _anim and _anim.has_animation("Object_0"):
		_anim.stop()
		_anim.play("Object_0")
	if sfx:
		sfx.play("shot", -2.0, randf_range(0.97, 1.03))
	if player:
		player.kick(randf_range(0.011, 0.017), randf_range(-0.004, 0.004))
	shot_fired.emit()
	ammo_changed.emit(mag, reserve, reloading)

func _do_melee() -> void:
	var cam := _camera()
	if cam == null:
		return
	var o := cam.global_position
	var r := _ray(o, o - cam.global_basis.z * melee_range)
	if r.is_empty():
		melee_swung.emit(o - cam.global_basis.z * melee_range, false)
		return
	var col: Object = r["collider"]
	if not (col is Node and (col as Node).has_meta("zombie")) and effects:
		effects.impact(r["position"], r["normal"])
	melee_swung.emit(r["position"], true)
	hit_something.emit(col, r["position"], r["normal"], damage * 1.5)

# ---------- вид оружия (кадр рендера) ----------
func _process(dt: float) -> void:
	var look := Vector2.ZERO
	var speed := 0.0
	if player:
		look = player.consume_look()
		speed = Vector2(player.velocity.x, player.velocity.z).length()
	var target := Vector2(clampf(-look.x * 0.0006, -0.05, 0.05), clampf(look.y * 0.0006, -0.04, 0.04))
	_sway = _sway.lerp(target, clampf(dt * 14.0, 0.0, 1.0))
	var k := clampf(speed / 3.2, 0.0, 1.5)
	_bob_t += dt * speed * 2.0
	var bobx := sin(_bob_t) * 0.006 * k
	var boby := absf(sin(_bob_t)) * 0.008 * k
	_kick = lerpf(_kick, 0.0, clampf(dt * 14.0, 0.0, 1.0))
	retract = lerpf(retract, _retract_target, clampf(dt * 16.0, 0.0, 1.0))
	var dip := 0.0
	if reloading:
		dip = sin(clampf(1.0 - _reload_t / reload_time, 0.0, 1.0) * PI)
	var sw := 0.0
	if _melee_t > 0.0:
		var ph := 1.0 - _melee_t / melee_cooldown
		if ph < 0.45:
			sw = sin(ph / 0.45 * PI)
	var pos := view_offset + Vector3(_sway.x + bobx - 0.18 * sw, _sway.y + boby - 0.22 * dip, _kick + retract - 0.25 * sw)
	_pivot.position = pos
	_pivot.rotation = Vector3(-_kick * 1.2 - 0.5 * dip + retract * 0.9, 0.9 * sw, 0.3 * dip)
	if _flash_t > 0.0:
		_flash_t -= dt
		var on := _flash_t > 0.0
		_flash_quad.visible = on
		_flash_light.light_energy = 5.0 if on else 0.0
		if on and muzzle:
			_flash_quad.global_position = muzzle.global_position
			_flash_quad.scale = Vector3.ONE * randf_range(0.7, 1.3)
			_flash_light.global_position = muzzle.global_position
