extends Node3D

@export_range(0.001, 0.015, 0.0001) var mouse_sensitivity: float = 0.0035
## Right stick: 160 deg/s. Mouse deltas are used as they come, never scaled by delta.
@export_range(0.5, 6.0, 0.01, "suffix:rad/s") var stick_speed: float = 2.79
@export_range(0.5, 10.0, 0.1, "suffix:m/s") var camera_return_speed: float = 4.0
## Acquire a target within this range; keep it until it passes hold_range.
@export_range(1.0, 50.0, 0.5, "suffix:m") var lock_range: float = 18.0
@export_range(1.0, 50.0, 0.5, "suffix:m") var hold_range: float = 21.0
## Candidates must lie within this yaw of the camera's centre.
@export_range(10.0, 90.0, 1.0, "degrees") var lock_yaw_limit: float = 55.0
@export_range(0.05, 1.0, 0.01, "suffix:s") var occlusion_grace_time: float = 0.35
@export_range(-0.4, 0.4, 0.01, "suffix:rad") var lock_yaw_offset: float = 0.0
@export_flags_3d_physics var sight_collision_mask: int = 1
## How quickly the rig catches up with the body. Lower values trail more and read as weight.
@export_range(1.0, 40.0, 0.5) var follow_rate: float = 16.0
@export_range(1.0, 40.0, 0.5) var vertical_follow_rate: float = 8.0
## Player setting, 0..1. Scales screen shake.
@export_range(0.0, 1.0, 0.05) var shake_strength: float = 1.0

var lock_target: Marker3D

var _mouse_motion: Vector2
var _using_mouse: bool = true
var _lock_requested: bool
var _switch_cooldown: float
var _stick_centered := true
## A wheel notch steps the lock once; the next notch counts after this long.
const WHEEL_COOLDOWN := 0.12
var _occlusion_time: float
var _camera_distance: float
var _anchor_offset: Vector3
var _follow: Vector3
var trauma: float
var _shake_clock: float
var _base_fov: float

@onready var _pitch: Node3D = $Pitch
@onready var _arm: SpringArm3D = $Pitch/SpringArm
@onready var _arm_end: Node3D = $Pitch/SpringArm/ArmEnd
@onready var _camera: Camera3D = $Pitch/SpringArm/ArmEnd/Camera
@onready var _lock_marker: Label3D = $"../LockMarker"


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_camera_distance = _arm.spring_length
	preload("res://scenes/ui/screen_prompt.gd").adopt(_lock_marker, 30, 40.0)
	_base_fov = _camera.fov
	_anchor_offset = position
	top_level = true
	_follow = get_parent().global_position + _anchor_offset
	global_position = _follow


