extends Node
## Autoload "UiFont". The interface's lettering is Tiny5 (assets/fonts/tiny5.ttf, SIL OFL 1.1;
## latin, latin-ext, cyrillic and cyrillic-ext merged into one file), the project's default font
## (project.godot, gui/theme/custom_font), imported without smoothing. The interface stretches with
## the window (canvas_items, expand, fractional): the picture always fills the window or the
## screen. Whole-step scaling kept the letters' pixels even but drew the game at 1x in a black
## frame whenever the window was not a whole multiple of 1152 x 648 (a 1080p screen among them).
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
	get_tree().root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL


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
