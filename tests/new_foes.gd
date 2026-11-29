extends SceneTree
## The torch watchman and the ash hooker (docs/npc-rigs.md, stage 4): each move lands on a hero
## in range, misses one out of range, and does nothing when interrupted in its windup; the
## torch's flame rides on the hand upright and goes out with its bearer; the torch is what
## strikes in a torch swing; both stand at their posts in the forest, the hamlet and the downs.

const ARENA := "res://scenes/duel/courtyard_duel.tscn"
const WATCHMAN := "res://scenes/expedition/enemies/watchman.tscn"
const HOOKER := "res://scenes/expedition/enemies/hooker.tscn"

var _checks := 0
var _failures := 0
var hero: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_torch()
	await _test_hook_audio()
	for move: Array in [[WATCHMAN, "heavy", "torch swing", 1.6, 0.0], [WATCHMAN, "light", "torch-bearer's blade", 1.4, 0.0],
			[HOOKER, "light", "hook drag", 2.4, 0.0], [HOOKER, "flank", "hook's flank return", 2.3, 1.0]]:
		await _test_move(move[0], move[1], move[2], move[3], move[4])
	await _test_posts()
	print("New foes: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _arena(path: String, distance: float, flank: float = 0.0) -> CharacterBody3D:
	change_scene_to_file(ARENA)
	await scene_changed
	current_scene.set_process(false)
	current_scene.set_physics_process(false)
	var old: Node3D = current_scene.get_node("Guard")
	old.set("ai_enabled", false)
	old.global_position = Vector3(40, 0.02, 40)
	hero = current_scene.get_node("Player")
	var foe: CharacterBody3D = (load(path) as PackedScene).instantiate()
	foe.set("ai_enabled", false)
	foe.set("player", hero)
	current_scene.add_child(foe)
	foe.global_position = Vector3(0, 0.02, 0)
	(foe.get_node("Heading") as Node3D).rotation.y = 0.0
	# In front (-z), or on its flank (+x right, -x left).
	hero.global_position = Vector3(flank * distance, 0.02, -distance * (1.0 - absf(flank)))
	var hero_combat: Node = hero.get_node("Combat")
	hero_combat.max_health = 1000.0
	hero_combat.health = 1000.0
	await physics_frame
	await physics_frame
	return foe


func _attack_of(foe: Node, which: String) -> DuelAttack:
	var combat: Node = foe.get_node("Combat")
	if which == "flank":
		return load("res://scenes/expedition/enemies/hook_flank.tres")
	return combat.heavy_attack if which == "heavy" else combat.light_attack


## Plays the move to its end; returns the damage the hero took.
func _swing(foe: Node, which: String, interrupt: bool = false) -> float:
	var combat: Node = foe.get_node("Combat")
	var hero_combat: Node = hero.get_node("Combat")
	var before: float = hero_combat.health
	var attack := _attack_of(foe, which)
	if attack.sweep_turn > 0.0:
		# As its tactics do: the sweep turns toward the side the hero stands on.
		var side: float = foe._flank_side(hero.global_position - foe.global_position)
		foe.set("_sweep_sign", side if side != 0.0 else 1.0)
	combat.start_attack(attack)
	for i in int((attack.windup + attack.active + attack.recovery) * 60.0) + 10:
		await physics_frame
		if interrupt and i == int(attack.windup * 60.0 * 0.5):
			combat.poise = 1.0
			combat.steady = false
			combat.receive_attack(hero_combat, load("res://scenes/duel/combat/heavy.tres"))
	return before - hero_combat.health


func _test_move(path: String, which: String, label: String, distance: float, flank: float) -> void:
	var foe := await _arena(path, distance, flank)
	var landed := await _swing(foe, which)
	foe = await _arena(path, distance + 2.2, flank)
	var missed := await _swing(foe, which)
	foe = await _arena(path, distance, flank)
	var cut := await _swing(foe, which, true)
	_check(landed > 0.0 and missed == 0.0 and cut == 0.0,
			"%s: lands in range (%.0f), misses beyond it (%.0f), nothing when interrupted in the windup (%.0f)" % [label, landed, missed, cut])


func _test_torch() -> void:
	var foe := await _arena(WATCHMAN, 1.6)
	var rig: Node3D = foe.get_node("Heading/Rig")
	var fire: Node3D = rig.get("torch_fire")
	_check(fire != null and fire.is_lit(), "the watchman carries a lit torch")
	if fire == null:
		return
	var crackle := fire.get_node_or_null(^"WatchFire/Crackle") as AudioStreamPlayer3D
	_check(crackle != null and crackle.playing and crackle.bus == &"Ambience",
			"the held flame carries its own positional crackle")
	var worst := 0.0
	var tilt := 0.0
	var combat: Node = foe.get_node("Combat")
	combat.start_attack(combat.heavy_attack)
	var serial: int = combat.action_serial
	var voice: NpcVoice = foe.voice
	var pool := root.get_node(^"Voices")
	var struck_with_torch := false
	for i in 50:
		await physics_frame
		worst = maxf(worst, fire.global_position.distance_to(rig.torch_point(rig.TORCH_HEAD)))
		tilt = maxf(tilt, fire.global_basis.y.angle_to(Vector3.UP))
		var segment: PackedVector3Array = rig.blade_segment()
		if combat.action == &"torch_swing" and segment.size() == 2 and segment[1].distance_to(fire.global_position) < 0.05:
			struck_with_torch = true
	_check(worst < 0.02 and tilt < 0.01, "the flame rides on the torch's head (%.3f m) and stays upright as the hand swings (%.3f rad)" % [worst, tilt])
	_check(struck_with_torch, "in a torch swing the torch is what strikes")
	var warnings: Array = pool.journal.filter(func(e: Dictionary) -> bool:
		return e.emitter == voice.life_id and e.event == serial and e.cue == &"warning" and e.result == &"played")
	_check(warnings.size() == 1, "one sharp inhale accompanies the raised torch")
	var light: Light3D = fire.get("light")
	_check(light != null and light.omni_range >= 3.5 and light.omni_range <= 5.0, "the torch lights its surroundings (range %.1f m)" % (light.omni_range if light else 0.0))
	for i in 17:
		await physics_frame
	var blade := combat.light_attack.duplicate() as DuelAttack
	blade.windup = 0.55
	var blade_started: bool = combat.start_attack(blade)
	serial = combat.action_serial
	await physics_frame
	await physics_frame
	_check(blade_started and not pool.journal.any(func(e: Dictionary) -> bool:
		return e.emitter == voice.life_id and e.event == serial and e.cue == &"warning"),
		"the torch inhale stays with the torch swing even if a sword windup is long")
	combat.health = 1.0
	combat.receive_attack(hero.get_node("Combat"), load("res://scenes/duel/combat/heavy.tres"))
	for i in 120:
		await physics_frame
	_check(not fire.is_lit(), "the torch goes out when its bearer dies")
	_check(crackle != null and not crackle.playing, "the crackle stops when the torch goes out")


func _test_hook_audio() -> void:
	var foe := await _arena(HOOKER, 2.4)
	var scrape := foe.find_child("HookScrape", true, false) as AudioStreamPlayer3D
	_check(scrape != null and scrape.get_parent().name == &"BladeTip" and scrape.bus == &"SFX",
			"the hook has a separate positional scrape at its tip")
	if scrape == null:
		return
	var combat: Node = foe.get_node("Combat")
	combat.start_attack(combat.light_attack)
	var serial: int = combat.action_serial
	var voice: NpcVoice = foe.voice
	var pool := root.get_node(^"Voices")
	var scraped_early := false
	var scraped_in_pull := false
	for i in 55:
		await physics_frame
		if scrape.playing:
			if combat.action_age < combat.light_attack.windup:
				scraped_early = true
			else:
				scraped_in_pull = true
	var cues: Array = pool.journal.filter(func(e: Dictionary) -> bool:
		return e.emitter == voice.life_id and e.event == serial and e.result == &"played")
	_check(cues.size() == 1 and cues[0].cue == &"strain", "the hook pull uses one sustained strain")
	_check(scraped_in_pull and not scraped_early, "the hook scrapes as it draws down")


func _test_posts() -> void:
	var hamlet := load("res://scenes/zones/hamlet_area.gd").new() as Node
	var hamlet_specs: Array = hamlet.get("foes_spec")
	var guards := hamlet_specs.filter(func(s: Array) -> bool: return s[0] == &"watchman")
	_check(guards.size() == 2 and guards.any(func(s: Array) -> bool: return absf(s[1].z - hamlet.GATE_Z) < 6.0),
			"two torch watchmen patrol the hamlet, with one by the gate")
	hamlet.free()
	var downs := load("res://scenes/zones/barrows_area.gd").new() as Node
	var downs_specs: Array = downs.get("foes_spec")
	_check(downs_specs.any(func(s: Array) -> bool: return s[0] == &"hooker"), "an ash hooker keeps the downs' cross path")
	downs.free()
	change_scene_to_file("res://scenes/forest/forest.tscn")
	await scene_changed
	var area: Node = current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	var bonfire: Vector3 = area.bonfire_transform().origin
	var post: Node3D = null
	for foe: Node in area.enemies():
		if foe.get("role") == &"watchman":
			post = foe
	_check(post != null and post.global_position.distance_to(bonfire) > 12.0 and post.global_position.distance_to(bonfire) < 32.0,
			"a torch watchman stands at the road's end before the bonfire (%.1f m from it)" % (post.global_position.distance_to(bonfire) if post else -1.0))


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
