extends SceneTree
## Contact and reaction (docs/npc-rigs.md, stage 2): a foe's blade cuts from the pose shown on
## the same tick; each contact has one final outcome; a reeling body leans away from where the
## blow came from; a blow that does not break poise jolts the chest for a few ticks only; the
## reeling poses follow physics time, not the wall clock.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"

var _checks := 0
var _failures := 0
var hero: CharacterBody3D
var guard: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_contact_pose()
	await _test_outcomes()
	await _test_direction()
	await _test_jolt()
	await _test_clock()
	print("Reactions: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _arena() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	hero = current_scene.get_node("Player")
	guard = current_scene.get_node("Guard")
	guard.set("ai_enabled", false)
	hero.global_position = Vector3(0, 0.02, 0)
	guard.global_position = Vector3(0, 0.02, -1.6)
	(guard.get_node("Heading") as Node3D).rotation.y = PI
	var combat: Node = guard.get_node("Combat")
	combat.max_health = 1000.0
	combat.health = 1000.0
	await physics_frame
	await physics_frame


func _test_contact_pose() -> void:
	await _arena()
	var combat: Node = guard.get_node("Combat")
	var rig: Node3D = guard.get_node("Heading/Rig")
	combat.start_attack(combat.light_attack)
	var matched := 0
	var active := 0
	for i in 90:
		await physics_frame
		if combat.attack == null:
			break
		var age: float = combat.action_age
		if age >= combat.attack.windup and age < combat.attack.windup + combat.attack.active:
			active += 1
			var swept: PackedVector3Array = combat.get("_blade_previous")
			var shown: PackedVector3Array = rig.blade_segment()
			if swept.size() == 2 and shown.size() == 2 and swept[1].distance_to(shown[1]) < 0.001:
				matched += 1
	_check(active > 0 and matched == active, "every active tick sweeps the blade the rig shows that tick (%d of %d)" % [matched, active])


func _outcome(attack: String, setup: Callable) -> Array:
	await _arena()
	var combat: Node = guard.get_node("Combat")
	setup.call(combat)
	var heard := []
	combat.struck.connect(func(outcome: StringName, _away: Vector3, _weight: float) -> void: heard.append(outcome))
	combat.receive_attack(hero.get_node("Combat"), load(attack))
	await physics_frame
	return heard


func _test_outcomes() -> void:
	var light := "res://scenes/duel/combat/light.tres"
	var heavy := "res://scenes/duel/combat/heavy.tres"
	var cases := [
		["a light cut on a steady body", light, func(c: Node) -> void: c.poise = 200.0, [&"hurt"]],
		["a heavy blow that breaks poise", heavy, func(c: Node) -> void: c.poise = 1.0, [&"stagger"]],
		["a blow on a raised guard", light, func(c: Node) -> void:
			c.blocking = true
			c.guard_raise = 1.0, [&"block"]],
		["a heavy blow through a spent guard", heavy, func(c: Node) -> void:
			c.blocking = true
			c.guard_raise = 1.0
			c.stamina = 1.0, [&"guard_break"]],
		["the killing blow", heavy, func(c: Node) -> void: c.health = 1.0, [&"death"]],
	]
	for case: Array in cases:
		var heard: Array = await _outcome(case[1], case[2])
		_check(heard == case[3], "%s: one outcome, %s (%s)" % [case[0], case[3], heard])


func _lean_after(from_side: float) -> float:
	await _arena()
	var combat: Node = guard.get_node("Combat")
	combat.poise = 1.0
	var heading: Node3D = guard.get_node("Heading")
	# The hero to the foe's left (side -1) or right (+1).
	hero.global_position = guard.global_position + heading.global_basis.x * from_side * 1.4
	combat.receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/heavy.tres"))
	var rig: Node3D = guard.get_node("Heading/Rig")
	var skeleton: Skeleton3D = rig.get("skeleton")
	var most := 0.0
	for i in 20:
		await physics_frame
		var up := skeleton.get_bone_global_pose(skeleton.find_bone("Chest")).basis.y
		if absf(up.x) > absf(most):
			most = up.x
	return most


func _test_direction() -> void:
	var from_left := await _lean_after(-1.0)
	var from_right := await _lean_after(1.0)
	_check(from_left > 0.05 and from_right < -0.05,
			"a blow from the left leans the body right, from the right leans it left (%.2f, %.2f)" % [from_left, from_right])


func _chest_track(react: bool) -> Array:
	await _arena()
	var combat: Node = guard.get_node("Combat")
	combat.poise = 200.0
	var rig: Node3D = guard.get_node("Heading/Rig")
	var skeleton: Skeleton3D = rig.get("skeleton")
	var chest := skeleton.find_bone("Chest")
	for i in 30:
		await physics_frame
	if not react:
		# The same blow (and push), without the rig's answer to it.
		for connection in combat.struck.get_connections():
			combat.struck.disconnect(connection.callable)
	combat.receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/light.tres"))
	var track := []
	for i in 16:
		await physics_frame
		track.append(skeleton.get_bone_pose_rotation(chest))
	track.append(combat.action)
	return track


## Against the same blow without the rig's answer, so the push and breath do not count.
func _test_jolt() -> void:
	var calm := await _chest_track(false)
	var struck := await _chest_track(true)
	var peak := 0.0
	var late := 0.0
	for i in 16:
		var turned: float = (calm[i] as Quaternion).angle_to(struck[i])
		if i < 8:
			peak = maxf(peak, turned)
		else:
			late = maxf(late, turned)
	_check(struck[16] == &"" and peak > 0.04 and late < peak * 0.35,
			"a cut that does not break poise jolts the chest (%.2f rad) and dies away within 8 ticks (%.2f after)" % [peak, late])


func _test_clock() -> void:
	var poses := []
	for run in 2:
		await _arena()
		var rig: Node3D = guard.get_node("Heading/Rig")
		guard.set_physics_process(false)
		var skeleton: Skeleton3D = rig.get("skeleton")
		for i in 40:
			rig.apply_motion(&"dazed", 0.5, Vector2.ZERO, 1.0 / 60.0)
			if run == 1 and i == 10:
				OS.delay_msec(120)
		poses.append(skeleton.get_bone_pose_rotation(skeleton.find_bone("Head")))
	_check((poses[0] as Quaternion).angle_to(poses[1]) < 0.001, "a reeling pose follows physics time, not the wall clock")


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