## After a teleport: jump straight to the body instead of gliding there.
func snap() -> void:
	_follow = get_parent().global_position + _anchor_offset
	global_position = _follow
	reset_physics_interpolation()


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"release_cursor"):
		_using_mouse = false
		_mouse_motion = Vector2.ZERO
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif (not _using_mouse and event is InputEventMouseButton
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		_using_mouse = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"lock_on") and (_using_mouse or event is InputEventJoypadButton):
		_lock_requested = true
	elif event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# The wheel steps the lock: up to the next foe on the right, down to the left.
		if is_instance_valid(lock_target) and _switch_cooldown == 0.0:
			switch_target(1.0 if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			_switch_cooldown = WHEEL_COOLDOWN
		get_viewport().set_input_as_handled()
	elif _using_mouse and event is InputEventMouseMotion:
		_mouse_motion += event.screen_relative


func update_orbit(delta: float) -> void:
	# Trail the body slightly: snappy in the plane, softer vertically so jumps and steps breathe.
	var goal: Vector3 = get_parent().global_position + _anchor_offset
	if _follow.distance_squared_to(goal) > 16.0:
		_follow = goal
		global_position = goal
		reset_physics_interpolation()
	var plane := 1.0 - exp(-follow_rate * delta)
	_follow.x = lerpf(_follow.x, goal.x, plane)
	_follow.z = lerpf(_follow.z, goal.z, plane)
	_follow.y = lerpf(_follow.y, goal.y, 1.0 - exp(-vertical_follow_rate * delta))
	global_position = _follow
	_update_lock(delta)
	_switch_cooldown = maxf(0.0, _switch_cooldown - delta)
	if is_instance_valid(lock_target):
		# Flick the right stick sideways to move the lock to the next foe that way (the mouse steps
		# it with its wheel, see _unhandled_input: moving the mouse no longer switches by accident).
		# The raw stick, not the action (its 0.5 deadzone left only the last few millimetres of
		# travel to count as a flick): past 0.6 it flicks, under 0.35 it is ready again.
		var stick_x := _right_stick_x()
		var flick := 0.0
		if _stick_centered and absf(stick_x) > 0.6:
			flick = signf(stick_x)
		_stick_centered = absf(stick_x) < 0.35
		if flick != 0.0 and _switch_cooldown == 0.0:
			switch_target(flick)
	if is_instance_valid(lock_target):
		var offset := lock_target.global_position - global_position
		var target_yaw := atan2(-offset.x, -offset.z) + lock_yaw_offset
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
		_pitch.rotation.x = lerpf(_pitch.rotation.x, -0.22, 1.0 - exp(-10.0 * delta))
		_lock_marker.global_position = lock_target.global_position + Vector3.UP * 0.92
	else:
		var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
		var motion := _mouse_motion * mouse_sensitivity + stick * stick_speed * delta
		rotation.y = wrapf(rotation.y - motion.x, -PI, PI)
		_pitch.rotation.x = clampf(_pitch.rotation.x - motion.y, -1.05, 0.65)
	_mouse_motion = Vector2.ZERO
	_lock_marker.visible = is_instance_valid(lock_target)
	# The arm endpoint has a valid position before the first physics query.
	var safe_distance := _arm_end.position.z
	_camera_distance = minf(safe_distance,
		move_toward(_camera_distance, _arm.spring_length, camera_return_speed * delta))
	# The arm moves its direct child immediately. The camera can only offset inward.
	_camera.position.z = _camera_distance - safe_distance


func _process(delta: float) -> void:
	# Projection offsets and FOV only: transforms move in the physics tick so that physics
	# interpolation can smooth them on high-refresh displays.
	_update_shake(delta)
	var body := get_parent()
	var sprint_fov: float = _base_fov + (4.0 if body.get(&"sprinting") else 0.0)
	_camera.fov = lerpf(_camera.fov, sprint_fov, 1.0 - exp(-4.0 * delta))


## Trauma-squared shake through the camera's projection offsets, decaying in real time so hit-stop cannot freeze it
## off-centre. Summed sines instead of per-frame noise keep it from buzzing.
func _update_shake(delta: float) -> void:
	var real_delta := delta / maxf(Engine.time_scale, 0.0001)
	if trauma <= 0.0:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0
		return
	trauma = maxf(trauma - 1.6 * real_delta, 0.0)
	_shake_clock += real_delta * 32.0
	var shake := trauma * trauma * shake_strength
	_camera.h_offset = 0.16 * shake * sin(_shake_clock * 1.7)
	_camera.v_offset = 0.11 * shake * sin(_shake_clock * 2.3 + 1.1)


func _update_lock(delta: float) -> void:
	if (is_instance_valid(lock_target) and lock_target.is_visible_in_tree()
			and get_parent().global_position.distance_to(lock_target.global_position) > hold_range):
		# Beyond the hold range the lock lets go (acquired within 18 m, kept up to 21 m).
		lock_target = null
	elif is_instance_valid(lock_target) and lock_target.is_visible_in_tree() and not _alive(lock_target):
		# The locked foe is dead (even before its marker hides): straight on to the nearest living.
		lock_target = _nearest_target()
		_occlusion_time = 0.0
	elif is_instance_valid(lock_target) and lock_target.is_visible_in_tree():
		if _can_see_target(lock_target.global_position):
			_occlusion_time = 0.0
		else:
			_occlusion_time += delta
			if _occlusion_time >= occlusion_grace_time:
				lock_target = null
	else:
		# The locked foe fell (its marker hides): carry the lock to the next one in view, as
		# Souls games do. A marker freed with its streamed area just drops the lock.
		lock_target = _nearest_target() if is_instance_valid(lock_target) else null
		_occlusion_time = 0.0

	if _lock_requested:
		lock_target = null if is_instance_valid(lock_target) else _find_target()
		_occlusion_time = 0.0
		_lock_requested = false


## Moves the lock to the next target on that side (-1 left, 1 right): the one at the smallest
## turn from the current target, seen from the camera, in the horizontal plane. Not only what is
## on screen: a foe just off the frame's edge counts, up to 150 degrees round.
func switch_target(side: float) -> bool:
	_switch_cooldown = 0.25
	if not is_instance_valid(lock_target):
		return false
	var eye := _camera.global_position
	var toward := lock_target.global_position - eye
	toward.y = 0.0
	if toward.length_squared() < 0.0001:
		return false
	var best: Marker3D
	var best_turn := INF
	for node in get_tree().get_nodes_in_group(&"lock_targets"):
		var target := node as Marker3D
		if target == null or target == lock_target or not _lockable(target):
			continue
		var point := target.global_position
		if get_parent().global_position.distance_to(point) > lock_range or not _can_see_target(point):
			continue
		var other := point - eye
		other.y = 0.0
		if other.length_squared() < 0.0001:
			continue
		# Positive is counter-clockwise from above: to the left of the current target.
		var turn := atan2(toward.cross(other).y, toward.dot(other))
		var rightward := -turn * side
		if rightward > deg_to_rad(2.0) and rightward < deg_to_rad(150.0) and rightward < best_turn:
			best = target
			best_turn = rightward
	if best == null:
		return false
	lock_target = best
	_occlusion_time = 0.0
	return true


## The strongest right-stick deflection sideways among the connected pads (raw, no deadzone).
func _right_stick_x() -> float:
	var strongest := 0.0
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		pads = [0]
	for pad in pads:
		var value := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)
		if absf(value) > absf(strongest):
			strongest = value
	return strongest


