extends SceneTree
## Enemy kinds and the Gatekeeper's move set.

const BOSS_SCENE := "res://scenes/expedition/boss_court.tscn"
const ARENA := "res://scenes/duel/courtyard_duel.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_kinds()
	await _test_boss()
	await _test_corpses()
	await _test_claws()
	print("Foes: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_kinds() -> void:
	# Their pace once they come on, half a second each: how soon either reacts is its own
	# (varying) matter and was making this flip from run to run.
	var husk := await _spawn("husk", 6.0)
	var husk_travel := await _pace(husk)
	var ghoul := await _spawn("ghoul", 6.0)
	var ghoul_travel := await _pace(ghoul)
	_check(ghoul_travel > husk_travel * 2.5, "a crawler closes ground far faster than a husk (%.1f vs %.1f m in half a second)" % [ghoul_travel, husk_travel])

	ghoul = await _spawn("ghoul", 1.4)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var before := ghoul.global_position.distance_to(hero.global_position)
	for i in 160:
		await physics_frame
		if ghoul.get_node("Combat").action != &"":
			continue
		if ghoul.global_position.distance_to(hero.global_position) > before + 0.4:
			break
	_check(ghoul.global_position.distance_to(hero.global_position) > before + 0.4,
		"a crawler backs off after it strikes")

	var brute := await _spawn("brute", 3.0, false)
	var brute_combat := brute.get_node("Combat")
	brute_combat.receive_attack(brute_combat, load("res://scenes/duel/combat/light.tres"))
	await _ticks(2)
	_check(brute_combat.action == &"", "a brute shrugs off a light blow")
	husk = await _spawn("husk", 3.0, false)
	var husk_combat := husk.get_node("Combat")
	husk_combat.receive_attack(husk_combat, load("res://scenes/duel/combat/light.tres"))
	await _ticks(2)
	_check(husk_combat.action == &"flinch", "a husk flinches from a light blow")
	_check(husk_combat.health < 100.0 - 18.0 or husk_combat.max_health == 55.0, "husk health matches its kind")

	brute = await _spawn("brute", 2.6, false)
	brute_combat = brute.get_node("Combat")
	brute_combat.start_attack(brute_combat.heavy_attack)
	await _ticks(150)
	_check(current_scene.get_node("Player/Combat").health < 100.0, "the brute's slam shockwave reaches the player")


func _test_boss() -> void:
	change_scene_to_file(BOSS_SCENE)
	await scene_changed
	await _ticks(4)
	var boss := current_scene.get_node("Guard")
	var hero := current_scene.get_node("Player") as CharacterBody3D
	boss.ai_enabled = false
	var moves: Array[StringName] = []
	# The Gatekeeper draws on the global generator: fixed draws, so the count is the plan's.
	seed(4040)
	for i in 40:
		boss._plan.clear()
		boss._boss_plan([1.5, 4.0, 8.0][i % 3])
		moves.append(boss.boss_move)
	var repeats := 0
	for i in range(1, moves.size()):
		if moves[i] == moves[i - 1]:
			repeats += 1
	_check(repeats == 0, "the Gatekeeper never repeats a move back to back")
	var kinds := {}
	for move in moves:
		kinds[move] = true
	_check(kinds.size() >= 6, "phase one draws on at least six moves (%d)" % kinds.size())

	boss.global_position = Vector3(0, 0.02, -6.0)
	hero.global_position = Vector3(0, 0.02, 2.0)
	boss.get_node("Heading").rotation.y = PI
	await _ticks(3)
	boss._leap_target = hero.global_position
	boss.get_node("Combat").start_attack(boss._boss_moves[&"leap"])
	await _ticks(100)
	_check(boss.global_position.distance_to(hero.global_position) < 3.0, "the leaping slam closes an 8 m gap")
	_check(hero.get_node("Combat").health < 100.0, "the landing shockwave strikes the player")

	hero.get_node("Combat").revive()
	boss.global_position = Vector3(0, 0.02, -4.0)
	await _ticks(60)
	var heading := boss.get_node("Heading") as Node3D
	var turned := 0.0
	var last := heading.rotation.y
	boss.get_node("Combat").start_attack(boss._boss_moves[&"spin"])
	for i in 80:
		await physics_frame
		turned += absf(angle_difference(last, heading.rotation.y))
		last = heading.rotation.y
	_check(turned > deg_to_rad(300.0), "the spin sweeps a full circle (%.0f°)" % rad_to_deg(turned))

	await _ticks(40)
	var bolts_before := current_scene.get_children().size()
	# The spin's recovery (or a blow of the boss's own) may still be running: start the wave as
	# soon as the boss is free, rather than once and maybe refused.
	var boss_combat := boss.get_node("Combat")
	var started := false
	for i in 180:
		boss_combat.stamina = 100.0
		if boss_combat.start_attack(boss._boss_moves[&"ash_wave"]):
			started = true
			break
		await physics_frame
	_check(started, "the ash wave starts once the boss is free")
	await _ticks(50)
	var spawned := current_scene.get_children().size() - bolts_before
	_check(spawned >= 3, "the ash wave throws a fan of three bolts")

	var delayed: DuelAttack = boss._boss_moves[&"delayed"]
	var plain: DuelAttack = boss._boss_moves[&"cleave"]
	var combat := boss.get_node("Combat")
	await _ticks(60)
	combat.start_attack(delayed)
	var ticks := 0
	while combat.action_age < delayed.windup and ticks < 200:
		await physics_frame
		ticks += 1
	_check(ticks > roundi((plain.windup + 0.45) * 60.0), "the delayed overhead hangs before it falls (%d ticks)" % ticks)


## Every body plan comes to rest on the floor: nothing floats and nothing sinks through.
func _test_corpses() -> void:
	for kind in ["husk", "ghoul", "brute", "bone_sentry", "shieldbearer"]:
		var foe := await _spawn(kind, 3.0, false)
		var hero := current_scene.get_node("Player")
		foe.get_node("Combat").health = 1.0
		foe.get_node("Combat").receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/heavy.tres"))
		await _ticks(130)
		var low := INF
		for part in foe.get_node("Heading/Rig").find_children("*", "MeshInstance3D", true, false):
			if part.name == &"BladeTrail" or not part.is_visible_in_tree() or part.mesh == null:
				continue
			for v in part.mesh.get_faces():
				low = minf(low, (part.global_transform * v).y)
		_check(low > -0.04 and low < 0.06, "a fallen %s lies on the floor (lowest point %.3f m)" % [kind, low])


## Clawed foes must land what the screen shows: the husk's rake reaches the hero while its blow
## can hit (the mocap clip's furthest reach falls inside the combat clock's cutting window).
func _test_claws() -> void:
	var husk := await _spawn("husk", 1.3)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var hero_combat := hero.get_node("Combat")
	hero_combat.max_health = 10000.0
	hero_combat.health = 10000.0
	await _ticks(600)
	_check(hero_combat.health < 10000.0, "a husk's claws wound a hero standing in reach (lost %.0f)" % (10000.0 - hero_combat.health))
	var rig := husk.get_node("Heading/Rig")
	var best := [-INF, 0.0]
	for k in 51:
		rig.apply_motion(&"enemy_slash", k / 50.0, Vector2.ZERO, 0.016)
		var segment: PackedVector3Array = rig.blade_segment()
		var reach: float = -((husk.get_node("Heading") as Node3D).global_transform.affine_inverse() * segment[1]).z
		if reach > best[0]:
			best = [reach, k / 50.0]
	_check(best[1] >= 0.44 and best[1] <= 0.66, "the rake reaches furthest inside the cutting window (phase %.2f)" % best[1])


func _spawn(kind: String, distance: float, ai: bool = true) -> CharacterBody3D:
	change_scene_to_file(ARENA)
	await scene_changed
	var watcher := current_scene.get_node("Guard") as CharacterBody3D
	watcher.ai_enabled = false
	watcher.global_position = Vector3(7.5, 0.02, 6.5)
	var hero := current_scene.get_node("Player") as CharacterBody3D
	hero.global_position = Vector3(0, 0.02, 2.0)
	var foe: CharacterBody3D = load("res://scenes/expedition/enemies/%s.tscn" % kind).instantiate()
	foe.player = hero
	foe.ai_enabled = ai
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 2.0 - distance)
	foe.get_node("Heading").rotation.y = PI
	await _ticks(3)
	return foe


## Ground covered in the half second after a foe comes on (engaged and moving).
func _pace(foe: CharacterBody3D) -> float:
	for i in 180:
		await physics_frame
		if foe.is_engaged() and Vector2(foe.velocity.x, foe.velocity.z).length() > 0.3:
			break
	var start := foe.global_position
	await _ticks(30)
	var moved := foe.global_position - start
	return Vector2(moved.x, moved.z).length()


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
