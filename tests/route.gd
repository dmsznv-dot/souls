extends SceneTree
## The way straight on from the bonfire, walked in the Thornwood as it is played (all zones
## together, not each alone): down to the crossing, over both walks to the far bank, up its
## steps into the belfry's gorge, through the crypt and the bell hall and up onto the bell
## square. Each leg is walked on foot through the zone's own geometry; a wall, a bound of one
## zone standing in the next, or a step that cannot be climbed fails it.

const FOREST := "res://scenes/forest/forest.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(FOREST)
	await scene_changed
	var area: Node = current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	var player: CharacterBody3D = current_scene.get_node("Player")
	var hero: Node = player.get_node("Combat")
	hero.max_health = 100000.0
	hero.health = 100000.0
	var crossing: Node3D = area.crossing
	var belfry: Node3D = area.belfry
	# Foes stay out of the way: this is about the ground.
	for zone: Node3D in [crossing, belfry]:
		while not zone.prepared:
			player.global_position = zone.to_global(zone.entry_local + Vector3(0, 0.3, 0))
			await physics_frame
		for foe: Node in zone.enemies():
			foe.process_mode = Node.PROCESS_MODE_DISABLED
			(foe as Node3D).visible = false
	var legs := [
		["the crossing's far walk", crossing, Vector3(0, -2.95, -56.0), Vector3(0, -2.95, -76.0)],
		["the far bank's steps", crossing, Vector3(0, -2.95, -80.0), crossing.EXIT + Vector3(0, 0.05, 2.0)],
		["into the belfry's gorge", crossing, crossing.EXIT + Vector3(0, 0.05, 2.0), crossing.EXIT + Vector3(0, 0.05, -6.0)],
		["through the gorge into the crypt", belfry, Vector3(0, 0.05, -2.0), Vector3(0, belfry.FLOOR_Y + 0.05, -20.0)],
		["the bell hall's stairs", belfry, Vector3(0, belfry.FLOOR_Y + 0.05, -31.5), Vector3(0, belfry.HALL_Y + 0.05, -40.5)],
		["the stairs to the exit", belfry, Vector3(0, belfry.HALL_Y + 0.05, -49.5), belfry.EXIT + Vector3(0, 0.05, 1.0)],
		["the climb to the bell square", belfry, belfry.EXIT + Vector3(0, 0.05, 1.0), belfry.SQUARE + Vector3(0, 0.05, 8.0)],
	]
	for leg: Array in legs:
		var zone: Node3D = leg[1]
		var ok := await _walk(player, zone.to_global(leg[2]), zone.to_global(leg[3]))
		_check(ok[0], "%s: walked through (%.1f m short)" % [leg[0], ok[1]])
	print("Route: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _walk(player: CharacterBody3D, from: Vector3, to: Vector3) -> Array:
	player.global_position = from
	player.velocity = Vector3.ZERO
	var camera: Node3D = player.get_node("CameraRig")
	for i in 5:
		await physics_frame
	Input.action_press(&"move_forward", 1.0)
	var best := INF
	var reached := false
	for i in 60 * 14:
		var to_goal := to - player.global_position
		camera.rotation.y = atan2(-to_goal.x, -to_goal.z)
		await physics_frame
		var flat := Vector2(to_goal.x, to_goal.z).length()
		best = minf(best, flat)
		if flat < 1.0 and absf(to_goal.y) < 0.8:
			reached = true
			break
	Input.action_release(&"move_forward")
	return [reached, best]


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
