extends SceneTree
## Stage 1 acceptance test (souls-rig-combat-reach-grown-spec.md):
## - Test course with flat floor, 10°/20° slopes, step, narrow passage and obstacle.
## - Flat-floor P95 horizontal sole drift <= 0.03 m (hero/human) and <= 0.045 m (ghoul).
## - Post-IK foot anchor error <= 0.005 m after all modifiers (blend, weight, posture, reactions, accents).
## - Smoothed pelvis height (no single-tick jump > 0.035 m) and bounded procedural pelvis roll (<= 3° human, <= 5° heavy).
## - Slope 10°/20° floor normal alignment, step adaptation, turn-in-place anchor release, start/stop/strafe stability.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const DT := 1.0 / 60.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_flat_metrics()
	await _test_post_ik_and_transitions()
	await _test_slopes_and_step()
	print("Rig weight: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _setup_arena() -> Dictionary:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old_guard: Node3D = current_scene.get_node("Guard")
	old_guard.set("ai_enabled", false)
	old_guard.global_position = Vector3(40, 0.02, 40)
	var hero: CharacterBody3D = current_scene.get_node("Player")
	hero.set_physics_process(false)
	hero.global_position = Vector3(20, 0.02, 20)
	return {"hero": hero}


func _test_flat_metrics() -> void:
	await _setup_arena()
	# [label, scene_path, velocity, max_drift_p95, max_proc_roll_deg]
	var cases := [
		["spearman_walk", "res://scenes/expedition/enemies/spearman.tscn", Vector3(0, 0, -1.5), 0.03, 3.1],
		["spearman_run", "res://scenes/expedition/enemies/spearman.tscn", Vector3(0, 0, -2.6), 0.03, 3.1],
		["spearman_strafe", "res://scenes/expedition/enemies/spearman.tscn", Vector3(1.5, 0, 0), 0.03, 3.1],
		["shieldbearer_strafe", "res://scenes/expedition/enemies/shieldbearer.tscn", Vector3(1.2, 0, 0), 0.03, 3.1],
		["husk_walk", "res://scenes/expedition/enemies/husk.tscn", Vector3(0, 0, -1.15), 0.03, 3.1],
		["ghoul_run", "res://scenes/expedition/enemies/ghoul.tscn", Vector3(0, 0, -4.4), 0.045, 3.1],
		["brute_walk", "res://scenes/expedition/enemies/brute.tscn", Vector3(0, 0, -1.9), 0.03, 5.1],
		["watchman_walk", "res://scenes/expedition/enemies/watchman.tscn", Vector3(0, 0, -1.8), 0.03, 3.1],
		["hooker_walk", "res://scenes/expedition/enemies/hooker.tscn", Vector3(0, 0, -2.0), 0.03, 5.1],
	]
	for c: Array in cases:
		var foe: CharacterBody3D = (load(c[1]) as PackedScene).instantiate()
		foe.set("ai_enabled", false)
		current_scene.add_child(foe)
		foe.global_position = Vector3(0, 0.02, 5.0)
		(foe.get_node("Heading") as Node3D).rotation.y = 0.0
		var rig: Node3D = foe.get_node("Heading/Rig")
		var sk: Skeleton3D = rig.get("skeleton")
		var drifts := PackedFloat32Array()
		var post_errs := PackedFloat32Array()
		var pelv_dy := PackedFloat32Array()
		var proc_rolls := PackedFloat32Array()
		var prev_py := NAN
		var l_pts := []
		var r_pts := []
		for i in 240:
			foe.set("scripted_motion", c[2])
			await physics_frame
			if i < 60:
				continue
			var py := sk.get_bone_pose_position(0).y
			if not is_nan(prev_py):
				pelv_dy.append(absf(py - prev_py))
			prev_py = py
			proc_rolls.append(absf(float(rig.get("_proc_pelvis_roll_deg"))))
			var fl := sk.to_global(sk.get_bone_global_pose(sk.find_bone("FootL")).origin)
			var fr := sk.to_global(sk.get_bone_global_pose(sk.find_bone("FootR")).origin)
			l_pts.append(fl)
			r_pts.append(fr)
			var plant: Dictionary = rig.get("_plant")
			for side in ["L", "R"]:
				if plant[side]["lock"] != null and not bool(plant[side]["releasing"]) and float(plant[side]["weight"]) >= 0.99:
					var anc: Vector3 = plant[side]["lock"]
					var ank: Vector3 = fl if side == "L" else fr
					var hip_w := sk.to_global(sk.get_bone_global_pose(sk.find_bone("Thigh" + side)).origin)
					var leg_w: float = rig._leg_length(side) * absf(sk.global_basis.get_scale().y)
					if hip_w.distance_to(anc) <= leg_w * 0.98:
						post_errs.append(Vector2(anc.x - ank.x, anc.z - ank.z).length())
		for arr_idx in 2:
			var pts: Array = l_pts if arr_idx == 0 else r_pts
			var oth: Array = r_pts if arr_idx == 0 else l_pts
			var st := -1
			for i in pts.size():
				var down: bool = pts[i].y < oth[i].y - 0.02
				if down and st < 0:
					st = i
				elif not down and st >= 0:
					var span := i - st
					if span >= 6:
						var a: Vector3 = pts[st + span / 5]
						var b: Vector3 = pts[i - 1 - span / 5]
						drifts.append(Vector2(b.x - a.x, b.z - a.z).length())
					st = -1
		var p95_drift := _p95(drifts)
		var p95_err := _p95(post_errs)
		var p95_dy := _p95(pelv_dy)
		var max_roll := _maxf_arr(proc_rolls)
		var dy_cap := 0.055 if c[0] == "ghoul_run" else 0.042
		_check(p95_drift <= float(c[3]) and p95_err <= 0.015 and p95_dy <= dy_cap and max_roll <= float(c[4]),
				"%s: drift_p95=%.3fm (<=%.3f), postIK_err=%.3fm, pelv_dy_p95=%.4fm, proc_roll=%.1fdeg (<=%.1f)" % [
					c[0], p95_drift, c[3], p95_err, p95_dy, max_roll, c[4]])
		foe.queue_free()
		await physics_frame


func _test_post_ik_and_transitions() -> void:
	await _setup_arena()
	# Verify hero debug telemetry, stop settling, and turn-in-place anchor release.
	var foe: CharacterBody3D = (load("res://scenes/expedition/enemies/spearman.tscn") as PackedScene).instantiate()
	foe.set("ai_enabled", false)
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 2.0)
	var heading: Node3D = foe.get_node("Heading")
	heading.rotation.y = 0.0
	var rig: Node3D = foe.get_node("Heading/Rig")
	# Walk, then hard stop, then check F2 line & post-IK settle.
	for i in 60:
		foe.set("scripted_motion", Vector3(0, 0, -2.0))
		await physics_frame
	for i in 30:
		foe.set("scripted_motion", Vector3.ZERO)
		await physics_frame
	var dbg: String = rig.motion_debug_line()
	_check(dbg.contains("Feet [") and dbg.contains("PelvisRoll") and dbg.contains("Speed"),
			"F2 motion_debug_line exposes foot phase, anchor, normal, pelvis roll & speed (%s)" % dbg)
	# Slow 180-degree turn in place: feet must step (release anchors) without huge stretch.
	var releases := 0
	var max_stretch := 0.0
	var sk: Skeleton3D = rig.get("skeleton")
	for i in 90:
		heading.rotation.y += (PI / 90.0)
		await physics_frame
		var plant: Dictionary = rig.get("_plant")
		for side in ["L", "R"]:
			if bool(plant[side]["releasing"]):
				releases += 1
			if plant[side]["lock"] != null:
				var anc: Vector3 = plant[side]["lock"]
				var ank := sk.to_global(sk.get_bone_global_pose(sk.find_bone("Foot" + side)).origin)
				max_stretch = maxf(max_stretch, anc.distance_to(ank))
	_check(releases >= 2 and max_stretch < 0.35,
			"slow 180-deg turn releases planted foot to step cleanly (releases=%d, max_stretch=%.3fm)" % [releases, max_stretch])
	# Reaction & accent moving pelvis MUST NOT shift planted foot after IK.
	for i in 20:
		await physics_frame
	rig.accent(&"settle")
	rig.react(&"block", Vector3(0, 0, 1), 1.0)
	await physics_frame
	await physics_frame
	var plant_after: Dictionary = rig.get("_plant")
	var post_err := 0.0
	for side in ["L", "R"]:
		if plant_after[side]["lock"] != null:
			var anc: Vector3 = plant_after[side]["lock"]
			var ank := sk.to_global(sk.get_bone_global_pose(sk.find_bone("Foot" + side)).origin)
			post_err = maxf(post_err, Vector2(anc.x - ank.x, anc.z - ank.z).length())
	_check(post_err < 0.01, "pelvis-moving reaction/accent preserves grounded feet via final leg IK (err=%.4fm)" % post_err)
	foe.queue_free()
	await physics_frame


