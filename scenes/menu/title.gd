extends Node3D
## The title screen (docs/story.md, "Title"). The right half: the hero sitting on the ground by a
## bonfire, knees up, looking at us, his sword standing in the earth at his side, alone in the dark;
## the fire breathes and the camera drifts a little. The left half: the NIGHT GRAVE logo (assets/ui/logo.png, tools/ui/make_logo.py,
## scaled by whole steps so its pixels stay square) and the menu:
##
##   Продолжить   only with a save: the run from the last bonfire lit (scenes/game/run.gd)
##   Проснуться   a new run, from the opening in the black
##   Настройки    resolution, window, sync, frame limit, 3D scale, pixelation, shadows, volume,
##                language (scenes/ui/settings.gd)
##   Выход        quit
##
## Keyboard, mouse and pad: up / down choose, Enter / A takes, left / right change a setting,
## Esc / B goes back.

const CourtPrologue = preload("res://scenes/intro/court_prologue.gd")
const Run = preload("res://scenes/game/run.gd")
const SitPose = preload("res://scenes/characters/sit_pose.gd")
const RIG := preload("res://scenes/characters/duelist_rig.tscn")
const LOGO := preload("res://assets/ui/logo.png")
const GAME := "res://scenes/expedition/boss_court.tscn"

const HERO := Vector3(1.0, 0.0, 0.6)
const FIRE := Vector3(-0.55, 0.0, 1.35)
## Where the camera rests (it drifts a little about this).
const EYE := Vector3(0.35, 1.45, 6.0)
## How far the pelvis sinks to sit on the ground (skeleton units).
const FLOOR_DROP := 0.7
const IDLE := Color(0.6, 0.56, 0.52)
const LIT := Color(0.98, 0.84, 0.56)

var page := &"main"
var buttons: Array[Button] = []
var _camera: Camera3D
var _rig: Node3D
var _clock := 0.0
var _ui: CanvasLayer
var _logo: TextureRect
var _list: VBoxContainer
var _cursor: Label
var _veil: ColorRect
var _leaving := false
var _fire_light: OmniLight3D


func _ready() -> void:
	add_to_group(&"no_pause")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_world()
	_build_ui()
	_show_main()
	var weather := get_node_or_null(^"/root/Weather")
	if weather != null:
		weather.set_preset(&"still")
		weather.bind_area(self)
	var music := get_node_or_null(^"/root/Music")
	if music != null:
		music.play_area(&"court", 2.5)
		music.set_intensity(0)
	var settings := get_node_or_null(^"/root/Settings")
	if settings != null:
		settings.changed.connect(func(_key: StringName) -> void: _refresh())
	get_viewport().size_changed.connect(_layout)
	_layout()
	# Out of the black.
	var rise := create_tween()
	rise.tween_property(_veil, ^"color:a", 0.0, 1.6).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------- the fire

func _build_world() -> void:
	var holder := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.01, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.3, 0.42)
	env.ambient_light_energy = 0.35
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.04, 0.08)
	env.fog_density = 0.09
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	holder.environment = env
	add_child(holder)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.6, 0.85)
	moon.light_energy = 0.22
	moon.shadow_enabled = false
	add_child(moon)
	moon.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-140.0), 0.0)
	# The ground: a patch of dark flagstones that the fog swallows.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(16, 16)
	ground.mesh = plane
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.13, 0.12, 0.13)
	earth.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	ground.material_override = earth
	add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.16, 0.15, 0.17)
	stone.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	for i in 10:
		var flag := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(rng.randf_range(0.5, 1.1), 0.04, rng.randf_range(0.4, 0.9))
		flag.mesh = box
		flag.material_override = stone
		add_child(flag)
		var angle := rng.randf() * TAU
		var reach := rng.randf_range(2.2, 5.0)
		flag.position = Vector3(cos(angle) * reach, 0.02, sin(angle) * reach)
		flag.rotation.y = rng.randf() * TAU
	# The fire in front of him and to his right, so it lights his face.
	var bonfire := CourtPrologue.lit_bonfire(false)
	add_child(bonfire)
	bonfire.position = FIRE
	_fire_light = bonfire.get_node("Fire/BonfireLight") as OmniLight3D
	# He sits on the ground facing the camera; his sword stands in the earth at his left.
	_rig = RIG.instantiate()
	add_child(_rig)
	# Empty-handed: the rig arms itself by default, but his sword is in the ground.
	var held: Node3D = _rig.get("_weapon_root")
	if held != null:
		held.visible = false
	_rig.position = HERO
	var to_camera := EYE - HERO
	# The rig faces its -Z.
	_rig.rotation.y = atan2(-to_camera.x, -to_camera.z)
	var sword := CourtPrologue.blade()
	add_child(sword)
	var side := Vector3(to_camera.z, 0.0, -to_camera.x).normalized()
	sword.position = HERO - side * 0.62 + to_camera.normalized() * 0.1 + Vector3(0, -0.32, 0)
	sword.rotation = Vector3(0.12, atan2(-to_camera.x, -to_camera.z) + 0.3, -0.1)
	_camera = Camera3D.new()
	_camera.fov = 38.0
	add_child(_camera)
	_camera.current = true
	_place_camera()


