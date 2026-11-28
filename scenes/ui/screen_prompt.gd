extends CanvasLayer
## Keeps a world-space Label3D readable. The retro filter resamples the whole 3D frame onto a
## coarse pixel grid, so text drawn in the world breaks up unless the camera is right next to it.
## adopt() hides the Label3D's own drawing and shows the same text, colour and visibility as a
## screen label above the filter, pinned to the Label3D's position. Game code keeps driving the
## Label3D (text, visible, modulate, position) as before.

const LAYER := 4
const FADE := 4.0

var source: Label3D
var max_distance := 16.0
var _label: Label


## Mirrors label on screen from now on. Size is the on-screen font size in pixels.
static func adopt(label: Label3D, size: int = 22, max_distance: float = 16.0) -> void:
	if label == null or label.has_node(^"ScreenPrompt"):
		return
	var mirror: CanvasLayer = (load("res://scenes/ui/screen_prompt.gd") as GDScript).new()
	mirror.name = "ScreenPrompt"
	mirror.source = label
	mirror.max_distance = max_distance
	mirror.layer = LAYER
	mirror.add_to_group(&"hud_overlay")
	var text := Label.new()
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override(&"font_size", size)
	text.add_theme_constant_override(&"outline_size", maxi(4, size / 4))
	text.add_theme_color_override(&"font_outline_color", Color(0.06, 0.04, 0.08, 0.95))
	text.add_theme_constant_override(&"shadow_offset_x", 0)
	text.add_theme_constant_override(&"shadow_offset_y", 2)
	text.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.6))
	text.visible = false
	mirror.add_child(text)
	mirror._label = text
	label.add_child(mirror)
	# The world copy is no longer drawn (no camera sees layer 0); the node stays for position,
	# text and visibility.
	label.layers = 0


func _process(_delta: float) -> void:
	if not is_instance_valid(source) or _label == null:
		return
	var camera := source.get_viewport().get_camera_3d() if source.is_inside_tree() else null
	if camera == null or not source.is_visible_in_tree() or source.text.is_empty():
		_label.visible = false
		return
	var at := source.global_position
	var distance := camera.global_position.distance_to(at)
	if camera.is_position_behind(at) or distance > max_distance:
		_label.visible = false
		return
	_label.text = source.text
	var color := source.modulate
	color.a *= clampf((max_distance - distance) / FADE, 0.0, 1.0)
	_label.modulate = color
	_label.reset_size()
	_label.position = (camera.unproject_position(at) - _label.size * 0.5).round()
	_label.visible = true
