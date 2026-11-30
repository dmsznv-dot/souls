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


## Sitting on the ground, knees up, laid over a standing pose: the pelvis comes down to the
## floor, the thighs rise forward a little above level, the shins run forward and down to the
## ground, the feet rest flat; the back rounds over the knees and the forearms lie on them.
## `seat_drop` is how far the pelvis goes down (in the skeleton's units) to sit on the floor.
static func apply_floor(skeleton: Skeleton3D, seat_drop: float, slump: float = 0.3) -> void:
	if skeleton == null:
		return
	var pelvis := skeleton.find_bone("Pelvis")
	var hips := skeleton.get_bone_pose_position(pelvis)
	skeleton.set_bone_pose_position(pelvis, Vector3(hips.x * 0.2, hips.y - seat_drop, hips.z))
	skeleton.set_bone_pose_rotation(pelvis, skeleton.get_bone_rest(pelvis).basis.get_rotation_quaternion())
	const KNEE_UP := 2.0
	const SHIN_DOWN := 0.95
	for side: String in ["L", "R"]:
		var out := 0.16 if side == "L" else -0.16
		_turn(skeleton, "Thigh" + side, Basis.from_euler(Vector3(FORWARD * KNEE_UP, 0.0, out)))
		_turn(skeleton, "Shin" + side, Basis.from_euler(Vector3(FORWARD * (SHIN_DOWN - KNEE_UP), 0.0, 0.0)))
		_turn(skeleton, "Foot" + side, Basis.from_euler(Vector3(-FORWARD * SHIN_DOWN, 0.0, 0.0)))
		# Forearms on the knees: the upper arm reaches forward and down, the elbow bends.
		_turn(skeleton, "Arm" + side, Basis.from_euler(Vector3(FORWARD * 0.75, 0.0, out * 0.6)))
		_turn(skeleton, "Elbow" + side, Basis.from_euler(Vector3(FORWARD * 0.85, 0.0, 0.0)))
	var chest := skeleton.find_bone("Chest")
	if chest >= 0:
		var rest := skeleton.get_bone_rest(chest).basis
		skeleton.set_bone_pose_rotation(chest, (Basis(Vector3.RIGHT, -FORWARD * slump) * rest).get_rotation_quaternion())
