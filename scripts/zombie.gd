class_name Zombie
extends CharacterBody3D
## Зомби: модель из GLB, поиск пути по карте, атака, зоны попадания на костях, смерть (падение от выстрела), кровь.

signal died(z: Zombie, headshot: bool)

enum State { CHASE, WINDUP, RECOVER, DYING, DEAD }

const GRAVITY := 20.0
# [кость, зона, радиус (м), кость-конец сегмента]
const ZONES := [
	["Head", "head", 0.13, "HeadTop_End"],
	["Neck", "body", 0.065, "Head"],
	["Spine2", "body", 0.19, "Neck"],
	["Spine1", "body", 0.18, "Spine2"],
	["Spine", "body", 0.18, "Spine1"],
	["Hips", "body", 0.18, "Spine"],
	["LeftArm", "armL", 0.055, "LeftForeArm"],
	["LeftForeArm", "armL", 0.05, "LeftHand"],
	["LeftHand", "armL", 0.06, ""],
	["RightArm", "armR", 0.055, "RightForeArm"],
	["RightForeArm", "armR", 0.05, "RightHand"],
	["RightHand", "armR", 0.06, ""],
	["LeftUpLeg", "legL", 0.095, "LeftLeg"],
	["LeftLeg", "legL", 0.075, "LeftFoot"],
	["LeftFoot", "legL", 0.07, "LeftToeBase"],
	["RightUpLeg", "legR", 0.095, "RightLeg"],
	["RightLeg", "legR", 0.075, "RightFoot"],
	["RightFoot", "legR", 0.07, "RightToeBase"],
]

static var _anim_cache := {}     # тип -> {имя клипа: Animation} (обработанные клипы общие для всех зомби типа)
static var _fall_cache := {}     # тип -> угол падения клипа Death относительно зомби

var type_id := "w"
var data := {}
var hp := 100.0
var state := State.CHASE
var target: Player
var level: Level
var effects: Effects
var sfx: Sfx
var skeleton: Skeleton3D
var anim: AnimationPlayer
var pose: ZombiePose
var areas: Array[Area3D] = []
var headshot_death := false

var _visual: Node3D
var _model: Node
var _path: Array[Vector3] = []
var _path_t := 0.0
var _los := true
var _los_t := 0.0
var _attack_cd := 0.0
var _state_t := 0.0
var _push_v := 0.0
var _push_dir := Vector3.ZERO
var _slide := Vector3.ZERO
var _target_yaw := 0.0
var _fall_angle := PI
var _voice: AudioStreamPlayer3D
var _groan_t := 2.0
var _dead_t := 0.0
var _cur_anim := ""

func setup(t: String, lvl: Level, plr: Player, fx: Effects, sf: Sfx) -> void:
	type_id = t
	data = ZombieTypes.DATA[t]
	hp = data["hp"]
	level = lvl
	target = plr
	effects = fx
	sfx = sf

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 4 | 8
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.875, 0)
	add_child(cs)
	_visual = Node3D.new()
	_visual.name = "Visual"
	_visual.rotation.y = PI             # модель смотрит в +Z, в Godot «вперёд» = -Z
	_visual.scale = Vector3.ONE * float(data["scale"])
	add_child(_visual)
	_model = (load(data["model"]) as PackedScene).instantiate()
	_visual.add_child(_model)
	skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_prepare_animations()
	_build_hit_areas()
	pose = ZombiePose.new()
	pose.name = "Pose"
	skeleton.add_child(pose)
	_voice = AudioStreamPlayer3D.new()
	_voice.unit_size = 4.0
	_voice.max_distance = 45.0
	_voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(_voice)
	_calibrate_fall()
	_target_yaw = rotation.y
	_play(_move_anim())
	_groan_t = randf_range(1.0, 4.0)

# ---------- анимации ----------
func _prepare_animations() -> void:
	if not _anim_cache.has(type_id):
		var set := {}
		for n in anim.get_animation_list():
			var a: Animation = anim.get_animation(n).duplicate()
			for t in a.get_track_count():
				# убираем «root motion»: бёдра не должны уезжать по горизонтали
				if a.track_get_type(t) == Animation.TYPE_POSITION_3D and String(a.track_get_path(t)).ends_with("mixamorig_Hips"):
					var v0: Vector3 = a.track_get_key_value(t, 0)
					for k in a.track_get_key_count(t):
						var v: Vector3 = a.track_get_key_value(t, k)
						a.track_set_key_value(t, k, Vector3(v0.x, v.y, v0.z))
			a.loop_mode = Animation.LOOP_LINEAR if n in ["Idle", "Walk", "Run"] else Animation.LOOP_NONE
			set[n] = a
		_anim_cache[type_id] = set
	var lib := anim.get_animation_library("")
	for n in _anim_cache[type_id]:
		lib.remove_animation(n)
		lib.add_animation(n, _anim_cache[type_id][n])
	anim.playback_default_blend_time = 0.18

