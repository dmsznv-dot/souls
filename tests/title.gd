extends SceneTree
## The title screen (scenes/menu/title.gd) and the settings (scenes/ui/settings.gd): the game
## opens on it; the logo is drawn at a whole-step scale; three entries (Продолжить first when
## there is a save); Settings lists every
## option, left / right change one, the change is kept in user://settings.cfg and the language
## switches the words; back with Esc; Enter does not open the pause there; Wake starts the game.

const TITLE := "res://scenes/menu/title.tscn"
const Run = preload("res://scenes/game/run.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var settings: Node = root.get_node("Settings")
	var kept: Dictionary = settings.choice.duplicate()
	_check(ProjectSettings.get_setting("application/run/main_scene") == TITLE, "the game opens on the title")
	_check(settings.option(&"language")[2][settings.DEFAULTS[&"language"]][1] == "en", "a first start (no settings.cfg) is in English")
	# No save yet: the first time the game is opened.
	Run.erase()
	change_scene_to_file(TITLE)
	await scene_changed
	await _frames(10)
	var title := current_scene
	var logo: TextureRect = title.get("_logo")
	var scale := logo.size.x / float(logo.texture.get_width())
	_check(logo.visible and is_equal_approx(scale, roundf(scale)) and scale >= 2.0 and logo.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
			"the logo, at a whole-step scale (x%.2f), pixels square" % scale)
	var buttons: Array = title.get("buttons")
	settings.choice[&"language"] = 0
	settings.apply(&"language")
	await _frames(2)
	_check(buttons.size() == 3 and buttons[0].text == "Проснуться" and buttons[1].text == "Настройки" and buttons[2].text == "Выход",
			"three entries: Проснуться, Настройки, Выход")
	_check(root.get_viewport().gui_get_focus_owner() == buttons[0], "the first entry has the focus")
	_check(root.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL
			and ProjectSettings.get_setting("display/window/stretch/scale_mode", "fractional") == "fractional",
			"the picture stretches to fill any window or screen (no whole-step black frame)")
	# The pause's own button (Start; Enter too) does nothing here.
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	Input.parse_input_event(start)
	await _frames(3)
	_check(not root.get_node("DevMenu").open and not paused and current_scene == title, "the pause does not open on the title")
	# Settings.
	buttons[1].emit_signal(&"pressed")
	await _frames(3)
	buttons = title.get("buttons")
	# One row per option, Back, and the Apply buttons of options that wait for one.
	_check(title.page == &"settings" and buttons.size() == settings.OPTIONS.size() + settings.DEFERRED.size() + 1 and not logo.visible,
			"Settings: one row per option and Back (%d)" % buttons.size())
	var language_row: Button = buttons[0]
	language_row.grab_focus()
	var event := InputEventAction.new()
	event.action = &"ui_right"
	event.pressed = true
	language_row.gui_input.emit(event)
	await _frames(2)
	_check(TranslationServer.get_locale().begins_with("en") and language_row.text.begins_with("Language") and tr(buttons[-1].text) == "Back",
			"right on Language switches to English: %s" % language_row.text)
	var saved := ConfigFile.new()
	_check(saved.load(settings.PATH) == OK and int(saved.get_value("settings", "language", -1)) == 1, "the choice is kept in settings.cfg")
	event = InputEventAction.new()
	event.action = &"ui_left"
	event.pressed = true
	language_row.gui_input.emit(event)
	await _frames(2)
	_check(TranslationServer.get_locale().begins_with("ru") and language_row.text.begins_with("Язык"), "and back to Russian")
	# Each option steps through all its choices and comes round.
	var round_trip := true
	for row: Array in settings.OPTIONS:
		var key: StringName = row[0]
		if key in [&"language", &"window", &"resolution", &"vsync"]:
			continue
		var before: int = settings.choice[key]
		for i in (row[2] as Array).size():
			settings.step(key, 1)
		round_trip = round_trip and settings.choice[key] == before
	_check(round_trip, "every option goes round its choices")
	settings.choice[&"pixels"] = 0
	settings.apply(&"pixels")
	var lines: float = root.get_node("RetroFX").get("_material").get_shader_parameter(&"virtual_lines")
	_check(is_equal_approx(lines, 180.0), "pixelation reaches the retro filter (%.0f lines)" % lines)
	# The resolution waits for Apply: stepping it shows the button under its row and changes
	# nothing yet; Apply puts it in force and keeps it; leaving without Apply goes back.
	var resolution_row: Button = null
	var apply_button: Button = null
	for b: Button in title.get("buttons"):
		if b.get_meta(&"key", &"") == &"resolution":
			resolution_row = b
		if b.get_meta(&"apply_for", &"") == &"resolution":
			apply_button = b
	var in_force: int = settings.applied[&"resolution"]
	_check(resolution_row != null and apply_button != null and not apply_button.visible, "no Apply while the resolution is the one in force")
	title.call(&"_step", &"resolution", 1)
	await _frames(2)
	_check(apply_button.visible and not apply_button.disabled and settings.is_pending(&"resolution")
			and settings.applied[&"resolution"] == in_force, "a new resolution shows Apply under its row and waits")
	apply_button.pressed.emit()
	await _frames(2)
	var kept_file := ConfigFile.new()
	kept_file.load(settings.PATH)
	_check(not settings.is_pending(&"resolution") and settings.applied[&"resolution"] == settings.choice[&"resolution"]
			and int(kept_file.get_value("settings", "resolution", -1)) == settings.choice[&"resolution"] and not apply_button.visible,
			"Apply puts it in force and keeps it")
	var now_in_force: int = settings.applied[&"resolution"]
	title.call(&"_step", &"resolution", 1)
	title.call(&"_leave_settings")
	await _frames(2)
	_check(settings.choice[&"resolution"] == now_in_force and not settings.is_pending(&"resolution"),
			"leaving the page without Apply goes back to the resolution in force")
	title.call(&"_show_settings")
	await _frames(2)
	# Back with Esc.
	_press(KEY_ESCAPE, true)
	await _frames(3)
	buttons = title.get("buttons")
	_check(title.page == &"main" and logo.visible and buttons.size() == 3, "Esc goes back to the main entries")
	# With a save (a fire lit): Продолжить comes first and has the focus.
	Engine.set_meta(&"hero_weapon", "res://scenes/combat/weapons/hammer.tres")
	Run.save(&"court")
	Run.reset()
	title.call(&"_show_main")
	await _frames(3)
	buttons = title.get("buttons")
	_check(buttons.size() == 4 and buttons[0].text == "Продолжить" and buttons[1].text == "Проснуться"
			and root.get_viewport().gui_get_focus_owner() == buttons[0], "with a save, Продолжить comes first, in focus")
	# A new run keeps the save until its own first fire; the metas start empty.
	Engine.set_meta(&"hero_weapon", "x")
	Run.erase()
	title.call(&"_show_main")
	await _frames(2)
	# Wake: into the game.
	title.wake()
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline and current_scene == title:
		await process_frame
	await _frames(3)
	_check(current_scene != null and current_scene.scene_file_path == "res://scenes/expedition/boss_court.tscn"
			and not Engine.has_meta(&"hero_weapon"), "Проснуться starts a new run")
	# Let the court's background loads finish before quitting.
	for path in ["res://scenes/expedition/outer_ruins_area.tscn"]:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
	# Leave the player's own settings as they were.
	settings.choice = kept
	settings.applied[&"resolution"] = kept[&"resolution"]
	settings.apply_all()
	settings.save()
	print("Title: %d/%d checks passed." % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _press(key: Key, unhandled: bool) -> void:
	var down := InputEventKey.new()
	down.physical_keycode = key
	down.keycode = key
	down.pressed = true
	Input.parse_input_event(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(passed: bool, description: String) -> bool:
	_checks += 1
	if passed:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
	return passed
