extends SceneTree
## Foes past the bonfire, inside the forest as the player meets them: the Barrow Downs and the
## Ashen Hamlet sit turned across the forest's axis. In each, every kind of foe sees a hero in
## front of it (over headstones too), faces the hero when its blow lands, and lands it; a body
## risen from a grave turns to the hero and fights at once.

const FOREST := "res://scenes/forest/forest.tscn"
const KINDS := [&"husk", &"spearman", &"shieldbearer", &"ghoul", &"brute", &"watchman", &"hooker"]
## zone -> [hero spot (local), foe spot (local)]
const SPOTS := {
	&"barrows": [Vector3(16.0, 0, -50.0), Vector3(16.0, 0, -55.0)],
	&"hamlet": [Vector3(-8.0, 0, -80.0), Vector3(-8.0, 0, -85.0)],
}

var _checks := 0
var _failures := 0
var area: Node3D
var hero: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(FOREST)
	await scene_changed
	area = current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	area.progress["west_done"] = true
	area.progress["gate_set"] = true
	hero = current_scene.get_node("Player") as CharacterBody3D
	hero.set_physics_process(false)
	var hero_combat := hero.get_node("Combat")
	hero_combat.max_health = 1000000.0
	hero_combat.health = 1000000.0
	for zone_name: StringName in SPOTS:
		var zone: Node3D = area.get(String(zone_name))
		hero.global_position = zone.entrance_transform().origin + Vector3(0, 0.5, 0)
		var waited := 0
		while not zone.prepared and waited < 1200:
			await physics_frame
			waited += 1
		await _ticks(30)
		_check(absf(zone.global_basis.get_euler().y) > 0.5, "%s is turned across the forest (%.0f degrees)" % [zone_name, rad_to_deg(zone.global_basis.get_euler().y)])
		_clear(zone)
		var results := []
		for kind: StringName in KINDS:
			results.append(await _trial(zone, zone_name, kind))
		var noticed := results.all(func(r: Dictionary) -> bool: return r.noticed >= 0 and r.noticed < 90)
		var facing := results.all(func(r: Dictionary) -> bool: return r.facing.size() > 0 and r.facing.max() <= 15)
		var hits := results.all(func(r: Dictionary) -> bool: return r.hits > 0)
		_check(noticed, "%s: every kind notices a hero 5 m in front of it within 1.5 s %s" % [zone_name, results.map(func(r): return r.noticed)])
		_check(facing, "%s: every blow lands facing the hero (worst %s degrees)" % [zone_name, results.map(func(r): return r.facing)])
		_check(hits, "%s: every kind wounds a hero standing in reach %s" % [zone_name, results.map(func(r): return r.hits)])
		if zone_name == &"barrows":
			await _risen(zone)
		if zone_name == &"hamlet":
			await _no_walking_home(zone)
	print("Zone foes: %d/%d checks passed." % [_checks - _failures, _checks])


## A foe led far from its post does not walk home past a hero standing in plain view near it
## (they used to turn round for their posts by the gate, the hero a metre away), and one that
## loses him round a corner close by goes round to him.
func _no_walking_home(zone: Node3D) -> void:
	_clear(zone)
	await _ticks(3)
	var spots: Array = SPOTS[&"hamlet"]
	var hero_at := _ground(zone, spots[0])
	hero.global_position = hero_at + Vector3(0, 0.05, 0)
	var foe_local: Vector3 = zone.to_local(_ground(zone, spots[1]))
	var d: Vector3 = zone.to_local(hero_at) - foe_local
	var foe: CharacterBody3D = zone.spawn_foe(&"husk", foe_local + Vector3(0, 0.05, 0), atan2(-d.x, -d.z))
	foe.ai_enabled = true
	for tick in 120:
		await physics_frame
		if foe.is_engaged():
			break
	# Its post, as if it had chased him here from the far end of the hamlet.
	foe.set("_post", foe.global_position + Vector3(0, 0, 40.0))
	var gave_up := false
	for tick in 300:
		await physics_frame
		if foe.mode != foe.Mode.HUNT:
			gave_up = true
	_check(not gave_up and foe.global_position.distance_to(hero.global_position) < 4.0,
			"40 m from its post, a husk keeps fighting the hero in front of it (%.1f m off)" % foe.global_position.distance_to(hero.global_position))
	foe.queue_free()
	await _ticks(3)
	quit(0 if _failures == 0 else 1)


func _clear(zone: Node3D) -> void:
	for foe in zone.enemies():
		foe.queue_free()
	if "emergence" in zone and zone.emergence != null:
		zone.emergence.cap = 0
	if "boss" in zone and is_instance_valid(zone.boss):
		zone.boss.queue_free()


func _ground(zone: Node3D, local: Vector3) -> Vector3:
	var space := zone.get_world_3d().direct_space_state
	var from := zone.to_global(local + Vector3(0, 6.0, 0))
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 20.0, 1))
	return hit.position if not hit.is_empty() else zone.to_global(local)


## A foe 5 m away, facing the hero, which stands still for ten seconds.
func _trial(zone: Node3D, zone_name: StringName, kind: StringName) -> Dictionary:
	var spots: Array = SPOTS[zone_name]
	var hero_at := _ground(zone, spots[0])
	hero.global_position = hero_at + Vector3(0, 0.05, 0)
	await _ticks(5)
	var foe_local: Vector3 = zone.to_local(_ground(zone, spots[1]))
	var d: Vector3 = zone.to_local(hero_at) - foe_local
	var foe: CharacterBody3D = zone.spawn_foe(kind, foe_local + Vector3(0, 0.05, 0), atan2(-d.x, -d.z))
	foe.ai_enabled = true
	var combat := foe.get_node("Combat")
	var hero_combat := hero.get_node("Combat")
	var health: float = hero_combat.health
	var result := {noticed = -1, facing = [], hits = 0}
	var measured := false
	var last: StringName = &""
	for tick in 600:
		await physics_frame
		if result.noticed < 0 and foe.is_engaged():
			result.noticed = tick
		if combat.action != last:
			last = combat.action
			measured = false
		if combat.attack != null and not measured and combat.action_age >= combat.attack.windup:
			measured = true
			var to_hero := hero.global_position - foe.global_position
			to_hero.y = 0.0
			var forward: Vector3 = -foe.get_node("Heading").global_basis.z
			forward.y = 0.0
			result.facing.append(roundi(rad_to_deg(forward.normalized().angle_to(to_hero.normalized()))))
		if hero_combat.health < health:
			result.hits += 1
			health = hero_combat.health
	foe.queue_free()
	await _ticks(3)
	return result


## Graves of the hollow wake with the hero beside them: the risen hunt it at once.
func _risen(zone: Node3D) -> void:
	zone.emergence.cap = 7
	hero.global_position = _ground(zone, Vector3(10.0, 0, -36.0)) + Vector3(0, 0.1, 0)
	await _ticks(10)
	zone.emergence.wake(&"hollow_a", 3)
	var engaged_all := false
	for tick in 300:
		await physics_frame
		var risen: Array = zone.enemies()
		if risen.size() >= 2 and risen.all(func(foe: Node) -> bool: return foe.is_engaged()):
			engaged_all = true
			break
	_check(engaged_all, "the risen turn to the hero and fight at once (not sent to look for it)")
	_clear(zone)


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
