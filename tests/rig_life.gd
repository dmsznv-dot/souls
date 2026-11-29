extends SceneTree
## Bodies that read as alive (docs/animation-life.md): the hero's arms hang heavy at a walk and
## work at a run; driving off from a stand he takes short quick steps with the trunk pitched
## forward, then settles into his stride; foes of one kind step out of unison, carry themselves
## differently, some limp (the bad leg's stance cut short), husks twitch, and a foe's head
## follows the hero.

const HERO := "res://scenes/duel/duel_player.tscn"
const HUSK := "res://scenes/expedition/enemies/husk.tscn"
const DT := 1.0 / 60.0

var _checks := 0
var _failures := 0
var stage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	stage = Node3D.new()
	get_root().add_child(stage)
	await _arms_and_drive()
	await _pack()
	await _distant_layers()
	print("Rig life: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _spawn(path: String, at: Vector3) -> Node3D:
	var body: Node3D = (load(path) as PackedScene).instantiate()
	body.position = at
	stage.add_child(body)
	body.set_physics_process(false)
	body.set_process(false)
	return body


func _arms_and_drive() -> void:
	var hero := _spawn(HERO, Vector3.ZERO)
	await physics_frame
	var rig: Node3D = hero.get("_rig")
	# Measured on a body that stands still: planted feet would hold.
	rig.set("plant_enabled", false)
	var swing := {}
	for pace: float in [2.0, 4.5]:
		var m := pace / 4.5
		for i in 120:
			rig.apply_motion(&"locomotion", 0.0, Vector2(0, -m), DT)
		var low := INF
		var high := -INF
		for i in 120:
			rig.apply_motion(&"locomotion", 0.0, Vector2(0, -m), DT)
			var hand := _bone(rig, "HandL")
			low = minf(low, hand.z)
			high = maxf(high, hand.z)
		swing[pace] = high - low
	_check(swing[2.0] < 0.7 * swing[4.5], "arms swing smaller at a walk than at a run (%.2f m against %.2f m)" % [swing[2.0], swing[4.5]])
	# From a stand to a run: the motor reaches pace in about 8 ticks; the body drives off.
	for i in 90:
		rig.track_velocity(Vector3.ZERO, DT, false)
		rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, DT)
	var steady_chest := 0.0
	var start_cycles := 0.0
	var steady_cycles := 0.0
	var start_chest := 0.0
	var peak_drive := 0.0
	for tick in 150:
		var pace := minf(4.5, 4.5 * (tick + 1) / 8.0)
		rig.track_velocity(Vector3(0, 0, -pace), DT, false)
		var before: float = rig.gait_clock
		rig.apply_motion(&"locomotion", 0.0, Vector2(0, -pace / 4.5), DT)
		var advance := fposmod(rig.gait_clock - before, 1.0)
		peak_drive = maxf(peak_drive, rig.drive)
		if tick >= 8 and tick < 26:
			start_cycles += advance
			start_chest += _chest_pitch(rig)
		elif tick >= 120 and tick < 138:
			steady_cycles += advance
			steady_chest += _chest_pitch(rig)
	_check(peak_drive > 0.8, "driving off from a stand registers (drive %.2f)" % peak_drive)
	_check(start_cycles > steady_cycles * 1.12, "the first steps are quicker than the settled stride at the same pace (%.2f against %.2f cycles)" % [start_cycles, steady_cycles])
	_check(start_chest / 18.0 > steady_chest / 18.0 + 0.06, "the trunk pitches forward driving off (%.2f rad against %.2f settled)" % [start_chest / 18.0, steady_chest / 18.0])
	_check(rig.drive < 0.05, "after a second at pace the drive has settled (%.2f)" % rig.drive)
	hero.queue_free()
	await physics_frame


