extends SceneTree
## Steadiness of every body (no "drunk" wobble): each family stands, walks and runs a straight
## line through its own motor and rig, and the trunk and head are measured in the body's own
## frame. A sober walk keeps the chest's side tilt within a few degrees and swings it at the
## stride's rhythm, the head steadier than the chest, the pelvis shifting a few centimetres
## from foot to foot; a body standing still barely moves.
##
## Reference (adult walking, gait-analysis literature, approximate): pelvic obliquity about
## +-4-5 degrees, lateral shift of the centre of mass about 4-5 cm peak to peak, the head
## stabilised in roll better than the trunk. The limits leave the stylised bodies room above
## that (a husk hangs and twitches, a brute waddles) and fail on the sway the bodies had before
## the trunk was steadied (chest 16-17 degrees at a walk, 30 at the hero's run, the brute's
## hips 19 cm).
##
## Pass --report for the table only (no failures).

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const FAMILIES := ["husk", "spearman", "ghoul", "brute", "watchman", "hooker", "shieldbearer", "thrower", "bone_sentry"]
## [walk m/s, run m/s] per family (husk and sentry do not run).
const PACE := {"husk": [1.1, 1.6], "ghoul": [1.4, 4.4], "brute": [1.2, 2.2], "bone_sentry": [1.1, 1.8]}
## Limits (radians, metres): chest roll peak to peak, head roll peak to peak, pelvis side shift
## peak to peak, |mean chest roll| (a held lean), tick-to-tick wobble of the chest roll.
const WALK := {chest = 0.19, head = 0.16, pelvis = 0.13, lean = 0.17, jitter = 0.004}
const RUN := {chest = 0.26, head = 0.21, pelvis = 0.13, lean = 0.17, jitter = 0.006}
## Least chest-against-hips turn and knee bend through a stride on the move (radians).
const MIN_TWIST := 0.05
const MIN_KNEE := 0.5
const STAND := {chest = 0.09, head = 0.09, pelvis = 0.05, lean = 0.17, jitter = 0.002}

var _checks := 0
var _failures := 0
var _report := false


func _initialize() -> void:
	_report = OS.get_cmdline_user_args().has("--report") or OS.get_cmdline_args().has("--report")
	_run.call_deferred()


