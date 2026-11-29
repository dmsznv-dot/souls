extends SceneTree
## Planted feet (docs/npc-rigs.md, stage 1): foes walk through their own motor and rig
## (guard.scripted_motion) on the flat court. A foot that takes the weight stays where it was
## put: at most 0.05 m of slide over the middle of a walking stance, 0.08 m at a run; a stop
## leaves both feet where they stand; a teleport and an attack let every hold go.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
## [kind, speed (negative: backing off), largest slide allowed]
const RUNS := [["husk", 1.15, 0.05], ["spearman", 1.3, 0.05], ["spearman", 2.6, 0.08], ["ghoul", 4.4, 0.08],
	["brute", 1.9, 0.05], ["shieldbearer", 2.05, 0.05], ["spearman", -1.3, 0.05], ["shieldbearer", -1.2, 0.05]]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for run: Array in RUNS:
		var result := await _walk(run[0], run[1])
		# Backing off the feet stay close together and both low: fewer clear single stances.
		_check(result.stances >= (2 if run[1] > 0.0 else 1) and result.worst <= run[2],
				"%s at %.2f m/s (negative: backing off): planted feet hold (worst slide %.3f m over %d stances, at most %.2f)" % [run[0], run[1], result.worst, result.stances, run[2]])
	await _stop_and_reset()
	print("Footing: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _arena(kind: String) -> CharacterBody3D:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old: Node3D = current_scene.get_node("Guard")
	old.set("ai_enabled", false)
	old.global_position = Vector3(40, 0.02, 40)
	var hero: Node3D = current_scene.get_node("Player")
	hero.global_position = Vector3(4, 0.02, 2)
	var foe: CharacterBody3D = (load("res://scenes/expedition/enemies/%s.tscn" % kind) as PackedScene).instantiate()
	foe.set("ai_enabled", false)
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 6.0)
	# Facing down the court (-z), the way it walks.
	(foe.get_node("Heading") as Node3D).rotation.y = 0.0
	return foe


func _walk(kind: String, speed: float) -> Dictionary:
	var foe := await _arena(kind)
	var rig: Node3D = foe.get_node("Heading/Rig")
	var skeleton: Skeleton3D = rig.get("skeleton")
	var feet := {"FootL": [], "FootR": []}
	for i in 220:
		foe.set("scripted_motion", Vector3(0, 0, -speed))
		await physics_frame
		if i < 60:
			continue
		for foot: String in feet:
			(feet[foot] as Array).append(skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(foot)).origin))
	var worst := 0.0
	var stances := 0
	for foot: String in feet:
		var points: Array = feet[foot]
		var other: Array = feet["FootR" if foot == "FootL" else "FootL"]
		var start := -1
		for i in points.size():
			var down: bool = points[i].y < other[i].y - 0.02
			if down and start < 0:
				start = i
			elif not down and start >= 0:
				var span := i - start
				if span >= 6:
					var a: Vector3 = points[start + span / 5]
					var b: Vector3 = points[i - 1 - span / 5]
					worst = maxf(worst, Vector2(b.x - a.x, b.z - a.z).length())
					stances += 1
				start = -1
	return {worst = worst, stances = stances}


func _stop_and_reset() -> void:
	var foe := await _arena("spearman")
	var rig: Node3D = foe.get_node("Heading/Rig")
	var skeleton: Skeleton3D = rig.get("skeleton")
	for i in 90:
		foe.set("scripted_motion", Vector3(0, 0, -1.3))
		await physics_frame
	for i in 40:
		foe.set("scripted_motion", Vector3.ZERO)
		await physics_frame
	var before := []
	for foot in ["FootL", "FootR"]:
		before.append(skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(foot)).origin))
	for i in 60:
		await physics_frame
	var moved := 0.0
	for k in 2:
		var foot: String = ["FootL", "FootR"][k]
		var now := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(foot)).origin)
		moved = maxf(moved, Vector2(now.x - before[k].x, now.z - before[k].z).length())
	_check(moved < 0.03, "standing after a stop, the feet stay where they are (%.3f m in a second)" % moved)
	var plant: Dictionary = rig.get("_plant")
	var held := plant["L"]["lock"] != null or plant["R"]["lock"] != null
	foe.global_position += Vector3(6, 0, 0)
	await physics_frame
	await physics_frame
	var after_teleport: Dictionary = rig.get("_plant")
	var stretched := false
	for side in ["L", "R"]:
		if after_teleport[side]["lock"] != null and (after_teleport[side]["lock"] as Vector3).distance_to(foe.global_position) > 1.5:
			stretched = true
	_check(held and not stretched, "a teleport lets every hold go (no leg reaching back to the old spot)")
	foe.get_node("Combat").start_attack(foe.get_node("Combat").light_attack)
	await physics_frame
	await physics_frame
	var during: Dictionary = rig.get("_plant")
	_check(during["L"]["lock"] == null and during["R"]["lock"] == null, "an attack's own footwork owns the legs: no hold during a blow")


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
