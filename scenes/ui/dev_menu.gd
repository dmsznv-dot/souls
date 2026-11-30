extends CanvasLayer
## The pause menu (Enter, or Start on a pad): the game stops while it is open.
##
## Interface: hides everything drawn over the picture (bars, titles, hints, prompts, the lock
## marker, foes' bars) for clean screenshots; it stays hidden after the menu closes until it is
## switched back on. God mode: the hero loses no health and no stamina, and every blow of the
## hero's kills. Keys while open: H interface, G god mode, Enter or Esc to resume.

const HUD_GROUP := &"hud_overlay"

var hud_hidden := false
var god_mode := false
var open := false

var _panel: PanelContainer
var _hud_button: Button
var _god_button: Button
var _resume_button: Button
var _title_button: Button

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
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 12)
	_panel.add_child(column)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 26)
	title.add_theme_color_override(&"font_color", Color(0.86, 0.76, 0.58))
	column.add_child(title)
	_hud_button = _button(column, func() -> void: set_hud_hidden(not hud_hidden))
	_god_button = _button(column, func() -> void: set_god_mode(not god_mode))
	_resume_button = _button(column, func() -> void: close())
	_title_button = _button(column, func() -> void: to_title())
	var hint := Label.new()
	hint.text = "H interface  ·  G god mode  ·  Enter / Esc resume"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override(&"font_size", 13)
	hint.add_theme_color_override(&"font_color", Color(0.6, 0.58, 0.55))
	column.add_child(hint)
	_refresh()
	# The shade belongs with the panel.
	_panel.visibility_changed.connect(func() -> void: shade.visible = _panel.visible)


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
	_hud_button.text = "Interface:  %s" % ("hidden" if hud_hidden else "shown")
	_god_button.text = "God mode:  %s" % ("on" if god_mode else "off")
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
		if key in [KEY_ENTER, KEY_KP_ENTER]:
			toggle = true
		elif open and key == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
		elif open and key == KEY_H:
			set_hud_hidden(not hud_hidden)
		elif open and key == KEY_G:
			set_god_mode(not god_mode)
	elif event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START:
		toggle = true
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
	_refresh()
	get_tree().paused = true
	_hud_button.grab_focus()


## Back to the title: the run ends.
func to_title() -> void:
	close()
	Engine.remove_meta(&"prologue_seen")
	Engine.remove_meta(&"anxiety_spoken")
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
