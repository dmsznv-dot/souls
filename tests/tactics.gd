extends SceneTree
## The enemy AI specification's acceptance checks: the move solver, what a foe knows (last seen
## position, one reaction per cue), planned retreats, combat leaps that hurt only on landing,
## the brute's sweep against a flank, and the Director's reservations and spacing.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const Solver = preload("res://scenes/ai/tactics_solver.gd")

var _checks := 0
var _failures := 0
var _hero: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_solver()
	await _test_last_seen()
	await _test_one_reaction()
	await _test_retreat_against_wall()
	await _test_leap_landing()
	await _test_sweep()
	await _test_director()
	print("Tactics: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_solver() -> void:
	var best := Solver.score(40.0, 1.0, 0.0, 1.0, 0.0, 0, false, 0.0)
	var repeated := Solver.score(40.0, 1.0, 0.0, 1.0, 0.0, 2, true, 0.0)
	_check(is_equal_approx(best - repeated, 32.0), "the last move costs 20 points and a third use in three another 12")
	var candidates := [
		{id = &"a", legal = true, score = 60.0},
		{id = &"b", legal = false, score = 90.0},
		{id = &"c", legal = true, score = 40.0},
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_check(Solver.pick(candidates, rng, false) == &"a", "an illegal move is never picked, however it scores")
	var close := [{id = &"a", legal = true, score = 60.0}, {id = &"b", legal = true, score = 55.0}, {id = &"c", legal = true, score = 30.0}]
	var first: Array[StringName] = []
	var second: Array[StringName] = []
	rng.seed = 11
	for i in 20:
		first.append(Solver.pick(close, rng, true))
	rng.seed = 11
	for i in 20:
		second.append(Solver.pick(close, rng, true))
	_check(first == second and not first.has(&"c") and first.has(&"a") and first.has(&"b"),
		"near-equal moves vary, far-behind ones are not drawn, and one seed replays the same picks")


## A1: a hunting foe does not lose a hero who ducks behind a pier a few metres off: within
## TRACK_RADIUS it keeps track of him by ear and goes round to him (it still cannot strike
## without seeing him). Far beyond that it acts on where it last saw him.
func _test_last_seen() -> void:
	await _arena()
	_hero.global_position = Vector3(-3.0, 0.02, 1.5)
	var husk := _spawn("husk", Vector3(-0.5, 0, -3.7) - _hero.global_position + Vector3(-3.0, 0.02, 1.5), true)
	await _ticks(30)
	_check(husk.mode == husk.Mode.HUNT, "the husk hunts the player in view")
	var seen_at := _hero.global_position
	# Behind the west pier, out of its line of sight.
	_hero.global_position = Vector3(-8.1, 0.02, -2.2)
	await _ticks(40)
	_check(husk.mode == husk.Mode.HUNT and husk._known.distance_to(_hero.global_position) < 1.0 and seen_at.distance_to(_hero.global_position) > 3.0,
		"out of sight but close, it keeps after the hero, not the spot it last saw him")


## A2: a swing is one cue: one reaction draw, after the foe's own reaction time; a swing
## behind a wall is no cue at all.
func _test_one_reaction() -> void:
	await _arena()
	var spear := _spawn("spearman", Vector3(0, 0, -1.9), true)
	spear.evade_chance = 1.0
	await _ticks(25)
	spear.hold_attacks(10.0)
	for i in 120:
		if spear.get_node("Combat").action == &"":
			break
		await physics_frame
	spear.hold_attacks(10.0)
	spear._evade_cooldown = 0.0
	_hero.get_node("Heading").rotation.y = 0.0
	var combat := _hero.get_node("Combat")
	combat.start_heavy()
	var key := "swing:%d" % combat.action_serial
	await _ticks(4)
	var record: Array = spear._cues.get(key, [])
	await _ticks(10)
	var later: Array = spear._cues.get(key, [])
	# The profile's 12-17 ticks, shortened for ordinary foes (guard.gd FOE_REACTION): 9-12.
	var least := roundi(12 * spear.FOE_REACTION)
	var most := roundi(17 * spear.FOE_REACTION)
	_check(not record.is_empty() and record == later and record[1] - record[0] >= least and record[1] - record[0] <= most,
		"a seen windup is recorded once, with one reaction time of %d-%d ticks (%d)" % [least, most, record[1] - record[0] if not record.is_empty() else -1])
	await _arena()
	var blind := _spawn("spearman", Vector3(0, 0, -1.9), true)
	blind.evade_chance = 1.0
	await _ticks(25)
	blind.hold_attacks(10.0)
	blind._visible = false
	blind._sight_delay = 10.0
	_hero.get_node("Combat").start_heavy()
	await _ticks(20)
	_check(blind._cues.is_empty() and blind.get_node("Combat").action != &"roll", "a swing it cannot see gets no reaction")


## A5: a step back is planned onto open ground; with a wall behind, a back diagonal or none.
func _test_retreat_against_wall() -> void:
	await _arena()
	var spear := _spawn("spearman", Vector3(0, 0, -1.5), true)
	await _ticks(5)
	var offset := _hero.global_position - spear.global_position
	offset.y = 0.0
	_check(spear._plan_retreat(offset), "with room behind it plans a step back")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 3.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	current_scene.add_child(wall)
	wall.global_position = spear.global_position + Vector3(0, 1.5, -0.75)
	await _ticks(2)
	var planned: bool = spear._plan_retreat(offset)
	var target: Vector3 = spear._move_target
	var straight_back := planned and absf(target.x - spear.global_position.x) < 0.05
	_check(not straight_back, "with a wall right behind it never plans the straight step back")


## T2: a pounce hurts only on a confirmed landing; with a wall in the way it is not chosen.
func _test_leap_landing() -> void:
	await _arena()
	var ghoul := _spawn("ghoul", Vector3(0, 0, -3.6), true)
	await _ticks(10)
	var combat := ghoul.get_node("Combat")
	var landing: Vector3 = ghoul._landing_for(_hero.global_position)
	_check(landing != Vector3.INF and landing.distance_to(_hero.global_position) > 0.8,
		"an open pounce lands short of the player, never on the body")
	ghoul._leap_target = landing
	combat.start_attack(combat.heavy_attack)
	ghoul.ai_enabled = false
	var landed_at := -1.0
	for i in 60:
		await physics_frame
		if combat.leap_landed and landed_at < 0.0:
			landed_at = combat.action_age
	_check(landed_at > 0.0, "the pounce lands and only then may strike (landed at %.2f s)" % landed_at)
	await _arena()
	var blocked := _spawn("ghoul", Vector3(0, 0, -3.6), true)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	current_scene.add_child(wall)
	wall.global_position = _hero.global_position + Vector3(0, 2.0, -1.8)
	await _ticks(3)
	_check(blocked._landing_for(_hero.global_position) == Vector3.INF, "a wall across the arc rules the pounce out")
	var hero_combat := _hero.get_node("Combat")
	var before: float = hero_combat.health
	var leaper := _spawn("ghoul", Vector3(0, 0, -3.6) + Vector3(3.0, 0, 0), false)
	leaper.get_node("Combat").start_attack(leaper.get_node("Combat").heavy_attack)
	# Held in the air (never lands): no damage, whatever the timing.
	leaper.global_position.y = 6.0
	leaper.set_physics_process(false)
	for i in 50:
		leaper.get_node("Combat").advance(1.0 / 60.0)
		await physics_frame
	_check(hero_combat.health == before and not leaper.get_node("Combat").leap_landed, "a pounce that never lands does no damage")


## T3: the brute sweeps only against a flank, turning its body through the arc.
func _test_sweep() -> void:
	await _arena()
	var brute := _spawn("brute", Vector3(0, 0, -2.2), true)
	await _ticks(20)
	var front := _hero.global_position - brute.global_position
	front.y = 0.0
	var entry: Dictionary = brute._profile.move(&"sweep")
	_check(brute._rejection(entry, front.length(), front) != "", "no sweep against a player straight ahead")
	brute.hold_attacks(10.0)
	brute.get_node("Heading").rotation.y = brute.get_node("Heading").rotation.y + PI * 0.5
	await _ticks(1)
	var side := _hero.global_position - brute.global_position
	side.y = 0.0
	brute._ready_at.erase(&"sweep")
	_check(brute._rejection(entry, side.length(), side) == "", "a player working its flank makes the sweep legal")
	var heading := brute.get_node("Heading") as Node3D
	var start := heading.rotation.y
	brute.ai_enabled = false
	for i in 180:
		if brute.get_node("Combat").action == &"":
			break
		await physics_frame
	start = heading.rotation.y
	brute._sweep_sign = 1.0
	brute.get_node("Combat").start_attack(entry.attack)
	await _ticks(60)
	_check(absf(angle_difference(start, heading.rotation.y)) > deg_to_rad(100.0), "the sweep turns the body through its arc")


## G1: reservations lapse unless the attack starts; starts are 27+ ticks apart; budget 3.
func _test_director() -> void:
	await _arena()
	var director := root.get_node("Director")
	var a := _spawn("husk", Vector3(3, 0, -3), false)
	var b := _spawn("husk", Vector3(-3, 0, -3), false)
	_check(director.request(a, 1), "a foe a short step from its move gets a reservation")
	_check(not director.request(b, 2) or director.used() <= 3, "the budget is never exceeded")
	await _ticks(16)
	_check(not director.holds(a), "an unconfirmed reservation lapses after 15 ticks")
	director.reset()
	_check(director.request(a, 1), "reserved again")
	director.confirm(a)
	_check(not director.request(b, 1), "another foe may not start within 27 ticks of a start")
	await _ticks(28)
	_check(director.request(b, 1), "after 27 ticks it may")
	director.reset()
	# A pack in the open: every pair of starts is 27+ ticks apart and the cost in play stays <= 3.
	await _arena()
	var pack: Array = []
	for i in 4:
		var angle := TAU * i / 4.0
		pack.append(_spawn("husk", Vector3(sin(angle), 0, cos(angle)) * 3.0, true))
	pack.append(_spawn("spearman", Vector3(0, 0, -4.0), true))
	var peak := 0
	for t in 900:
		await physics_frame
		_hero.get_node("Combat").health = 100.0
		peak = maxi(peak, director.used())
	var gaps_ok := true
	var starts: Array = director.starts
	for i in range(1, starts.size()):
		if starts[i][1] != starts[i - 1][1] and starts[i][0] - starts[i - 1][0] < 27:
			gaps_ok = false
	_check(starts.size() >= 4 and gaps_ok and peak <= 3, "starts of different foes are 27+ ticks apart, cost in play <= 3 (%d starts, peak %d)" % [starts.size(), peak])


func _arena() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	var watcher := current_scene.get_node("Guard") as CharacterBody3D
	watcher.ai_enabled = false
	watcher.global_position = Vector3(8.0, 0.02, 7.0)
	watcher.remove_from_group(&"foes")
	_hero = current_scene.get_node("Player")
	_hero.global_position = Vector3(0, 0.02, 1.0)
	root.get_node("Director").reset()
	await _ticks(2)


func _spawn(kind: String, offset: Vector3, ai: bool, yaw: float = PI) -> CharacterBody3D:
	var foe: CharacterBody3D = load("res://scenes/expedition/enemies/%s.tscn" % kind).instantiate()
	foe.player = _hero
	foe.ai_enabled = ai
	foe.position = _hero.global_position + offset
	current_scene.add_child(foe)
	foe.get_node("Heading").rotation.y = yaw
	return foe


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
