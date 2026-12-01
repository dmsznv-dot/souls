extends Node
## Sitting by the court's bonfire after the Gatekeeper (docs/story.md, "Prologue"): the hero sits
## on the stone where Anxiety sat, and the view leaves him to a film camera. The arrows (or the
## stick, A / D, the D-pad) cut between set-ups around the fire, each with its own lens: through
## the flames, over his shoulder, a long lens from behind a pillar, from above, in profile, and
## watched as if through a gap. Interact gets him up again and hands the game back.
##
## The Compatibility renderer has no depth of field (Godot warns "only available when using the
## Forward+ or Mobile renderer"), so an out-of-focus foreground is laid over the frame instead:
## soft dark shapes and bokeh rings under the retro pass, which pixelates and dithers them like
## the rest of the picture.

const SitPose = preload("res://scenes/characters/sit_pose.gd")

## The stone's top, above the ground.
const SEAT_TOP := 0.44
## Film gate height (full frame) for showing a lens's focal length from the vertical field of view.
const GATE_HEIGHT := 24.0

## One set-up: where the eye is and where it looks, in the frame of the seat (u: toward the fire,
## p: across, y: up; metres from the seat), the vertical field of view, and what stands blurred
## in front of the lens.
const SHOTS := [
	{"name": "сквозь огонь", "eye": Vector3(5.4, 0.8, 1.1), "look": Vector3(0.0, 0.95, 0.0), "fov": 27.0, "fore": &"embers"},
	{"name": "через плечо", "eye": Vector3(-0.95, 1.62, 0.5), "look": Vector3(1.9, 0.55, 0.0), "fov": 58.0, "fore": &"shoulder"},
	{"name": "из-за колонны", "eye": Vector3(-2.4, 1.45, 5.0), "look": Vector3(0.5, 1.0, 0.0), "fov": 16.0, "fore": &"pillar"},
	{"name": "сверху", "eye": Vector3(1.0, 7.5, 1.2), "look": Vector3(0.95, 0.3, 0.0), "fov": 42.0, "fore": &"beam"},
	{"name": "профиль", "eye": Vector3(0.5, 0.9, -3.6), "look": Vector3(0.45, 0.85, 0.0), "fov": 33.0, "fore": &"rubble"},
	{"name": "панорама", "eye": Vector3(-0.7, 3.6, 5.0), "look": Vector3(0.9, 0.3, 0.0), "fov": 100.0, "fore": &"fisheye", "wide": true},
	{"name": "подглядывание", "eye": Vector3(-6.0, 0.75, -2.6), "look": Vector3(0.2, 1.05, 0.0), "fov": 22.0, "fore": &"gap"},
]

## Letterbox: the picture's height as a share of the screen's (2.39 : 1 on a 16 : 9 screen), and a
## wider one (about 2.76 : 1) for the fisheye panorama.
const FRAME := 0.75
const WIDE_FRAME := 0.645

signal stood_up

var court: Node3D
var hero: CharacterBody3D
var seated := false
var _health_at_sit := 0.0
var shot := 0
var _seat: Transform3D
var _toward: Vector3
var _across: Vector3
var _game_camera: Camera3D
var _camera: Camera3D
var _lens: CanvasLayer
var _fore: Control
var _hint: CanvasLayer
var _lens_label: Label
var _clock := 0.0
var _drop := 0.37
var _bokeh_drift: Array[Control] = []
var _bars: Array[ColorRect] = []
var _fisheye: ColorRect
var interface_hidden := false
var _hidden_overlays: Array[Node] = []


func setup(court_node: Node3D, hero_body: CharacterBody3D, seat: Transform3D, fire: Vector3) -> void:
	court = court_node
	hero = hero_body
	_seat = seat
	var to_fire := fire - seat.origin
	to_fire.y = 0.0
	_toward = to_fire.normalized()
	_across = Vector3(_toward.z, 0.0, -_toward.x)


## A point in the seat's frame (toward the fire, up, across) in the world.
func _at(local: Vector3) -> Vector3:
	return _seat.origin + _toward * local.x + Vector3.UP * local.y + _across * local.z


