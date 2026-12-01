extends SceneTree
## The side ways from the Thornwood bonfire: the west branch (the Barrow Downs) and its story
## event, graves woken by the route taken, and what survives unloading.

const FOREST := "res://scenes/forest/forest.tscn"
const BARROWS := "res://scenes/zones/barrows.tscn"
const HAMLET := "res://scenes/zones/hamlet.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_side_way()
	await _test_routes()
	await _test_graves_by_route()
	await _test_stone_and_progress()
	await _test_hamlet_gate_and_routes()
	await _test_hamlet_doors()
	await _test_east_way()
	await _test_boss()
	print("Branches: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


## From the clearing the west way runs to the edge of the map; the downs are built as the
## player walks it, and the way stays shut until they are.
func _test_side_way() -> void:
	change_scene_to_file(FOREST)
	await scene_changed
	var area := current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var world = area.world
	var space := hero.get_world_3d().direct_space_state
	var clearing: Vector3 = area.to_global(world.point(world.CLEARING.x, world.CLEARING.z)) + Vector3(0, 0.3, 0)
	hero.global_position = clearing
	await _ticks(2)
	var gate_shut: bool = not area._side_gates[area.barrows].disabled
	_check(not area.barrows.prepared and gate_shut, "the way west is shut while the downs are not built")
	# By the bonfire both side zones build, one after the other, so a turn either way meets a
	# zone already there (docs/performance.md).
	await _until(func() -> bool: return area.barrows.prepared and area.hamlet.prepared, 3000)
	_check(area.barrows.prepared and area.hamlet.prepared, "standing at the bonfire builds both side zones, one after the other")
	# Walk the side way: the corridor is level and clear of trees.
	var mid: Vector3 = area.to_global(world.point(-34.0, world.WEST_Z)) + Vector3(0, 1.0, 0)
	var ray := PhysicsRayQueryParameters3D.create(clearing + Vector3(-14, 0.7, world.WEST_Z - world.CLEARING.z), mid, 1)
	_check(space.intersect_ray(ray).is_empty(), "the side way west is clear of trunks")
	hero.global_position = mid
	await _until(func() -> bool: return area.barrows.prepared)
	_check(area.barrows.prepared and area._side_gates[area.barrows].disabled, "walking it builds the downs and opens the way")
	hero.global_position = area.barrows.entrance_transform().origin + Vector3(0, 0.3, 0)
	await _ticks(20)
	_check(area.zone == &"barrows" and area.barrows.active and hero.is_on_floor(), "past the fence the player is in the Barrow Downs")
	_check(area.respawn_transform().origin.distance_to(area.entrance_transform().origin) < 0.1, "a fall there rises at the forest's edge (no bonfire lit)")
	# Near the bonfire they stay (no rebuilding while the player paces about); further back
	# along the road they are freed.
	hero.global_position = clearing
	await _ticks(40)
	_check(area.barrows.prepared, "back at the bonfire the downs stay built")
	hero.global_position = area.to_global(world.point(world.road_x(-100.0), -100.0)) + Vector3(0, 0.3, 0)
	await _until(func() -> bool: return not area.barrows.prepared)
	_check(not area.barrows.prepared, "further back along the road they are freed")


## Two ways to the circle, both walkable: along the ridge and down the hollow.
func _test_routes() -> void:
	change_scene_to_file(BARROWS)
	await scene_changed
	var area := current_scene.get_node("Area")
	await _until(func() -> bool: return area.prepared)
	await _ticks(30)
	var map: RID = (area.get_node("Content/Navigation") as NavigationRegion3D).get_navigation_map()
	var start: Vector3 = area.to_global(Vector3(0, 0, -3))
	var circle: Vector3 = area.to_global(area.point(0, -88))
	for route: Array in [["ridge", area.ridge_x(-55.0), 2.0], ["hollow", area.hollow_x(-55.0), -0.5]]:
		var via: Vector3 = area.to_global(area.point(route[1], -55.0))
		var first := NavigationServer3D.map_get_path(map, start, via, true)
		var second := NavigationServer3D.map_get_path(map, via, circle, true)
		var ok: bool = first.size() > 1 and second.size() > 1 and first[-1].distance_to(via) < 1.0 and second[-1].distance_to(circle) < 1.0
		var high: bool = via.y > route[2] if route[2] > 0.0 else via.y < route[2]
		_check(ok and high, "the %s leads to the circle (at %.1f m)" % [route[0], via.y])


## Which graves wake depends on the way taken; the zone never has more than its cap up.
func _test_graves_by_route() -> void:
	var woken := []
	for route: Array in [[-1, "ridge"], [1, "hollow"]]:
		change_scene_to_file(BARROWS)
		await scene_changed
		var area := current_scene.get_node("Area")
		await _until(func() -> bool: return area.prepared)
		var hero := current_scene.get_node("Player") as CharacterBody3D
		var combat := hero.get_node("Combat")
		combat.max_health = 100000.0
		combat.health = 100000.0
		hero.set_physics_process(false)
		var peak := 0
		for z in range(-10, -80, -2):
			var x: float = area.ridge_x(z) if route[0] < 0 else area.hollow_x(z)
			hero.global_position = area.to_global(area.point(x, z)) + Vector3(0, 0.1, 0)
			for i in 6:
				await physics_frame
				peak = maxi(peak, area.emergence.up_count())
		await _ticks(90)
		woken.append(area.emergence.state["woken"].keys())
		_check(peak <= area.emergence.cap, "the %s never has more than %d foes up (peak %d)" % [route[1], area.emergence.cap, peak])
		var risen := 0
		for point: Dictionary in area.emergence.points:
			if point.state >= area.emergence.State.ACTIVE:
				risen += 1
		_check(risen >= 2, "walking the %s raises the dead (%d)" % [route[1], risen])
	_check(woken[0].has(&"ridge") and not woken[0].has(&"hollow_b"), "the ridge wakes its own graves and passes the hollow's by (%s)" % [woken[0]])
	_check(woken[1].has(&"hollow_a") and woken[1].has(&"hollow_b") and not woken[1].has(&"ridge"), "the hollow wakes more groups (%s)" % [woken[1]])


## The marked stone turns once, opens the latched gate, and the downs remember it.
func _test_stone_and_progress() -> void:
	change_scene_to_file(BARROWS)
	await scene_changed
	var area := current_scene.get_node("Area")
	await _until(func() -> bool: return area.prepared)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var stories := []
	area.story.connect(func(text: String) -> void: stories.append(text))
	# The circle's graves already spent, so no burst interrupts the test.
	area.emergence.state["woken"][&"circle"] = true
	hero.global_position = area.to_global(area.point(0.0, -96.4)) + Vector3(0, 0.2, 0)
	await _ticks(10)
	_check(area.can_take_stone() and area._soul.visible, "at the circle, with no fight near, the soul stone floats over its stele and can be taken")
	_check(not area._gate_body.disabled, "the latched gate is shut before")
	area.take_stone()
	await _ticks(90)
	_check(area.progress.get("west_done", false) and area._gate_body.disabled and not area._soul.visible and stories.is_empty(),
		"taking it opens the latched gate; the ring is gone from the stele; no caption")
	area.take_stone()
	await _ticks(30)
	_check(not area.can_take_stone(), "it cannot be taken twice")
	# Spent graves and the story survive the zone being freed and built again.
	var point: Dictionary = area.emergence.points[0]
	area.emergence.state["spent"][point.id] = true
	area.unload()
	await _ticks(3)
	await area.prepare(hero, false)
	var again: Dictionary = area.emergence.points[0]
	_check(area._gate_body.disabled and not area._soul.visible, "built again, the gate is open and the stele empty")
	_check(again.state == area.emergence.State.SPENT, "a spent grave stays spent until a rest")
	area.reset_foes()
	await _ticks(2)
	_check(area.emergence.points[0].state == area.emergence.State.DORMANT and area.progress.get("west_done", false),
		"a rest puts the graves back to sleep; the story stays")


## The town's gate is shut until the west's stone is turned; then it opens for good. Two ways
## lead to the courtyard before the square: the streets, and through houses and over roofs.
func _test_hamlet_gate_and_routes() -> void:
	change_scene_to_file(HAMLET)
	await scene_changed
	var area := current_scene.get_node("Area")
	await _until(func() -> bool: return area.prepared)
	await _ticks(30)
	var space := (area as Node3D).get_world_3d().direct_space_state
	var through := PhysicsRayQueryParameters3D.create(area.to_global(Vector3(0, 1.2, -11.0)), area.to_global(Vector3(0, 1.2, -17.0)), 1)
	_check(not space.intersect_ray(through).is_empty() and not area._gate_body.disabled, "before the soul stone is set the town gate is shut")
	var hero_here := current_scene.get_node("Player") as CharacterBody3D
	hero_here.global_position = area.to_global(area.SOCKET + Vector3(0, 0.2, 1.2))
	await _ticks(3)
	_check(not area.can_set_stone(), "without the soul stone the socket takes nothing")
	area.progress["west_done"] = true
	await _ticks(3)
	_check(area.can_set_stone(), "carrying the stone, by the socket, it can be set")
	area.set_stone()
	await _ticks(20)
	var leaf: Node3D = area._gate_leaves[0]
	var early := absf(leaf.rotation.y)
	await _ticks(300)
	_check(area.progress.get("gate_set", false) and early < 1.0 and absf(leaf.rotation.y) > 1.5 and space.intersect_ray(through).is_empty(),
			"set in the socket, the gate swings open slowly (%.2f rad after 0.3 s) and stands open" % early)
	var map: RID = (area.get_node("Content/Navigation") as NavigationRegion3D).get_navigation_map()
	var start: Vector3 = area.to_global(Vector3(0, 0, -3))
	var forecourt: Vector3 = area.to_global(Vector3(4, 0, -70))
	var street := NavigationServer3D.map_get_path(map, start, forecourt, true)
	_check(street.size() > 1 and street[-1].distance_to(forecourt) < 1.0, "the streets lead to the courtyard before the square")
	var roof: Vector3 = area.to_global(Vector3(17.0, area.ROOF_Y + 0.2, -56.0))
	var up := NavigationServer3D.map_get_path(map, area.to_global(Vector3(17, 0, -25)), roof, true)
	var down := NavigationServer3D.map_get_path(map, roof, forecourt, true)
	_check(up.size() > 1 and up[-1].distance_to(roof) < 1.0, "from the back yard the tall house's stairs lead onto the roofs")
	_check(down.size() > 1 and down[-1].distance_to(forecourt) < 1.0, "and the outside stairs lead down into the courtyard")
	var square: Vector3 = area.to_global(Vector3(-8, 0, -88))
	var arena := NavigationServer3D.map_get_path(map, forecourt, square, true)
	_check(arena.size() > 1 and arena[-1].distance_to(square) < 1.0, "the courtyard opens onto the square, round the fountain")


## Walking the main street wakes its doors: a door swings, then a foe steps over the threshold.
func _test_hamlet_doors() -> void:
	change_scene_to_file(HAMLET)
	await scene_changed
	var area := current_scene.get_node("Area")
	area.progress["west_done"] = true
	area.progress["gate_set"] = true
	await _until(func() -> bool: return area.prepared)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var combat := hero.get_node("Combat")
	combat.max_health = 100000.0
	combat.health = 100000.0
	hero.set_physics_process(false)
	var door: Dictionary = area._doors["h1_e"]
	var door_emitter := hash("door_h1_e")
	var pool := root.get_node(^"Voices")
	var heard_closed := false
	for z in range(-10, -34, -2):
		hero.global_position = area.to_global(Vector3(0, 0.1, z))
		hero.get_node(^"CameraRig").snap()
		for i in 6:
			await physics_frame
			if not heard_closed and is_instance_valid(door.leaf) and absf(angle_difference(door.leaf.rotation.y, door.yaw)) < 0.05:
				heard_closed = pool.journal.any(func(e: Dictionary) -> bool:
					return e.emitter == door_emitter and e.cue == &"emerge" and e.bus == &"MobVoiceMuffled" and e.result == &"played")
	await _ticks(60)
	_check(area.emergence.state["woken"].has(&"street_a"), "walking the main street wakes its houses")
	_check(heard_closed, "a muffled voice comes from inside the first door while it is shut")
	var opened := false
	for key in area._doors:
		var leaf = area._doors[key].leaf
		if key.begins_with("h1") or key.begins_with("h2"):
			opened = opened or (is_instance_valid(leaf) and absf(angle_difference(leaf.rotation.y, area._doors[key].yaw)) > 0.5)
	var up: int = area.emergence.up_count()
	_check(opened and up >= 1 and up <= area.emergence.cap, "a door swings open and foes step out (%d up)" % up)


## The east way out of the clearing builds the town as the player walks it.
func _test_east_way() -> void:
	change_scene_to_file(FOREST)
	await scene_changed
	var area := current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var world = area.world
	hero.global_position = area.to_global(world.point(40.0, world.EAST_Z)) + Vector3(0, 1.0, 0)
	await _until(func() -> bool: return area.hamlet.prepared, 3000)
	_check(area.hamlet.prepared and area._side_gates[area.hamlet].disabled, "walking the east way builds the Ashen Hamlet")
	hero.global_position = area.hamlet.entrance_transform().origin + Vector3(0, 0.3, 0)
	await _ticks(20)
	_check(area.zone == &"hamlet" and hero.is_on_floor(), "its outskirts are reached on foot from the bonfire")


## The Grown-Together: asleep in its pile until the player steps into the square; every move
## strikes with a visible limb; the second phase comes once; the slam's wave stops at the
## fountain's basin; leaving the square calls the fight off; the victory is recorded once.
func _test_boss() -> void:
	change_scene_to_file(HAMLET)
	await scene_changed
	var area := current_scene.get_node("Area")
	area.progress["west_done"] = true
	area.progress["gate_set"] = true
	await _until(func() -> bool: return area.prepared)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var hero_combat := hero.get_node("Combat")
	hero_combat.max_health = 100000.0
	hero_combat.health = 100000.0
	var boss: CharacterBody3D = area.boss
	# The town's other dead stand aside: only the boss's blows count here.
	for foe in area.enemies():
		if foe != boss:
			foe.queue_free()
	var rig = boss.get_node("Heading/Rig")
	_check(is_instance_valid(boss) and not boss.ai_enabled and rig.risen < 0.1, "the boss lies in its pile by the fountain")
	hero.global_position = area.to_global(Vector3(4, 0.1, -70))
	await _ticks(20)
	_check(not area.fight, "the courtyard before the square does not start the fight")
	var fights := []
	area.boss_fight.connect(func(on: bool) -> void: fights.append(on))
	hero.global_position = area.to_global(Vector3(4, 0.1, -78))
	await _ticks(130)
	_check(area.fight and boss.ai_enabled and rig.risen > 0.9 and fights == [true], "stepping into the square raises it and starts the fight once")
	# Each move strikes with a limb the player can see.
	var combat := boss.get_node("Combat")
	boss.ai_enabled = false
	var limbs_ok := true
	for move: String in ["sweep", "double_a", "double_b", "slam", "spin", "step"]:
		await _until(func() -> bool: return combat.action == &"")
		var attack: DuelAttack = load("res://scenes/expedition/enemies/grown/%s.tres" % move)
		combat.start_attack(attack)
		while combat.action_age < attack.windup + attack.active * 0.5:
			await physics_frame
		var segment: PackedVector3Array = rig.blade_segment()
		var reach := Vector2(segment[1].x - boss.global_position.x, segment[1].z - boss.global_position.z).length() if segment.size() == 2 else 0.0
		var limb := &"shoulder" if move == "double_b" else &"core"
		if reach < 1.2 or rig.contact_source() != limb:
			limbs_ok = false
			printerr("  ", move, " reach ", reach, " source ", rig.contact_source())
	_check(limbs_ok, "every move strikes with its leading claws, well out from its body")
	# The slam's wave does not cross the fountain's basin.
	await _until(func() -> bool: return combat.action == &"")
	boss.global_position = area.to_global(area.FOUNTAIN + Vector3(0, 0, 5.2))
	boss.get_node("Heading").rotation.y = 0.0
	hero.global_position = area.to_global(area.FOUNTAIN + Vector3(0, 0.1, 1.4))
	hero.set_physics_process(false)
	await _ticks(2)
	var before: float = hero_combat.health
	combat.start_attack(load("res://scenes/expedition/enemies/grown/slam.tres"))
	await _ticks(130)
	_check(hero_combat.health == before, "crouched behind the basin, the slam's wave does not reach")
	hero.set_physics_process(true)
	# Standing still in front of it, the hero is caught by its claws, not only by the wave.
	boss.global_position = area.to_global(Vector3(-4, 0.0, -83))
	hero.global_position = area.to_global(Vector3(-4, 0.1, -80.6))
	boss.ai_enabled = true
	var clawed := false
	for i in 900:
		var health: float = hero_combat.health
		await physics_frame
		if hero_combat.health < health and combat.action != &"grown_slam":
			clawed = true
			break
	boss.ai_enabled = false
	_check(clawed, "a hero standing in front of it is struck by its claws")
	await _until(func() -> bool: return combat.action == &"")
	# The second phase, once.
	var phases := []
	boss.phase_changed.connect(func(phase: int) -> void: phases.append(phase))
	boss.ai_enabled = true
	combat.health = combat.max_health * 0.5
	await _ticks(240)
	_check(boss.boss_phase == 2 and phases == [2], "below 55% it changes its stance once and fights in its second phase")
	# Leaving the square calls the fight off.
	hero.global_position = area.to_global(Vector3(4, 0.1, -56))
	await _ticks(480)
	_check(not area.fight and combat.health == combat.max_health and not boss.ai_enabled and fights.size() == 2,
		"seven seconds away from the square call the fight off and the boss lies down whole")
	# The victory, once, and it is remembered.
	var stories := []
	area.story.connect(func(text: String) -> void: stories.append(text))
	var ends := []
	area.boss_fight.connect(func(on: bool) -> void: ends.append(on))
	hero.global_position = area.to_global(Vector3(4, 0.1, -78))
	await _ticks(20)
	combat.health = 0.0
	combat.defeated.emit()
	combat.defeated.emit()
	await _ticks(5)
	_check(area.progress.get("boss_done", false) and stories.is_empty() and ends.count(false) == 1 and not area.fight, "its fall is recorded once, with no caption (%s, %s)" % [stories, ends])
	area.unload()
	await _ticks(3)
	await area.prepare(hero, false)
	_check(not is_instance_valid(area.boss), "beaten, it does not come back")


func _until(done: Callable, limit: int = 900) -> void:
	var waited := 0
	while not done.call() and waited < limit:
		await physics_frame
		waited += 1


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
