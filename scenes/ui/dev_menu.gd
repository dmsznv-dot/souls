extends CanvasLayer
## The pause menu (Enter or Esc, or Start / Options on a pad): the game stops while it is open.
## Beside the menu, the controls: for the keyboard and mouse, an Xbox pad and a PlayStation pad,
## opened on the device last used (scenes/ui/pad.gd); LB / RB, Q / E or the tabs switch between
## them. After a death the menu's first entry raises the hero (as T, A or ✕ on the death screen).
##
## Interface: hides everything drawn over the picture (bars, titles, hints, prompts, the lock
## marker, foes' bars) for clean screenshots; it stays hidden after the menu closes until it is
## switched back on. God mode: the hero loses no health and no stamina, and every blow of the
## hero's kills. Keys while open: H interface, G god mode, Enter or Esc to resume.

const HUD_GROUP := &"hud_overlay"
const DEVICES: Array[StringName] = [&"pc", &"xbox", &"ps"]
const DEVICE_NAMES := ["PC", "Xbox", "PlayStation"]
## [what it does, keyboard and mouse, Xbox, PlayStation].
const CONTROLS := [
	["Move", "WASD", "Left stick", "Left stick"],
	["Camera", "Mouse", "Right stick", "Right stick"],
	["Light attack", "LMB", "RB", "R1"],
	["Heavy attack", "R", "RT", "R2"],
	["Block", "RMB", "LB", "L1"],
	["Parry", "Q", "LT", "L2"],
	["Roll", "Space", "B", "○"],
	["Jump", "F", "A", "✕"],
	["Sprint", "Shift (hold)", "L3 (press)", "L3 (press)"],
	["Lock on", "MMB", "R3", "R3"],
	["Switch target", "Wheel ↑ / ↓", "Right stick < >", "Right stick < >"],
	["Interact", "E", "X", "□"],
	["Flask", "C", "Y", "△"],
	["Rise after death", "T", "A", "✕"],
	["Pause", "Enter / Esc", "Menu", "Options"],
]

var hud_hidden := false
var god_mode := false
var open := false

var _panel: PanelContainer
var _hud_button: Button
var _god_button: Button
var _resume_button: Button
var _title_button: Button
var _rise_button: Button
var _tabs: Array[Button] = []
var _keys: Array[Label] = []
var shown_device: StringName = &"pc"

const TITLE := "res://scenes/menu/title.tscn"
var _mouse_before := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_panel.visible = false


func _build() -> void:
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.color = Color(0.02, 0.02, 0.03, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = PanelContainer.new()
	_panel.name = "Menu"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.053, 0.054, 0.071, 0.96)
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.69, 0.53, 0.32)
	style.content_margin_left = 36.0
	style.content_margin_right = 36.0
	style.content_margin_top = 22.0
	style.content_margin_bottom = 22.0
	_panel.add_theme_stylebox_override(&"panel", style)
	var holder := Control.new()
	holder.name = "Holder"
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)
	center.add_child(_panel)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override(&"separation", 40)
	_panel.add_child(sides)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	sides.add_child(column)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 26)
	title.add_theme_color_override(&"font_color", Color(0.86, 0.76, 0.58))
	column.add_child(title)
	_rise_button = _button(column, func() -> void: rise())
	_hud_button = _button(column, func() -> void: set_hud_hidden(not hud_hidden))
	_god_button = _button(column, func() -> void: set_god_mode(not god_mode))
	_resume_button = _button(column, func() -> void: close())
	_title_button = _button(column, func() -> void: to_title())
	var hint := Label.new()
	# God mode is a developer's switch: shown in the editor and debug builds, not in a release.
	hint.text = "H interface  ·  G god mode  ·  Enter / Esc resume" if OS.is_debug_build() else "H interface  ·  Enter / Esc resume"
	_build_controls(sides)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override(&"font_size", 13)
	hint.add_theme_color_override(&"font_color", Color(0.6, 0.58, 0.55))
	column.add_child(hint)
	_refresh()
	# The shade belongs with the panel.
	_panel.visibility_changed.connect(func() -> void: shade.visible = _panel.visible)


## The controls table: three device tabs over two columns, what it does and its button.
func _build_controls(parent: Node) -> void:
	var box := VBoxContainer.new()
	box.name = "Controls"
	box.add_theme_constant_override(&"separation", 8)
	parent.add_child(box)
	var heading := Label.new()
	heading.text = "Controls"
	heading.add_theme_font_size_override(&"font_size", 24)
	heading.add_theme_color_override(&"font_color", Color(0.86, 0.76, 0.58))
	box.add_child(heading)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 8)
	box.add_child(tabs)
	for i in DEVICES.size():
		var tab := Button.new()
		tab.text = DEVICE_NAMES[i]
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_ALL
		tab.custom_minimum_size = Vector2(120, 32)
		tab.add_theme_font_size_override(&"font_size", 16)
		var device: StringName = DEVICES[i]
		tab.pressed.connect(func() -> void: show_device(device))
		tabs.add_child(tab)
		_tabs.append(tab)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 32)
	grid.add_theme_constant_override(&"v_separation", 4)
	box.add_child(grid)
	for row: Array in CONTROLS:
		var what := Label.new()
		what.text = row[0]
		what.add_theme_font_size_override(&"font_size", 16)
		what.add_theme_color_override(&"font_color", Color(0.74, 0.71, 0.66))
		grid.add_child(what)
		var key := Label.new()
		key.add_theme_font_size_override(&"font_size", 16)
		key.add_theme_color_override(&"font_color", Color(0.97, 0.86, 0.62))
		grid.add_child(key)
		_keys.append(key)
	var switch := Label.new()
	switch.text = "LB / RB  device"
	switch.add_theme_font_size_override(&"font_size", 16)
	switch.add_theme_color_override(&"font_color", Color(0.6, 0.58, 0.55))
	box.add_child(switch)
	show_device(shown_device)