func _pack() -> void:
	var husks: Array[Node3D] = []
	for i in 12:
		husks.append(_spawn(HUSK, Vector3(i * 3.0, 0, 0)))
	await physics_frame
	var clocks := []
	var limpers := []
	var hunches := []
	for husk in husks:
		var rig: Node3D = husk.get("_rig")
		rig.set("plant_enabled", false)
		clocks.append(rig.gait_clock)
		var traits: Dictionary = rig.traits()
		hunches.append(traits.get("hunch", 0.0))
		if traits.get("limp", 0.0) > 0.0:
			limpers.append(rig)
	clocks.sort()
	_check(clocks[-1] - clocks[0] > 0.5, "a pack of husks is out of step (gait phases %.2f to %.2f)" % [clocks[0], clocks[-1]])
	_check(hunches.max() - hunches.min() > 0.05, "husks carry themselves differently (hunch %.2f to %.2f rad)" % [hunches.min(), hunches.max()])
	_check(limpers.size() >= 2 and limpers.size() <= 9, "some husks limp, not all (%d of 12)" % limpers.size())
	if not limpers.is_empty():
		var rig: Node3D = limpers[0]
		var side: String = rig.traits()["limp_side"]
		var down := {"L": 0, "R": 0}
		for i in 120:
			rig.apply_motion(&"locomotion", 0.0, Vector2(0, -0.24), DT)
		for i in 600:
			rig.apply_motion(&"locomotion", 0.0, Vector2(0, -0.24), DT)
			down["L" if _bone(rig, "FootL").y < _bone(rig, "FootR").y else "R"] += 1
		var bad: int = down[side]
		var good: int = down["R" if side == "L" else "L"]
		_check(bad < good * 0.88, "a limper's bad leg bears weight for less time (%d against %d frames)" % [bad, good])
	var watcher: Node3D = husks[0].get("_rig")
	_check(watcher.traits().get("twitch", false), "husks twitch")
	# Off to the foe's left (its own frame: it faces -z).
	watcher.look_target = watcher.global_position + watcher.global_basis.orthonormalized() * Vector3(-4.0, 1.5, -1.0)
	for i in 40:
		watcher.apply_motion(&"locomotion", 0.0, Vector2.ZERO, DT)
	var look: Vector2 = watcher.get("_look")
	_check(look.x > 0.7, "a foe's head turns to the hero off to its left (%.2f rad)" % look.x)
	for husk in husks:
		husk.queue_free()
	await physics_frame


func _distant_layers() -> void:
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.make_current()
	var husk := _spawn(HUSK, Vector3(0, 0, -32))
	await physics_frame
	var rig: Node3D = husk.get("_rig")
	rig.look_target = rig.global_position + Vector3(-4.0, 1.5, -1.0)
	rig.accent(&"settle")
	rig.set("_twitch_timer", 1.0)
	var initial_look: Vector2 = rig.get("_look")
	var first_gait: float = rig.gait_clock
	rig.apply_motion(&"locomotion", 0.0, Vector2(0, -0.4), DT)
	var held_look: Vector2 = rig.get("_look")
	var held_twitch: float = rig.get("_twitch_timer")
	var held_accent: float = rig.get("_accent_age")
	var second_gait: float = rig.gait_clock
	rig.apply_motion(&"locomotion", 0.0, Vector2(0, -0.4), DT)
	_check(held_look == initial_look and not held_look.is_equal_approx(rig.get("_look")),
			"far head aim advances every other physics tick")
	_check(held_twitch == 1.0 and is_equal_approx(rig.get("_twitch_timer"), 1.0 - 2.0 * DT)
			and held_accent == 0.0 and is_equal_approx(rig.get("_accent_age"), 2.0 * DT),
			"far twitch and accent clocks retain elapsed time")
	_check(first_gait != second_gait and second_gait != rig.gait_clock,
			"far gait advances on both physics ticks")
	camera.position = Vector3(0, 0, -25)
	var distant_look: Vector2 = rig.get("_look")
	rig.apply_motion(&"locomotion", 0.0, Vector2(0, -0.4), DT)
	_check(not distant_look.is_equal_approx(rig.get("_look")),
			"approaching the camera restores per-tick updates")
	husk.queue_free()
	camera.queue_free()
	await physics_frame


func _bone(rig: Node3D, bone: String) -> Vector3:
	var sk: Skeleton3D = rig.skeleton
	return rig.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone(bone)).origin))


## How far the chest leans forward of upright (radians).
func _chest_pitch(rig: Node3D) -> float:
	var sk: Skeleton3D = rig.skeleton
	var up := sk.get_bone_global_pose(sk.find_bone("Chest")).basis.y.normalized()
	return atan2(-up.z, up.y)


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
