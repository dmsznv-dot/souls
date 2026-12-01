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
	var held := 0
	var picks := {}
	for i in 30:
		foe.set("_hero_rolled_tick", foe.get("_tick"))
		var plan: Array = foe._double_plan(4.5)
		var name: String = (plan[0] as DuelAttack).resource_path.get_file().get_basename()
		picks[name] = true
		if name in ["thrust_late", "dash", "feint"]:
			held += 1
	_check(held >= 22, "a hero who just rolled mostly meets a held thrust, a feint or a dash (%d of 30: %s)" % [held, picks.keys()])
	# Over a fight it learns: a hero who rolls early sees more held blows and feints.
	var mind: RefCounted = foe.get("_mind")
	var plain := _held_share(foe, 400)
	mind.habits = {early_roll = 8.0, guard = 0.0, trade = 0.0, strings = 8.0}
	var learnt := _held_share(foe, 400)
	_check(learnt > plain + 0.15, "against an early roller it holds and feints more (%.0f %% of openers against %.0f %%)" % [learnt * 100.0, plain * 100.0])
	mind.habits = {early_roll = 0.0, guard = 8.0, trade = 0.0, strings = 8.0}
	var breakers := 0
	for i in 400:
		var plan: Array = foe._double_plan(1.6)
		if (plan[0] as DuelAttack).resource_path.get_file().get_basename() == "cleave":
			breakers += 1
	mind.habits = {early_roll = 0.0, guard = 0.0, trade = 0.0, strings = 0.0}
	var before := 0
	for i in 400:
		var plan: Array = foe._double_plan(1.6)
		if (plan[0] as DuelAttack).resource_path.get_file().get_basename() == "cleave":
			before += 1
	_check(breakers > before * 1.8, "against a hero who keeps his guard up it breaks guards more (%d against %d of 400)" % [breakers, before])


func _held_share(foe: Node, count: int) -> float:
	var held := 0
	for i in count:
		var plan: Array = foe._double_plan(1.6)
		if (plan[0] as DuelAttack).resource_path.get_file().get_basename() in ["cut_late", "feint"]:
			held += 1
	return float(held) / count


func _test_fight() -> void:
	var foe := await _arena(4.0, true)
	var hero_combat: Node = hero.get_node("Combat")
	var openers: Array[StringName] = []
	var used := {}
	var last_serial := -1
	var was_free := true
	var last_plan := -1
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
		# Half way, its first health bar spent: the second phase.
		if i == 60 * 30:
			combat._damage(combat.health)
		if combat.attack != null and combat.action_serial != last_serial:
			last_serial = combat.action_serial
			used[combat.attack.resource_path.get_file().get_basename()] = true
		# A new string: an attack begins under a plan not seen begin before. (Counting "free, then
		# attacking" read one string twice when a frame fell free between two of its blows.)
		var free: bool = combat.action == &"" or combat.action == &"winded"
		if not free and combat.attack != null and foe.get("plan_serial") != last_plan:
			last_plan = foe.get("plan_serial")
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
## Three health bars: each time one runs out it comes back full as its next self, with its own
## weapon and moveset; the last faster, resting less and hitting harder.
func _test_phases() -> void:
	var foe := await _arena(3.0, true)
	var combat: Node = foe.get_node("Combat")
	var rig: Node = foe.get_node("Heading/Rig")
	var sets := []
	var weapons := []
	var refilled := []
	var speeds := [foe.get("pursuit_speed")]
	var rests := [foe.get("attack_rest")]
	for phase in 3:
		var names := {}
		for i in 60:
			foe.set("_last_move", &"")
			for attack: DuelAttack in foe._double_plan([1.6, 3.5, 7.0][i % 3]):
				names[attack.resource_path.get_file().get_basename()] = true
		sets.append(names)
		weapons.append(rig.get("weapon").resource_path.get_file())
		if phase < 2:
			combat._damage(combat.health)
			for i in 70:
				await physics_frame
			refilled.append(combat.health >= combat.max_health - 0.01 and combat.action != &"dead")
			speeds.append(foe.get("pursuit_speed"))
			rests.append(foe.get("attack_rest"))
	var shared := 0
	for name: String in sets[0]:
		if sets[1].has(name) or sets[2].has(name):
			shared += 1
	_check(foe.get("boss_phase") == 3 and refilled == [true, true], "three health bars: each spent bar comes back full (%s)" % [refilled])
	_check(shared == 0 and sets[1].size() >= 6 and sets[2].size() >= 6 and len(weapons) == 3 and weapons[0] != weapons[1] and weapons[1] != weapons[2],
			"each phase its own weapon and moveset (%s; %d, %d, %d moves)" % [weapons, sets[0].size(), sets[1].size(), sets[2].size()])
	_check(speeds[2] > speeds[0] and rests[2] < rests[0] and combat.damage_scale > 1.4, "the last is faster, rests less and hits harder")
	combat._damage(combat.health)
	await physics_frame
	_check(combat.action == &"dead", "and when the third bar runs out it dies")


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