func sit() -> void:
	if seated:
		return
	seated = true
	shot = 0
	var combat := hero.get_node_or_null(^"Combat")
	_health_at_sit = combat.health if combat != null else 0.0
	hero.set("can_fight", false)
	hero.set_physics_process(false)
	hero.velocity = Vector3.ZERO
	var rig := hero.get_node("Heading/Rig") as Node3D
	var scale_y := rig.global_basis.get_scale().y
	_drop = maxf(0.0, (0.8 * scale_y - (SEAT_TOP + 0.04)) / scale_y)
	hero.global_position = _seat.origin + _toward * 0.06
	(hero.get_node("Heading") as Node3D).global_rotation.y = atan2(-_toward.x, -_toward.z)
	hero.reset_physics_interpolation()
	_set_hud(false)
	# The world's own prompts and foe bars (screen overlays) stay out of the film.
	for overlay in court.get_tree().get_nodes_in_group(&"hud_overlay"):
		if overlay is CanvasLayer and (overlay as CanvasLayer).visible:
			(overlay as CanvasLayer).visible = false
			_hidden_overlays.append(overlay)
	_game_camera = court.get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.name = "FireWatchCamera"
	_camera.far = 200.0
	court.add_child(_camera)
	_camera.current = true
	_build_lens()
	_show(0)


func stand() -> void:
	if not seated:
		return
	seated = false
	if is_instance_valid(_camera):
		_camera.queue_free()
	if is_instance_valid(_lens):
		_lens.queue_free()
	if is_instance_valid(_hint):
		_hint.queue_free()
	interface_hidden = false
	for overlay in _hidden_overlays:
		if is_instance_valid(overlay):
			(overlay as CanvasLayer).visible = true
	_hidden_overlays.clear()
	if is_instance_valid(_game_camera):
		_game_camera.current = true
	hero.global_position = _seat.origin + _toward * 0.75 + Vector3.UP * 0.05
	hero.reset_physics_interpolation()
	hero.set_physics_process(true)
	hero.set("can_fight", true)
	var rig := hero.get_node_or_null(^"CameraRig")
	if rig != null and rig.has_method(&"snap"):
		(rig as Node3D).rotation.y = atan2(-_toward.x, -_toward.z)
		rig.snap()
	_set_hud(true)
	stood_up.emit()


## Hides the words on screen (the hints, the lens): only the picture and its bars stay.
func hide_interface(hidden: bool) -> void:
	interface_hidden = hidden
	if is_instance_valid(_hint):
		_hint.visible = not hidden


## Sets the letterbox to show a picture this tall (share of the screen).
func _frame(height: float) -> void:
	var bar := (1.0 - height) * 0.5
	if _bars.size() == 2:
		_bars[0].anchor_bottom = bar
		_bars[1].anchor_top = 1.0 - bar


func next_shot(step: int) -> void:
	_show(posmod(shot + step, SHOTS.size()))


func _show(index: int) -> void:
	shot = index
	var set_up: Dictionary = SHOTS[index]
	_camera.fov = set_up.fov
	_place(0.0)
	_camera.reset_physics_interpolation()
	_lay_foreground(set_up.fore)
	var wide: bool = set_up.get("wide", false)
	_fisheye.visible = wide
	_frame(WIDE_FRAME if wide else FRAME)
	var lens := "%d %s" % [roundi(focal_length(set_up.fov)), tr("мм")]
	_lens_label.text = "  ·  ".join([lens, tr("рыбий глаз"), tr(set_up.name)] if wide else [lens, tr(set_up.name)])
	_lens_label.modulate.a = 1.0
	var fade := _lens_label.create_tween()
	fade.tween_interval(1.6)
	fade.tween_property(_lens_label, ^"modulate:a", 0.0, 0.8)


## Focal length (mm, full frame) for a vertical field of view in degrees.
static func focal_length(fov: float) -> float:
	return GATE_HEIGHT * 0.5 / tan(deg_to_rad(fov) * 0.5)


