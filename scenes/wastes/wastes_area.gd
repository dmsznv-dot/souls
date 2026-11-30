extends "res://scenes/zones/zone_area.gd"
## The Wastes: where the warden's ring leads. Flat grey ground under a fog that swallows
## everything past a few metres. Far ahead one light burns; walk to it and it is a lantern on a
## stake at a crossroads, over a grave without a stone, apart from every other grave in the
## game. Walk any other way and the fog gives nothing back: past REACH from the grave the ground
## goes on but the hero is drawn back, so only the light leads anywhere.
##
## At the grave: the sign is read, and interact lies the hero down. The screen goes white, the
## last line is his own, and the road begins again at the court.
##
## Local space: the hero arrives at the origin facing -Z; the grave is GRAVE.

signal story(text: String)

## Within the camera's 80 m: from the arrival the light is just in sight through the fog.
const GRAVE := Vector3(0.0, 0.0, -70.0)
## Beyond this distance from the grave the hero is held back (the fog has no other way out);
## past 80 m the light is lost, and turning round finds it again.
const REACH := 105.0
## Where the hero hears each line, by distance from the grave.
const LINES := [
	[200.0, "Fog. Somewhere ahead, a light."],
	[30.0, "A crossroads. A stake. No stone."],
	[5.0, "HERE LIES THE ONE WHO DID NOT GO"],
]
const LAST_LINE := "I know. I chose."
## The mound beside the stake, and how near it the hero can lie down.
const MOUND := GRAVE + Vector3(2.6, 0.0, -2.6)
const LIE_REACH := 2.6
const START_SCENE := "res://scenes/expedition/boss_court.tscn"

var lain := false
var _said := 0
var _prompt: Label3D
var _beacon: MeshInstance3D
var _lantern: OmniLight3D
var _clock := 0.0


func _init() -> void:
	zone_id = "wastes"
	weather_preset = &"wastes"
	title = "THE WASTES"
	bounds = AABB(Vector3(-130, -5, -190), Vector3(260, 50, 240))
	entry_local = Vector3(0, 0.05, 0)
	respawn_local = Vector3(0, 0.05, 0)
	load_distance = Vector2(400.0, 500.0)


func _layout() -> void:
	var ash := material("wastes_ash", Color(0.2, 0.2, 0.21), 0.95)
	box(Vector3(GRAVE.x, -0.5, GRAVE.z), Vector3(260, 1.0, 260), ash)
	await pace()
	# Low tufts and stones with no collision: the eye has something to pass, nothing to reach.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7301
	var tuft := material("wastes_tuft", Color(0.42, 0.41, 0.36), 0.95)
	var rock := material("wastes_rock", Color(0.27, 0.27, 0.29), 0.9)
	for i in 420:
		var at := Vector3(rng.randf_range(-110, 110), 0.0, rng.randf_range(-175, 35))
		if Vector2(at.x - GRAVE.x, at.z - GRAVE.z).length() < 6.0:
			continue
		if i % 3 == 0:
			var size := Vector3(rng.randf_range(0.3, 0.9), rng.randf_range(0.15, 0.5), rng.randf_range(0.3, 0.8))
			box(at + Vector3(0, size.y * 0.3, 0), size, rock, rng.randf() * TAU, false)
		else:
			box(at + Vector3(0, 0.12, 0), Vector3(0.06, rng.randf_range(0.15, 0.45), 0.06), tuft, rng.randf() * TAU, false)
		if i % 60 == 0:
			await pace()
	_crossroads()
	await pace()
	_grave()


## Two worn tracks meeting at the grave, darker than the ash round them.
func _crossroads() -> void:
	var track := material("wastes_track", Color(0.24, 0.23, 0.22), 0.95)
	box(GRAVE + Vector3(0, 0.01, 0), Vector3(2.2, 0.02, 90.0), track, 0.0, false)
	box(GRAVE + Vector3(0, 0.012, 0), Vector3(2.2, 0.02, 90.0), track, PI * 0.5, false)


