extends Node3D
## The Grown-Together: several dead bodies grown into one. The main body is a husk half again
## as tall as a man. Smaller bodies hang from the shoulders, back and hip. The core carries
## the mass and most blows. The shoulder takes the second rake of the double blow.
##
## Combat sweeps only the claws of the leading limb. Other bodies hang back and follow the
## core's movement with a short delay.

const Props = preload("res://scenes/forest/forest_props.gd")
const DUELIST = preload("res://scenes/characters/duelist_rig.tscn")
const POSES = preload("res://scenes/characters/duelist_poses.gd")
const CLAWS = preload("res://scenes/combat/weapons/husk_claws.tres")
const BodyMesh = preload("res://scenes/characters/grown_body_mesh.gd")

const CORE_SCALE := 1.7
const SKIN := Color(0.34, 0.33, 0.29)
const WOUND := Color(0.34, 0.1, 0.08)
## [Core clip, leading right claws]. Keep the source fixed across windup, cut and recovery
## so consecutive physics samples never sweep from one hand to another.
const MOVES := {
	&"grown_sweep": [&"melee_hook", &"core"],
	&"grown_double_a": [&"zombie_scratch", &"core"],
	&"grown_double_b": [&"punch_cross", &"shoulder"],
	&"grown_slam": [&"slam", &"core"],
	&"grown_spin": [&"melee_hook", &"core"],
	&"grown_step": [&"zombie_scratch", &"core"],
}
## [Mount joint, offset, Euler degrees, scale, visible legs, delay in seconds, sway amplitude].
## Graft roots sit nested inside the unified deformable torso/collar mass (no daylight gaps).
const GRAFTS := {
	&"shoulder": [&"Chest", Vector3(0.24, 0.15, 0.0), Vector3(0, -25, -52), 0.72, false, 0.10, 0.18],
	&"left": [&"Chest", Vector3(-0.22, 0.08, -0.04), Vector3(-15, 30, 48), 0.60, false, 0.13, 0.15],
	&"back": [&"Chest", Vector3(0.0, 0.08, 0.15), Vector3(-35, 180, 0), 0.66, false, 0.16, 0.12],
	&"hip": [&"Pelvis", Vector3(-0.18, -0.02, 0.07), Vector3(20, 40, 98), 0.55, true, 0.18, 0.10],
}

var guard_up := true
var weapon = CLAWS
var core: Node3D
var body_mass: MeshInstance3D
var _grafts: Dictionary = {}
var _materials: Array[StandardMaterial3D] = []
var _mass_clock := 0.0
## Pitch, twist, bank and their timestamp in physics time.
var _mass_history: Array[Vector4] = []
var _clip: StringName = &"locomotion"
var _contact: StringName = &""
## 0 lying in its pile by the fountain, 1 risen.
var risen := 1.0
var _rise_target := 1.0
var _second_stance := 0.0


func _ready() -> void:
	core = _husk(CORE_SCALE)
	core.name = "Core"
	add_child(core)
	# Replace the core's thin individual torso/pelvis/rag parts with one unified, bone-weighted
	# deformable mass while preserving core's two load-bearing legs, head, and leading arm.
	for part in core.find_children("*", "MeshInstance3D", true, false):
		var pname := String(part.name)
		if pname in ["Hips", "Rags", "Torso"] or pname.begins_with("Tatter") or pname.begins_with("Crack"):
			(part as Node3D).visible = false
	var core_sk: Skeleton3D = core.get("skeleton")
	var mats := BodyMesh.build_materials()
	_materials.append(mats["flesh"])
	_materials.append(mats["seam"])
	body_mass = MeshInstance3D.new()
	body_mass.name = "GrownMass"
	body_mass.mesh = BodyMesh.build_mesh(mats)
	body_mass.skin = core_sk.create_skin_from_rest_transforms()
	core_sk.add_child(body_mass)
	body_mass.skeleton = NodePath("..")
	for name: StringName in GRAFTS:
		var spec: Array = GRAFTS[name]
		var joint := core_sk.get_node(String(spec[0])) as Node3D
		var graft := _husk(spec[3])
		graft.name = "Graft_%s" % name
		graft.set("plant_enabled", false)
		joint.add_child(graft)
		graft.position = spec[1]
		graft.rotation_degrees = spec[2]
		for part in graft.find_children("*", "MeshInstance3D", true, false):
			var pname := String(part.name)
			var hide_lower: bool = (not spec[4]) and pname in ["Thigh", "Shin", "Foot", "Hips", "Rags"]
			var hide_hip_upper: bool = spec[4] and not (pname in ["Thigh", "Shin", "Foot", "Hips"])
			if hide_lower or hide_hip_upper or pname.begins_with("Tatter") or pname.begins_with("Crack"):
				(part as Node3D).visible = false
		_grafts[name] = graft
		graft.reset_motion()
		graft.apply_motion(&"graft_rest", 0.0, Vector2.ZERO, 0.0)
	# Grey, soot-darkened dead flesh: the bodies read as one heavy mass under the braziers.
	core.tint(Color(0.1, 0.095, 0.09), 0.55)


