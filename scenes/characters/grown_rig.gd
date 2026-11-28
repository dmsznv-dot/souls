extends Node3D
## The Grown-Together: several bodies grown into one. A main torso hunched on two thick legs
## carries the weight; a second torso grows out of its right shoulder, a third out of its back.
## Each body has its own arms with their own rhythm. Built from low-poly frusta in code; posed
## by key frames on the combat clock (the windup ends at 0.44, the cutting window runs to
## 0.66), so the limb that strikes on screen is the one that can hit: blade_segment() returns
## that limb's forearm and hand.
##
## The interface the body controller and the combatant use: apply_motion, track_velocity,
## guard_up, absorb, blade_segment, tint; wake() raises it from its pile by the fountain.

const Props = preload("res://scenes/forest/forest_props.gd")

const SKIN := Color(0.36, 0.33, 0.3)
const DARK := Color(0.2, 0.18, 0.17)
const WOUND := Color(0.32, 0.12, 0.1)

## Limbs: name -> [shoulder (local), upper length, forearm length, thickness].
const LIMBS := {
	&"main_r": [Vector3(0.95, 2.75, -0.2), 1.15, 1.35, 0.22],
	&"main_l": [Vector3(-0.95, 2.75, -0.2), 1.0, 1.15, 0.2],
	&"side": [Vector3(1.75, 3.15, 0.15), 0.9, 1.05, 0.16],
	&"back_r": [Vector3(0.35, 3.75, 0.95), 0.75, 0.85, 0.12],
	&"back_l": [Vector3(-0.55, 3.7, 0.95), 0.75, 0.85, 0.12],
}
## Rest: [shoulder euler (pitch, yaw, roll) in degrees, elbow bend in degrees].
const REST := {
	&"main_r": [Vector3(18, -12, 0), 25.0], &"main_l": [Vector3(15, 10, 0), 20.0],
	&"side": [Vector3(35, -40, 0), 40.0], &"back_r": [Vector3(150, -30, 0), 40.0], &"back_l": [Vector3(150, 30, 0), 40.0],
}
## Poses per clip: [phase, {limb: [euler, elbow]}], limbs not named keep their rest pose.
const POSES := {
	# Low side swing: the outer hand touches the cobbles, then sweeps across; it rests on the
	# stone after.
	&"grown_sweep": [
		[0.0, {}],
		[0.3, {&"main_r": [Vector3(70, -105, 0), 15.0]}],
		[0.44, {&"main_r": [Vector3(78, -100, 0), 8.0]}],
		[0.55, {&"main_r": [Vector3(80, -10, 0), 6.0]}],
		[0.66, {&"main_r": [Vector3(76, 70, 0), 10.0]}],
		[0.85, {&"main_r": [Vector3(62, 55, 0), 20.0]}],
		[1.0, {}],
	],
	# First of two: the main torso shifts its weight and chops down with its right.
	&"grown_double_a": [
		[0.0, {}],
		[0.35, {&"main_r": [Vector3(200, -10, 0), 40.0], &"side": [Vector3(60, -90, 0), 60.0]}],
		[0.44, {&"main_r": [Vector3(205, -8, 0), 35.0], &"side": [Vector3(65, -100, 0), 60.0]}],
		[0.55, {&"main_r": [Vector3(110, -6, 0), 10.0], &"side": [Vector3(70, -110, 0), 60.0]}],
		[0.66, {&"main_r": [Vector3(70, -4, 0), 10.0], &"side": [Vector3(72, -115, 0), 60.0]}],
		[1.0, {&"main_r": [Vector3(60, -6, 0), 15.0], &"side": [Vector3(70, -115, 0), 55.0]}],
	],
	# Second: the shoulder body, already drawn back, hooks across.
	&"grown_double_b": [
		[0.0, {&"main_r": [Vector3(60, -6, 0), 15.0], &"side": [Vector3(70, -115, 0), 55.0]}],
		[0.44, {&"main_r": [Vector3(50, -6, 0), 20.0], &"side": [Vector3(88, -125, 0), 30.0]}],
		[0.55, {&"side": [Vector3(92, -40, 0), 10.0]}],
		[0.66, {&"side": [Vector3(88, 40, 0), 12.0]}],
		[1.0, {}],
	],
	# Ground slam: both upper arms rise, the body crouches, every hand comes down at once.
	&"grown_slam": [
		[0.0, {}],
		[0.38, {&"main_r": [Vector3(195, -15, 0), 30.0], &"main_l": [Vector3(195, 15, 0), 30.0],
				&"back_r": [Vector3(185, -10, 0), 20.0], &"back_l": [Vector3(185, 10, 0), 20.0]}],
		[0.44, {&"main_r": [Vector3(200, -15, 0), 25.0], &"main_l": [Vector3(200, 15, 0), 25.0],
				&"back_r": [Vector3(190, -10, 0), 20.0], &"back_l": [Vector3(190, 10, 0), 20.0]}],
		[0.55, {&"main_r": [Vector3(95, -10, 0), 0.0], &"main_l": [Vector3(95, 10, 0), 0.0],
				&"back_r": [Vector3(120, -10, 0), 20.0], &"back_l": [Vector3(120, 10, 0), 20.0]}],
		[0.66, {&"main_r": [Vector3(55, -10, 0), 0.0], &"main_l": [Vector3(55, 10, 0), 0.0]}],
		[0.9, {&"main_r": [Vector3(50, -12, 0), 10.0], &"main_l": [Vector3(50, 12, 0), 10.0]}],
		[1.0, {}],
	],
	# The turn (second phase): the back arms open first, the right arm swings out wide and the
	# body turns through the cut.
	&"grown_spin": [
		[0.0, {}],
		[0.3, {&"back_r": [Vector3(100, -80, 0), 10.0], &"back_l": [Vector3(100, 80, 0), 10.0]}],
		[0.44, {&"main_r": [Vector3(88, -95, 0), 5.0], &"main_l": [Vector3(80, 70, 0), 10.0],
				&"back_r": [Vector3(95, -90, 0), 5.0], &"back_l": [Vector3(95, 90, 0), 5.0]}],
		[0.66, {&"main_r": [Vector3(88, -95, 0), 5.0], &"main_l": [Vector3(80, 70, 0), 10.0],
				&"back_r": [Vector3(95, -90, 0), 5.0], &"back_l": [Vector3(95, 90, 0), 5.0]}],
		[1.0, {}],
	],
	# The long step (second phase): the main torso throws itself forward behind its left.
	&"grown_step": [
		[0.0, {}],
		[0.38, {&"main_l": [Vector3(20, 30, 0), 80.0], &"main_r": [Vector3(40, -30, 0), 30.0]}],
		[0.44, {&"main_l": [Vector3(15, 35, 0), 85.0]}],
		[0.55, {&"main_l": [Vector3(96, 5, 0), 0.0]}],
		[0.66, {&"main_l": [Vector3(92, 0, 0), 0.0]}],
		[1.0, {}],
	],
	# The torsos change their stance (second phase).
	&"boss_phase": [
		[0.0, {}],
		[0.5, {&"back_r": [Vector3(170, -70, 0), 0.0], &"back_l": [Vector3(170, 70, 0), 0.0], &"side": [Vector3(120, -80, 0), 30.0]}],
		[1.0, {&"back_r": [Vector3(120, -60, 0), 20.0], &"back_l": [Vector3(120, 60, 0), 20.0], &"side": [Vector3(50, -60, 0), 40.0]}],
	],
}
## Which limb strikes in each clip.
const STRIKER := {&"grown_sweep": &"main_r", &"grown_double_a": &"main_r", &"grown_double_b": &"side",
		&"grown_slam": &"main_r", &"grown_spin": &"main_r", &"grown_step": &"main_l"}