func _move_anim() -> String:
	return "Run" if type_id == "r" else "Walk"

func _play(name: String, speed: float = 1.0) -> void:
	if _cur_anim == name and anim.is_playing():
		anim.speed_scale = speed
		return
	_cur_anim = name
	anim.play(name, -1.0, speed)

# направление падения клипа Death (угол от оси +Z зомби), измеряется один раз на тип
func _calibrate_fall() -> void:
	if _fall_cache.has(type_id):
		_fall_angle = _fall_cache[type_id]
		return
	var a: Animation = anim.get_animation("Death")
	anim.play("Death")
	anim.seek(a.length, true)
	anim.advance(0.0)
	var head := skeleton.find_bone("mixamorig_Head")
	var hips := skeleton.find_bone("mixamorig_Hips")
	var ph: Vector3 = to_local(skeleton.global_transform * skeleton.get_bone_global_pose(head).origin)
	var pp: Vector3 = to_local(skeleton.global_transform * skeleton.get_bone_global_pose(hips).origin)
	var d := ph - pp
	d.y = 0.0
	if d.length() > 0.1:
		_fall_angle = atan2(d.x, d.z)
	_fall_cache[type_id] = _fall_angle
	anim.stop()
	skeleton.reset_bone_poses()
	_cur_anim = ""

# ---------- зоны попадания на костях ----------
func _build_hit_areas() -> void:
	for z in ZONES:
		var bi := skeleton.find_bone("mixamorig_" + z[0])
		if bi < 0:
			continue
		var ci := -1
		if z[3] != "":
			ci = skeleton.find_bone("mixamorig_" + z[3])
		if ci < 0:
			var kids := skeleton.get_bone_children(bi)
			ci = kids[0] if kids.size() > 0 else -1
		var dir_v := Vector3(0, 0.1, 0)
		if ci >= 0:
			dir_v = skeleton.get_bone_rest(ci).origin
		var length := dir_v.length()
		var att := BoneAttachment3D.new()
		att.bone_name = "mixamorig_" + z[0]
		skeleton.add_child(att)
		var area := Area3D.new()
		area.collision_layer = 2
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("zombie", self)
		area.set_meta("zone", z[1])
		var cs := CollisionShape3D.new()
		var r: float = z[2]
		if z[1] == "head":
			var sp := SphereShape3D.new()
			sp.radius = r
			cs.shape = sp
			cs.position = dir_v * 0.55
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = r
			cap.height = maxf(length + r * 2.0, r * 2.0 + 0.02)
			cs.shape = cap
			cs.position = dir_v * 0.5
			if length > 0.001:
				cs.basis = Basis(Quaternion(Vector3.UP, dir_v.normalized()))
		area.add_child(cs)
		att.add_child(area)
		areas.append(area)

# ---------- попадание и смерть ----------
func take_hit(zone: String, dmg: float, dir: Vector3, point: Vector3) -> void:
	if state == State.DYING or state == State.DEAD:
		return
	var mult: float = ZombieTypes.ZONE_MULT.get(zone, 1.0)
	hp -= dmg * mult
	if effects:
		effects.blood(point, -dir, 14 if zone == "head" else 8)
	pose.hit_k = minf(1.0, pose.hit_k + (1.0 if zone == "head" else 0.75))
	pose.hit_side = randf_range(-1.0, 1.0)
	_push_v += (0.6 if type_id == "h" else 1.8) * (1.3 if zone == "head" else 1.0)
	_push_dir = Vector3(dir.x, 0, dir.z).normalized()
	_play_voice("hit")
	if hp <= 0.0:
		_die(dir, zone == "head")

func _die(dir: Vector3, headshot: bool) -> void:
	state = State.DYING
	headshot_death = headshot
	_state_t = 0.0
	pose.hit_k = 0.0
	collision_layer = 0
	for a in areas:
		a.collision_layer = 0
	var flat := Vector3(dir.x, 0, dir.z)
	if flat.length() < 0.01:
		flat = -global_basis.z
	flat = flat.normalized()
	# клип Death — падение вперёд: разворачиваем зомби так, чтобы он падал по направлению выстрела
	_target_yaw = atan2(flat.x, flat.z) - _fall_angle
	_slide = flat * 2.6 * (1.25 if headshot else 1.0)
	_play("Death", anim.get_animation("Death").length / 1.3)
	_play_voice("death")
	if effects:
		effects.floor_splat(global_position)
	died.emit(self, headshot)

func _play_voice(kind: String) -> void:
	if sfx == null:
		return
	var id := ""
	var v: String = data["voice"]
	match kind:
		"idle": id = "zombie_groan" if v == "w" else v + "_idle"
		"death": id = "zombie_death" if v == "w" else v + "_death"
		"attack": id = "" if v == "w" else v + "_attack"
		"hit": id = "" if v == "w" else v + "_hit"
	if id == "":
		return
	var st := sfx.stream(id)
	if st == null:
		return
	_voice.stream = st
	_voice.pitch_scale = randf_range(0.95, 1.05)
	_voice.play()

