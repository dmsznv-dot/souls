extends SceneTree
## The pause menu: Enter opens it and stops the game; the interface can be hidden; god mode
## keeps the hero whole and kills with every blow.

const HAMLET := "res://scenes/zones/hamlet.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(HAMLET)
	await scene_changed
	var area := current_scene.get_node("Area")
	area.progress["west_done"] = true
	area.progress["gate_set"] = true
	while not area.prepared:
		await physics_frame
	await _ticks(10)
	var menu := root.get_node("DevMenu")
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var hero_combat := hero.get_node("Combat")
	# Enter opens it and pauses; Enter again resumes.
	_press(KEY_ENTER)
	await process_frame
	_check(menu.open and paused, "Enter opens the menu and stops the game")
	_press(KEY_H)
	await process_frame
	var interface := current_scene.get_node("Interface") as CanvasLayer
	_check(menu.hud_hidden and not interface.visible, "H hides the interface")
	_press(KEY_G)
	_press(KEY_ENTER)
	await process_frame
	_check(not menu.open and not paused and menu.god_mode, "G turns god mode on; Enter resumes")
	var prompts := get_nodes_in_group(&"hud_overlay")
	_check(prompts.all(func(n: Node) -> bool: return not (n as CanvasLayer).visible), "prompts and the lock marker stay hidden too (%d)" % prompts.size())
	# God mode: a husk's blows do nothing, the hero's first blow kills it, and stamina stays.
	for foe in area.enemies():
		if foe != area.boss:
			foe.queue_free()
	await _ticks(2)
	var husk: CharacterBody3D = area.spawn_foe(&"husk", Vector3(0, 0, -6.0), PI)
	hero.global_position = area.to_global(Vector3(0, 0.1, -4.6))
	husk.ai_enabled = true
	var health: float = hero_combat.health
	await _ticks(400)
	_check(hero_combat.health == health, "a husk's blows leave the hero whole")
	var foe_combat := husk.get_node("Combat")
	var before: float = hero_combat.stamina
	foe_combat.receive_attack(hero_combat, load("res://scenes/expedition/enemies/husk_claw.tres"))
	_check(foe_combat.health == 0.0, "one blow of the hero's kills")
	hero_combat.drain(50.0)
	_check(hero_combat.stamina == before, "stamina is not spent")
	menu.set_god_mode(false)
	menu.set_hud_hidden(false)
	_check(interface.visible, "the interface comes back")
	print("Menu: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	root.push_input(release)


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
