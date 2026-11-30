extends SceneTree
## Every flight of stairs in every zone can be walked up and down without a jump: the hero is put
## a metre before the first step, holds forward and must reach the top landing; then turns and
## walks back down to the bottom. A body that only gets up by jumping fails.

const ZONES := ["res://scenes/zones/crossing.tscn", "res://scenes/zones/belfry.tscn", "res://scenes/zones/hamlet.tscn"]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for path in ZONES:
		await _zone(path)
	print("Stairs: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _zone(path: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	var area: Node3D = current_scene.get("_area")
	while not area.active:
		await physics_frame
	for foe: Node in area.enemies():
		foe.set("ai_enabled", false)
		(foe as Node3D).global_position += Vector3(0, -200, 0)
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterBody3D = current_scene.get_node("Player")
	if area.zone_id == "crossing":
		# The way up to the ring is kept by the warden until the Grown-Together falls.
		area.progress["boss_done"] = true
		for i in 60 * 3:
			await physics_frame
		await _foes_climb(area, player)
	var index := 0
	for flight: Dictionary in area.stair_runs:
		index += 1
		var label := "%s, flight %d (%.1f m up over %.1f m)" % [area.zone_id, index, flight.rise, flight.run]
		var up := await _walk(area, player, flight, true)
		_check(up.reached and not up.jumped, "%s: walked up (top %.2f of %.2f, %.1f s)" % [label, up.height, flight.rise, up.time])
		var down := await _walk(area, player, flight, false)
		_check(down.reached and not down.jumped, "%s: walked down (%.1f s)" % [label, down.time])


## Foes of each build walk the same flight through their own motor (scripted, AI off).
func _foes_climb(area: Node3D, player: CharacterBody3D) -> void:
	var flight: Dictionary = area.stair_runs[0]
	var direction: Vector3 = flight.direction
	player.global_position = area.to_global(flight.from - direction * 6.0 + Vector3(4, 0.05, 0))
	for path in ["husk", "spearman", "ghoul", "brute", "watchman", "hooker"].map(func(n: String) -> String: return "res://scenes/expedition/enemies/%s.tscn" % n):
		if not ResourceLoader.exists(path):
			continue
		var foe: CharacterBody3D = (load(path) as PackedScene).instantiate()
		foe.set("ai_enabled", false)
		foe.set("player", player)
		current_scene.add_child(foe)
		foe.global_position = area.to_global(flight.from - direction * 1.2 + Vector3(0, 0.05, 0))
		(foe.get_node("Heading") as Node3D).global_rotation.y = atan2(-direction.x, -direction.z)
		for i in 4:
			await physics_frame
		var top_y := area.to_global(flight.from).y + float(flight.rise)
		var reached := false
		for i in 60 * 10:
			foe.set("scripted_motion", area.global_basis * direction * 1.6)
			await physics_frame
			if foe.global_position.y > top_y - 0.1:
				reached = true
				break
		_check(reached, "%s walks up the crossing's stairs (%.2f of %.2f m)" % [path.get_file().get_basename(), foe.global_position.y - area.to_global(flight.from).y, flight.rise])
		foe.queue_free()
		await physics_frame


func _walk(area: Node3D, player: CharacterBody3D, flight: Dictionary, upward: bool) -> Dictionary:
	var direction: Vector3 = flight.direction
	var bottom: Vector3 = flight.from
	var top: Vector3 = bottom + direction * flight.run + Vector3(0, flight.rise, 0)
	# Approach from the floor a metre out where there is room; a flight against a wall (inside
	# a house) is started on its first or last tread instead.
	var tread: float = flight.run / maxf(1.0, round(flight.rise / 0.3))
	var foot := bottom - direction * 1.0
	if _enclosed(area, player, foot) or not _supported(area, player, foot):
		foot = bottom + direction * tread * 0.5 + Vector3(0, flight.rise / round(flight.rise / 0.3), 0)
	var head := top + direction * 0.4
	if _enclosed(area, player, head) or not _supported(area, player, head):
		head = top - direction * tread * 0.5
	var start := area.to_global((foot if upward else head) + Vector3(0, 0.05, 0))
	var goal := area.to_global(top + direction * 0.3) if upward else area.to_global(foot)
	if not upward and foot.y > bottom.y + 0.01:
		goal = area.to_global(foot)
	var heading := direction if upward else -direction
	player.global_position = start
	player.velocity = Vector3.ZERO
	var camera: Node3D = player.get_node("CameraRig")
	camera.rotation.y = atan2(-heading.x, -heading.z)
	for i in 6:
		await physics_frame
	Input.action_press(&"move_forward", 1.0)
	var result := {reached = false, jumped = false, height = 0.0, time = 0.0}
	var airborne := 0
	var base_y := area.to_global(bottom).y
	for i in 60 * 8:
		await physics_frame
		camera.rotation.y = atan2(-heading.x, -heading.z)
		airborne = 0 if player.is_on_floor() else airborne + 1
		# Leaving the floor for more than a third of a second on a flight is a jump or a fall.
		if airborne > 20:
			result.jumped = true
		result.height = maxf(result.height, player.global_position.y - base_y)
		var flat := Vector2(player.global_position.x - goal.x, player.global_position.z - goal.z)
		if flat.length() < 0.6 and absf(player.global_position.y - goal.y) < 0.4:
			result.reached = true
			result.time = i / 60.0
			break
	Input.action_release(&"move_forward")
	if not result.reached:
		result.time = 8.0
	return result


## Whether there is floor under an area-space point (a flight may leave sideways at its top).
func _supported(area: Node3D, player: CharacterBody3D, at: Vector3) -> bool:
	var from := area.to_global(at + Vector3(0, 0.3, 0))
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -0.6, 0), 1, [player.get_rid()])
	return not player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Whether the hero's body would overlap the world standing at an area-space point.
func _enclosed(area: Node3D, player: CharacterBody3D, at: Vector3) -> bool:
	var holder: CollisionShape3D = player.get_node("CollisionShape3D")
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = holder.shape
	query.transform = Transform3D(Basis(), area.to_global(at) + holder.position + Vector3(0, 0.08, 0))
	query.exclude = [player.get_rid()]
	return not player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