# ---------- поведение ----------
func _physics_process(dt: float) -> void:
	_state_t += dt
	_attack_cd = maxf(0.0, _attack_cd - dt)
	pose.hit_k = maxf(0.0, pose.hit_k - dt * 5.5)
	match state:
		State.CHASE: _chase(dt)
		State.WINDUP: _windup(dt)
		State.RECOVER: _recover(dt)
		State.DYING: _dying(dt)
		State.DEAD:
			_dead_t += dt
			if _dead_t > 6.0:
				queue_free()

func _flat_to_target() -> Vector3:
	var d := target.global_position - global_position
	d.y = 0.0
	return d

func _update_los(dt: float) -> void:
	_los_t -= dt
	if _los_t > 0.0:
		return
	_los_t = 0.25
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.2, 0), target.global_position + Vector3(0, 1.2, 0), 1)
	_los = get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _chase(dt: float) -> void:
	var to_t := _flat_to_target()
	var dist := to_t.length()
	_update_los(dt)
	var move_dir := to_t.normalized()
	if dist > 3.0 and not _los:
		_path_t -= dt
		if _path_t <= 0.0 or _path.is_empty():
			_path_t = 0.5
			_path = level.find_path(global_position, target.global_position)
		while _path.size() > 0 and Vector2(_path[0].x - global_position.x, _path[0].z - global_position.z).length() < 0.7:
			_path.pop_front()
		if _path.size() > 0:
			var wp := _path[0] - global_position
			wp.y = 0.0
			move_dir = wp.normalized()
	var spd: float = data["speed"]
	var desired := move_dir * spd
	if dist < float(data["reach"]) * 0.8:
		desired = Vector3.ZERO
	velocity.x = lerpf(velocity.x, desired.x, clampf(dt * 8.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, desired.z, clampf(dt * 8.0, 0.0, 1.0))
	_apply_push_and_gravity(dt)
	move_and_slide()
	_face(move_dir if dist > 1.2 else to_t.normalized(), dt, 7.0)
	_play(_move_anim(), clampf(Vector2(velocity.x, velocity.z).length() / spd, 0.5, 1.3) if spd > 0.0 else 1.0)
	_groan_t -= dt
	if _groan_t <= 0.0:
		_groan_t = randf_range(3.0, 7.0)
		if dist < 25.0:
			_play_voice("idle")
	if dist < float(data["reach"]) and _attack_cd <= 0.0 and target.health > 0.0:
		state = State.WINDUP
		_state_t = 0.0
		var an: String = data["attack"]
		if type_id != "h" and anim.has_animation("Bite") and randf() < 0.3:
			an = "Bite"
		_play(an)
		_play_voice("attack")

func _windup(dt: float) -> void:
	var to_t := _flat_to_target()
	_face(to_t.normalized(), dt, 9.0)
	velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 10.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, 0.0, clampf(dt * 10.0, 0.0, 1.0))
	_apply_push_and_gravity(dt)
	move_and_slide()
	if _state_t >= float(data["windup"]):
		if to_t.length() < float(data["hit_reach"]):
			target.take_damage(float(data["dmg"]), global_position)
		state = State.RECOVER
		_state_t = 0.0
		_attack_cd = float(data["cooldown"])

func _recover(dt: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, clampf(dt * 10.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, 0.0, clampf(dt * 10.0, 0.0, 1.0))
	_apply_push_and_gravity(dt)
	move_and_slide()
	if _state_t >= 0.5:
		state = State.CHASE
		_state_t = 0.0

func _dying(dt: float) -> void:
	rotation.y = lerp_angle(rotation.y, _target_yaw, clampf(dt * 16.0, 0.0, 1.0))
	velocity = Vector3(_slide.x, velocity.y - GRAVITY * dt, _slide.z)
	if is_on_floor():
		velocity.y = -0.5
	move_and_slide()
	_slide *= exp(-4.5 * dt)
	if _state_t >= 1.4:
		state = State.DEAD
		_dead_t = 0.0

func _apply_push_and_gravity(dt: float) -> void:
	if _push_v > 0.02:
		velocity.x += _push_dir.x * _push_v
		velocity.z += _push_dir.z * _push_v
		_push_v *= exp(-7.0 * dt)
	if not is_on_floor():
		velocity.y -= GRAVITY * dt
	else:
		velocity.y = -0.5

func _face(dir: Vector3, dt: float, rate: float) -> void:
	if dir.length() < 0.01:
		return
	var yaw := atan2(dir.x, dir.z) + PI        # «вперёд» зомби = -Z
	rotation.y = lerp_angle(rotation.y, yaw, clampf(dt * rate, 0.0, 1.0))
