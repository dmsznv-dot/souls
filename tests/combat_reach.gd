extends SceneTree
## Stage 2 acceptance test (souls-rig-combat-reach-grown-spec.md):
## - Calibrated reach table is fresh (matches live clip, weapon, scale, lunge/leap, mask).
## - 20 seeded open-ground approach runs per ordinary role:
##     * >= 90% start their opener before entering the role's close range,
##     * >= 90% of starts inside confirmed working range hit the standing hero.
## - Timely hero sidestep/exit after windup commitment produces an intentional miss per role.
## - Blocked path / wall / ledge prevents illegal lunges, throws, and leaps.
## - F2 debug_line exposes move, start distance, predicted distance, working range, token, and contact/miss.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const ReachData = preload("res://scenes/ai/attack_reach_data.gd")
const DT := 1.0 / 60.0

## [label, scene_path, start_dist, close_threshold, opener_ids]
const ROLES := [
	["husk", "res://scenes/expedition/enemies/husk.tscn", 4.5, 1.35, [&"reach"]],
	["spearman", "res://scenes/expedition/enemies/spearman.tscn", 5.5, 2.35, [&"lunge", &"thrust"]],
	["shieldbearer", "res://scenes/expedition/enemies/shieldbearer.tscn", 4.5, 1.55, [&"step", &"strike"]],
	["bone_sentry", "res://scenes/expedition/enemies/bone_sentry.tscn", 4.5, 1.55, [&"heavy", &"strike"]],
	["thrower", "res://scenes/expedition/enemies/thrower.tscn", 7.8, 3.8, [&"throw"]],
	["ghoul", "res://scenes/expedition/enemies/ghoul.tscn", 5.8, 2.2, [&"pounce"]],
	["brute", "res://scenes/expedition/enemies/brute.tscn", 5.2, 2.0, [&"strike", &"slam"]],
	["watchman", "res://scenes/expedition/enemies/watchman.tscn", 4.5, 1.6, [&"torch"]],
	["hooker", "res://scenes/expedition/enemies/hooker.tscn", 5.2, 2.05, [&"drag"]],
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old_guard: Node3D = current_scene.get_node("Guard")
	old_guard.set("ai_enabled", false)
	old_guard.set_physics_process(false)
	old_guard.global_position = Vector3(40, 0.02, 40)
	old_guard.remove_from_group(&"foes")
	var hero: CharacterBody3D = current_scene.get_node("Player")
	hero.set_physics_process(false)

	await _test_calibration_freshness(hero)
	for spec: Array in ROLES:
		await _test_role(hero, spec)
	await _test_blocked_path_and_f2(hero)
	print("Combat reach: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_calibration_freshness(hero: CharacterBody3D) -> void:
	var stale := PackedStringArray()
	for spec: Array in ROLES:
		var foe: CharacterBody3D = (load(spec[1]) as PackedScene).instantiate()
		foe.set("ai_enabled", false)
		foe.set("player", hero)
		current_scene.add_child(foe)
		foe.set_physics_process(false)
		var profile = foe.get("_profile")
		for entry: Dictionary in profile.moves:
			var cal := ReachData.lookup(foe, entry.id)
			if cal.is_empty():
				continue
			var attack: DuelAttack = foe._attack_of(entry)
			if ReachData.is_stale(foe, attack, cal):
				stale.append("%s:%s" % [spec[0], entry.id])
		foe.queue_free()
	await physics_frame
	_check(stale.is_empty(), "all calibrated enemy attacks match live clip/weapon/scale/mask signatures (stale: %s)" % [stale])


func _test_role(hero: CharacterBody3D, spec: Array) -> void:
	var label: String = spec[0]
	var scene_path: String = spec[1]
	var start_dist: float = spec[2]
	var close_thresh: float = spec[3]
	var hcombat: Node = hero.get_node("Combat")
	var director := root.get_node("Director")
	var foe: CharacterBody3D = (load(scene_path) as PackedScene).instantiate()
	foe.set("player", hero)
	foe.set("ai_enabled", true)
	current_scene.add_child(foe)
	foe.set_physics_process(false)
	var fcombat: Node = foe.get_node("Combat")
	var heading: Node3D = foe.get_node("Heading")
	var rig: Node3D = foe.get_node("Heading/Rig")

	var starts_before_close := 0
	var hits_from_valid := 0
	var valid_starts := 0
	var trials := 20
	for trial in trials:
		director.reset()
		foe._forget_fight()
		foe._ready_at.clear()
		foe._history.clear()
		foe._reline = false
		foe._escaped = false
		foe._rng.seed = 1000 + trial * 37 + hash(label)
		hero.global_position = Vector3(0.0, 0.02, 3.0)
		foe.global_position = Vector3(0.0, 0.02, 3.0 - start_dist)
		foe.velocity = Vector3.ZERO
		heading.rotation.y = PI
		fcombat.revive()
		hcombat.revive()
		hcombat.max_health = 100000.0
		hcombat.health = 100000.0
		rig.reset_motion()
		foe.mode = foe.Mode.IDLE
		foe._alerted = false
		foe._sight_delay = 0.0
		await physics_frame
		foe.rouse()
		var hp_before: float = hcombat.health
		var started_dist := -1.0
		var hit := false
		for t in 360:
			foe._physics_process(DT)
			director._physics_process(DT)
			if label == "thrower":
				for child in current_scene.get_children():
					if child.get_script() != null and String(child.get_script().resource_path).ends_with("thrown_bolt.gd"):
						child._physics_process(DT)
			if started_dist < 0.0 and fcombat.attack != null:
				started_dist = Vector2(foe.global_position.x - hero.global_position.x, foe.global_position.z - hero.global_position.z).length()
			if hcombat.health < hp_before:
				hit = true
				break
			if started_dist >= 0.0 and fcombat.attack == null and label != "thrower":
				break
		if label == "thrower":
			for child in current_scene.get_children():
				if child.get_script() != null and String(child.get_script().resource_path).ends_with("thrown_bolt.gd"):
					child.queue_free()
		if started_dist >= 0.0:
			valid_starts += 1
			if started_dist >= close_thresh:
				starts_before_close += 1
			if hit:
				hits_from_valid += 1

	# Intentional miss scenario: hero dodges well out of the arc right after windup commitment.
	director.reset()
	foe._forget_fight()
	foe._ready_at.clear()
	foe._reline = false
	foe._rng.seed = 9001 + hash(label)
	hero.global_position = Vector3(0.0, 0.02, 3.0)
	foe.global_position = Vector3(0.0, 0.02, 3.0 - start_dist)
	foe.velocity = Vector3.ZERO
	heading.rotation.y = PI
	fcombat.revive()
	hcombat.revive()
	hcombat.max_health = 100000.0
	hcombat.health = 100000.0
	rig.reset_motion()
	foe._sight_delay = 0.0
	await physics_frame
	foe.rouse()
	var dodged := false
	var miss_hp_before: float = hcombat.health
	var started_miss_attack := false
	for t in 360:
		foe._physics_process(DT)
		director._physics_process(DT)
		if label == "thrower":
			for child in current_scene.get_children():
				if child.get_script() != null and String(child.get_script().resource_path).ends_with("thrown_bolt.gd"):
					child._physics_process(DT)
		if fcombat.attack != null:
			started_miss_attack = true
			if not dodged and fcombat.action_age >= fcombat.attack.windup * 0.55:
				# Timely dodge out of the committed arc (sync PhysicsServer3D for shockwaves too).
				hero.global_position += Vector3(4.2, 0.0, 2.2)
				await physics_frame
				dodged = true
		elif started_miss_attack:
			break
	if label == "thrower":
		for child in current_scene.get_children():
			if child.get_script() != null and String(child.get_script().resource_path).ends_with("thrown_bolt.gd"):
				child.queue_free()
	var missed_cleanly: bool = started_miss_attack and dodged and hcombat.health == miss_hp_before

	var pct_open := 100.0 * float(starts_before_close) / float(trials)
	var pct_hit := 100.0 * float(hits_from_valid) / float(maxi(valid_starts, 1))
	_check(starts_before_close >= 18 and hits_from_valid >= 18 and missed_cleanly,
			"%-13s: ranged_start=%d/20 (%.0f%% >=90%%), valid_hit=%d/%d (%.0f%% >=90%%), timely_dodge_miss=%s" % [
				label, starts_before_close, pct_open, hits_from_valid, valid_starts, pct_hit, missed_cleanly])
	foe.queue_free()
	await physics_frame


func _test_blocked_path_and_f2(hero: CharacterBody3D) -> void:
	# Wall between spearman and hero must reject spear_lunge cleanly, and F2 shows calibrated data.
	var spear: CharacterBody3D = (load("res://scenes/expedition/enemies/spearman.tscn") as PackedScene).instantiate()
	spear.set("player", hero)
	spear.set("ai_enabled", false)
	current_scene.add_child(spear)
	spear.set_physics_process(false)
	hero.global_position = Vector3(0.0, 0.02, 0.0)
	spear.global_position = Vector3(0.0, 0.02, 3.2)
	(spear.get_node("Heading") as Node3D).rotation.y = 0.0
	var wall := StaticBody3D.new()
	var sh := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(3.0, 0.7, 0.4)
	sh.shape = bx
	wall.add_child(sh)
	current_scene.add_child(wall)
	wall.global_position = Vector3(0.0, 0.35, 1.8)
	await physics_frame
	await physics_frame
	spear._visible = true
	spear._known = hero.global_position
	var off := hero.global_position - spear.global_position
	off.y = 0.0
	var lunge_entry: Dictionary = spear._profile.move(&"lunge")
	var reason: String = spear._rejection(lunge_entry, off.length(), off)
	_check(not reason.is_empty(), "low wall blocking the lunge corridor rejects spear_lunge (%s)" % reason)
	var dbg: String = spear.debug_line()
	_check(dbg.contains("move=") and dbg.contains("work=[") and dbg.contains("pred=") and dbg.contains("res="),
			"F2 debug_line displays move, start/pred distance, working range & contact/miss result")
	wall.queue_free()
	spear.queue_free()
	await physics_frame


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