## The fire and the hero on the right of the frame; the camera drifts a hand's breadth.
func _place_camera() -> void:
	var middle := HERO * 0.6 + FIRE * 0.4 + Vector3(0, 0.5, 0)
	var drift := Vector3(sin(_clock * 0.11) * 0.22, sin(_clock * 0.07 + 1.0) * 0.07, 0.0)
	_camera.position = EYE + drift
	_camera.look_at(middle, Vector3.UP)
	var right := _camera.global_basis.x
	_camera.look_at(middle - right * 1.45, Vector3.UP)


func _process(delta: float) -> void:
	_clock += delta
	_place_camera()
	if is_instance_valid(_rig):
		_rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, delta)
		SitPose.apply_floor(_rig.get("skeleton"), FLOOR_DROP, 0.3)
		_rig.set("look_target", _camera.global_position)
	# The logo glows with the fire.
	if _logo != null and is_instance_valid(_fire_light):
		var glow := 0.9 + 0.1 * (0.5 + 0.5 * sin(_clock * 7.3) * sin(_clock * 3.1 + 0.4))
		_logo.modulate = Color(glow, glow * 0.98, glow * 0.95)
	if _cursor != null and _cursor.visible:
		var focused := get_viewport().gui_get_focus_owner()
		if focused is Button and focused in buttons:
			var box := (focused as Button).get_global_rect()
			_cursor.global_position = Vector2(box.position.x - 28.0 - 3.0 * (0.5 + 0.5 * sin(_clock * 5.0)),
					box.position.y + (box.size.y - _cursor.size.y) * 0.5)


# ---------------------------------------------------------------- the menu

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 2
	add_child(_ui)
	var frame := Control.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(frame)
	_logo = TextureRect.new()
	_logo.texture = LOGO
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_logo.stretch_mode = TextureRect.STRETCH_SCALE
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_logo)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override(&"separation", 18)
	frame.add_child(_list)
	_cursor = Label.new()
	_cursor.text = ">"
	_cursor.add_theme_font_size_override(&"font_size", 24)
	_cursor.add_theme_color_override(&"font_color", LIT)
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_cursor)
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 1)
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_veil)


## The logo at the largest whole-step scale that fits the left side; the menu under it.
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var size := LOGO.get_size()
	var scale := maxi(1, mini(int(view.x * 0.42 / size.x), int(view.y * 0.52 / size.y)))
	_logo.size = size * scale
	_logo.position = Vector2(roundf(view.x * 0.06), roundf(view.y * 0.06))
	# Settings take the logo's place: their list is long.
	_logo.visible = page != &"settings"
	var top := _logo.position.y + _logo.size.y + 32.0 if _logo.visible else view.y * 0.1
	_list.position = Vector2(_logo.position.x + 40.0, top)
	_list.size = Vector2(view.x * 0.42, 0)


func _clear() -> void:
	for button in buttons:
		button.queue_free()
	buttons.clear()