## The eye breathes a little, as a camera held on a tripod in wind does.
func _place(t: float) -> void:
	var set_up: Dictionary = SHOTS[shot]
	var sway := Vector3(sin(t * 0.37) * 0.025, sin(t * 0.29 + 1.1) * 0.018, sin(t * 0.23 + 2.0) * 0.02)
	var eye := _at(set_up.eye) + sway
	_camera.global_position = eye
	_camera.look_at(_at(set_up.look), Vector3.UP)


func _physics_process(delta: float) -> void:
	if not seated:
		return
	# A blow gets him up at once.
	var combat := hero.get_node_or_null(^"Combat")
	if combat != null and combat.health < _health_at_sit:
		stand()
		return
	_clock += delta
	var rig: Node3D = hero.get_node_or_null(^"Heading/Rig")
	if rig != null:
		rig.apply_motion(&"locomotion", 0.0, Vector2.ZERO, delta)
		SitPose.apply(rig.get("skeleton"), _drop, 0.32)
	_place(_clock)
	for i in _bokeh_drift.size():
		var ring := _bokeh_drift[i]
		if is_instance_valid(ring):
			ring.position.y -= delta * (6.0 + float(i % 3) * 4.0)
			ring.position.x += sin(_clock * 0.7 + i) * delta * 5.0
			if ring.position.y < ring.get_parent_area_size().y * 0.45:
				ring.position.y = ring.get_parent_area_size().y * 1.02


func _unhandled_input(event: InputEvent) -> void:
	if not seated:
		return
	if event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_right"):
		next_shot(1)
	elif event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_left"):
		next_shot(-1)
	elif event.is_action_pressed(&"interact") or event.is_action_pressed(&"ui_cancel"):
		stand()
	elif (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_H) \
			or (event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK):
		hide_interface(not interface_hidden)
	else:
		return
	get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- the lens

func _build_lens() -> void:
	# Under the retro pass (layer 0), so the overlay is pixelated and dithered like the scene.
	_lens = CanvasLayer.new()
	_lens.name = "FireWatchLens"
	_lens.layer = -1
	court.add_child(_lens)
	var frame := Control.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.add_child(frame)
	# The fisheye bend, drawn first so it bends the 3D frame only, not what is laid over it.
	_fisheye = ColorRect.new()
	_fisheye.name = "Fisheye"
	_fisheye.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fisheye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bend := ShaderMaterial.new()
	bend.shader = preload("res://scenes/fx/fisheye.gdshader")
	_fisheye.material = bend
	_fisheye.visible = false
	frame.add_child(_fisheye)
	_fore = Control.new()
	_fore.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fore.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_fore)
	# Letterbox bars.
	_bars.clear()
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.anchor_right = 1.0
		bar.anchor_top = 0.0 if top else 0.875
		bar.anchor_bottom = 0.125 if top else 1.0
		frame.add_child(bar)
		_bars.append(bar)
	_hint = CanvasLayer.new()
	_hint.name = "FireWatchHint"
	_hint.layer = 41
	court.add_child(_hint)
	var hint := Label.new()
	hint.text = "< >  Ракурс     H / Select  Скрыть надписи     E / A  Встать"
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 0.91
	hint.anchor_bottom = 0.98
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override(&"font_size", 16)
	hint.add_theme_color_override(&"font_color", Color(0.72, 0.7, 0.66))
	_hint.add_child(hint)
	_lens_label = Label.new()
	_lens_label.anchor_left = 0.6
	_lens_label.anchor_right = 0.97
	_lens_label.anchor_top = 0.03
	_lens_label.anchor_bottom = 0.1
	_lens_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_lens_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_lens_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lens_label.add_theme_font_size_override(&"font_size", 16)
	_lens_label.add_theme_color_override(&"font_color", Color(0.85, 0.82, 0.74))
	_hint.add_child(_lens_label)