func _run() -> void:
	print("%-13s %-6s %7s %7s %7s %7s %7s %7s %7s" % ["body", "gait", "chest", "head", "pelvis", "lean", "jitter", "twist", "knee"])
	for family: String in FAMILIES:
		await _family(family)
	await _hero()
	print("Rig steadiness: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 or _report else 1)


func _arena() -> CharacterBody3D:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old: Node3D = current_scene.get_node("Guard")
	old.set("ai_enabled", false)
	old.process_mode = Node.PROCESS_MODE_DISABLED
	old.global_position = Vector3(60, -50, 60)
	var hero: CharacterBody3D = current_scene.get_node("Player")
	return hero


func _family(family: String) -> void:
	var pace: Array = PACE.get(family, [1.2, 2.6])
	for gait: String in ["stand", "walk", "run"]:
		var hero := await _arena()
		hero.global_position = Vector3(30, 0.02, 30)
		var foe: CharacterBody3D = (load("res://scenes/expedition/enemies/%s.tscn" % family) as PackedScene).instantiate()
		foe.set("ai_enabled", false)
		foe.set("player", hero)
		current_scene.add_child(foe)
		foe.global_position = Vector3(-6, 0.02, 12)
		var heading: Node3D = foe.get_node("Heading")
		heading.rotation.y = 0.0
		var speed := 0.0 if gait == "stand" else float(pace[0] if gait == "walk" else pace[1])
		var metrics: Dictionary = await _measure(foe, heading, foe.get_node("Heading/Rig"), func() -> void:
			foe.set("scripted_motion", -heading.global_basis.z * speed))
		_judge(family, gait, metrics)


func _hero() -> void:
	for gait: String in ["stand", "walk", "run"]:
		var hero := await _arena()
		hero.global_position = Vector3(0, 0.02, 12)
		var camera: Node3D = hero.get_node("CameraRig")
		camera.rotation.y = 0.0
		var strength := 0.0 if gait == "stand" else (0.5 if gait == "walk" else 1.0)
		if strength > 0.0:
			Input.action_press(&"move_forward", strength)
		var metrics: Dictionary = await _measure(hero, hero.get_node("Heading"), hero.get_node("Heading/Rig"), func() -> void:
			camera.rotation.y = 0.0)
		Input.action_release(&"move_forward")
		_judge("hero", gait, metrics)


## Settles for a second, then samples three seconds of the trunk and head in the body's frame.
func _measure(body: Node3D, heading: Node3D, rig: Node3D, drive: Callable) -> Dictionary:
	var skeleton: Skeleton3D = rig.find_child("*", true, false) as Skeleton3D
	for node in rig.find_children("*", "Skeleton3D", true, false):
		skeleton = node
		break
	var chest := skeleton.find_bone("Chest")
	var head := skeleton.find_bone("Head")
	var pelvis := skeleton.find_bone("Pelvis")
	var thigh := skeleton.find_bone("ThighL")
	var shin := skeleton.find_bone("ShinL")
	var twist: Array[float] = []
	var knee: Array[float] = []
	var chest_roll: Array[float] = []
	var head_roll: Array[float] = []
	var side: Array[float] = []
	for i in 60 * 4:
		drive.call()
		await physics_frame
		if i < 60:
			continue
		var frame := heading.global_basis.orthonormalized()
		var chest_up := frame.inverse() * (skeleton.global_basis * skeleton.get_bone_global_pose(chest).basis).y
		var head_up := frame.inverse() * (skeleton.global_basis * skeleton.get_bone_global_pose(head).basis).y
		# Side tilt only: the up axis out of the body's sagittal plane, whatever its pitch (a
		# hunched husk or a crawling ghoul leans far forward without rolling).
		chest_roll.append(asin(clampf(chest_up.normalized().x, -1.0, 1.0)))
		head_roll.append(asin(clampf(head_up.normalized().x, -1.0, 1.0)))
		# Flexibility: the chest turning against the pelvis, the knee bending through a stride.
		var in_pelvis := skeleton.get_bone_global_pose(pelvis).basis.inverse() * skeleton.get_bone_global_pose(chest).basis
		twist.append(atan2(-in_pelvis.x.z, in_pelvis.x.x))
		knee.append(skeleton.get_bone_global_pose(thigh).basis.y.angle_to(skeleton.get_bone_global_pose(shin).basis.y))
		var hips := skeleton.global_transform * skeleton.get_bone_global_pose(pelvis).origin
		side.append((frame.inverse() * (hips - body.global_position)).x)
	var jitter := 0.0
	for k in range(2, chest_roll.size()):
		jitter += absf(chest_roll[k] - 2.0 * chest_roll[k - 1] + chest_roll[k - 2])
	jitter /= maxf(1.0, chest_roll.size() - 2.0)
	var mean := 0.0
	for value in chest_roll:
		mean += value
	mean /= maxf(1.0, chest_roll.size())
	return {chest = _spread(chest_roll), head = _spread(head_roll), pelvis = _spread(side), lean = absf(mean), jitter = jitter,
			twist = _spread(twist), knee = _spread(knee)}


## Peak to peak without the outermost 2 % (a single odd frame is not a sway).
func _spread(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var cut := int(sorted.size() * 0.02)
	return float(sorted[sorted.size() - 1 - cut]) - float(sorted[cut])


func _judge(body: String, gait: String, m: Dictionary) -> void:
	print("%-13s %-6s %6.1f° %6.1f° %5.1fcm %6.1f° %7.4f %6.1f° %6.1f°" % [body, gait, rad_to_deg(m.chest), rad_to_deg(m.head),
			m.pelvis * 100.0, rad_to_deg(m.lean), m.jitter, rad_to_deg(m.twist), rad_to_deg(m.knee)])
	var limit: Dictionary = STAND if gait == "stand" else (WALK if gait == "walk" else RUN)
	var over: Array[String] = []
	for key: String in ["chest", "head", "pelvis", "lean", "jitter"]:
		if float(m[key]) > float(limit[key]):
			over.append(key)
	_check(over.is_empty(), "%s %s: steady (over the limit: %s)" % [body, gait, ", ".join(over) if not over.is_empty() else "none"])
	if gait != "stand":
		# Not stiff either: the trunk still turns against the hips and the knee bends through
		# the stride (a real walk: thorax-pelvis rotation some +-4-8 degrees, knee 0-60).
		_check(m.twist >= MIN_TWIST and m.knee >= MIN_KNEE, "%s %s: supple (chest against hips %.1f°, knee %.0f°)" % [body, gait, rad_to_deg(m.twist), rad_to_deg(m.knee)])


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		if not _report:
			printerr("FAIL: ", description)
		else:
			print("OVER: ", description)
	return passed
