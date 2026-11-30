extends SceneTree
## The Ashen Hamlet stands on a cliff (docs/branches.md): no invisible walls at its sides or
## far end; a hero who walks off the edge falls and is lost.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for edge: Array in [["west side", Vector3(-20.0, 0.05, -58.0), Vector3(-1, 0, 0)], ["east side", Vector3(17.0, 0.05, -24.0), Vector3(1, 0, 0)],
			["far end", Vector3(-2.0, 0.05, -100.0), Vector3(0, 0, -1)]]:
		await _walk_off(edge[0], edge[1], edge[2])
	print("Cliff: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _walk_off(label: String, from: Vector3, toward: Vector3) -> void:
	change_scene_to_file("res://scenes/zones/hamlet.tscn")
	await scene_changed
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	for foe: Node in area.enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterBody3D = current_scene.get_node("Player")
	player.global_position = area.to_global(from)
	var camera: Node3D = player.get_node("CameraRig")
	var dir := area.global_basis * toward
	for i in 5:
		await physics_frame
	Input.action_press(&"move_forward", 1.0)
	var fell := false
	for i in 60 * 6:
		camera.rotation.y = atan2(-dir.x, -dir.z)
		await physics_frame
		if player.get_node("Combat").health <= 0.0:
			fell = true
			break
	Input.action_release(&"move_forward")
	_check(fell, "walking off the %s, the hero goes over the cliff (%.1f m down)" % [label, area.to_local(player.global_position).y])


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
