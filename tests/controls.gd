extends SceneTree
## The controls: the pad layout (✕ / A jump, ○ / B roll, △ / Y flask, □ / X interact), button
## names in the text following the device in use, the pause menu's controls for PC, Xbox and
## PlayStation, rising from a death with a pad or from the menu, and the healing flask (one
## draught, one more for every bonfire kindled, filled at every rest and every rise).

const HAMLET := "res://scenes/zones/hamlet.tscn"
const FOREST := "res://scenes/forest/forest.tscn"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_map()
	_test_glyphs()
	# The forest first: quitting while its zones still stream in on worker threads can abort the
	# exit, so the run ends in the hamlet, built whole.
	await _test_flask_grows()
	await _test_pause_and_rise()
	await _test_flask()
	await _test_sprint_latch()
	await _ticks(30)
	print("Controls: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _buttons(action: StringName) -> Array:
	var found := []
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			found.append((event as InputEventJoypadButton).button_index)
	return found


func _keys(action: StringName) -> Array:
	var found := []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			found.append((event as InputEventKey).physical_keycode)
	return found


func _test_map() -> void:
	_check(_buttons(&"jump") == [JOY_BUTTON_A], "jump on A / ✕")
	_check(_buttons(&"roll") == [JOY_BUTTON_B], "roll on B / ○")
	_check(_buttons(&"use_item") == [JOY_BUTTON_Y] and _keys(&"use_item") == [KEY_C], "the flask on Y / △ and C")
	_check(_buttons(&"interact") == [JOY_BUTTON_X] and _keys(&"interact") == [KEY_E], "interact on X / □ and E")
	_check(_buttons(&"rise") == [JOY_BUTTON_A] and _keys(&"rise") == [KEY_T], "rise after a death on A / ✕ and T")
	_check(_buttons(&"restart_duel").is_empty(), "Start no longer restarts: it opens the pause")
	_check(_buttons(&"ui_accept") == [JOY_BUTTON_A] and _buttons(&"ui_cancel") == [JOY_BUTTON_B],
			"menus confirm on A / ✕ and back out on B / ○")
	var font := load("res://assets/fonts/tiny5.ttf") as FontFile
	_check(font != null and [0x2715, 0x25CB, 0x25B3, 0x25A1].all(func(c: int) -> bool: return font.has_char(c)),
			"Tiny5 carries ✕ ○ △ □")


func _test_glyphs() -> void:
	var pad := root.get_node("Pad")
	var settings := root.get_node("Settings")
	settings.choice[&"language"] = 0
	settings.apply(&"language")
	pad._use(&"ps")
	_check(tr("E / A   Сесть") == "□   Сесть" and tr("T / Menu   Rise again") == "✕   Подняться снова",
			"on a PlayStation pad the prompts name □ and ✕ (%s / %s)" % [tr("E / A   Сесть"), tr("T / Menu   Rise again")])
	pad._use(&"xbox")
	_check(tr("E / A   Сесть") == "X   Сесть" and tr("T / Menu   Rise again") == "A   Подняться снова", "on an Xbox pad X and A")
	pad._use(&"pc")
	_check(tr("E / A   Сесть") == "E   Сесть" and tr("T / Menu   Rise again") == "T   Подняться снова", "on the keyboard E and T")
	_check(pad.kind_of(0) in [&"xbox", &"ps"], "any pad reads as Xbox or PlayStation")


func _test_pause_and_rise() -> void:
	change_scene_to_file(HAMLET)
	await scene_changed
	var area := current_scene.get_node("Area")
	area.progress["west_done"] = true
	area.progress["gate_set"] = true
	while not area.prepared:
		await physics_frame
	await _ticks(10)
	var menu := root.get_node("DevMenu")
	root.get_node("Pad")._use(&"ps")
	_pad(JOY_BUTTON_START)
	await _frames(3)
	_check(menu.open and paused and menu.shown_device == root.get_node("Pad").device, "Start opens the pause, on the layout of the pad in hand (%s)" % menu.shown_device)
	menu.show_device(&"ps")
	var keys: Array = menu.get("_keys")
	_check(keys[7].text == "✕" and keys[6].text == "○" and keys[12].text == "△" and keys[11].text == "□" and keys[10].text == "Right stick < >",
			"jump ✕, roll ○, flask △, interact □")
	_check(not menu.get("_rise_button").visible, "alive, there is nothing to rise from")
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	await _frames(3)
	_check(menu.shown_device == &"xbox" and keys[7].text == "A" and keys[12].text == "Y", "LB turns from PlayStation to the Xbox layout")
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	await _frames(3)
	_check(menu.shown_device == &"pc" and keys[12].text == "C" and keys[11].text == "E" and keys[10].text == "Wheel ↑ / ↓", "and again to the keyboard")
	_pad(JOY_BUTTON_START)
	await _frames(3)
	_check(not menu.open and not paused, "Start resumes")
	# A death: A / ✕ raises the hero on the death screen.
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var combat := hero.get_node("Combat")
	combat.fall_to_death()
	await _until_fallen()
	_check(current_scene.get("fallen"), "the hero has fallen")
	_pad(JOY_BUTTON_A)
	await _ticks(5)
	_check(not current_scene.get("fallen") and combat.health == combat.max_health, "A / ✕ raises him")
	# Another: from the pause, whose first entry is to rise.
	combat.fall_to_death()
	await _until_fallen()
	_pad(JOY_BUTTON_START)
	await _frames(3)
	var rise: Button = menu.get("_rise_button")
	_check(menu.open and rise.visible and root.get_viewport().gui_get_focus_owner() == rise,
			"fallen, the pause opens on Rise (%s %s %s)" % [menu.open, rise.visible, root.get_viewport().gui_get_focus_owner()])
	rise.emit_signal(&"pressed")
	await _ticks(5)
	_check(not menu.open and not paused and not current_scene.get("fallen"), "and Rise raises him")
	root.get_node("Pad")._use(&"pc")


func _test_flask() -> void:
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var combat := hero.get_node("Combat")
	for foe: Node in current_scene.get_node("Area").enemies():
		foe.process_mode = Node.PROCESS_MODE_DISABLED
	await _ticks(10)
	_check(hero.flasks == 1 and hero.flask_max == 1, "the flask holds one draught at first")
	var slot: CanvasLayer = hero.get("_flask_slot")
	var corner: Vector2 = slot.slot.get_global_rect().position if slot != null else Vector2.ZERO
	var screen := root.get_visible_rect().size
	_check(slot != null and slot.count.text == "1" and corner.x < screen.x * 0.2 and corner.y > screen.y * 0.7,
			"the flask sits in its square, bottom left, with its count (%s at %s)" % [slot.count.text if slot else "none", corner])
	root.get_node("Pad")._use(&"ps")
	_check(slot.button.text == "△", "beside it the button that drinks: △ on a PlayStation pad")
	root.get_node("Pad")._use(&"pc")
	_check(slot.button.text == "C", "C on the keyboard")
	combat.health = combat.max_health * 0.3
	_pad(JOY_BUTTON_Y)
	await _ticks(3)
	_check(combat.action == &"drink" and hero.flasks == 0, "Y / △ drinks")
	await _ticks(20)
	_check(hero.get_node("Heading/Rig").drink > 0.3, "the flask comes up to the mouth")
	await _ticks(60)
	_check(combat.health >= combat.max_health * 0.74, "the draught gives back nearly half the health (%.0f)" % combat.health)
	await _ticks(20)
	var before: float = combat.health
	_pad(JOY_BUTTON_Y)
	await _ticks(40)
	_check(combat.action != &"drink" and combat.health == before, "an empty flask gives nothing")
	combat.fall_to_death()
	await _until_fallen()
	_pad(JOY_BUTTON_A)
	await _ticks(5)
	_check(hero.flasks == 1 and slot.count.text == "1", "rising fills it again")


## L3 is pressed once, not held: the hero runs on with the button let go, stops when the stick
## comes back to the middle, and a second press stops him too.
func _test_sprint_latch() -> void:
	var hero := current_scene.get_node("Player") as CharacterBody3D
	var combat := hero.get_node("Combat")
	await _ticks(40)
	combat.stamina = 100.0
	Input.action_press(&"move_forward")
	await _ticks(10)
	_check(not hero.sprinting, "walking, no sprint")
	_pad(JOY_BUTTON_LEFT_STICK)
	await _ticks(30)
	_check(hero.sprinting and not Input.is_action_pressed(&"sprint"), "one press of L3 and he sprints on with the button let go")
	Input.action_release(&"move_forward")
	await _ticks(40)
	Input.action_press(&"move_forward")
	await _ticks(10)
	_check(not hero.sprinting, "the stick let go ends the sprint; pushing on again he only runs")
	combat.stamina = 100.0
	_pad(JOY_BUTTON_LEFT_STICK)
	await _ticks(20)
	var on: bool = hero.sprinting
	_pad(JOY_BUTTON_LEFT_STICK)
	await _ticks(10)
	_check(on and not hero.sprinting, "a second press stops it")
	Input.action_release(&"move_forward")


func _test_flask_grows() -> void:
	change_scene_to_file(FOREST)
	await scene_changed
	var area := current_scene.get_node("Area")
	while not area.built:
		await physics_frame
	var hero := current_scene.get_node("Player") as CharacterBody3D
	hero.global_position = area.bonfire_transform().origin + Vector3(0, 0.3, 0)
	await _ticks(10)
	area.rest()
	await _ticks(3)
	_check(area.fires_kindled() == 1 and hero.flask_max == 2 and hero.flasks == 2, "the clearing's bonfire kindled: two draughts")
	hero.flasks = 0
	area.rest()
	await _ticks(3)
	_check(hero.flask_max == 2 and hero.flasks == 2, "a rest fills it, no more than that")


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate() as InputEventJoypadButton
	release.pressed = false
	Input.parse_input_event(release)


## Waits for the scene's death screen (its own timing, slower under load).
func _until_fallen() -> void:
	for i in 600:
		if current_scene.get("fallen"):
			break
		await physics_frame
	await _ticks(5)


## Pushed input is dispatched on the next turn of the loop: wait a few frames for it.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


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
