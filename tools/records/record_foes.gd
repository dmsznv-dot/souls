extends SceneTree
## Comparable recordings of a foe's body (docs/npc-rigs.md, stage 0): the same route for every
## run. Stand, walk in at its own speed, stop hard, turn 150 degrees on the spot, stand, take a
## light blow from the front, a heavy one from the left, recover. The body goes through its own
## motor and rig (guard.scripted_motion), so what is recorded is what the game shows.
##
##   xvfb-run -a godot --rendering-driver opengl3 --path . --fixed-fps 30 \
##       --write-movie out/frames.png --script res://tools/records/record_foes.gd
##
## Env: KIND (husk, spearman, ghoul, brute, ...), VIEW (side | game), METRICS (json path).
## The script also writes stance metrics: for each foot's stance on the walk, how far the
## planted foot slid on the ground (world metres) and how far its sole sat off the floor.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const ENEMIES := "res://scenes/expedition/enemies/%s.tscn"
const LIGHT := "res://scenes/duel/combat/light.tres"
const HEAVY := "res://scenes/duel/combat/heavy.tres"
## Seconds of each beat of the route.
const ROUTE := [[1.0, &"stand"], [3.0, &"walk"], [1.0, &"stop"], [1.2, &"turn"], [1.0, &"stand"],
	[1.6, &"light"], [3.0, &"heavy"]]

var foe: CharacterBody3D
var hero: CharacterBody3D
var camera: Camera3D
var rig: Node3D
var _tick := 0
var _feet := {"FootL": [], "FootR": []}
var _beat := &""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	# The duel's own script and its guard step aside.
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old := current_scene.get_node_or_null("Guard")
	if old != null:
		old.set("ai_enabled", false)
		old.global_position = Vector3(40, 0.02, 40)
		old.visible = false
	hero = current_scene.get_node("Player")
	hero.set("can_fight", false)
	hero.global_position = Vector3(0, 0.02, 30.0)
	var kind := OS.get_environment("KIND")
	foe = (load(ENEMIES % (kind if kind != "" else "husk")) as PackedScene).instantiate()
	foe.set("ai_enabled", false)
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 4.0)
	rig = foe.get_node("Heading/Rig")
	camera = Camera3D.new()
	camera.fov = 45.0
	current_scene.add_child(camera)
	camera.make_current()
	for hud in current_scene.get_children():
		if hud is CanvasLayer:
			hud.visible = false
	var speed: float = foe.get("pursuit_speed")
	var heading: Node3D = foe.get_node("Heading")
	heading.rotation.y = 0.0
	for beat: Array in ROUTE:
		_beat = beat[1]
		var ticks := int(beat[0] * 60.0)
		for t in ticks:
			match _beat:
				&"stand", &"stop":
					foe.set("scripted_motion", Vector3.ZERO)
				&"walk":
					foe.set("scripted_motion", -heading.global_basis.z * speed)
				&"turn":
					foe.set("scripted_motion", Vector3.ZERO)
					heading.rotation.y = move_toward(heading.rotation.y, deg_to_rad(150.0), 4.0 / 60.0)
			if t == 10 and _beat in [&"light", &"heavy"]:
				_strike(_beat == &"heavy")
			await physics_frame
			_record()
			_frame_camera()
	_report()
	quit(0)


## A blow from the hero: the light from in front, the heavy from the foe's left.
func _strike(heavy: bool) -> void:
	var heading: Node3D = foe.get_node("Heading")
	var side := -heading.global_basis.z
	if heavy:
		# From the foe's flank on the far side from the side camera, so the hero never hides it.
		side = heading.global_basis.x if heading.global_basis.x.x < 0.0 else -heading.global_basis.x
	hero.global_position = foe.global_position + side * 1.4
	var combat: Node = foe.get_node("Combat")
	combat.set("max_health", 100000.0)
	combat.set("health", 100000.0)
	combat.receive_attack(hero.get_node("Combat"), load(HEAVY if heavy else LIGHT))


func _frame_camera() -> void:
	var at := foe.global_position
	if OS.get_environment("VIEW") == "game":
		camera.global_position = at + Vector3(2.2, 2.3, 4.2)
	else:
		camera.global_position = at + Vector3(4.2, 0.9, 0.0)
	camera.look_at(at + Vector3(0, 0.85, 0))


func _record() -> void:
	_tick += 1
	if _beat != &"walk":
		return
	var skeleton: Skeleton3D = rig.get("skeleton")
	for foot: String in _feet:
		var at := skeleton.to_global(skeleton.get_bone_global_pose(skeleton.find_bone(foot)).origin)
		(_feet[foot] as Array).append(at)


## Stance: the lower foot (the other at least 2 cm higher). Slip: the horizontal distance it
## covers over the middle of its stance (the first and last fifth, the roll onto and off the
## foot, left out).
func _report() -> void:
	var slips := []
	var soles := []
	for foot: String in _feet:
		var points: Array = _feet[foot]
		var other: Array = _feet["FootR" if foot == "FootL" else "FootL"]
		var low := INF
		for p: Vector3 in points:
			low = minf(low, p.y)
		var start := -1
		for i in points.size():
			var down: bool = points[i].y < other[i].y - 0.02
			if down and start < 0:
				start = i
			elif not down and start >= 0:
				var span := i - start
				if span >= 6 and start > 30:
					var a: Vector3 = points[start + span / 5]
					var b: Vector3 = points[i - 1 - span / 5]
					slips.append(snappedf(Vector2(b.x - a.x, b.z - a.z).length(), 0.001))
				start = -1
		soles.append(snappedf(low, 0.001))
	slips.sort()
	var result := {
		"kind": OS.get_environment("KIND"), "stances": slips.size(),
		"slip_median": slips[slips.size() / 2] if slips.size() > 0 else -1.0,
		"slip_max": slips[-1] if slips.size() > 0 else -1.0, "slips": slips, "ankle_low": soles,
	}
	print("RECORD ", JSON.stringify(result))
	var path := OS.get_environment("METRICS")
	if path != "":
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(result, "  "))