func _grave() -> void:
	var earth := material("wastes_earth", Color(0.2, 0.17, 0.14), 0.95)
	var wood_dark := material("wastes_wood", Color(0.26, 0.19, 0.13), 0.9)
	var mound_at := MOUND
	box(mound_at + Vector3(0, 0.18, 0), Vector3(1.1, 0.36, 2.2), earth, PI * 0.25)
	box(mound_at + Vector3(0, 0.38, 0), Vector3(0.8, 0.12, 1.8), earth, PI * 0.25, false)
	# The stake at the head, a board nailed across it, the lantern hung from its top.
	var stake := GRAVE + Vector3(1.9, 0.0, -1.9)
	box(stake + Vector3(0, 0.9, 0), Vector3(0.12, 1.8, 0.12), wood_dark, PI * 0.25)
	box(stake + Vector3(0, 1.2, 0), Vector3(0.7, 0.24, 0.04), wood_dark, PI * 0.25, false)
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.text = "HERE LIES\nTHE ONE WHO\nDID NOT GO"
	sign.font_size = 22
	sign.pixel_size = 0.0035
	sign.modulate = Color(0.85, 0.8, 0.7)
	sign.outline_size = 0
	_content.add_child(sign)
	sign.position = stake + Vector3(-0.05, 1.2, 0.05)
	sign.rotation.y = PI * 0.25
	_lantern = lamp(stake + Vector3(-0.3, 1.75, 0.3), 3.2, 7.0, Color(1.0, 0.72, 0.42), &"lantern", "GraveLantern")
	var glass := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3(0.16, 0.22, 0.16)
	glass.mesh = cube
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.78, 0.45)
	glass.material_override = glow
	_content.add_child(glass)
	glass.position = _lantern.position
	# The light seen through the fog from afar: a faint column the fog does not touch.
	_beacon = MeshInstance3D.new()
	_beacon.name = "Beacon"
	var quad := QuadMesh.new()
	quad.size = Vector2(5.0, 36.0)
	_beacon.mesh = quad
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shine.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shine.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	shine.disable_fog = true
	shine.albedo_color = Color(1.0, 0.62, 0.3, 0.5)
	# A soft tall glow, brightest just over the lantern, fading up and to the sides.
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.35, Color(1, 1, 1, 0.35))
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.92)
	texture.fill_to = Vector2(1.0, 0.92)
	texture.width = 64
	texture.height = 256
	shine.albedo_texture = texture
	shine.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beacon.material_override = shine
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(_beacon)
	_beacon.position = _lantern.position + Vector3(0, 36.0 * 0.5 - 36.0 * 0.08, 0)
	_prompt = Label3D.new()
	_prompt.name = "Prompt"
	_prompt.text = "E / A   Lie down"
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.font_size = 40
	_prompt.pixel_size = 0.004
	_prompt.outline_size = 8
	_prompt.visible = false
	_content.add_child(_prompt)
	_prompt.position = mound_at + Vector3(0, 1.6, 0)


## The fog closes in: denser and paler than the forest's, low under a grey sky.
func activate() -> void:
	super()
	var world: WorldEnvironment = null
	for node in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		world = node
	if world != null and world.environment != null:
		var env: Environment = world.environment
		env.fog_enabled = true
		env.fog_light_color = Color(0.13, 0.135, 0.15)
		env.fog_light_energy = 1.0
		env.fog_density = 0.09
		env.fog_sky_affect = 1.0
		env.fog_height_density = 0.0
		env.fog_aerial_perspective = 0.0


func distance_to_grave() -> float:
	if not is_instance_valid(player):
		return INF
	var here := to_local(player.global_position)
	return Vector2(here.x - GRAVE.x, here.z - GRAVE.z).length()


func can_lie_down() -> bool:
	if lain or not active or not is_instance_valid(player):
		return false
	var here := to_local(player.global_position) - MOUND
	return Vector2(here.x, here.z).length() < LIE_REACH and absf(here.y) < 1.0


func _physics_process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_beacon):
		var shine := _beacon.material_override as StandardMaterial3D
		shine.albedo_color.a = 0.5 + 0.1 * sin(_clock * 0.7)
	if not active or not prepared or not is_instance_valid(player):
		return
	var distance := distance_to_grave()
	# Every way but the light's leads back into the fog.
	if distance > REACH:
		var here := to_local(player.global_position)
		var flat := Vector2(here.x - GRAVE.x, here.z - GRAVE.z).normalized() * REACH
		player.global_position = to_global(Vector3(GRAVE.x + flat.x, here.y, GRAVE.z + flat.y))
	while _said < LINES.size() and distance < float(LINES[_said][0]):
		story.emit(String(LINES[_said][1]))
		_said += 1
	if is_instance_valid(_prompt):
		_prompt.visible = can_lie_down()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and can_lie_down():
		get_viewport().set_input_as_handled()
		lie_down()


## The end: the hero lies down by the grave, the screen goes white, his own last line, and the
## road begins again at the court.
func lie_down() -> void:
	if lain:
		return
	lain = true
	_prompt.visible = false
	player.set("can_fight", false)
	player.set_physics_process(false)
	var rig := player.get_node_or_null(^"Heading/Rig")
	if rig != null and rig.has_method(&"lie_down"):
		rig.lie_down()
	var veil := ColorRect.new()
	veil.color = Color(0.92, 0.92, 0.94, 0.0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	layer.add_child(veil)
	var words := Label.new()
	words.text = LAST_LINE
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.add_theme_color_override(&"font_color", Color(0.12, 0.12, 0.14))
	words.add_theme_font_size_override(&"font_size", 28)
	words.modulate.a = 0.0
	layer.add_child(words)
	var tween := create_tween()
	tween.tween_interval(1.6)
	tween.tween_property(veil, ^"color:a", 1.0, 4.0)
	tween.tween_property(words, ^"modulate:a", 1.0, 1.6)
	tween.tween_interval(4.0)
	tween.tween_property(words, ^"modulate:a", 0.0, 1.6)
	tween.tween_interval(1.0)
	tween.tween_callback(func() -> void: get_tree().change_scene_to_file(START_SCENE))
