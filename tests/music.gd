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
	var theme := StringName("%s:combat" % music.combat_theme)
	_check(music.intensity == 2 and music.combat_theme in [&"court", &"warden"] and music._players[theme].playing,
		"the Gatekeeper noticing the player starts one of his two themes (%s)" % music.combat_theme)
	_check(music._stinger.playing and String(music._stinger.stream.resource_path).ends_with("notice.ogg"),
		"a notice stinger marks the start of the fight")
	await _ticks(90)
	_check(music._players[theme].volume_db > -6.0 and music._players[&"court:explore"].volume_db < -30.0,
		"the combat theme replaces the exploration score")
	hero.global_position = Vector3(0, 0.02, 7.5)
	boss.get_node("Combat").health = 60.0
	await _ticks(120)
	_check(music.combat_phase == 2, "the Gatekeeper's second phase adds the choir layer")
	boss.get_node("Combat").health = 1.0
	boss.get_node("Combat").receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/light.tres"))
	await _ticks(150)
	_check(music.intensity == 1 and music._gain[&"court:explore"] > 0.9 and music._gain[theme] < 0.1,
		"after the fight the exploration score returns")
	await _test_scores(music)
	print("Music: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


## Every area's stems load; exploration melodies span a whole number of base loops (three
## movements over one base); the zones play their own scores and the hamlet's boss its own.
func _test_scores(music: Node) -> void:
	var stems_ok := true
	var aligned := true
	for kind in ["explore", "combat"]:
		var table: Dictionary = music.SCORES if kind == "explore" else music.THEMES
		for score: StringName in table:
			var lengths := []
			for path: String in table[score]:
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
	hamlet.progress["gate_set"] = true
	while not hamlet.prepared:
		await physics_frame
	await _ticks(5)
	var before: StringName = music.area
	var hero := current_scene.get_node("Player") as CharacterBody3D
	hero.get_node("Combat").max_health = 100000.0
	hero.get_node("Combat").health = 100000.0
	hero.global_position = hamlet.to_global(Vector3(4, 0.1, -78))
	await _ticks(200)
	_check(before == &"hamlet" and music.area == &"grown" and music.intensity == 2 and music.combat_theme == &"grown",
		"the hamlet plays its score, and its boss fight the boss's theme (%s, %s)" % [before, music.area])
	await _test_pools(music)


## Ordinary fights draw from the three dark themes, never the same twice running; exploration
## draws from the scores already heard, the area's own about half the time; reaching an area
## unlocks its score for good.
func _test_pools(music: Node) -> void:
	music.set_intensity(1)
	music.play_area(&"forest")
	var themes := []
	var repeats := 0
	for i in 12:
		music.set_intensity(2)
		themes.append(music.combat_theme)
		if i > 0 and themes[i] == themes[i - 1]:
			repeats += 1
		music.set_intensity(1)
	var drawn := {}
	for t: StringName in themes:
		drawn[t] = true
	_check(repeats == 0 and drawn.size() == 3 and drawn.keys().all(func(t: StringName) -> bool: return t in music.COMBAT_POOL),
			"forest fights draw hamlet, dread and siege themes, never one twice running %s" % [themes])
	for score: StringName in [&"forest", &"barrows", &"crossing", &"belfry", &"hamlet"]:
		music.unlock(score)
	var saved := ConfigFile.new()
	saved.load(music.SAVE_PATH)
	_check((saved.get_value("music", "unlocked", []) as Array).has("belfry"), "unlocked scores are remembered between sessions")
	var picks := {}
	var home := 0
	for i in 40:
		music._choose_score(&"forest")
		picks[music.explore_score] = true
		if music.explore_score == &"forest":
			home += 1
	_check(picks.size() >= 5 and home >= 10 and home <= 30,
			"exploring the forest draws from every unlocked score, its own about half the time (%d of 40 own; %s)" % [home, picks.keys()])
	music._choose_score(&"forest", music.explore_score)
	var before: StringName = music.explore_score
	music._explore_time = 10000.0
	await _ticks(2)
	_check(music.explore_score != before, "after a full turn of its melodies another score is drawn")
	# After a fight in the open, the score that returns is drawn afresh, never the one before.
	music.play_area(&"forest")
	var after := {}
	var same := 0
	for i in 30:
		var held: StringName = music.explore_score
		music.set_intensity(2)
		music.set_intensity(1)
		after[music.explore_score] = true
		if music.explore_score == held:
			same += 1
	_check(same == 0 and after.has(&"embers") and after.has(&"hollow"),
			"after each fight another score comes back, the two that belong nowhere among them (%s)" % [after.keys()])
	# The bosses: the Gatekeeper draws one of his two, the summit plays the most hostile.
	var gate := {}
	music.play_area(&"court")
	for i in 10:
		music.set_intensity(2)
		gate[music.combat_theme] = true
		music.set_intensity(1)
	_check(gate.size() == 2 and gate.has(&"court") and gate.has(&"warden"), "the Gatekeeper's fights draw both his themes")
	_check(music.score_for(&"belfry", true) == &"summit" and music.AREAS[&"summit"]["combat"] == &"abyss",
			"the fight at the summit plays the abyss theme")
	music.play_area(&"court")
	_check(music.explore_score == &"court", "the Gatekeeper's court always plays its own score")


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