## The core's head watches the hero (set each step by the body controller).
var look_target: Vector3 = Vector3.INF:
	set(value):
		look_target = value
		if core != null:
			core.look_target = value


func _husk(size: float) -> Node3D:
	var rig := DUELIST.instantiate()
	rig.set("creature", 1)
	rig.set("body_style", 2)
	rig.set("weapon", CLAWS)
	rig.scale = Vector3.ONE * size
	return rig


## Swollen flesh where a body grows out of another, with an open wound.
func _flesh(joint: Node3D, at: Vector3, size: float) -> void:
	var material := Props.vertex_material(0.9)
	_materials.append(material)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 100.0) + 7
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	Props.blob(tool, at, 0.09 * size / 0.7, Vector3(1.2, 0.8, 1.0), SKIN, SKIN.darkened(0.35), rng)
	Props.blob(tool, at + Vector3(0.02, 0.03, -0.05) * size, 0.045 * size / 0.7, Vector3(1.4, 0.5, 0.6), WOUND, WOUND.darkened(0.4), rng)
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.name = "Flesh"
	view.mesh = tool.commit()
	view.material_override = material
	joint.add_child(view)


## Called every physics step by the body controller.
func apply_motion(clip: StringName, phase: float, local_motion: Vector2, delta: float) -> void:
	if core == null:
		return
	if clip == &"boss_phase":
		_second_stance = smoothstep(0.45, 1.0, phase)
	elif _clip == &"boss_phase":
		_second_stance = 1.0
	_clip = clip
	risen = move_toward(risen, _rise_target, delta / 1.6)
	core.set("guard_up", guard_up)
	core.set("wide_stance", 0.65 * _second_stance)
	var move: Array = MOVES.get(clip, [])
	_contact = move[1] if risen >= 1.0 and not move.is_empty() else &""
	core.set("show_strike_trail", _contact == &"core")
	if risen < 1.0 and clip != &"dead":
		core.apply_motion(&"knockdown", 0.5 if risen <= 0.0 else 0.72 + 0.28 * risen, Vector2.ZERO, delta)
	else:
		var core_clip: StringName = move[0] if not move.is_empty() else (&"stagger" if clip == &"boss_phase" else clip)
		core.apply_motion(core_clip, phase, local_motion, delta)
	var reach := smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.75, 1.0, phase))
	if _contact == &"shoulder":
		# The core twists into the graft's rake and closes its own hands.
		_fold_arms(core.skeleton, reach, false)
	var gain := (1.0 + 0.2 * _second_stance) * risen
	if risen > 0.0 and clip != &"dead" and delta > 0.0:
		_record_mass(core.skeleton, local_motion, delta)
	for name: StringName in _grafts:
		var graft: Node3D = _grafts[name]
		var spec: Array = GRAFTS[name]
		var mount: Vector3 = spec[2]
		if clip == &"dead":
			graft.rotation_degrees = mount
			graft.apply_motion(&"dead", phase, Vector2.ZERO, delta)
		elif name == _contact:
			graft.rotation_degrees = mount + Vector3(0, 24, 0) * reach
			graft.apply_motion(&"melee_hook", clampf(phase - 0.03, 0.0, 1.0), Vector2.ZERO, delta)
			_fold_arms(graft.skeleton, 1.0, true)
		else:
			graft.rotation = mount * (PI / 180.0) + _delayed_mass(spec[5]) * float(spec[6]) * gain
			if graft.last_clip != &"graft_rest" or graft.blend_remaining > 0.0:
				graft.apply_motion(&"graft_rest", 0.0, Vector2.ZERO, delta)


