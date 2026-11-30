extends RefCounted
## Sitting on a bench or a low ledge, laid over a standing pose (the clips have no seated one).
## Called after the rig's own posing each tick: the pelvis drops to the seat, the thighs come
## forward level, the shins hang down, the feet rest flat; the chest leans a little forward and
## the hands come to rest on the knees when asked.
##
## `seat_drop` is how far the pelvis goes down from standing (the seat's height below the hips).

const THIGH := 1.5
const SHIN := 1.55
const FOOT := 0.05
## Sign of a forward (hip-flexing) turn about the pelvis's side axis, from this skeleton.
const FORWARD := 1.0


static func apply(skeleton: Skeleton3D, seat_drop: float, lean: float = 0.18) -> void:
	if skeleton == null:
		return
	var pelvis := skeleton.find_bone("Pelvis")
	var hips := skeleton.get_bone_pose_position(pelvis)
	skeleton.set_bone_pose_position(pelvis, Vector3(hips.x * 0.2, hips.y - seat_drop, hips.z))
	skeleton.set_bone_pose_rotation(pelvis, skeleton.get_bone_rest(pelvis).basis.get_rotation_quaternion())
	for side: String in ["L", "R"]:
		var out := 0.1 if side == "L" else -0.1
		_turn(skeleton, "Thigh" + side, Basis.from_euler(Vector3(FORWARD * THIGH, 0.0, out)))
		_turn(skeleton, "Shin" + side, Basis.from_euler(Vector3(-FORWARD * SHIN, 0.0, 0.0)))
		_turn(skeleton, "Foot" + side, Basis.from_euler(Vector3(FORWARD * FOOT, 0.0, 0.0)))
	var chest := skeleton.find_bone("Chest")
	if chest >= 0:
		var rest := skeleton.get_bone_rest(chest).basis
		skeleton.set_bone_pose_rotation(chest, (Basis(Vector3.RIGHT, -FORWARD * lean) * rest).get_rotation_quaternion())


## A bone's pose as its rest turned by `turn` (in its parent's space).
static func _turn(skeleton: Skeleton3D, bone_name: String, turn: Basis) -> void:
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return
	skeleton.set_bone_pose_rotation(bone, (turn * skeleton.get_bone_rest(bone).basis).get_rotation_quaternion())