func _button(text: String, size: int, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.flat = true
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override(&"font_size", size)
	for state in [&"normal", &"hover", &"pressed", &"focus", &"disabled", &"hover_pressed"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_color_override(&"font_color", IDLE)
	button.add_theme_color_override(&"font_hover_color", LIT)
	button.add_theme_color_override(&"font_focus_color", LIT)
	button.add_theme_color_override(&"font_pressed_color", LIT)
	button.add_theme_color_override(&"font_hover_pressed_color", LIT)
	button.add_theme_color_override(&"font_outline_color", Color(0.02, 0.015, 0.03))
	button.add_theme_constant_override(&"outline_size", 6)
	button.pressed.connect(pressed)
	button.mouse_entered.connect(func() -> void: button.grab_focus())
	_list.add_child(button)
	buttons.append(button)
	return button


func _show_main() -> void:
	page = &"main"
	_clear()
	_layout()
	if Run.has_save():
		_button("Продолжить", 24, continue_run)
	_button("Проснуться", 24, wake)
	_button("Настройки", 24, _show_settings)
	_button("Выход", 24, quit)
	buttons[0].grab_focus.call_deferred()


func _show_settings() -> void:
	page = &"settings"
	_clear()
	_layout()
	var settings := get_node_or_null(^"/root/Settings")
	if settings == null:
		return
	for row: Array in settings.OPTIONS:
		var key: StringName = row[0]
		var button := _button("", 16, func() -> void: _step(key, 1))
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.set_meta(&"key", key)
		button.gui_input.connect(func(event: InputEvent) -> void:
			if event.is_action_pressed(&"ui_left"):
				_step(key, -1)
				button.accept_event()
			elif event.is_action_pressed(&"ui_right"):
				_step(key, 1)
				button.accept_event())
		if key in settings.DEFERRED:
			# Right under its row while a new choice waits: Apply (or why it cannot be applied).
			var apply := _button("", 16, func() -> void:
				settings.confirm(key)
				_refresh()
				button.grab_focus())
			apply.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			apply.set_meta(&"apply_for", key)
			apply.visible = false
	var back := _button("Назад", 16, _leave_settings)
	back.set_meta(&"back", true)
	_refresh()
	buttons[0].grab_focus.call_deferred()


## Back to the main page; a resolution not applied goes back to the one in force.
func _leave_settings() -> void:
	var settings := get_node_or_null(^"/root/Settings")
	if settings != null:
		settings.discard()
	_show_main()


func _step(key: StringName, by: int) -> void:
	var settings := get_node_or_null(^"/root/Settings")
	if settings != null:
		settings.step(key, by)
		_refresh()


## Each setting's row: its name, and its choice between arrows.
func _refresh() -> void:
	var settings := get_node_or_null(^"/root/Settings")
	if settings == null or page != &"settings":
		return
	for button in buttons:
		if button.has_meta(&"apply_for"):
			var target: StringName = button.get_meta(&"apply_for")
			var why: String = settings.blocked(target)
			button.visible = settings.is_pending(target)
			button.disabled = why != ""
			button.text = "      " + (tr(why) if why != "" else "> " + tr("Применить"))
			continue
		if not button.has_meta(&"key"):
			continue
		var key: StringName = button.get_meta(&"key")
		var name := tr(String(settings.option(key)[1]))
		button.text = "%s  < %s >" % [name, tr(settings.label(key))]


func _unhandled_input(event: InputEvent) -> void:
	if _leaving:
		return
	if event.is_action_pressed(&"ui_cancel") and page == &"settings":
		_leave_settings()
		get_viewport().set_input_as_handled()


## Into the game: the screen goes black and the opening begins in that black. A new run; the
## save stays until the first fire of this one writes over it.
func wake() -> void:
	if _leaving:
		return
	Run.reset()
	_enter_game()


## The run from the save: the hero wakes by the last fire he lit.
func continue_run() -> void:
	if _leaving or not Run.load_save():
		return
	_enter_game()


func _enter_game() -> void:
	_leaving = true
	for button in buttons:
		button.disabled = true
	_cursor.visible = false
	var fade := create_tween()
	fade.tween_property(_veil, ^"color:a", 1.0, 1.2).set_trans(Tween.TRANS_SINE)
	await fade.finished
	get_tree().change_scene_to_file(GAME)


func quit() -> void:
	get_tree().quit()
