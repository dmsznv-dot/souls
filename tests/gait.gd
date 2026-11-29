extends SceneTree
## Gait: the planted foot keeps pace with the ground. For the hero at walk, run and sprint and for
## every kind of foe at its closing speed, the foot that is down moves back against the body at
## 0.8 to 1.25 times the body's speed (it was up to 4.6 for foes playing a full run at any speed);
## the stride warp never makes a leg jump between frames; a body turning on the spot steps round.

const BODIES := {
	"hero": "res://scenes/duel/duel_player.tscn",
	"husk": "res://scenes/expedition/enemies/husk.tscn",
	"spearman": "res://scenes/expedition/enemies/spearman.tscn",
	"shieldbearer": "res://scenes/expedition/enemies/shieldbearer.tscn",
	"ghoul": "res://scenes/expedition/enemies/ghoul.tscn",
	"brute": "res://scenes/expedition/enemies/brute.tscn",
}
const HERO_SPEEDS := [2.0, 3.2, 4.5, 6.3]
const DT := 1.0 / 60.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	for key: String in BODIES:
		var body: Node3D = (load(BODIES[key]) as PackedScene).instantiate()
		root.add_child(body)
		await physics_frame
		body.set_physics_process(false)
		body.set_process(false)
		var rig: Node3D = body.get("_rig")
		# The base gait, without the foe's own traits (a limp is measured in rig_life.gd).
		rig.set("_traits", {})
		# The clip's own timing: the body stands still here, so planted feet would hold.
		rig.set("plant_enabled", false)
		var scale_world := absf(rig.global_basis.get_scale().z)
		var speeds: Array = HERO_SPEEDS if key == "hero" else [body.get("pursuit_speed"), 0.5 * float(body.get("pursuit_speed"))]
		var ratios := []
		var worst_jump := 0.0
		for v: float in speeds:
			var measured := _measure(rig, v / (rig.gait_reference * scale_world))
			ratios.append(snappedf(measured.stance * scale_world / v, 0.01))
			worst_jump = maxf(worst_jump, measured.jump)
		_check(ratios.all(func(r: float) -> bool: return r >= 0.8 and r <= 1.25),
				"%s: the planted foot keeps pace with the ground at %s m/s (foot / body %s)" % [key, speeds, ratios])
		_check(worst_jump < 0.25, "%s: no leg jumps between frames (largest foot move %.2f m in a frame)" % [key, worst_jump])
		if key != "hero":
			var turned := await _turn_on_spot(body, rig)
			_check(turned > 0.5, "%s: turning on the spot it steps round (%.2f gait cycles in a half turn)" % [key, turned])
		body.queue_free()
		await physics_frame
	print("Gait: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


## The planted foot's mean speed against the body (rig units per second) and the largest jump of a foot
## between frames, walking straight ahead with motion m.
func _measure(rig: Node3D, m: float) -> Dictionary:
	for i in 120:
		rig.apply_motion(&"locomotion", 0.0, Vector2(0, -m), DT)
	var sk: Skeleton3D = rig.skeleton
	var track := {"FootL": [], "FootR": []}
	for i in 360:
		rig.apply_motion(&"locomotion", 0.0, Vector2(0, -m), DT)
		for f: String in track:
			track[f].append(rig.to_local(sk.to_global(sk.get_bone_global_pose(sk.find_bone(f)).origin)))
	var speeds := []
	var jump := 0.0
	for f: String in track:
		var points: Array = track[f]
		var other: Array = track["FootR" if f == "FootL" else "FootL"]
		var low := INF
		for p: Vector3 in points:
			low = minf(low, p.y)
		for i in range(1, points.size()):
			jump = maxf(jump, (points[i] - points[i - 1]).length())
			if points[i].y < low + 0.07 and points[i - 1].y < low + 0.07 and points[i].y < other[i].y:
				speeds.append((points[i].z - points[i - 1].z) / DT)
	var total := 0.0
	for speed: float in speeds:
		total += speed
	return {stance = total / maxf(speeds.size(), 1.0), jump = jump}


## Half a turn in place at the foes' turn rate; how far the gait clock runs.
func _turn_on_spot(body: Node3D, rig: Node3D) -> float:
	var heading: Node3D = body.get_node("Heading")
	for i in 60:
		rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, DT)
	var cycles := 0.0
	var previous: float = rig.gait_clock
	var turned := 0.0
	while turned < PI:
		heading.rotation.y += 5.0 * DT
		turned += 5.0 * DT
		rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, DT)
		cycles += absf(wrapf(rig.gait_clock - previous, -0.5, 0.5))
		previous = rig.gait_clock
	return cycles


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
