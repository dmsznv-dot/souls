extends SceneTree
## The road's end (docs/story.md): at the Flooded Crossing the warden keeps the way up while the
## Grown-Together lives and speaks to the hero; once it has fallen he stands aside, the ring over
## the rock opens and leads to the Wastes. There the fog lets the hero go only toward the light,
## the light is the lantern over the grave, and lying down there ends the road at the court.

const CROSSING := "res://scenes/zones/crossing.tscn"

var _checks := 0
var _failures := 0
var _lines: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_crossing()
	await _test_wastes()
	# The court starts loading the ruins behind it; quitting mid-load floods the log.
	for path in ["res://scenes/expedition/outer_ruins_area.tscn", "res://scenes/forest/forest_area.tscn"]:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
	await _ticks(30)
	print("Ending: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _hold_toward(player: CharacterBody3D, goal: Vector3, seconds: float, near: float) -> bool:
	var camera: Node3D = player.get_node("CameraRig")
	Input.action_press(&"move_forward", 1.0)
	var reached := false
	for i in int(seconds * 60.0):
		var to_goal := goal - player.global_position
		camera.rotation.y = atan2(-to_goal.x, -to_goal.z)
		await physics_frame
		if Vector2(to_goal.x, to_goal.z).length() < near and absf(to_goal.y) < 0.6:
			reached = true
			break
	Input.action_release(&"move_forward")
	return reached


func _test_crossing() -> void:
	change_scene_to_file(CROSSING)
	await scene_changed
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	area.story.connect(func(text: String) -> void: _lines.append(text))
	for foe: Node in area.enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterBody3D = current_scene.get_node("Player")
	var foot: Vector3 = area.UP_FROM - Vector3(1.6, 0, 0)
	player.global_position = area.to_global(foot + Vector3(0, 0.05, -1.4))
	await _ticks(10)
	var portal: Node3D = area.portal
	_check(is_instance_valid(area.warden) and area.warden.position.distance_to(area.WARDEN_SEAT) < 0.4 and not portal.is_open,
			"the warden sits by the hut, keeps the steps, and the ring is shut while the Grown-Together lives")
	_check(not area.warden.is_in_group(&"enemies") and area.enemies().all(func(f: Node) -> bool: return f.name != "Warden"), "he is no foe")
	var top: Vector3 = portal.to_global(portal.THRESHOLD)
	var up := await _hold_toward(player, top, 4.0, 0.8)
	_check(not up and player.global_position.y < area.to_global(area.UP_FROM).y + 0.5, "the hero cannot get past him onto the stairs (%.2f m up)" % (player.global_position.y - area.to_global(area.UP_FROM).y))
	_check(_lines.any(func(t: String) -> bool: return t.begins_with("WARDEN:") and t.contains("square")), "he says the thing in the square must die first")
	area.progress["boss_done"] = true
	await _ticks(60 * 4)
	_check(portal.is_open and area._barrier.disabled, "with it fallen he lets the hero by and the ring opens")
	player.global_position = area.to_global(foot + Vector3(0, 0.05, 0))
	await _ticks(5)
	up = await _hold_toward(player, top, 8.0, 0.8)
	_check(up, "the hero walks up onto the rock")
	await _ticks(10)
	_check(portal.can_enter(), "and can step into the ring there")
	portal.entered.emit()
	var arrived := false
	for i in 60 * 6:
		await process_frame
		if current_scene != null and current_scene.name == "Wastes":
			arrived = true
			break
	_check(arrived, "the ring leads to the Wastes")


func _test_wastes() -> void:
	if current_scene == null or current_scene.name != "Wastes":
		change_scene_to_file("res://scenes/wastes/wastes.tscn")
		await scene_changed
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	_lines.clear()
	area.story.connect(func(text: String) -> void: _lines.append(text))
	await _ticks(10)
	var player: CharacterBody3D = current_scene.get_node("Player")
	var env: Environment = null
	for node in root.find_children("*", "WorldEnvironment", true, false):
		env = (node as WorldEnvironment).environment
	_check(env != null and env.fog_enabled and env.fog_density >= 0.08, "the Wastes are deep in fog (density %.3f)" % (env.fog_density if env else 0.0))
	var beacon: MeshInstance3D = area.find_child("BeamCore", true, false)
	_check(beacon != null and (beacon.material_override as BaseMaterial3D).disable_fog, "the light over the grave shows through the fog")
	# Away from the light the fog only gives the hero back.
	var grave: Vector3 = area.to_global(area.GRAVE)
	player.global_position = grave + Vector3(0, 0.05, area.REACH + 12.0)
	await _ticks(3)
	_check(area.distance_to_grave() <= area.REACH + 0.5, "walking away from the light leads nowhere (held at %.1f m)" % area.distance_to_grave())
	# The column: hardly there from the arrival, clear at the grave.
	player.global_position = area.to_global(Vector3(0, 0.05, 0))
	await _ticks(3)
	var far: float = area.beam_clarity()
	player.global_position = grave + Vector3(0, 0.05, 30.0)
	await _ticks(3)
	var mid: float = area.beam_clarity()
	var reached := await _hold_toward(player, area.to_global(area.BENCH + Vector3(0, 0, 0.6)), 20.0, 1.2)
	var near: float = area.beam_clarity()
	_check(far < 0.1 and mid > far and near > 0.85, "the cold light is dim through the fog and clearer on the way (%.2f, %.2f, %.2f)" % [far, mid, near])
	_check(reached, "the road leads to the grave and the bench beside it")
	_check(_lines.has("Fog. Somewhere ahead, a light."), "the arrival is spoken (%s)" % [_lines])
	_check(area.can_sit(), "at the bench the hero can sit")
	area.sit_down()
	await _ticks(60 * 3)
	var skeleton: Skeleton3D = player.get_node("Heading/Rig").get("skeleton")
	var hips := skeleton.global_transform * skeleton.get_bone_global_pose(0).origin
	var seat_y: float = area.to_global(area.BENCH).y + area.SEAT_TOP
	_check(hips.y > seat_y - 0.05 and hips.y < seat_y + 0.3, "he sits on the bench (hips %.2f m over the seat)" % (hips.y - seat_y))
	var sword: Node3D = area.find_child("*", true, false)
	for node in area.find_children("*", "Node3D", true, false):
		if node.has_meta(&"leaning"):
			sword = node
	var stone: Vector3 = area.to_global(area.HEADSTONE)
	_check(sword != null and sword.has_meta(&"leaning") and sword.global_position.distance_to(stone) < 1.4,
			"his sword leans against the headstone (%.2f m)" % (sword.global_position.distance_to(stone) if sword else -1.0))
	var start_scene: String = area.START_SCENE
	var titles := false
	var ended := false
	var deadline := Time.get_ticks_msec() + 50000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(area) and area.find_child("Titles", true, false) != null:
			titles = true
		if current_scene != null and current_scene.scene_file_path == start_scene:
			ended = true
			break
	_check(titles, "the light swells into the titles")
	_check(ended, "and after them the road begins again at the court")


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
