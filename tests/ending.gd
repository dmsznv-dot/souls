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
	_check(is_instance_valid(area.warden) and not portal.is_open, "the warden keeps the way up and the ring is shut while the Grown-Together lives")
	var top: Vector3 = area.to_global(area.THRESHOLD)
	var up := await _hold_toward(player, top, 4.0, 0.8)
	_check(not up and player.global_position.y < area.to_global(area.UP_FROM).y + 0.5, "the hero cannot get past him onto the stairs (%.2f m up)" % (player.global_position.y - area.to_global(area.UP_FROM).y))
	_check(_lines.any(func(t: String) -> bool: return t.begins_with("WARDEN:") and t.contains("square")), "he says the thing in the square must die first")
	area.progress["boss_done"] = true
	await _ticks(60 * 4)
	_check(portal.is_open and area.warden.position.distance_to(area.WARDEN_ASIDE) < 0.1, "with it fallen he stands aside and the ring opens")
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
	var beacon: MeshInstance3D = area.find_child("Beacon", true, false)
	_check(beacon != null and (beacon.material_override as BaseMaterial3D).disable_fog, "the light over the grave shows through the fog")
	# Away from the light the fog only gives the hero back.
	var grave: Vector3 = area.to_global(area.GRAVE)
	player.global_position = grave + Vector3(0, 0.05, area.REACH + 12.0)
	await _ticks(3)
	_check(area.distance_to_grave() <= area.REACH + 0.5, "walking away from the light leads nowhere (held at %.1f m)" % area.distance_to_grave())
	# Toward it: the lines come in order and the grave is reached on foot.
	player.global_position = grave + Vector3(0, 0.05, 50.0)
	await _ticks(3)
	var reached := await _hold_toward(player, area.to_global(area.MOUND), 20.0, 2.0)
	_check(reached, "walking toward the light reaches the grave")
	_check(_lines.has("A crossroads. A stake. No stone.") and _lines.has("HERE LIES THE ONE WHO DID NOT GO"), "the crossroads and the sign are read on the way (%s)" % [_lines])
	_check(area.can_lie_down(), "at the grave the hero can lie down")
	area.lie_down()
	var start_scene: String = area.START_SCENE
	var lain: bool = area.lain
	var ended := false
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == start_scene:
			ended = true
			break
	_check(lain, "lying down ends the road")
	_check(ended, "and it begins again at the court")


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
