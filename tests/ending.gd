extends SceneTree
## The road's end (docs/story.md): at the Flooded Crossing the warden sits by the hut and
## speaks (he bars nothing); past the crossing one climb leads onto the Proving, still until
## the Grown-Together falls; then three waves, the plate's rise to the Summit, the double, and
## touching its body carries the hero into the Wastes: a road through the fog to a cold column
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
	var player: CharacterBody3D = current_scene.get_node("Player")
	_check(area.enemies().is_empty(), "no foe waits on the islet")
	_check(is_instance_valid(area.fear) and area.fear.seat_position().distance_to(area.to_global(area.FEAR_SEAT)) < 0.4,
			"Fear sits on a stone by the crossing's fire")
	_check(is_instance_valid(area.bonfire) and area.bonfire.position.distance_to(area.FIRE) < 0.1, "the third bonfire burns on the islet")
	player.global_position = area.rest_transform().origin
	await _ticks(20)
	_check(_lines.is_empty() and not area.fear.can_talk(), "from the fire, Fear does not speak up")
	# Beside it: five quiet lines in its shaking minor voice, ^страшно^ red, underlined, trembling.
	var fear: Node3D = area.fear
	var to_fire: Vector3 = area.to_global(area.FIRE) - fear.seat_position()
	player.global_position = fear.seat_position() + to_fire.normalized() * 1.1 + Vector3.UP * 0.1
	await _ticks(4)
	_check(fear.can_talk() and fear.busy(), "beside it, Fear can be spoken to (the fire's rest waits)")
	# Before the Grown-Together has fallen: one line, and it stays.
	area.progress.erase("boss_done")
	var early: Array[String] = []
	fear.talk()
	var early_deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < early_deadline and fear.phase != &"waiting":
		await process_frame
		var said: String = fear.speech.shown_text()
		if said != "" and (early.is_empty() or early[-1] != said):
			early.append(said)
	await _ticks(10)
	_check(early.size() == 1 and early[0].begins_with("Если ты уж решил идти до конца") and fear.phase == &"waiting"
			and is_instance_valid(fear.get("_rig")) and fear.can_talk(),
			"come before the hamlet's boss falls, Fear says it is not finished yet and stays (%s)" % [early])
	area.progress["boss_done"] = true
	var frights := [0]
	fear.speech.fright.connect(func() -> void: frights[0] += 1)
	var heard: Array[String] = []
	var red := false
	fear.talk()
	var talk_deadline := Time.get_ticks_msec() + 90000
	while Time.get_ticks_msec() < talk_deadline and fear.phase != &"done":
		await process_frame
		var shown: String = fear.speech.shown_text()
		if shown != "" and (heard.is_empty() or heard[-1] != shown):
			heard.append(shown)
		if fear.speech.get("_label").text.contains("[color=#e23a32][u]"):
			red = true
	_check(heard.size() == 5 and heard[0] == "Знаешь..." and heard[1] == "Мне очень страшно." and heard[4].begins_with("Тут так тихо"),
			"Fear says its five lines, the marks gone from the text (%s)" % [heard])
	var parsed: Array = fear.speech._parse("Мне очень ^страшно^.")
	_check(red and frights[0] == 1 and parsed[1][10] == 4 and parsed[1][0] == 0 and parsed[1][17] == 0,
			"^страшно^ is frightened: red and underlined, with a shiver, the rest plain (%d)" % frights[0])
	_check(fear.speech._has_bank(&"fear", &"scared") and fear.speech._has_bank(&"fear", &"tremble")
			and ResourceLoader.exists("res://assets/audio/speech/fear/shiver.wav"), "in its own scared voice, trembling on the word")
	_check(fear.phase == &"done" and _lines.is_empty(), "then it comes apart")
	# It bars nothing: the walk on to the far bank is open.
	var walk := area.to_global(Vector3(0, -2.95, -57.5))
	var far_bank := area.to_global(Vector3(0, -2.95, -78.0))
	var through := await _hold_toward(player, walk, 8.0, 1.0) and await _hold_toward(player, far_bank, 12.0, 1.2)
	_check(through, "the hero can walk on past it to the far bank")