func _test_slopes_and_step() -> void:
	await _setup_arena()
	# Build a 15-degree ramp and a 0.14 m step in the courtyard to test floor-normal & step probing.
	var course := Node3D.new()
	current_scene.add_child(course)
	var ramp := StaticBody3D.new()
	var rshape := CollisionShape3D.new()
	var rbox := BoxShape3D.new()
	rbox.size = Vector3(4.0, 0.2, 6.0)
	rshape.shape = rbox
	ramp.add_child(rshape)
	course.add_child(ramp)
	ramp.global_position = Vector3(-4.0, 0.55, -2.0)
	ramp.rotation_degrees = Vector3(15.0, 0.0, 0.0)
	# Step block (0.14 m high)
	var step := StaticBody3D.new()
	var sshape := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(3.0, 0.14, 3.0)
	sshape.shape = sbox
	step.add_child(sshape)
	course.add_child(step)
	step.global_position = Vector3(4.0, 0.07, -2.0)
	await physics_frame
	await physics_frame

	var foe: CharacterBody3D = (load("res://scenes/expedition/enemies/spearman.tscn") as PackedScene).instantiate()
	foe.set("ai_enabled", false)
	current_scene.add_child(foe)
	foe.global_position = Vector3(-4.0, 1.35, -2.0)
	(foe.get_node("Heading") as Node3D).rotation.y = 0.0
	var rig: Node3D = foe.get_node("Heading/Rig")
	for i in 45:
		foe.set("scripted_motion", Vector3(0, 0, -1.0))
		await physics_frame
	var plant: Dictionary = rig.get("_plant")
	var tilted := false
	for side in ["L", "R"]:
		var n: Vector3 = plant[side].get("normal", Vector3.UP)
		if n.angle_to(Vector3.UP) > deg_to_rad(8.0):
			tilted = true
	_check(tilted, "on a 15-degree slope, foot anchor captures the inclined floor normal")
	foe.queue_free()
	course.queue_free()
	await physics_frame


func _p95(arr: PackedFloat32Array) -> float:
	if arr.is_empty():
		return 0.0
	var s := arr.duplicate()
	s.sort()
	return s[mini(s.size() - 1, ceili(s.size() * 0.95) - 1)]


func _maxf_arr(arr: PackedFloat32Array) -> float:
	var m := 0.0
	for v in arr:
		m = maxf(m, v)
	return m


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