## Shows the controls of one device: &"pc", &"xbox" or &"ps".
func show_device(device: StringName) -> void:
	var index := maxi(0, DEVICES.find(device))
	shown_device = DEVICES[index]
	for i in _tabs.size():
		_tabs[i].button_pressed = i == index
	for i in _keys.size():
		_keys[i].text = CONTROLS[i][index + 1]


func _button(parent: Node, pressed: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(320, 40)
	button.add_theme_font_size_override(&"font_size", 18)
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(pressed)
	parent.add_child(button)
	return button


func _refresh() -> void:
	if _hud_button == null:
		return
	_hud_button.text = "Interface:  hidden" if hud_hidden else "Interface:  shown"
	_god_button.text = "God mode:  on" if god_mode else "God mode:  off"
	_god_button.visible = OS.is_debug_build()
	_rise_button.text = "Rise"
	_rise_button.visible = open and hero_fallen()
	_resume_button.text = "Resume"
	_title_button.text = "Main menu"


func _input(event: InputEvent) -> void:
	# The title screen is a menu of its own: no pause there.
	var scene := get_tree().current_scene
	if not open and scene != null and scene.is_in_group(&"no_pause"):
		return
	var toggle := false
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = (event as InputEventKey).physical_keycode
		if key in [KEY_ENTER, KEY_KP_ENTER] or (not open and key == KEY_ESCAPE):
			toggle = true
		elif open and key == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
		elif open and key == KEY_H:
			set_hud_hidden(not hud_hidden)
		elif open and key == KEY_G and OS.is_debug_build():
			set_god_mode(not god_mode)
		elif open and key in [KEY_Q, KEY_E]:
			_step_device(-1 if key == KEY_Q else 1)
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START:
		toggle = true
	elif open and event is InputEventJoypadButton and event.pressed \
			and (event as InputEventJoypadButton).button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_step_device(-1 if (event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER else 1)
		get_viewport().set_input_as_handled()
		return
	if toggle:
		if open:
			close()
		else:
			show_menu()
		get_viewport().set_input_as_handled()


func show_menu() -> void:
	if open:
		return
	open = true
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_panel.visible = true
	var pad := get_node_or_null(^"/root/Pad")
	show_device(pad.device if pad != null else &"pc")
	_refresh()
	get_tree().paused = true
	(_rise_button if _rise_button.visible else _resume_button).grab_focus()


func _step_device(by: int) -> void:
	show_device(DEVICES[posmod(DEVICES.find(shown_device) + by, DEVICES.size())])


## Whether the hero lies dead in the current scene (its "Player" with a "Combat").
func hero_fallen() -> bool:
	var scene := get_tree().current_scene
	var combat := scene.get_node_or_null(^"Player/Combat") if scene != null else null
	return combat != null and (combat.get("health") <= 0.0 or combat.get("action") == &"dead")


## Closes the menu and raises the hero: the scene's own rise, as from the death screen.
func rise() -> void:
	close()
	var press := InputEventAction.new()
	press.action = &"rise"
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventAction.new()
	release.action = &"rise"
	release.pressed = false
	Input.parse_input_event(release)


## Back to the title: the run ends.
func to_title() -> void:
	close()
	# What was done since the last fire is lost; the save keeps the run up to it.
	preload("res://scenes/game/run.gd").reset()
	get_tree().change_scene_to_file(TITLE)


func close() -> void:
	if not open:
		return
	open = false
	_panel.visible = false
	get_tree().paused = false
	Input.mouse_mode = _mouse_before


func set_hud_hidden(hidden: bool) -> void:
	hud_hidden = hidden
	_refresh()
	_apply_hud()


func set_god_mode(on: bool) -> void:
	god_mode = on
	_refresh()


## Every frame (cheap): prompts and bars come and go with the scenes, so new ones follow too.
func _process(_delta: float) -> void:
	if hud_hidden:
		_apply_hud()


func _apply_hud() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		for child in scene.get_children():
			if child is CanvasLayer and child.name == &"Interface":
				(child as CanvasLayer).visible = not hud_hidden
	for node in get_tree().get_nodes_in_group(HUD_GROUP):
		if node is CanvasLayer:
			(node as CanvasLayer).visible = not hud_hidden
		elif node is CanvasItem:
			(node as CanvasItem).visible = not hud_hidden