func _fold_arms(skeleton: Skeleton3D, weight: float, left_only: bool) -> void:
	for name: String in POSES.GRAFT_ARMS:
		if left_only and name.ends_with("R"):
			continue
		var bone := skeleton.find_bone(name)
		var angles: Vector3 = POSES.GRAFT_ARMS[name]
		var folded := Quaternion.from_euler(angles * (PI / 180.0))
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(folded, weight))


func _record_mass(skeleton: Skeleton3D, motion: Vector2, delta: float) -> void:
	# The chest carries the current lean and twist. The velocity keeps the grafts trailing
	# through a lunge or a stop, even when the main body's attack clip takes over the lean.
	var tilt := skeleton.get_bone_pose_rotation(skeleton.find_bone("Chest")).get_euler()
	var mass := (tilt + Vector3(-motion.y * 0.24, 0.0, motion.x * 0.22)).limit_length(1.0)
	_mass_clock += delta
	_mass_history.append(Vector4(mass.x, mass.y, mass.z, _mass_clock))
	while _mass_history.size() > 1 and _mass_history[1].w <= _mass_clock - 0.2:
		_mass_history.pop_front()


func _delayed_mass(delay: float) -> Vector3:
	var at := _mass_clock - delay
	if _mass_history.is_empty() or at < _mass_history[0].w:
		return Vector3.ZERO
	for i in range(1, _mass_history.size()):
		var next := _mass_history[i]
		if at <= next.w:
			var previous := _mass_history[i - 1]
			var blend := previous.lerp(next, inverse_lerp(previous.w, next.w, at))
			return Vector3(blend.x, blend.y, blend.z)
	return Vector3.ZERO


## World scale of the core body, whose legs carry the whole.
func gait_scale() -> float:
	return maxf(absf(core.global_basis.get_scale().z), 0.1) if core != null else 1.0


func track_velocity(velocity: Vector3, delta: float, busy: bool) -> void:
	if core != null and _rise_target > 0.0:
		core.track_velocity(velocity, delta, busy)


func absorb(strength: float) -> void:
	if core != null:
		core.absorb(strength)


func react(outcome: StringName, away: Vector3, weight: float) -> void:
	if core != null and risen >= 1.0 and _contact.is_empty():
		core.react(outcome, away, weight)


func set_weapon(_next) -> void:
	pass


## Lying in its pile until the fight starts; wake() raises it over about 1.6 s.
func lie_down() -> void:
	risen = 0.0
	_rise_target = 0.0
	_clip = &"locomotion"
	_second_stance = 0.0
	_contact = &""
	_mass_clock = 0.0
	_mass_history.clear()
	look_target = Vector3.INF
	if core != null:
		core.reset_motion()
		for graft: Node3D in _grafts.values():
			graft.reset_motion()
		apply_motion(&"locomotion", 0.0, Vector2.ZERO, 0.0)


func wake() -> void:
	_rise_target = 1.0


func contact_source() -> StringName:
	return _contact


## The selected right claws, on the pose set this physics tick.
func blade_segment() -> PackedVector3Array:
	if _contact.is_empty() or core == null or not core.is_inside_tree():
		return PackedVector3Array()
	if _contact == &"core":
		return core.blade_segment()
	var graft: Node3D = _grafts[_contact]
	var blade: PackedVector3Array = graft.blade_segment()
	if blade.size() != 2:
		return blade
	# The mount's BoneAttachment updates after posing. Compose the current parent bone
	# transform directly so the segment cannot lag the visible claws by a physics tick.
	var skeleton: Skeleton3D = core.skeleton
	var joint := skeleton.find_bone(GRAFTS[_contact][0])
	var posed := skeleton.global_transform * skeleton.get_bone_global_pose(joint) * graft.transform
	var to_posed := posed * graft.global_transform.affine_inverse()
	return PackedVector3Array([to_posed * blade[0], to_posed * blade[1]])


func motion_debug_line() -> String:
	return core.motion_debug_line() if core != null else ""


func tint(color: Color, amount: float) -> void:
	if core != null:
		core.tint(color, amount)
	for material in _materials:
		material.albedo_color = Color.WHITE.lerp(color * 2.0, amount)