var guard_up := true
var weapon = null
var _limbs: Dictionary = {}
var _clip: StringName = &"locomotion"
var _phase := 0.0
var _stride := 0.0
var _dip := 0.0
var _legs: Array[Node3D] = []
var _body: Node3D
var _materials: Array[StandardMaterial3D] = []
## 0 lying in its pile by the fountain, 1 risen.
var risen := 1.0
var _rise_target := 1.0
var _second_stance := 0.0


func _ready() -> void:
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_build()


func _build() -> void:
	var material := Props.vertex_material(0.85)
	_materials.append(material)
	# Legs: thick columns that step.
	for side: float in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(side * 0.6, 1.45, 0.1)
		_body.add_child(hip)
		_legs.append(hip)
		_mesh(hip, func(tool: SurfaceTool) -> void:
			Props.frustum(tool, Vector3(0, -1.45, 0), 0.32, 0.38, 1.45, 7, DARK, SKIN.darkened(0.1)), material)
	# The main torso, hunched forward, a lump of a head; the second torso out of the right
	# shoulder; the third out of the back, leaning away.
	_mesh(_body, func(tool: SurfaceTool) -> void:
		Props.frustum(tool, Vector3(0, 1.35, 0.1), 0.75, 0.95, 1.6, 9, SKIN.darkened(0.15), SKIN, 0.0, Vector3(0, 0, -0.45))
		Props.blob(tool, Vector3(0, 3.0, -0.35), 0.55, Vector3(1.6, 0.9, 1.3), SKIN, SKIN.darkened(0.3), _rng(3))
		Props.blob(tool, Vector3(0.05, 3.35, -0.75), 0.32, Vector3(1.0, 1.1, 1.0), SKIN.lightened(0.05), DARK, _rng(4))
		Props.frustum(tool, Vector3(1.05, 2.6, 0.0), 0.38, 0.3, 0.8, 7, SKIN.darkened(0.1), SKIN, 0.3, Vector3(0.55, 0, 0.1))
		Props.blob(tool, Vector3(1.85, 3.55, 0.15), 0.28, Vector3(1.0, 1.2, 1.0), SKIN, DARK, _rng(5))
		Props.frustum(tool, Vector3(-0.1, 2.5, 0.55), 0.42, 0.32, 1.1, 7, SKIN.darkened(0.12), SKIN, 0.6, Vector3(-0.15, 0, 0.45))
		Props.blob(tool, Vector3(-0.25, 4.05, 1.05), 0.27, Vector3(1.0, 1.1, 1.0), SKIN, DARK, _rng(6))
		# Wounds where the bodies meet.
		Props.blob(tool, Vector3(0.75, 2.85, -0.1), 0.2, Vector3(1.2, 0.6, 0.8), WOUND, WOUND.darkened(0.4), _rng(7))
		Props.blob(tool, Vector3(-0.05, 2.65, 0.6), 0.18, Vector3(1.2, 0.6, 0.8), WOUND, WOUND.darkened(0.4), _rng(8)), material)
	for name: StringName in LIMBS:
		_limbs[name] = _limb(name, material)
	_pose({})


