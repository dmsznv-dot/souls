extends CanvasLayer
## The flask's slot, bottom left: a square with a pixel flask in it (amber while there is a
## draught left, dark glass when empty), the draughts left in its corner, and beside it the button
## that drinks, named for the device in use (scenes/ui/pad.gd).

const Pad = preload("res://scenes/ui/pad.gd")
## The flask, row by row: # outline, c cork, g glass, h highlight, l liquid.
const ART := [
	"....####....",
	"....#cc#....",
	"....#cc#....",
	".....##.....",
	"....#gg#....",
	"....#gg#....",
	"...#gggg#...",
	"..#gggggg#..",
	".#gghggggg#.",
	".#ghllllll#.",
	".#gllllllg#.",
	".#gllllllg#.",
	"..#llllll#..",
	"...######...",
]
const PIXEL := 4
const SIZE := 64
const COLORS := {
	"#": Color(0.09, 0.07, 0.06),
	"c": Color(0.5, 0.34, 0.2),
	"g": Color(0.34, 0.38, 0.4, 0.75),
	"h": Color(0.86, 0.9, 0.92),
	"l": Color(1.0, 0.66, 0.26),
}

var left := 1
var slot: Panel
var count: Label
var button: Label
var _icon: Control


func _ready() -> void:
	name = "FlaskSlot"
	layer = 10
	add_to_group(&"hud_overlay")
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_left = 0.0
	holder.anchor_right = 0.0
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_left = 24.0
	holder.offset_right = 24.0 + SIZE + 64.0
	holder.offset_top = -24.0 - SIZE
	holder.offset_bottom = -24.0
	add_child(holder)
	slot = Panel.new()
	slot.name = "Slot"
	slot.size = Vector2(SIZE, SIZE)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.05, 0.05, 0.07, 0.78)
	frame.border_color = Color(0.69, 0.53, 0.32)
	frame.set_border_width_all(2)
	slot.add_theme_stylebox_override(&"panel", frame)
	holder.add_child(slot)
	_icon = Control.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.size = Vector2(ART[0].length() * PIXEL, ART.size() * PIXEL)
	_icon.position = ((Vector2(SIZE, SIZE) - _icon.size) * 0.5).floor()
	_icon.draw.connect(_draw_flask)
	slot.add_child(_icon)
	count = Label.new()
	count.name = "Count"
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.add_theme_font_size_override(&"font_size", 16)
	count.add_theme_color_override(&"font_outline_color", Color(0.04, 0.03, 0.05))
	count.add_theme_constant_override(&"outline_size", 6)
	count.position = Vector2(SIZE - 18, SIZE - 22)
	slot.add_child(count)
	button = Label.new()
	button.name = "Button"
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_theme_font_size_override(&"font_size", 32)
	button.add_theme_color_override(&"font_color", Color(0.97, 0.86, 0.62))
	button.add_theme_color_override(&"font_outline_color", Color(0.04, 0.03, 0.05))
	button.add_theme_constant_override(&"outline_size", 6)
	button.position = Vector2(SIZE + 14, SIZE * 0.5 - 20)
	holder.add_child(button)
	var pad := get_node_or_null(^"/root/Pad")
	if pad != null:
		pad.device_changed.connect(func(_device: StringName) -> void: _show())
	_show()


func set_left(draughts: int) -> void:
	left = draughts
	_show()


func _show() -> void:
	if count == null:
		return
	count.text = str(left)
	count.add_theme_color_override(&"font_color", Color(0.97, 0.86, 0.62) if left > 0 else Color(0.5, 0.46, 0.42))
	var pad := get_node_or_null(^"/root/Pad")
	button.text = Pad.glyphs("C / Y", pad.device if pad != null else &"pc")
	_icon.queue_redraw()


func _draw_flask() -> void:
	for y in ART.size():
		var row: String = ART[y]
		for x in row.length():
			var mark := row[x]
			if not COLORS.has(mark):
				continue
			var color: Color = COLORS[mark]
			if mark == "l" and left <= 0:
				color = Color(0.16, 0.17, 0.19, 0.8)
			_icon.draw_rect(Rect2(x * PIXEL, y * PIXEL, PIXEL, PIXEL), color)

