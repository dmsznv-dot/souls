extends SceneTree
## The road's end (docs/story.md): at the Flooded Crossing the warden sits by the hut and
## speaks (he bars nothing); up past the roots of the belfry the bell square is empty and its
## bell dumb until the Grown-Together falls; then the double waits there, and once it falls
## the bell's toll carries the hero into the Wastes: a road through the fog to a cold column
## of light, a nameless grave and a bench; sitting there ends the road in the titles.

const CROSSING := "res://scenes/zones/crossing.tscn"
const BELFRY := "res://scenes/zones/belfry.tscn"

var _checks := 0
var _failures := 0
var _lines: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_crossing()
	await _test_belfry()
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
	_check(is_instance_valid(area.warden) and area.warden.position.distance_to(area.WARDEN_SEAT) < 0.4,
			"the warden sits by the hut between the walks")
	_check(area.enemies().all(func(f: Node) -> bool: return f.name != "Warden"), "he is no foe")
	player.global_position = area.to_global(area.WARDEN_SEAT + Vector3(0, 0.05, 2.0))
	await _ticks(20)
	_check(_lines.any(func(t: String) -> bool: return t.begins_with("WARDEN:") and t.contains("won't ring")), "before the Grown-Together falls he says the bell won't ring")
	# He bars nothing: the walk on to the far bank is open.
	var walk := area.to_global(Vector3(0, -2.95, -57.5))
	var far_bank := area.to_global(Vector3(0, -2.95, -78.0))
	var through := await _hold_toward(player, walk, 8.0, 1.0) and await _hold_toward(player, far_bank, 12.0, 1.2)
	_check(through, "the hero can walk on past him to the far bank")
	_lines.clear()
	area.progress["boss_done"] = true
	player.global_position = area.to_global(area.WARDEN_SEAT + Vector3(0, 0.05, 2.0))
	area.set("_warden_said", -INF)
	await _ticks(20)
	_check(_lines.any(func(t: String) -> bool: return t.contains("bell will answer")), "after it he sends the hero on to the bell")


func _test_belfry() -> void:
	change_scene_to_file(BELFRY)
	await scene_changed
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	_lines.clear()
	area.story.connect(func(text: String) -> void: _lines.append(text))
	for foe: Node in area.enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterBody3D = current_scene.get_node("Player")
	var hero_combat: Node = player.get_node("Combat")
	hero_combat.max_health = 100000.0
	hero_combat.health = 100000.0
	# The climb out of the roots onto the square.
	player.global_position = area.to_global(area.EXIT + Vector3(0, 0.05, -1.0))
	await _ticks(5)
	var up := await _hold_toward(player, area.to_global(area.SQUARE + Vector3(0, 0, 8.0)), 10.0, 1.2)
	_check(up and area.on_square(), "a long flight climbs from the roots onto the bell square")
	_check(not is_instance_valid(area.double), "before the Grown-Together falls the square is empty")
	player.global_position = area.to_global(area.GREAT_BELL + Vector3(0, 0.05, 1.6))
	await _ticks(5)
	_check(area.can_strike(), "the hero can reach the bell")
	area.strike()
	await _ticks(60)
	_check(_lines.any(func(t: String) -> bool: return t.contains("dull knock")) and current_scene.name != "Wastes",
			"and it gives back only a dull knock")
	# Once the Grown-Together has fallen the double waits there; stepping on starts the fight.
	area.progress["boss_done"] = true
	player.global_position = area.to_global(area.SQUARE + Vector3(0, 0.05, 10.5))
	await _ticks(10)
	var double: Node = area.double
	_check(is_instance_valid(double) and double.visible, "with it fallen, the double stands on the square")
	await _ticks(30)
	var start: float = double.global_position.distance_to(player.global_position)
	await _ticks(90)
	_check(area.fight and double.get("ai_enabled") and double.global_position.distance_to(player.global_position) < start - 3.0,
			"stepping onto the square starts the fight: the double comes at the hero")
	player.global_position = area.to_global(area.GREAT_BELL + Vector3(0, 0.05, 1.6))
	await _ticks(3)
	_check(not area.can_strike(), "the bell cannot be struck while the double stands")
	var combat: Node = double.get_node("Combat")
	# It rolls away from some blows: strike until one lands.
	for attempt in 12:
		if combat.health <= 0.0:
			break
		combat.health = 1.0
		combat.receive_attack(hero_combat, load("res://scenes/duel/combat/heavy.tres"))
		await _ticks(30)
	await _ticks(60)
	_check(area.progress.get("double_done", false) and not area.fight, "the double falls and the fight ends")
	player.global_position = area.to_global(area.GREAT_BELL + Vector3(0, 0.05, 1.6))
	await _ticks(5)
	_check(area.can_strike(), "now the bell can be struck")
	area.strike()
	var arrived := false
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.name == "Wastes":
			arrived = true
			break
	_check(arrived, "its toll carries the hero into the Wastes")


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