func _rng(seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng


func _mesh(parent: Node3D, draw: Callable, material: Material) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	draw.call(tool)
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = material
	parent.add_child(view)
	return view


## A limb: a shoulder pivot with the upper arm hanging down it, an elbow pivot at its end with
## the forearm and a big hand.
func _limb(name: StringName, material: Material) -> Dictionary:
	var spec: Array = LIMBS[name]
	var shoulder := Node3D.new()
	shoulder.name = "Shoulder_%s" % name
	shoulder.position = spec[0]
	_body.add_child(shoulder)
	var upper: float = spec[1]
	var lower: float = spec[2]
	var thick: float = spec[3]
	_mesh(shoulder, func(tool: SurfaceTool) -> void:
		Props.frustum(tool, Vector3(0, -upper, 0), thick * 0.85, thick, upper, 6, SKIN.darkened(0.1), SKIN), material)
	var elbow := Node3D.new()
	elbow.position = Vector3(0, -upper, 0)
	shoulder.add_child(elbow)
	_mesh(elbow, func(tool: SurfaceTool) -> void:
		Props.frustum(tool, Vector3(0, -lower, 0), thick * 0.7, thick * 0.85, lower, 6, DARK, SKIN.darkened(0.1))
		Props.blob(tool, Vector3(0, -lower - thick * 0.6, 0), thick * 1.5, Vector3(1.0, 1.3, 0.8), SKIN.darkened(0.05), DARK, _rng(name.length()))
		, material)
	return {shoulder = shoulder, elbow = elbow, lower = lower, thick = thick}


func _pose(keys: Dictionary) -> void:
	for name: StringName in _limbs:
		var limb: Dictionary = _limbs[name]
		var pose: Array = keys.get(name, REST[name])
		var euler: Vector3 = pose[0]
		var basis := Basis.from_euler(Vector3(deg_to_rad(euler.x), deg_to_rad(euler.y), deg_to_rad(euler.z)))
		(limb.shoulder as Node3D).basis = basis
		(limb.elbow as Node3D).rotation = Vector3(deg_to_rad(pose[1]), 0, 0)


func _sample(clip: StringName, phase: float) -> Dictionary:
	var keys: Array = POSES.get(clip, [])
	if keys.is_empty():
		return {}
	var i := 0
	while i < keys.size() - 2 and phase > keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	var t := clampf((phase - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var out := {}
	for name: StringName in _limbs:
		var from: Array = (a[1] as Dictionary).get(name, REST[name])
		var to: Array = (b[1] as Dictionary).get(name, REST[name])
		out[name] = [(from[0] as Vector3).lerp(to[0], t), lerpf(from[1], to[1], t)]
	return out


## Called every physics step by the body controller.
func apply_motion(clip: StringName, phase: float, local_motion: Vector2, delta: float) -> void:
	_clip = clip
	_phase = phase
	var speed := local_motion.length()
	_stride = fposmod(_stride + delta * (0.9 + 1.4 * speed), 1.0)
	risen = move_toward(risen, _rise_target, delta / 1.6)
	var keys := _sample(clip, phase)
	if clip == &"locomotion" or keys.is_empty():
		keys = {}
		# A heavy, swaying walk; the arms drag.
		var swing := sin(_stride * TAU) * 0.6 * speed
		keys[&"main_r"] = [Vector3(18 + 20 * swing, -12, 0), 25.0]
		keys[&"main_l"] = [Vector3(15 - 20 * swing, 10, 0), 20.0]
		if _second_stance > 0.0:
			keys[&"back_r"] = [Vector3(120, -60, 0), 20.0]
			keys[&"back_l"] = [Vector3(120, 60, 0), 20.0]
	if clip == &"boss_phase" and phase > 0.5:
		_second_stance = 1.0
	_pose(keys)
	for i in _legs.size():
		var side := 1.0 if i == 0 else -1.0
		_legs[i].rotation.x = sin((_stride + 0.5 * i) * TAU) * 0.35 * speed * side
	# Crouch into the slam, lean into the step, settle from a landing; lie in the pile before
	# it wakes; collapse when it dies.
	var crouch := 0.0
	if clip == &"grown_slam":
		crouch = sin(clampf(phase / 0.66, 0.0, 1.0) * PI) * 0.35
	_dip = move_toward(_dip, 0.0, delta * 2.0)
	var lean := 0.0
	if clip == &"grown_step" and phase > 0.4 and phase < 0.75:
		lean = 0.35
	_body.position.y = -crouch - _dip * 0.3 + sin(_stride * TAU * 2.0) * 0.04 * speed - (1.0 - risen) * 1.3
	_body.rotation.x = -lean - (1.0 - risen) * 0.6
	if clip == &"dead":
		_body.rotation.x = -clampf(phase * 1.6, 0.0, 1.0) * 1.3
		_body.position.y = -clampf(phase * 1.6, 0.0, 1.0) * 1.2


func track_velocity(_velocity: Vector3, _delta: float, _busy: bool) -> void:
	pass


func absorb(strength: float) -> void:
	_dip = maxf(_dip, clampf(strength, 0.0, 1.0))


## Lying in its pile until the fight starts; wake() raises it over about 1.6 s.
func lie_down() -> void:
	risen = 0.0
	_rise_target = 0.0


func wake() -> void:
	_rise_target = 1.0


## The striking limb's forearm and hand, a little past the hand (the knuckles and claws).
func blade_segment() -> PackedVector3Array:
	var name: StringName = STRIKER.get(_clip, &"")
	if name == &"" or not _limbs.has(name):
		return PackedVector3Array()
	var limb: Dictionary = _limbs[name]
	var elbow: Node3D = limb.elbow
	var base := elbow.global_position
	var tip := elbow.global_transform * Vector3(0, -limb.lower - limb.thick * 2.2, 0)
	return PackedVector3Array([base, tip])


func tint(color: Color, amount: float) -> void:
	for material in _materials:
		material.albedo_color = Color.WHITE.lerp(color * 2.0, amount)
