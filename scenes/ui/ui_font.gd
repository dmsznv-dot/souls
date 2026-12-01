extends Node
## Autoload "UiFont". The interface's lettering is Tiny5 (assets/fonts/tiny5.ttf, SIL OFL 1.1;
## latin, latin-ext, cyrillic and cyrillic-ext merged into one file), the project's default font
## (project.godot, gui/theme/custom_font), imported without smoothing; the interface is scaled by
## whole steps only (display/window/stretch/scale_mode = integer).
##
## Tiny5 is drawn on an 8 px grid (1024 units per em, 128 per pixel; capitals 5 px tall), so it is
## crisp only at multiples of 8 px. Every font size set on a Control is snapped to the nearest
## multiple of 8, 16 at least (at 8 the capitals are 5 px, too small to read), as the Control
## enters the tree.
##
## Text placed in the world (Label3D) would be drawn under the retro filter, which resamples the
## 3D frame onto a coarse grid and breaks the letters up: each Label3D is mirrored on screen above
## the filter (scenes/ui/screen_prompt.gd) as it enters the tree, unless it carries the meta
## "in_world" or was adopted already with its own size.

const ScreenPrompt = preload("res://scenes/ui/screen_prompt.gd")
const HudStyle = preload("res://scenes/ui/hud_style.gd")
const GRID := 8
const LEAST := 16
const SIZES := [&"font_size", &"normal_font_size", &"bold_font_size", &"italics_font_size", &"mono_font_size"]


func _ready() -> void:
	ThemeDB.fallback_font_size = LEAST
	get_tree().node_added.connect(_on_node_added)
	get_tree().root.size_changed.connect(_fit)
	_fit()


## Whole steps while the window holds the base size at least; below it (a small window, the
## editor's Game tab) whole steps would leave a scale of 1 and crop the interface, so the scale
## goes fractional until the window is large enough again.
func _fit() -> void:
	var window := get_tree().root
	var base := window.content_scale_size
	if base == Vector2i.ZERO:
		base = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width", 1152),
				ProjectSettings.get_setting("display/window/size/viewport_height", 648))
	var small := window.size.x < base.x or window.size.y < base.y
	window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL if small else Window.CONTENT_SCALE_STRETCH_INTEGER


static func snap(size: int) -> int:
	return maxi(LEAST, roundi(float(size) / GRID) * GRID)


func _on_node_added(node: Node) -> void:
	if node is Control:
		_snap_sizes.call_deferred(node)
		if HudStyle.is_bar(node) or HudStyle.is_place_label(node):
			_hud.call_deferred(node)
	elif node is Label3D:
		_mirror.call_deferred(node)


func _snap_sizes(control: Control) -> void:
	if not is_instance_valid(control):
		return
	for size_name: StringName in SIZES:
		if control.has_theme_font_size_override(size_name):
			var size := control.get_theme_font_size(size_name)
			var snapped := snap(size)
			if snapped != size:
				control.add_theme_font_size_override(size_name, snapped)


## The bars in the game's look, and no place name over the hero's (scenes/ui/hud_style.gd).
func _hud(control: Control) -> void:
	if not is_instance_valid(control):
		return
	if control is ProgressBar:
		HudStyle.style(control)
	else:
		control.visible = false


func _mirror(label: Label3D) -> void:
	if not is_instance_valid(label) or not label.is_inside_tree() or label.has_meta(&"in_world"):
		return
	if label.has_node(^"ScreenPrompt"):
		return
	ScreenPrompt.adopt(label, 16, 16.0)