## A marker on a living body that can be locked: shown, and its owner not dead.
func _lockable(target: Marker3D) -> bool:
	return target.is_visible_in_tree() and _alive(target)


func _alive(target: Node) -> bool:
	var body := target.get_parent()
	var combat := body.get_node_or_null(^"Combat") if body != null else null
	if combat == null:
		return true
	return combat.get("health") > 0.0 and combat.get("action") != &"dead"


## After a kill: the nearest living foe in range that can be seen, wherever it stands; null when
## there is none.
func _nearest_target() -> Marker3D:
	var hero: Vector3 = get_parent().global_position
	var best: Marker3D
	var best_distance := lock_range
	for node in get_tree().get_nodes_in_group(&"lock_targets"):
		var target := node as Marker3D
		if target == null or not _lockable(target):
			continue
		var distance := hero.distance_to(target.global_position)
		if distance < best_distance and _has_line_of_sight(global_position, target.global_position):
			best = target
			best_distance = distance
	return best


## Best candidate by 0.70 x distance from screen centre (over the half viewport) + 0.30 x
## distance over the acquire range. Dead, hidden, behind-camera and off-centre (beyond 55 deg
## of yaw) targets are dropped before projection; ties go to the lower instance id.
func _find_target() -> Marker3D:
	var best_target: Marker3D
	var best_score := INF
	var half := get_viewport().get_visible_rect().size * 0.5
	var hero: Vector3 = get_parent().global_position
	var forward := -_camera.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for node in get_tree().get_nodes_in_group(&"lock_targets"):
		var target := node as Marker3D
		if target == null or not _lockable(target):
			continue
		var point := target.global_position
		var distance := hero.distance_to(point)
		if distance > lock_range or _camera.is_position_behind(point) or not _camera.is_position_in_frustum(point):
			continue
		var flat := point - _camera.global_position
		flat.y = 0.0
		if flat.length_squared() > 0.0001 and rad_to_deg(forward.angle_to(flat.normalized())) > lock_yaw_limit:
			continue
		var screen := (_camera.unproject_position(point) - half) / half
		var score := 0.7 * screen.length() + 0.3 * distance / lock_range
		if score < best_score - 0.0001 or (absf(score - best_score) <= 0.0001 and best_target != null and target.get_instance_id() < best_target.get_instance_id()):
			if _can_see_target(point):
				best_target = target
				best_score = score
	return best_target


func _can_see_target(point: Vector3) -> bool:
	return (_has_line_of_sight(global_position, point)
		and _has_line_of_sight(_camera.global_position, point))


func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, sight_collision_mask)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()
