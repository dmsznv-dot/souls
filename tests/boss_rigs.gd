extends SceneTree
## The blade must follow the displayed limb and each Gatekeeper cue must arrive during windup.

const GROWN = preload("res://scenes/characters/grown_rig.gd")
const GUARD := "res://scenes/duel/guard.tscn"
const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const STEP := 1.0 / 60.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var original := current_scene.get_node("Guard") as CharacterBody3D
	original.ai_enabled = false
	original.set_physics_process(false)
	original.global_position = Vector3(7, 0.02, 6.0)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	hero.set_physics_process(false)
	await _test_grown(hero)
	await _test_gatekeeper(hero)
	print("Boss rigs: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_grown(hero: CharacterBody3D) -> void:
	var boss := (load(GUARD) as PackedScene).instantiate() as CharacterBody3D
	boss.role = &"grown"
	boss.ai_enabled = false
	boss.set_physics_process(false)
	var heading := boss.get_node("Heading") as Node3D
	heading.rotation.y = 0.0
	heading.get_node("Rig").free()
	var rig := GROWN.new()
	rig.name = "Rig"
	heading.add_child(rig)
	current_scene.add_child(boss)
	boss.global_position = Vector3(0, 0.025, 0)
	var combat := boss.get_node("Combat")
	var defender := hero.get_node("Combat")
	var hits: Array[StringName] = []
	defender.struck.connect(func(outcome: StringName, _away: Vector3, _weight: float) -> void: hits.append(outcome))
	var targets := {
		"sweep": Vector3(0.48, 0.04, -2.49), "double_a": Vector3(-0.58, 0.04, -1.74),
		"double_b": Vector3(0.44, 0.04, -2.28), "slam": Vector3(0.55, 0.10, -1.62),
		"spin": Vector3(0.48, 0.04, -2.49), "step": Vector3(-0.58, 0.04, -1.74),
	}
	for move: String in targets:
		var attack: DuelAttack = load("res://scenes/expedition/enemies/grown/%s.tres" % move)
		var limb := &"shoulder" if move == "double_b" else &"core"
		hero.global_position = targets[move]
		defender.revive()
		hits.clear()
		await physics_frame
		var matched := _play_attack(combat, rig, attack, limb)
		_check(matched and hits in [[&"hurt"], [&"stagger"]],
			"%s sweeps only %s and lands one contact (%s)" % [move, limb, hits])

	# At this point on the other side only the hanging left forearm reaches the hero.
	var sweep: DuelAttack = load("res://scenes/expedition/enemies/grown/sweep.tres")
	hero.global_position = Vector3(-1.58, 0.04, -0.26)
	defender.revive()
	hits.clear()
	await physics_frame
	_play_attack(combat, rig, sweep, &"core")
	for i in 12:
		rig.apply_motion(&"grown_sweep", 0.55, Vector2.ZERO, STEP)
	var left_tip := _posed_claw_tip(rig, &"left")
	_check(hits.is_empty() and left_tip.distance_to(hero.global_position + Vector3.UP * 0.8) < 0.30,
		"the hanging left claws pass through the hero without extending the sweep")

	rig.lie_down()
	var sleeping := _bone(rig.core, "Chest")
	_check(rig.risen == 0.0 and rig.blade_segment().is_empty(), "the sleeping pile has no contact source")
	rig.wake()
	for i in 130:
		rig.apply_motion(&"locomotion", 1.0, Vector2.ZERO, STEP)
	var left: Node3D = rig._grafts[&"left"]
	var before := left.rotation
	for i in 5:
		rig.apply_motion(&"grown_sweep", 0.6, Vector2(0, -1), STEP)
	var early := left.rotation.distance_to(before)
	for i in 12:
		rig.apply_motion(&"grown_sweep", 0.6, Vector2(0, -1), STEP)
	var after := left.rotation.distance_to(before)
	_check(early < 0.025 and after > 0.04 and after < 0.24, "the left graft trails the core with a smaller swing (%.2f / %.2f rad)" % [early, after])
	rig.apply_motion(&"boss_phase", 0.95, Vector2.ZERO, STEP)
	rig.apply_motion(&"locomotion", 1.0, Vector2.ZERO, STEP)
	_check(rig.risen == 1.0 and rig.core.wide_stance > 0.0 and rig.blade_segment().is_empty(),
		"the risen boss enters phase two in stance with the attack cleared")
	rig.lie_down()
	_check(rig.risen == 0.0 and rig.core.wide_stance == 0.0 and sleeping.is_equal_approx(_bone(rig.core, "Chest"))
		and rig.blade_segment().is_empty(), "reset returns phase two to the same sleeping pose")
	boss.queue_free()


func _play_attack(combat: Node, rig: Node3D, attack: DuelAttack, limb: StringName) -> bool:
	if not combat.start_attack(attack):
		return false
	var matched := 0
	while combat.attack != null:
		combat.advance(STEP)
		rig.apply_motion(combat.clip(), combat.pose_phase(), Vector2.ZERO, STEP)
		combat.resolve_contact()
		if combat.action_age < attack.windup or combat.action_age >= attack.windup + attack.active:
			continue
		var blade: PackedVector3Array = rig.blade_segment()
		var swept: PackedVector3Array = combat._blade_previous
		if rig.contact_source() != limb or blade.size() != 2 or blade != swept or not blade[1].is_equal_approx(_posed_claw_tip(rig, limb)):
			return false
		matched += 1
	return matched > 0


func _posed_claw_tip(rig: Node3D, limb: StringName) -> Vector3:
	var source: Node3D = rig.core if limb == &"core" else rig._grafts[limb]
	var skeleton: Skeleton3D = source.skeleton
	var pose := skeleton.global_transform
	if limb != &"core":
		var core: Skeleton3D = rig.core.skeleton
		pose = core.global_transform * core.get_bone_global_pose(core.find_bone("Chest")) * source.transform * skeleton.transform
	var hand := pose * skeleton.get_bone_global_pose(skeleton.find_bone("HandR"))
	var weapon := skeleton.get_node("HandR/Weapon") as Node3D
	var tip := weapon.get_node("BladeTip") as Marker3D
	return hand * weapon.transform * tip.position


func _test_gatekeeper(hero: CharacterBody3D) -> void:
	hero.global_position = Vector3(7.0, 0.025, -6.0)
	var boss := (load(GUARD) as PackedScene).instantiate() as CharacterBody3D
	boss.boss_enabled = true
	boss.ai_enabled = false
	boss.position = Vector3(0, 0.025, 0)
	current_scene.add_child(boss)
	var combat := boss.get_node("Combat")
	var rig := boss.get_node("Heading/Rig") as Node3D
	await physics_frame
	for move: StringName in [&"delayed", &"thrust", &"charge", &"leap"]:
		combat.revive()
		var attack: DuelAttack = boss._boss_moves[move]
		combat.start_attack(attack)
		for i in floori(attack.windup * 0.30 / STEP):
			await physics_frame
		var chest := _bone(rig, "Chest").get_euler()
		var pelvis: Vector3 = rig.skeleton.get_bone_pose_position(0) - rig.skeleton.get_bone_rest(0).origin
		var cue := false
		match move:
			&"delayed":
				cue = chest.x > 0.27
			&"thrust", &"charge":
				cue = chest.y < -0.68 and _bone(rig, "Pelvis").get_euler().y < -0.4
			&"leap":
				cue = pelvis.y < -0.14 and _bone(rig, "ShinL").get_euler().x < -1.0
		_check(cue and combat.action_age <= attack.windup * 0.30, "%s shows its pose within 30%% of windup (%.2f, %s, %s)"
			% [move, combat.action_age / attack.windup, chest, pelvis])

	combat.revive()
	boss.set_physics_process(false)
	rig.plant_enabled = false
	var first := _walking_stance(rig)
	boss.set_physics_process(true)
	combat.health = combat.max_health * 0.49
	for i in 75:
		await physics_frame
	boss.set_physics_process(false)
	var second := _walking_stance(rig)
	_check(boss.boss_phase == 2 and second.x > first.x + 0.08 and second.y < first.y - 0.04,
		"phase-two walking widens and lowers the stance (%s to %s)" % [first, second])


func _walking_stance(rig: Node3D) -> Vector2:
	rig.reset_motion()
	var skeleton: Skeleton3D = rig.skeleton
	var total := Vector2.ZERO
	for i in 90:
		rig.apply_motion(&"locomotion", 1.0, Vector2(0, -0.42), STEP)
		if i < 30:
			continue
		var left := skeleton.get_bone_global_pose(skeleton.find_bone("FootL")).origin
		var right := skeleton.get_bone_global_pose(skeleton.find_bone("FootR")).origin
		total += Vector2(absf(right.x - left.x), skeleton.get_bone_pose_position(0).y)
	return total / 60.0


func _bone(rig: Node3D, name: String) -> Quaternion:
	var skeleton: Skeleton3D = rig.skeleton
	return skeleton.get_bone_pose_rotation(skeleton.find_bone(name))


func _check(passed: bool, description: String) -> void:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
