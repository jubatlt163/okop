class_name ZombiePose
extends SkeletonModifier3D
## Процедурная поза поверх анимации: отдача от попадания (корпус и голова откидываются назад).
## SkeletonModifier3D выполняется после AnimationPlayer, поэтому клип не затирает эффект.

var hit_k := 0.0
var hit_side := 0.0
var _ids := {}

func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["Spine", "Spine1", "Spine2", "Neck", "Head"]:
		_ids[n] = sk.find_bone("mixamorig_" + n)

func _rot(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i: int = _ids.get(bone, -1)
	if i < 0:
		return
	sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i) * Quaternion(axis, angle))

func _process_modification() -> void:
	if hit_k <= 0.004:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	_rot(sk, "Spine", Vector3.RIGHT, -0.10 * hit_k)
	_rot(sk, "Spine1", Vector3.RIGHT, -0.14 * hit_k)
	_rot(sk, "Spine2", Vector3.RIGHT, -0.16 * hit_k)
	_rot(sk, "Neck", Vector3.RIGHT, -0.12 * hit_k)
	_rot(sk, "Head", Vector3.RIGHT, -0.22 * hit_k)
	_rot(sk, "Spine1", Vector3.UP, 0.18 * hit_k * hit_side)
	_rot(sk, "Head", Vector3.BACK, 0.15 * hit_k * hit_side)
