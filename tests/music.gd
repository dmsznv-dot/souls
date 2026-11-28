extends SceneTree
## Adaptive score: notice stinger and combat theme on engagement, phase layer, return after.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var music := root.get_node("Music")
	change_scene_to_file("res://scenes/expedition/boss_court.tscn")
	await scene_changed
	await _ticks(10)
	_check(music.area == &"court" and music.intensity == 1, "the court opens on its exploration score")
	var boss := current_scene.get_node("Guard")
	var hero := current_scene.get_node("Player") as CharacterBody3D
	hero.global_position = Vector3(0, 0.02, -1.0)
	await _ticks(30)
	_check(music.intensity == 2 and music._players[&"court:combat"].playing,
		"the Gatekeeper noticing the player starts the combat theme")
	_check(music._stinger.playing and String(music._stinger.stream.resource_path).ends_with("notice.ogg"),
		"a notice stinger marks the start of the fight")
	await _ticks(90)
	_check(music._players[&"court:combat"].volume_db > -6.0 and music._players[&"court:explore"].volume_db < -30.0,
		"the combat theme replaces the exploration score")
	hero.global_position = Vector3(0, 0.02, 7.5)
	boss.get_node("Combat").health = 60.0
	await _ticks(120)
	_check(music.combat_phase == 2, "the Gatekeeper's second phase adds the choir layer")
	boss.get_node("Combat").health = 1.0
	boss.get_node("Combat").receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/light.tres"))
	await _ticks(150)
	_check(music.intensity == 1 and music._gain[&"court:explore"] > 0.9 and music._gain[&"court:combat"] < 0.1,
		"after the fight the exploration score returns")
	await _test_scores(music)
	print("Music: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


## Every area's stems load; exploration melodies span a whole number of base loops (three
## movements over one base); the zones play their own scores and the hamlet's boss its own.
func _test_scores(music: Node) -> void:
	var stems_ok := true
	var aligned := true
	for area: StringName in music.AREAS:
		for kind in ["explore", "combat"]:
			var lengths := []
			for path: String in music.AREAS[area][kind]:
				var stream := load(path) as AudioStream
				if stream == null:
					stems_ok = false
					continue
				lengths.append(stream.get_length())
			if kind == "explore" and lengths.size() == 2:
				var ratio: float = lengths[1] / lengths[0]
				aligned = aligned and absf(ratio - roundf(ratio)) < 0.0005
			elif kind == "combat" and lengths.size() == 3:
				aligned = aligned and absf(lengths[0] - lengths[1]) < 0.01 and absf(lengths[0] - lengths[2]) < 0.01
	_check(stems_ok and aligned, "every score's stems load and stay aligned (melodies over whole base loops)")
	var zones := {&"barrows": "res://scenes/zones/barrows.tscn", &"crossing": "res://scenes/zones/crossing.tscn",
		&"belfry": "res://scenes/zones/belfry.tscn"}
	var played := []
	for zone: StringName in zones:
		change_scene_to_file(zones[zone])
		await scene_changed
		var area := current_scene.get_node("Area")
		while not area.prepared:
			await physics_frame
		await _ticks(5)
		played.append(music.area)
	_check(played == [&"barrows", &"crossing", &"belfry"], "the downs, the crossing and the belfry play their own scores (%s)" % [played])
	change_scene_to_file("res://scenes/zones/hamlet.tscn")
	await scene_changed
	var hamlet := current_scene.get_node("Area")
	hamlet.progress["west_done"] = true
	while not hamlet.prepared:
		await physics_frame
	await _ticks(5)
	var before: StringName = music.area
	var hero := current_scene.get_node("Player") as CharacterBody3D
	hero.get_node("Combat").max_health = 100000.0
	hero.get_node("Combat").health = 100000.0
	hero.global_position = hamlet.to_global(Vector3(4, 0.1, -78))
	await _ticks(200)
	_check(before == &"hamlet" and music.area == &"grown" and music.intensity == 2,
		"the hamlet plays its score, and its boss fight the boss's theme (%s, %s)" % [before, music.area])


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
