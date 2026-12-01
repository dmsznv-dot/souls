extends RefCounted
## The interface's bars in the game's own look (the frame of the flask's slot,
## scenes/ui/flask_slot.gd): a hard black outline and a bronze trim, a dark well, and a fill with
## a lit top row and a shaded bottom one, drawn as small pixel textures and stretched only
## sideways, never smoothed. Applied by name as each bar enters the tree (scenes/ui/ui_font.gd);
## the place name over the hero's bars goes (the zone's title is shown as you enter it).

const OUTLINE := Color(0.02, 0.016, 0.024)
const TRIM := Color(0.62, 0.47, 0.28)
const WELL := Color(0.07, 0.06, 0.08, 0.94)
## Fill colour and height in pixels per bar.
const BARS := {
	&"PlayerHP": [Color(0.72, 0.2, 0.17), 14],
	&"Vitality": [Color(0.72, 0.2, 0.17), 14],
	&"Stamina": [Color(0.36, 0.66, 0.42), 10],
	&"Focus": [Color(0.44, 0.42, 0.88), 8],
	&"GuardHP": [Color(0.7, 0.16, 0.14), 14],
	&"BossHP": [Color(0.7, 0.16, 0.14), 14],
	&"OpponentHealth": [Color(0.7, 0.16, 0.14), 12],
	&"Posture": [Color(0.86, 0.62, 0.28), 8],
}
## Labels that named the place over the hero's bars.
const PLACE_LABELS: Array[StringName] = [&"GroupStatus"]

static var _cache := {}


static func is_bar(node: Node) -> bool:
	return node is ProgressBar and BARS.has(StringName(node.name))


static func is_place_label(node: Node) -> bool:
	if not node is Label:
		return false
	if PLACE_LABELS.has(StringName(node.name)):
		return true
	return node.name == &"Caption" and node.get_parent() != null and node.get_parent().name == &"HeroMeters"


static func style(bar: ProgressBar) -> void:
	var spec: Array = BARS[StringName(bar.name)]
	var height: int = spec[1]
	bar.custom_minimum_size.y = height
	bar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bar.add_theme_stylebox_override(&"background", _box("well", WELL, height))
	bar.add_theme_stylebox_override(&"fill", _box("fill", spec[0], height))


## A 6-px-wide strip as tall as the bar: outline, trim, then the inside; its 2-px edges stay
## put and the middle stretches sideways.
static func _box(kind: String, color: Color, height: int) -> StyleBoxTexture:
	var key := "%s %s %d" % [kind, color.to_html(), height]
	if _cache.has(key):
		return _cache[key]
	var image := Image.create(6, height, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in 6:
			var edge := mini(mini(x, 5 - x), mini(y, height - 1 - y))
			var pixel: Color
			if edge == 0:
				pixel = OUTLINE
			elif edge == 1:
				pixel = TRIM
			elif kind == "well":
				pixel = WELL.lerp(OUTLINE, 0.5) if y == 2 else WELL
			elif y == 2:
				pixel = color.lightened(0.35)
			elif y >= height - 3:
				pixel = color.darkened(0.35)
			else:
				pixel = color
			image.set_pixel(x, y, pixel)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(image)
	box.texture_margin_left = 2
	box.texture_margin_right = 2
	box.texture_margin_top = 2
	box.texture_margin_bottom = 2
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	_cache[key] = box
	return box
