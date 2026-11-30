extends SceneTree
## The double, the last boss at the bell (docs/double.md): the hero's own shape, quick, hard to
## read. Checks: its moves land in their range and miss beyond it; pairs that look the same
## (the same clip and windup) differ only in their hold; a feint turns into a real blow; a hero
## who has just rolled is met by a held thrust or a dash; in a fight it draws on many moves and
## openers, never the same opener twice running, and its strings vary in length.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const DOUBLE := "res://scenes/expedition/enemies/double.tscn"
const MOVES := "res://scenes/expedition/enemies/double/%s.tres"

var _checks := 0
var _failures := 0
var hero: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_pairs()
	for move: Array in [["cut", 1.8], ["thrust", 2.8], ["dash", 4.6], ["sweep", 1.8], ["cleave", 2.2]]:
		await _test_move(move[0], move[1])
	await _test_reads_rolls()
	await _test_fight()
	await _test_phases()
	print("Double: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _arena(distance: float, ai: bool = false) -> CharacterBody3D:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old: Node3D = current_scene.get_node("Guard")
	old.set("ai_enabled", false)
	old.process_mode = Node.PROCESS_MODE_DISABLED
	old.global_position = Vector3(40, -30, 40)
	hero = current_scene.get_node("Player")
	var foe: CharacterBody3D = (load(DOUBLE) as PackedScene).instantiate()
	foe.set("ai_enabled", ai)
	foe.set("player", hero)
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 0)
	(foe.get_node("Heading") as Node3D).rotation.y = 0.0
	hero.global_position = Vector3(0, 0.02, -distance)
	var hero_combat: Node = hero.get_node("Combat")
	hero_combat.max_health = 100000.0
	hero_combat.health = 100000.0
	await physics_frame
	await physics_frame
	return foe


func _test_pairs() -> void:
	var same := true
	for pair: Array in [["cut", "cut_late"], ["thrust", "thrust_late"]]:
		var a: DuelAttack = load(MOVES % pair[0])
		var b: DuelAttack = load(MOVES % pair[1])
		same = same and a.clip == b.clip and is_equal_approx(a.windup, b.windup) and a.delay == 0.0 and b.delay >= 0.3
	_check(same, "the quick and the held cut, the quick and the held thrust: one look, two timings")
	var feint: DuelAttack = load(MOVES % "feint")
	var cleave: DuelAttack = load(MOVES % "cleave")
	_check(feint.clip == cleave.clip and feint.windup < cleave.windup and feint.damage <= 1.0, "a feint opens like the cleave and cuts nothing")


func _swing(foe: Node, attack: DuelAttack) -> float:
	var combat: Node = foe.get_node("Combat")
	var hero_combat: Node = hero.get_node("Combat")
	var before: float = hero_combat.health
	combat.start_attack(attack)
	for i in int((attack.windup + attack.delay + attack.active + attack.recovery) * 60.0) + 20:
		await physics_frame
	return before - hero_combat.health


func _test_move(name: String, distance: float) -> void:
	var attack: DuelAttack = load(MOVES % name)
	var foe := await _arena(distance)
	var landed := await _swing(foe, attack)
	foe = await _arena(distance + 2.6)
	var missed := await _swing(foe, attack)
	_check(landed > 0.0 and missed == 0.0, "%s lands at %.1f m (%.0f) and misses 2.6 m further (%.0f)" % [name, distance, landed, missed])


func _test_reads_rolls() -> void:
	var foe := await _arena(4.5)
	var picks := {}
	for i in 12:
		foe.set("_hero_rolled_tick", foe.get("_tick"))
		foe.set("_last_move", &"")
		var plan: Array = foe._double_plan(4.5)
		picks[(plan[0] as DuelAttack).resource_path.get_file().get_basename()] = true
	_check(picks.keys().all(func(k: String) -> bool: return k in ["thrust_late", "dash"]), "a hero who just rolled meets a held thrust or a dash (%s)" % [picks.keys()])


func _test_fight() -> void:
	var foe := await _arena(4.0, true)
	var hero_combat: Node = hero.get_node("Combat")
	var openers: Array[StringName] = []
	var used := {}
	var last_serial := -1
	var was_free := true
	for i in 60 * 70:
		await physics_frame
		# The hero gives ground now and then (4-7 m off), as a player backing away would.
		if i % 480 == 240:
			var away := (hero.global_position - foe.global_position).normalized()
			if away.length() < 0.5:
				away = Vector3(0, 0, -1)
			var gap := 4.0 + (i / 480) % 4
			hero.global_position = foe.global_position + Vector3(away.x, 0, away.z).normalized() * gap
			if hero.global_position.length() > 9.0:
				hero.global_position = -hero.global_position.normalized() * 3.0 + Vector3(0, 0.02, 0)
		var combat: Node = foe.get_node("Combat")
		# Half way, worn below half its health: the second phase.
		if i == 60 * 30:
			combat.health = combat.max_health * 0.45
		if combat.attack != null and combat.action_serial != last_serial:
			last_serial = combat.action_serial
			used[combat.attack.resource_path.get_file().get_basename()] = true
		# A new string starts when an attack begins after the double was free.
		var free: bool = combat.action == &"" or combat.action == &"winded"
		if was_free and not free and combat.attack != null:
			openers.append(foe.get("_last_move"))
		was_free = free
	var repeats := 0
	for k in range(1, openers.size()):
		if openers[k] == openers[k - 1]:
			repeats += 1
	_check(used.size() >= 10 and foe.get("boss_phase") == 2, "in 70 s over both phases it uses many moves (%d: %s)" % [used.size(), used.keys()])
	var kinds := {}
	for o in openers:
		kinds[o] = true
	_check(openers.size() >= 8 and repeats == 0 and kinds.size() >= 6, "it opens %d times, never the same way twice running (%s)" % [openers.size(), openers])
	_check(hero_combat.health < hero_combat.max_health, "its blows land on a hero who stands (%.0f taken)" % (hero_combat.max_health - hero_combat.health))


## Three phases: below 66 % and below 33 % of its health, the last faster, harder and with
## longer strings.
func _test_phases() -> void:
	var foe := await _arena(3.0, true)
	var combat: Node = foe.get_node("Combat")
	var phases := []
	var rest: float = foe.get("attack_rest")
	var speed: float = foe.get("pursuit_speed")
	for share: float in [0.6, 0.3]:
		combat.health = combat.max_health * share
		for i in 120:
			await physics_frame
			if foe.get("boss_phase") == (2 if share > 0.5 else 3):
				break
		phases.append(foe.get("boss_phase"))
	var longest := 0
	for i in 20:
		foe.set("_last_move", &"")
		longest = maxi(longest, (foe._double_plan(1.5) as Array).size())
	_check(phases == [2, 3] and combat.max_health >= 400.0, "three phases over %.0f health (%s)" % [combat.max_health, phases])
	_check(foe.get("pursuit_speed") > speed and foe.get("attack_rest") < rest and combat.damage_scale > 1.25 and longest >= 5,
			"the last is faster, rests less, hits harder, strings longer (up to %d blows)" % longest)


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