## What stands out of focus between the lens and the hero for a set-up.
func _lay_foreground(kind: StringName) -> void:
	for child in _fore.get_children():
		child.queue_free()
	_bokeh_drift.clear()
	var dark := Color(0.015, 0.012, 0.02)
	match kind:
		&"embers":
			# Sparks off the fire right at the lens: soft warm rings drifting up.
			var rng := RandomNumberGenerator.new()
			rng.seed = 41
			for i in 9:
				var size := rng.randf_range(0.06, 0.16)
				var ring := _soft(Vector2(rng.randf_range(0.05, 0.9), rng.randf_range(0.55, 0.95)),
						Vector2(size, size * 1.78), Color(1.0, 0.55, 0.2, rng.randf_range(0.18, 0.4)), true)
				_bokeh_drift.append(ring)
		&"shoulder":
			_soft(Vector2(-0.12, 0.35), Vector2(0.42, 0.9), Color(dark, 0.92))
		&"pillar":
			_band(0.0, 0.26, Color(dark, 0.97), true)
			_band(0.86, 0.14, Color(dark, 0.9), false)
		&"beam":
			var beam := _band(0.04, 0.2, Color(dark, 0.9), true)
			beam.anchor_top = -0.5
			beam.anchor_bottom = 1.5
			beam.rotation = deg_to_rad(-24.0)
		&"rubble":
			_soft(Vector2(-0.12, 0.56), Vector2(0.5, 0.6), Color(dark, 0.96))
			_soft(Vector2(0.68, 0.62), Vector2(0.45, 0.55), Color(dark, 0.92))
		&"gap":
			# Watched through a gap in broken masonry: a soft, uneven window in the dark.
			_window(Color(dark, 0.98))


## A soft blob (a radial falloff), position and size in fractions of the screen.
func _soft(at: Vector2, size: Vector2, color: Color, ring: bool = false) -> Control:
	var gradient := Gradient.new()
	if ring:
		# Bokeh: a disc with a brighter rim, as an out-of-focus point of light looks.
		gradient.offsets = PackedFloat32Array([0.0, 0.62, 0.7, 0.74])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.0)])
	else:
		gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 128
	texture.height = 128
	var view := TextureRect.new()
	view.texture = texture
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.modulate = color
	view.anchor_left = at.x
	view.anchor_top = at.y
	view.anchor_right = at.x + size.x
	view.anchor_bottom = at.y + size.y
	_fore.add_child(view)
	return view


## A soft vertical band from one edge (a pillar's edge out of focus).
func _band(from: float, width: float, color: Color, solid_left: bool) -> Control:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var solid := Color(1, 1, 1, 1)
	var clear := Color(1, 1, 1, 0)
	gradient.colors = PackedColorArray([solid, Color(1, 1, 1, 0.8), clear] if solid_left else [clear, Color(1, 1, 1, 0.8), solid])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 4
	var view := TextureRect.new()
	view.texture = texture
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.modulate = color
	view.anchor_left = from
	view.anchor_right = from + width
	view.anchor_top = -0.1
	view.anchor_bottom = 1.1
	_fore.add_child(view)
	return view


## Dark all round but for an uneven soft opening a little off centre.
func _window(color: Color) -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.34, 0.6, 0.8])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 1)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.54, 0.5)
	texture.fill_to = Vector2(1.04, 0.5)
	texture.width = 256
	texture.height = 256
	var view := TextureRect.new()
	view.texture = texture
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.modulate = color
	view.anchor_left = -0.05
	view.anchor_right = 1.05
	view.anchor_top = -0.1
	view.anchor_bottom = 1.1
	_fore.add_child(view)
	# Broken edges biting into the opening.
	_soft(Vector2(0.6, 0.02), Vector2(0.34, 0.5), Color(color, 0.97))
	_soft(Vector2(0.0, 0.55), Vector2(0.34, 0.5), Color(color, 0.97))
	_soft(Vector2(0.2, -0.05), Vector2(0.22, 0.3), Color(color, 0.9))


func _set_hud(on: bool) -> void:
	var hud := court.get_node_or_null(^"Interface")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = on