func _test_belfry() -> void:
	change_scene_to_file(BELFRY)
	await scene_changed
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	_lines.clear()
	area.story.connect(func(text: String) -> void: _lines.append(text))
	var player: CharacterBody3D = current_scene.get_node("Player")
	var hero_combat: Node = player.get_node("Combat")
	hero_combat.max_health = 100000.0
	hero_combat.health = 100000.0
	# One climb from the gorge to the Proving.
	player.global_position = area.to_global(Vector3(0, 0.05, -3.0))
	await _ticks(5)
	var up := await _hold_toward(player, area.to_global(area.ARENA + Vector3(0, 0, 8.0)), 12.0, 1.2)
	_check(up and area.on_proving(), "one straight climb from the gorge onto the Proving")
	await _ticks(30)
	_check(area.wave < 0 and area.enemies().is_empty() and area.lift_state == &"idle",
			"before the Grown-Together falls the Proving is still and its plate dead")
	# With it fallen, stepping onto the Proving wakes three waves, one after another.
	area.progress["boss_done"] = true
	player.global_position = area.to_global(area.ARENA + Vector3(0, 0.05, 6.0))
	await _ticks(10)
	_check(area.wave == 0 and area.wave_left() >= 4, "with it fallen, the first wave comes (%d foes)" % area.wave_left())
	# They climb out of the ground one after another, not all at once in front of him.
	var rising := 0
	for foe: Node in area.enemies():
		var rig := foe.get_node_or_null(^"Heading/Rig") as Node3D
		if rig != null and (not rig.visible or rig.position.y < -0.3) and not foe.get("ai_enabled"):
			rising += 1
	_check(rising >= 2, "the wave climbs out of the ground in turn (%d still below)" % rising)
	# The waves keep to the Proving: lured to the stair, they stop at its head and do not go home.
	player.global_position = area.to_global(area.ARENA + Vector3(0, -1.6, area.ARENA_HALF + 4.5))
	await _ticks(300)
	var kept := 0
	for foe: Node in area.enemies():
		var here: Vector3 = area.to_local(foe.global_position) - area.ARENA
		if here.y > -0.6 and absf(here.z) < area.ARENA_HALF + 0.2 and foe.mode != foe.Mode.RETURN:
			kept += 1
	_check(kept == area.enemies().size(), "with the hero down the stair, the wave stays up on the Proving (%d of %d)" % [kept, area.enemies().size()])
	player.global_position = area.to_global(area.ARENA + Vector3(0, 0.05, 6.0))
	await _ticks(10)
	var waves_seen := 0
	for round in 3:
		if area.wave_left() > 0:
			waves_seen += 1
		for foe: Node in area.enemies():
			var c: Node = foe.get_node("Combat")
			if c.health > 0.0:
				c.fall_to_death()
		await _ticks(10)
	_check(waves_seen == 3 and area.progress.get("proving_done", false) and area.lift_state == &"ready",
			"three waves, and when the last falls the plate wakes (%d waves)" % waves_seen)
	for foe: Node in area.enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
		(foe as Node3D).visible = false
	# Standing on the plate carries the hero up through the storm and docks at the Summit.
	player.global_position = area.to_global(area.ARENA + Vector3(0, 0.3, 0))
	var deadline := Time.get_ticks_msec() + 30000
	var rose := false
	while Time.get_ticks_msec() < deadline:
		await physics_frame
		if area.lift_state == &"rising":
			rose = true
		if area.lift_state == &"docked":
			break
	await _ticks(20)
	var height: float = area.to_local(player.global_position).y
	_check(rose and area.lift_state == &"docked" and area.on_summit() and height > area.SKY_Y - 0.5,
			"the plate rises with the hero on it and docks into the Summit (%.1f m up)" % height)
	var double: Node = area.double
	_check(is_instance_valid(double) and area.fight and double.get("ai_enabled"), "the double waits there and the fight begins")
	_check(double.has_meta(&"top_bar") and double.find_child("DoubleCrown", true, false) is OmniLight3D
			and double.find_child("DoubleFeet", true, false) is OmniLight3D, "the double is lit red from above and below and has the boss bar")
	var combat: Node = double.get_node("Combat")
	_check(combat.max_health * (combat.lives + 1) >= 900.0, "the double has three health bars (%.0f each)" % combat.max_health)
	player.global_position = double.global_position + Vector3(0, 0.05, 1.5)
	await _ticks(3)
	_check(not area.can_touch(), "the double cannot be touched while it stands")
	for attempt in 12:
		if combat.health <= 0.0:
			break
		combat.health = 1.0
		combat.receive_attack(hero_combat, load("res://scenes/duel/combat/heavy.tres"))
		await _ticks(30)
	await _ticks(60)
	_check(area.progress.get("double_done", false) and not area.fight, "the double falls and the fight ends")
	player.global_position = double.global_position + Vector3(0, 0.05, 1.2)
	await _ticks(5)
	_check(area.can_touch(), "the hero can touch its body")
	area.touch()
	var arrived := false
	deadline = Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.name == "Wastes":
			arrived = true
			break
	_check(arrived, "touching it carries the hero into the Wastes")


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
	_check(_lines.is_empty(), "no captions over the Wastes (%s)" % [_lines])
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
	preload("res://scenes/game/run.gd").save(&"court")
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
	_check(ended and start_scene == "res://scenes/menu/title.tscn" and not preload("res://scenes/game/run.gd").has_save(),
			"and after them the title screen; the run's save is gone")


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
